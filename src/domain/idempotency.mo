// src/domain/idempotency.mo
import Text "mo:base/Text";
import Time "mo:base/Time";
import Result "mo:base/Result";
import Debug "mo:base/Debug";
import Crypto "mo:sha2/SHA256";
import Array "mo:base/Array";
import Char "mo:base/Char";
import Nat "mo:base/Nat";
import Nat8 "mo:base/Nat8";
import Nat32 "mo:base/Nat32";
import Int "mo:base/Int";

import Types "../models/types";
import Validation "validation";
import CanDBClient "../store/candb_client";

module {
  public type IdempotencyService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create idempotency service
  public func createIdempotencyService(dbClient: CanDBClient.CanDBClient) : IdempotencyService {
    { dbClient = dbClient }
  };

  // Check if idempotency key exists and return associated reservation
  public func checkIdempotencyKey(
    service: IdempotencyService,
    guestId: Text,
    idempotencyKey: Text
  ) : async ?Types.IdempotencyRecord {
    if (not isValidIdempotencyKey(idempotencyKey)) {
      return null;
    };

    try {
      await service.dbClient.getIdempotencyRecord(guestId, idempotencyKey)
    } catch (error) {
      Debug.print("Error checking idempotency key: " # debug_show(error));
      null
    }
  };

  // Store idempotency record
  public func storeIdempotencyRecord(
    service: IdempotencyService,
    guestId: Text,
    idempotencyKey: Text,
    reservationId: Text
  ) : async Bool {
    if (not isValidIdempotencyKey(idempotencyKey)) {
      return false;
    };

    if (not Validation.isValidUserId(guestId)) {
      return false;
    };

    if (not Validation.isValidReservationId(reservationId)) {
      return false;
    };

    try {
      await service.dbClient.putIdempotencyRecord(guestId, idempotencyKey, reservationId);
      true
    } catch (error) {
      Debug.print("Error storing idempotency record: " # debug_show(error));
      false
    }
  };

  // Generate idempotency key from request parameters
  public func generateIdempotencyKey(
    guestId: Text,
    listingId: Text,
    checkIn: Text,
    checkOut: Text,
    guests: Nat,
    timestamp: ?Int
  ) : Text {
    let ts = switch (timestamp) {
      case (?t) t;
      case null Time.now();
    };

    let input = guestId # "|" # listingId # "|" # checkIn # "|" # checkOut # "|" # Nat.toText(guests) # "|" # Int.toText(ts);
    let hash = Crypto.sha256(Text.encodeUtf8(input));
    
    // Convert hash to hex string (simplified)
    Text.fromArray(Array.map<Nat8, Char>(hash, func(byte) {
      let hex = Nat8.toNat(byte);
      if (hex < 10) {
        Char.fromNat32(Nat32.fromNat(hex + 48)) // '0'-'9'
      } else {
        Char.fromNat32(Nat32.fromNat(hex - 10 + 97)) // 'a'-'f'
      }
    }))
  };

  // Validate idempotency key format
  private func isValidIdempotencyKey(key: Text) : Bool {
    key.size() > 0 and key.size() <= 100 and isAlphanumericWithDashes(key)
  };

  private func isAlphanumericWithDashes(text: Text) : Bool {
    for (char in text.chars()) {
      if (not (Char.isAlphabetic(char) or Char.isDigit(char) or char == '-' or char == '_')) {
        return false;
      };
    };
    true
  };

  // Clean up expired idempotency records (called by sweeper)
  public func cleanupExpiredRecords(
    service: IdempotencyService,
    guestId: Text,
    maxAge: Int
  ) : async Nat {
    let cutoffTime = Time.now() - maxAge;
    var cleanedCount = 0;

    try {
      // Scan idempotency records for this guest
      let records = await service.dbClient.scan("IDEMP#" # guestId, null, null, null, ?true);
      
      for (entity in records.entities.vals()) {
        // Check if record is old enough to clean up
        // This is a simplified implementation - in production, you'd store timestamps
        // For now, we'll clean up records associated with expired/cancelled reservations
        switch (await service.dbClient.getIdempotencyRecord(guestId, entity.sk)) {
          case (?record) {
            switch (await service.dbClient.getReservation(record.reservationId)) {
              case (?reservation) {
                // Clean up if reservation is expired or cancelled and old enough
                if ((reservation.status == #EXPIRED or reservation.status == #CANCELLED) and 
                    reservation.createdAt < cutoffTime) {
                  await service.dbClient.delete("IDEMP#" # guestId, entity.sk);
                  cleanedCount += 1;
                };
              };
              case null {
                // Reservation doesn't exist, clean up the idempotency record
                await service.dbClient.delete("IDEMP#" # guestId, entity.sk);
                cleanedCount += 1;
              };
            };
          };
          case null {};
        };
      };
    } catch (error) {
      Debug.print("Error cleaning up idempotency records: " # debug_show(error));
    };

    cleanedCount
  };

  // Get all idempotency records for a guest (admin function)
  public func getGuestIdempotencyRecords(
    service: IdempotencyService,
    guestId: Text
  ) : async [(Text, Types.IdempotencyRecord)] {
    if (not Validation.isValidUserId(guestId)) {
      return [];
    };

    try {
      let records = await service.dbClient.scan("IDEMP#" # guestId, null, null, null, ?true);
      var results : [(Text, Types.IdempotencyRecord)] = [];

      for (entity in records.entities.vals()) {
        switch (await service.dbClient.getIdempotencyRecord(guestId, entity.sk)) {
          case (?record) {
            results := Array.append(results, [(entity.sk, record)]);
          };
          case null {};
        };
      };

      results
    } catch (error) {
      Debug.print("Error getting guest idempotency records: " # debug_show(error));
      []
    }
  };

  // Validate idempotency for hold request
  public func validateHoldIdempotency(
    service: IdempotencyService,
    request: Types.HoldRequest,
    guestId: Text
  ) : async Result.Result<(), Types.ApiError> {
    // Check if idempotency key is provided
    if (request.idempotencyKey.size() == 0) {
      return #Err({
        error = "Idempotency key is required";
        code = #MISSING_FIELD;
      });
    };

    // Validate idempotency key format
    if (not isValidIdempotencyKey(request.idempotencyKey)) {
      return #Err({
        error = "Invalid idempotency key format";
        code = #BAD_REQUEST;
      });
    };

    // Check for existing record
    switch (await checkIdempotencyKey(service, guestId, request.idempotencyKey)) {
      case (?existing) {
        // Verify the existing record matches the current request
        switch (await service.dbClient.getReservation(existing.reservationId)) {
          case (?reservation) {
            if (reservation.listingId == request.listingId and
                reservation.checkIn == request.checkIn and
                reservation.checkOut == request.checkOut and
                reservation.guests == request.guests) {
              // Same request, this is valid idempotency
              #Ok(())
            } else {
              // Different request with same idempotency key
              #Err({
                error = "Idempotency key already used for different request";
                code = #BAD_REQUEST;
              })
            }
          };
          case null {
            // Reservation not found, but idempotency record exists - data inconsistency
            #Err({
              error = "Data inconsistency detected";
              code = #BAD_REQUEST;
            })
          };
        }
      };
      case null {
        // No existing record, this is a new request
        #Ok(())
      };
    }
  };

  // Create a unique idempotency key for a request
  public func createUniqueKey(
    guestId: Text,
    requestData: Text,
    salt: ?Text
  ) : Text {
    let timestamp = Time.now();
    let saltValue = switch (salt) {
      case (?s) s;
      case null Int.toText(timestamp);
    };
    
    let input = guestId # "|" # requestData # "|" # saltValue;
    let hash = Crypto.sha256(Text.encodeUtf8(input));
    
    // Take first 16 bytes and convert to hex
    let shortHash = Array.subArray<Nat8>(hash, 0, 16);
    "idem_" # Text.fromArray(Array.map<Nat8, Char>(shortHash, func(byte) {
      let hex = Nat8.toNat(byte) % 16;
      if (hex < 10) {
        Char.fromNat32(Nat32.fromNat(hex + 48)) // '0'-'9'
      } else {
        Char.fromNat32(Nat32.fromNat(hex - 10 + 97)) // 'a'-'f'
      }
    }))
  };

  // Check if two requests are identical (for idempotency validation)
  public func areRequestsIdentical(
    req1: Types.HoldRequest,
    req2: Types.HoldRequest
  ) : Bool {
    req1.listingId == req2.listingId and
    req1.checkIn == req2.checkIn and
    req1.checkOut == req2.checkOut and
    req1.guests == req2.guests and
    req1.idempotencyKey == req2.idempotencyKey
  };
}
