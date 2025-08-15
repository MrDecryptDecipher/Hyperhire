// src/domain/reservations.mo
import Array "mo:base/Array";
import Text "mo:base/Text";
import Debug "mo:base/Debug";
import Time "mo:base/Time";
import Int "mo:base/Int";
import Nat "mo:base/Nat";
import Buffer "mo:base/Buffer";

import Types "../models/types";
import Validation "validation";
import Pricing "pricing";
import Availability "availability";
import CanDBClient "../store/candb_client";

module {
  public type ReservationService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create reservation service
  public func createReservationService(dbClient: CanDBClient.CanDBClient) : ReservationService {
    { dbClient = dbClient }
  };

  // Create a hold on dates
  public func createHold(
    service: ReservationService,
    request: Types.HoldRequest,
    guestId: Text
  ) : async Types.ApiResponse<Types.HoldResponse> {
    // Validate input
    switch (validateHoldRequest(request, guestId)) {
      case (#Err(error)) return #Err(error);
      case (#Ok(_)) {};
    };

    try {
      // Check for existing idempotency record
      switch (await service.dbClient.getIdempotencyRecord(guestId, request.idempotencyKey)) {
        case (?existing) {
          // Return existing reservation
          switch (await service.dbClient.getReservation(existing.reservationId)) {
            case (?reservation) {
              return #Ok({
                reservationId = reservation.reservationId;
                listingId = reservation.listingId;
                checkIn = reservation.checkIn;
                checkOut = reservation.checkOut;
                holdExpiresAt = switch (reservation.holdExpiresAt) { case (?exp) exp; case null 0 };
                totalUSD = reservation.totalUSD;
                status = reservation.status;
              });
            };
            case null {
              return #Err({
                error = "Idempotency record found but reservation missing";
                code = #BAD_REQUEST;
              });
            };
          }
        };
        case null {}; // No existing record, proceed with new hold
      };

      // Verify listing exists and get details
      switch (await service.dbClient.getListing(request.listingId)) {
        case (?listing) {
          // Validate guest capacity
          if (not Validation.isValidCapacity(request.guests, listing.capacity)) {
            return #Err({
              error = "Guest count exceeds listing capacity";
              code = #OVER_CAPACITY;
            });
          };

          // Check availability
          let availabilityService = Availability.createAvailabilityService(service.dbClient);
          let dateRange = Validation.expandDateRange(request.checkIn, request.checkOut);
          
          let datesAvailable = await Availability.areDatesAvailable(availabilityService, request.listingId, dateRange);
          if (not datesAvailable) {
            return #Err({
              error = "Selected dates are not available";
              code = #OVERLAP;
            });
          };

          // Calculate pricing
          let calendarDays = await service.dbClient.scanCalendarDays(request.listingId, ?request.checkIn, ?request.checkOut);
          let pricingContext = {
            listing = listing;
            checkIn = request.checkIn;
            checkOut = request.checkOut;
            guests = request.guests;
            calendarDays = calendarDays;
          };

          switch (Pricing.calculatePricing(pricingContext)) {
            case (?pricing) {
              // Create reservation
              let reservationId = generateReservationId();
              let holdMinutes = Validation.validateHoldMinutes(request.holdMinutes);
              let holdExpiresAt = Time.now() + (holdMinutes * 60 * 1_000_000_000);

              let reservation = {
                reservationId = reservationId;
                listingId = request.listingId;
                guestId = guestId;
                checkIn = request.checkIn;
                checkOut = request.checkOut;
                guests = request.guests;
                status = #HOLD;
                holdExpiresAt = ?holdExpiresAt;
                totalUSD = pricing.totalUSD;
                idempotencyKey = request.idempotencyKey;
                createdAt = Time.now();
              };

              // Atomic operation: create reservation and update calendar
              await service.dbClient.putReservation(reservation);
              await service.dbClient.putIdempotencyRecord(guestId, request.idempotencyKey, reservationId);
              
              // Update calendar days with hold
              for (date in dateRange.vals()) {
                // Get existing calendar day or create new one
                let existingDay = await service.dbClient.getCalendarDay(request.listingId, date);
                let priceUSD = switch (existingDay) {
                  case (?day) day.priceUSD;
                  case null listing.nightlyRateUSD;
                };

                let calendarDay = {
                  date = date;
                  priceUSD = priceUSD;
                  isBlocked = false;
                  reservationId = null;
                  holdExpiresAt = ?holdExpiresAt;
                };
                await service.dbClient.putCalendarDay(request.listingId, calendarDay);
              };

              #Ok({
                reservationId = reservationId;
                listingId = request.listingId;
                checkIn = request.checkIn;
                checkOut = request.checkOut;
                holdExpiresAt = holdExpiresAt;
                totalUSD = pricing.totalUSD;
                status = #HOLD;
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
      Debug.print("Error creating hold");
      #Err({
        error = "Failed to create hold";
        code = #BAD_REQUEST;
      })
    }
  };

  // Confirm a hold
  public func confirmReservation(
    service: ReservationService,
    request: Types.ConfirmRequest,
    guestId: Text
  ) : async Types.ApiResponse<Types.ReservationResponse> {
    // Validate input
    if (not Validation.isValidReservationId(request.reservationId)) {
      return #Err({
        error = "Invalid reservation ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      // Get reservation
      switch (await service.dbClient.getReservation(request.reservationId)) {
        case (?reservation) {
          // Verify ownership
          if (reservation.guestId != guestId) {
            return #Err({
              error = "Unauthorized to confirm this reservation";
              code = #UNAUTHORIZED;
            });
          };

          // Verify reservation details match
          if (reservation.listingId != request.listingId or 
              reservation.checkIn != request.checkIn or 
              reservation.checkOut != request.checkOut) {
            return #Err({
              error = "Reservation details do not match";
              code = #BAD_REQUEST;
            });
          };

          // Check current status
          switch (reservation.status) {
            case (#HOLD) {
              // Check if hold is still valid
              switch (reservation.holdExpiresAt) {
                case (?expiry) {
                  if (expiry <= Time.now()) {
                    return #Err({
                      error = "Hold has expired";
                      code = #HOLD_EXPIRED;
                    });
                  };
                };
                case null {
                  return #Err({
                    error = "Invalid hold state";
                    code = #INVALID_STATE;
                  });
                };
              };

              // Update reservation status
              let confirmedReservation = {
                reservation with
                status = #CONFIRMED;
                holdExpiresAt = null;
              };
              await service.dbClient.putReservation(confirmedReservation);

              // Update calendar days with confirmed reservation
              let dateRange = Validation.expandDateRange(request.checkIn, request.checkOut);
              for (date in dateRange.vals()) {
                switch (await service.dbClient.getCalendarDay(request.listingId, date)) {
                  case (?calendarDay) {
                    let updatedDay = {
                      calendarDay with
                      reservationId = ?request.reservationId;
                      holdExpiresAt = null;
                    };
                    await service.dbClient.putCalendarDay(request.listingId, updatedDay);
                  };
                  case null {}; // Calendar day not found, skip
                };
              };

              #Ok({
                reservationId = request.reservationId;
                status = #CONFIRMED;
              })
            };
            case (#CONFIRMED) {
              // Already confirmed
              #Ok({
                reservationId = request.reservationId;
                status = #CONFIRMED;
              })
            };
            case _ #Err({
              error = "Cannot confirm reservation in current state";
              code = #INVALID_STATE;
            });
          }
        };
        case null #Err({
          error = "Reservation not found";
          code = #NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error confirming reservation");
      #Err({
        error = "Failed to confirm reservation";
        code = #BAD_REQUEST;
      })
    }
  };

  // Generate unique reservation ID
  private func generateReservationId() : Text {
    let timestamp = Int.abs(Time.now() / 1_000_000); // Convert to milliseconds
    "RES-" # Nat.toText(timestamp)
  };

  // Validate hold request
  private func validateHoldRequest(request: Types.HoldRequest, guestId: Text) : Types.ApiResponse<()> {
    // Validate listing ID
    if (not Validation.isValidListingId(request.listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    // Validate guest ID
    if (not Validation.isValidUserId(guestId)) {
      return #Err({
        error = "Invalid guest ID format";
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

    // Validate idempotency key
    if (request.idempotencyKey.size() == 0 or request.idempotencyKey.size() > 100) {
      return #Err({
        error = "Invalid idempotency key";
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

  // Cancel a reservation
  public func cancelReservation(
    service: ReservationService,
    request: Types.CancelRequest,
    guestId: Text
  ) : async Types.ApiResponse<Types.ReservationResponse> {
    // Validate input
    if (not Validation.isValidReservationId(request.reservationId)) {
      return #Err({
        error = "Invalid reservation ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      // Get reservation
      switch (await service.dbClient.getReservation(request.reservationId)) {
        case (?reservation) {
          // Verify ownership
          if (reservation.guestId != guestId) {
            return #Err({
              error = "Unauthorized to cancel this reservation";
              code = #UNAUTHORIZED;
            });
          };

          // Verify reservation details match
          if (reservation.listingId != request.listingId or
              reservation.checkIn != request.checkIn or
              reservation.checkOut != request.checkOut) {
            return #Err({
              error = "Reservation details do not match";
              code = #BAD_REQUEST;
            });
          };

          // Check if cancellation is allowed
          switch (reservation.status) {
            case (#HOLD or #CONFIRMED) {
              // Update reservation status
              let cancelledReservation = {
                reservation with
                status = #CANCELLED;
                holdExpiresAt = null;
              };
              await service.dbClient.putReservation(cancelledReservation);

              // Free up calendar days
              let dateRange = Validation.expandDateRange(request.checkIn, request.checkOut);
              for (date in dateRange.vals()) {
                switch (await service.dbClient.getCalendarDay(request.listingId, date)) {
                  case (?calendarDay) {
                    let freedDay = {
                      calendarDay with
                      reservationId = null;
                      holdExpiresAt = null;
                    };
                    await service.dbClient.putCalendarDay(request.listingId, freedDay);
                  };
                  case null {}; // Calendar day not found, skip
                };
              };

              #Ok({
                reservationId = request.reservationId;
                status = #CANCELLED;
              })
            };
            case (#CANCELLED) {
              // Already cancelled
              #Ok({
                reservationId = request.reservationId;
                status = #CANCELLED;
              })
            };
            case _ #Err({
              error = "Cannot cancel reservation in current state";
              code = #INVALID_STATE;
            });
          }
        };
        case null #Err({
          error = "Reservation not found";
          code = #NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error cancelling reservation");
      #Err({
        error = "Failed to cancel reservation";
        code = #BAD_REQUEST;
      })
    }
  };

  // Get reservation details
  public func getReservation(
    service: ReservationService,
    reservationId: Text,
    guestId: Text
  ) : async Types.ApiResponse<Types.Reservation> {
    if (not Validation.isValidReservationId(reservationId)) {
      return #Err({
        error = "Invalid reservation ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      switch (await service.dbClient.getReservation(reservationId)) {
        case (?reservation) {
          // Verify ownership
          if (reservation.guestId != guestId) {
            return #Err({
              error = "Unauthorized to view this reservation";
              code = #UNAUTHORIZED;
            });
          };
          #Ok(reservation)
        };
        case null #Err({
          error = "Reservation not found";
          code = #NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error getting reservation");
      #Err({
        error = "Failed to retrieve reservation";
        code = #BAD_REQUEST;
      })
    }
  };

  // Get user's reservations
  public func getUserReservations(
    service: ReservationService,
    guestId: Text,
    status: ?Types.ReservationStatus
  ) : async Types.ApiResponse<[Types.Reservation]> {
    if (not Validation.isValidUserId(guestId)) {
      return #Err({
        error = "Invalid guest ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      // Scan all reservations (in production, this would be optimized with proper indexing)
      let allReservations = await service.dbClient.scan("RESERVATIONS", null, null, null, ?true);
      let userReservationsBuffer = Buffer.Buffer<Types.Reservation>(0);

      for (entity in allReservations.entities.vals()) {
        switch (await service.dbClient.getReservation(entity.sk)) {
          case (?reservation) {
            if (reservation.guestId == guestId) {
              switch (status) {
                case (?filterStatus) {
                  if (reservation.status == filterStatus) {
                    userReservationsBuffer.add(reservation);
                  };
                };
                case null {
                  userReservationsBuffer.add(reservation);
                };
              };
            };
          };
          case null {};
        };
      };

      #Ok(Buffer.toArray(userReservationsBuffer))
    } catch (error) {
      Debug.print("Error getting user reservations");
      #Err({
        error = "Failed to retrieve user reservations";
        code = #BAD_REQUEST;
      })
    }
  };
}
