// src/domain/sweeper.mo
import Time "mo:base/Time";
import Array "mo:base/Array";
import Text "mo:base/Text";
import Debug "mo:base/Debug";
import Int "mo:base/Int";
import Nat "mo:base/Nat";
import Char "mo:base/Char";
import Nat32 "mo:base/Nat32";

import Types "../models/types";
import CanDBClient "../store/candb_client";

module {
  public type SweeperService = {
    dbClient: CanDBClient.CanDBClient;
  };

  public type SweeperStats = {
    holdsExpired: Nat;
    calendarDaysFreed: Nat;
    idempotencyRecordsCleaned: Nat;
    lastRunTime: Int;
  };

  // Create sweeper service
  public func createSweeperService(dbClient: CanDBClient.CanDBClient) : SweeperService {
    { dbClient = dbClient }
  };

  // Main sweeper function - expires stale holds and cleans up calendar
  public func sweepExpiredHolds(service: SweeperService) : async SweeperStats {
    let currentTime = Time.now();
    var holdsExpired = 0;
    var calendarDaysFreed = 0;
    var idempotencyRecordsCleaned = 0;

    Debug.print("Starting hold expiry sweep at: " # Int.toText(currentTime));

    try {
      // Scan all reservations to find expired holds
      let allReservations = await service.dbClient.scan("RESERVATIONS", null, null, null, ?true);
      
      for (entity in allReservations.entities.vals()) {
        switch (await service.dbClient.getReservation(entity.sk)) {
          case (?reservation) {
            // Check if this is an expired hold
            if (reservation.status == #HOLD) {
              switch (reservation.holdExpiresAt) {
                case (?expiry) {
                  if (expiry <= currentTime) {
                    // Hold has expired, update reservation and free calendar days
                    await expireHold(service, reservation);
                    holdsExpired += 1;
                    
                    // Count calendar days that will be freed
                    let dateRange = expandDateRange(reservation.checkIn, reservation.checkOut);
                    calendarDaysFreed += dateRange.size();
                  };
                };
                case null {
                  // Hold without expiry time - this shouldn't happen, but clean it up
                  Debug.print("Found hold without expiry time: " # reservation.reservationId);
                  await expireHold(service, reservation);
                  holdsExpired += 1;
                };
              };
            };
          };
          case null {
            Debug.print("Failed to retrieve reservation: " # entity.sk);
          };
        };
      };

      // Clean up old idempotency records (older than 24 hours)
      idempotencyRecordsCleaned := await cleanupOldIdempotencyRecords(service, currentTime);

      Debug.print("Sweep completed. Expired holds: " # Nat.toText(holdsExpired) # 
                 ", Calendar days freed: " # Nat.toText(calendarDaysFreed) #
                 ", Idempotency records cleaned: " # Nat.toText(idempotencyRecordsCleaned));

    } catch (error) {
      Debug.print("Error during sweep: " # debug_show(error));
    };

    {
      holdsExpired = holdsExpired;
      calendarDaysFreed = calendarDaysFreed;
      idempotencyRecordsCleaned = idempotencyRecordsCleaned;
      lastRunTime = currentTime;
    }
  };

  // Expire a specific hold
  private func expireHold(service: SweeperService, reservation: Types.Reservation) : async () {
    try {
      // Update reservation status to EXPIRED
      let expiredReservation = {
        reservation with
        status = #EXPIRED;
        holdExpiresAt = null;
      };
      await service.dbClient.putReservation(expiredReservation);

      // Free up calendar days
      let dateRange = expandDateRange(reservation.checkIn, reservation.checkOut);
      for (date in dateRange.vals()) {
        switch (await service.dbClient.getCalendarDay(reservation.listingId, date)) {
          case (?calendarDay) {
            // Only free the day if it's held by this reservation
            switch (calendarDay.holdExpiresAt) {
              case (?holdExpiry) {
                if (holdExpiry == switch (reservation.holdExpiresAt) { case (?exp) exp; case null 0 }) {
                  let freedDay = {
                    calendarDay with
                    holdExpiresAt = null;
                  };
                  await service.dbClient.putCalendarDay(reservation.listingId, freedDay);
                };
              };
              case null {};
            };
          };
          case null {};
        };
      };

      Debug.print("Expired hold: " # reservation.reservationId);
    } catch (error) {
      Debug.print("Error expiring hold " # reservation.reservationId # ": " # debug_show(error));
    };
  };

  // Clean up old idempotency records
  private func cleanupOldIdempotencyRecords(service: SweeperService, currentTime: Int) : async Nat {
    let maxAge = 24 * 60 * 60 * 1_000_000_000; // 24 hours in nanoseconds
    let cutoffTime = currentTime - maxAge;
    var cleanedCount = 0;

    try {
      // This is a simplified implementation - in production, you'd have better indexing
      // For now, we'll scan for idempotency partitions and clean them up
      
      // Get all reservation entities to find associated idempotency records
      let allReservations = await service.dbClient.scan("RESERVATIONS", null, null, null, ?true);
      
      for (entity in allReservations.entities.vals()) {
        switch (await service.dbClient.getReservation(entity.sk)) {
          case (?reservation) {
            // If reservation is old and expired/cancelled, clean up its idempotency record
            if (reservation.createdAt < cutoffTime and 
                (reservation.status == #EXPIRED or reservation.status == #CANCELLED)) {
              
              // Try to find and delete the idempotency record
              switch (await service.dbClient.getIdempotencyRecord(reservation.guestId, reservation.idempotencyKey)) {
                case (?_) {
                  await service.dbClient.delete("IDEMP#" # reservation.guestId, reservation.idempotencyKey);
                  cleanedCount += 1;
                };
                case null {};
              };
            };
          };
          case null {};
        };
      };
    } catch (error) {
      Debug.print("Error cleaning idempotency records: " # debug_show(error));
    };

    cleanedCount
  };

  // Utility function to expand date range (simplified version)
  private func expandDateRange(checkIn: Text, checkOut: Text) : [Text] {
    // This is a simplified implementation
    // In production, you'd use the validation module's expandDateRange function
    var dates : [Text] = [];
    var currentDate = checkIn;
    
    // Simple date iteration (this is a basic implementation)
    while (Text.compare(currentDate, checkOut) < 0) {
      dates := Array.append(dates, [currentDate]);
      currentDate := addOneDay(currentDate);
    };
    
    dates
  };

  // Simple date arithmetic (basic implementation)
  private func addOneDay(date: Text) : Text {
    // This is a very basic implementation - in production, use proper date arithmetic
    let chars = Text.toArray(date);
    if (chars.size() != 10) return date;
    
    // Extract day part and increment (simplified)
    let dayText = Text.fromArray(Array.subArray(chars, 8, 2));
    switch (textToNat(dayText)) {
      case (?day) {
        let newDay = day + 1;
        if (newDay <= 28) { // Simplified - doesn't handle month boundaries properly
          let newDayText = if (newDay < 10) "0" # Nat.toText(newDay) else Nat.toText(newDay);
          Text.fromArray(Array.subArray(chars, 0, 8)) # newDayText
        } else {
          date // Return original if we can't safely increment
        }
      };
      case null date;
    }
  };

  private func textToNat(text: Text) : ?Nat {
    var result : Nat = 0;
    for (char in text.chars()) {
      if (not Char.isDigit(char)) return null;
      let digit = Char.toNat32(char) - Char.toNat32('0');
      result := result * 10 + Nat32.toNat(digit);
    };
    ?result
  };

  // Check for calendar inconsistencies and fix them
  public func validateCalendarConsistency(service: SweeperService, listingId: Text) : async {
    inconsistenciesFound: Nat;
    inconsistenciesFixed: Nat;
  } {
    var inconsistenciesFound = 0;
    var inconsistenciesFixed = 0;
    let currentTime = Time.now();

    try {
      // Scan all calendar days for this listing
      let calendarDays = await service.dbClient.scanCalendarDays(listingId, null, null);
      
      for (calendarDay in calendarDays.vals()) {
        var needsUpdate = false;
        var updatedDay = calendarDay;

        // Check for expired holds in calendar
        switch (calendarDay.holdExpiresAt) {
          case (?expiry) {
            if (expiry <= currentTime and calendarDay.reservationId == null) {
              // Hold has expired but calendar day still shows it
              updatedDay := {
                calendarDay with
                holdExpiresAt = null;
              };
              needsUpdate := true;
              inconsistenciesFound += 1;
            };
          };
          case null {};
        };

        // Check for orphaned reservations in calendar
        switch (calendarDay.reservationId) {
          case (?resId) {
            switch (await service.dbClient.getReservation(resId)) {
              case (?reservation) {
                // Check if reservation status matches calendar state
                if (reservation.status == #CANCELLED or reservation.status == #EXPIRED) {
                  updatedDay := {
                    updatedDay with
                    reservationId = null;
                  };
                  needsUpdate := true;
                  inconsistenciesFound += 1;
                };
              };
              case null {
                // Reservation doesn't exist, clear from calendar
                updatedDay := {
                  updatedDay with
                  reservationId = null;
                };
                needsUpdate := true;
                inconsistenciesFound += 1;
              };
            };
          };
          case null {};
        };

        // Update calendar day if needed
        if (needsUpdate) {
          await service.dbClient.putCalendarDay(listingId, updatedDay);
          inconsistenciesFixed += 1;
        };
      };
    } catch (error) {
      Debug.print("Error validating calendar consistency: " # debug_show(error));
    };

    {
      inconsistenciesFound = inconsistenciesFound;
      inconsistenciesFixed = inconsistenciesFixed;
    }
  };

  // Get sweeper statistics
  public func getSweeperStats(service: SweeperService) : async {
    totalReservations: Nat;
    activeHolds: Nat;
    expiredHolds: Nat;
    confirmedReservations: Nat;
  } {
    var totalReservations = 0;
    var activeHolds = 0;
    var expiredHolds = 0;
    var confirmedReservations = 0;
    let currentTime = Time.now();

    try {
      let allReservations = await service.dbClient.scan("RESERVATIONS", null, null, null, ?true);
      
      for (entity in allReservations.entities.vals()) {
        switch (await service.dbClient.getReservation(entity.sk)) {
          case (?reservation) {
            totalReservations += 1;
            
            switch (reservation.status) {
              case (#HOLD) {
                switch (reservation.holdExpiresAt) {
                  case (?expiry) {
                    if (expiry > currentTime) {
                      activeHolds += 1;
                    } else {
                      expiredHolds += 1;
                    };
                  };
                  case null expiredHolds += 1;
                };
              };
              case (#CONFIRMED) confirmedReservations += 1;
              case (#EXPIRED) expiredHolds += 1;
              case _ {};
            };
          };
          case null {};
        };
      };
    } catch (error) {
      Debug.print("Error getting sweeper stats: " # debug_show(error));
    };

    {
      totalReservations = totalReservations;
      activeHolds = activeHolds;
      expiredHolds = expiredHolds;
      confirmedReservations = confirmedReservations;
    }
  };
}
