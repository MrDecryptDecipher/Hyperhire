// src/domain/availability.mo
import Array "mo:base/Array";
import Text "mo:base/Text";
import Debug "mo:base/Debug";
import Time "mo:base/Time";
import Int "mo:base/Int";
import Buffer "mo:base/Buffer";

import Types "../models/types";
import Validation "validation";
import Pricing "pricing";
import CanDBClient "../store/candb_client";

module {
  public type AvailabilityService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create availability service
  public func createAvailabilityService(dbClient: CanDBClient.CanDBClient) : AvailabilityService {
    { dbClient = dbClient }
  };

  // Check availability for a date range
  public func checkAvailability(
    service: AvailabilityService,
    request: Types.AvailabilityRequest
  ) : async Types.ApiResponse<Types.AvailabilityResponse> {
    // Validate input parameters
    switch (validateAvailabilityRequest(request)) {
      case (#Err(error)) return #Err(error);
      case (#Ok(_)) {};
    };

    try {
      // Get listing details
      switch (await service.dbClient.getListing(request.listingId)) {
        case (?listing) {
          // Validate guest capacity
          if (not Validation.isValidCapacity(request.guests, listing.capacity)) {
            return #Err({
              error = "Guest count exceeds listing capacity";
              code = #OVER_CAPACITY;
            });
          };

          // Get calendar data for the date range
          let dateRange = Validation.expandDateRange(request.checkIn, request.checkOut);
          let calendarDays = await service.dbClient.scanCalendarDays(
            request.listingId, 
            ?request.checkIn, 
            ?request.checkOut
          );

          // Check for conflicts and build night info
          let (nightInfos, blockReasons) = await buildNightInfos(dateRange, calendarDays, listing);

          // Calculate pricing
          let pricingContext = {
            listing = listing;
            checkIn = request.checkIn;
            checkOut = request.checkOut;
            guests = request.guests;
            calendarDays = calendarDays;
          };

          switch (Pricing.calculatePricing(pricingContext)) {
            case (?pricing) {
              #Ok({
                listingId = request.listingId;
                checkIn = request.checkIn;
                checkOut = request.checkOut;
                nights = nightInfos;
                subtotalUSD = pricing.subtotalUSD;
                fees = { cleaning = pricing.cleaningFeeUSD };
                totalUSD = pricing.totalUSD;
                blockReasons = blockReasons;
              })
            };
            case null #Err({
              error = "Failed to calculate pricing";
              code = #BAD_REQUEST;
            });
          }
        };
        case null #Err({
          error = "Listing not found";
          code = #LISTING_NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error checking availability");
      #Err({
        error = "Failed to check availability";
        code = #BAD_REQUEST;
      })
    }
  };

  // Build night information with conflict detection
  private func buildNightInfos(
    dateRange: [Text],
    calendarDays: [Types.CalendarDay],
    listing: Types.Listing
  ) : async ([Types.NightInfo], [Text]) {
    let nightInfosBuffer = Buffer.Buffer<Types.NightInfo>(dateRange.size());
    let blockReasonsBuffer = Buffer.Buffer<Text>(0);
    let currentTime = Time.now();

    for (date in dateRange.vals()) {
      // Find calendar entry for this date
      let calendarDay = Array.find<Types.CalendarDay>(calendarDays, func(day) { day.date == date });
      
      let (nightInfo, blockReason) = switch (calendarDay) {
        case (?day) {
          // Check if date is blocked
          if (day.isBlocked) {
            ({
              date = date;
              priceUSD = day.priceUSD;
              blocked = true;
            }, ?"Date is blocked by host")
          } else {
            // Check for existing reservations
            switch (day.reservationId) {
              case (?resId) {
                ({
                  date = date;
                  priceUSD = day.priceUSD;
                  blocked = true;
                }, ?"Date already reserved")
              };
              case null {
                // Check for active holds
                switch (day.holdExpiresAt) {
                  case (?expiry) {
                    if (expiry > currentTime) {
                      ({
                        date = date;
                        priceUSD = day.priceUSD;
                        blocked = true;
                      }, ?"Date has active hold")
                    } else {
                      // Hold expired, date is available
                      ({
                        date = date;
                        priceUSD = day.priceUSD;
                        blocked = false;
                      }, null)
                    }
                  };
                  case null {
                    // No hold, date is available
                    ({
                      date = date;
                      priceUSD = day.priceUSD;
                      blocked = false;
                    }, null)
                  };
                }
              };
            }
          }
        };
        case null {
          // No calendar entry, use default pricing and mark as available
          ({
            date = date;
            priceUSD = listing.nightlyRateUSD;
            blocked = false;
          }, null)
        };
      };

      nightInfosBuffer.add(nightInfo);
      switch (blockReason) {
        case (?reason) blockReasonsBuffer.add(reason);
        case null {};
      };
    };

    (Buffer.toArray(nightInfosBuffer), Buffer.toArray(blockReasonsBuffer))
  };

  // Validate availability request
  private func validateAvailabilityRequest(request: Types.AvailabilityRequest) : Types.ApiResponse<()> {
    // Validate listing ID
    if (not Validation.isValidListingId(request.listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    // Validate date range
    if (not Validation.isValidDateRange(request.checkIn, request.checkOut)) {
      return #Err({
        error = "Invalid date range";
        code = #INVALID_RANGE;
      });
    };

    // Validate guest count
    if (request.guests == 0) {
      return #Err({
        error = "Guest count must be at least 1";
        code = #BAD_REQUEST;
      });
    };

    // Check maximum nights
    switch (Validation.calculateNights(request.checkIn, request.checkOut)) {
      case (?nights) {
        if (nights > Types.MAX_NIGHTS) {
          return #Err({
            error = "Stay exceeds maximum allowed nights";
            code = #MAX_NIGHTS;
          });
        };
      };
      case null {
        return #Err({
          error = "Invalid date range";
          code = #INVALID_RANGE;
        });
      };
    };

    #Ok(())
  };

  // Check if specific dates are available (utility function)
  public func areDatesAvailable(
    service: AvailabilityService,
    listingId: Text,
    dates: [Text]
  ) : async Bool {
    try {
      let calendarDays = await service.dbClient.scanCalendarDays(listingId, null, null);
      let currentTime = Time.now();

      for (date in dates.vals()) {
        switch (Array.find<Types.CalendarDay>(calendarDays, func(day) { day.date == date })) {
          case (?day) {
            // Check if blocked
            if (day.isBlocked) return false;
            
            // Check for reservations
            switch (day.reservationId) {
              case (?_) return false;
              case null {};
            };
            
            // Check for active holds
            switch (day.holdExpiresAt) {
              case (?expiry) {
                if (expiry > currentTime) return false;
              };
              case null {};
            };
          };
          case null {}; // No calendar entry means available
        };
      };
      
      true
    } catch (error) {
      Debug.print("Error checking date availability");
      false
    }
  };

  // Block specific dates (admin function)
  public func blockDates(
    service: AvailabilityService,
    listingId: Text,
    dates: [Text],
    reason: Text
  ) : async Types.ApiResponse<()> {
    if (not Validation.isValidListingId(listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      // Get listing to use default pricing
      switch (await service.dbClient.getListing(listingId)) {
        case (?listing) {
          for (date in dates.vals()) {
            if (Validation.isValidDateISO(date)) {
              let calendarDay = {
                date = date;
                priceUSD = listing.nightlyRateUSD;
                isBlocked = true;
                reservationId = null;
                holdExpiresAt = null;
              };
              await service.dbClient.putCalendarDay(listingId, calendarDay);
            };
          };
          #Ok(())
        };
        case null #Err({
          error = "Listing not found";
          code = #LISTING_NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error blocking dates");
      #Err({
        error = "Failed to block dates";
        code = #BAD_REQUEST;
      })
    }
  };

  // Unblock specific dates (admin function)
  public func unblockDates(
    service: AvailabilityService,
    listingId: Text,
    dates: [Text]
  ) : async Types.ApiResponse<()> {
    if (not Validation.isValidListingId(listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      // Get listing to use default pricing
      switch (await service.dbClient.getListing(listingId)) {
        case (?listing) {
          for (date in dates.vals()) {
            if (Validation.isValidDateISO(date)) {
              let calendarDay = {
                date = date;
                priceUSD = listing.nightlyRateUSD;
                isBlocked = false;
                reservationId = null;
                holdExpiresAt = null;
              };
              await service.dbClient.putCalendarDay(listingId, calendarDay);
            };
          };
          #Ok(())
        };
        case null #Err({
          error = "Listing not found";
          code = #LISTING_NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error unblocking dates");
      #Err({
        error = "Failed to unblock dates";
        code = #BAD_REQUEST;
      })
    }
  };

  // Get availability summary for a listing
  public func getAvailabilitySummary(
    service: AvailabilityService,
    listingId: Text,
    startDate: Text,
    endDate: Text
  ) : async Types.ApiResponse<{
    totalDays: Nat;
    availableDays: Nat;
    blockedDays: Nat;
    reservedDays: Nat;
  }> {
    if (not Validation.isValidListingId(listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    if (not Validation.isValidDateRange(startDate, endDate)) {
      return #Err({
        error = "Invalid date range";
        code = #INVALID_RANGE;
      });
    };

    try {
      let dateRange = Validation.expandDateRange(startDate, endDate);
      let calendarDays = await service.dbClient.scanCalendarDays(listingId, ?startDate, ?endDate);
      let currentTime = Time.now();
      
      var availableDays = 0;
      var blockedDays = 0;
      var reservedDays = 0;

      for (date in dateRange.vals()) {
        switch (Array.find<Types.CalendarDay>(calendarDays, func(day) { day.date == date })) {
          case (?day) {
            if (day.isBlocked) {
              blockedDays += 1;
            } else {
              switch (day.reservationId) {
                case (?_) reservedDays += 1;
                case null {
                  switch (day.holdExpiresAt) {
                    case (?expiry) {
                      if (expiry > currentTime) {
                        reservedDays += 1; // Active hold counts as reserved
                      } else {
                        availableDays += 1;
                      }
                    };
                    case null availableDays += 1;
                  };
                };
              };
            };
          };
          case null availableDays += 1; // No calendar entry means available
        };
      };

      #Ok({
        totalDays = dateRange.size();
        availableDays = availableDays;
        blockedDays = blockedDays;
        reservedDays = reservedDays;
      })
    } catch (error) {
      Debug.print("Error getting availability summary");
      #Err({
        error = "Failed to get availability summary";
        code = #BAD_REQUEST;
      })
    }
  };
}
