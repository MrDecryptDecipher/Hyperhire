// src/store/candb_client.mo - Simple CanDB client for assignment
import CanDB "mo:candb/SingleCanisterCanDB";
import Entity "mo:candb/Entity";
import Text "mo:base/Text";
import Array "mo:base/Array";
import Iter "mo:base/Iter";
import Nat32 "mo:base/Nat32";
import Char "mo:base/Char";
import Nat64 "mo:base/Nat64";
import Int64 "mo:base/Int64";
import Int "mo:base/Int";
import Nat "mo:base/Nat";
import Float "mo:base/Float";

import Types "../models/types";
import Keys "keys";

module {
  public type Entity = Entity.Entity;

  // Helper functions for working with entities (candb 1.0.7 API)
  public func extractText(entity: Entity.Entity, key: Text) : Text {
    switch (Entity.getAttributeMapValueForKey(entity.attributes, key)) {
      case (?#text(value)) value;
      case (?#int(i)) Int.toText(i);
      case (?#bool(b)) if (b) "true" else "false";
      case (?#float(f)) debug_show(f);
      case (?#blob(_)) "";
      case (?#tuple(_)) "";
      case (?#arrayText(arr)) Text.join(",", arr.vals());
      case (?#arrayInt(_)) "";
      case (?#arrayBool(_)) "";
      case (?#arrayFloat(_)) "";
      case (?#tree(t)) {
        // Not expected for our simple schema
        ""
      };
      case (?#candy(_)) "";
      case null "";
    }
  };

  public func extractNat(entity: Entity.Entity, key: Text) : Nat {
    let v = extractText(entity, key);
    switch (textToNat(v)) { case (?n) n; case null 0 }
  };

  public func extractFloat(entity: Entity.Entity, key: Text) : Float {
    switch (Entity.getAttributeMapValueForKey(entity.attributes, key)) {
      case (?#float(value)) value;
      case (?#int(i)) Float.fromInt(i);
      case (?#text(t)) switch (textToFloat(t)) { case (?f) f; case null 0.0 };
      case _ 0.0;
    }
  };

  public func extractInt(entity: Entity.Entity, key: Text) : Int {
    switch (Entity.getAttributeMapValueForKey(entity.attributes, key)) {
      case (?#int(value)) value;
      case (?#text(t)) switch (textToInt(t)) { case (?i) i; case null 0 };
      case _ 0;
    }
  };

  public func extractArrayText(entity: Entity.Entity, key: Text) : [Text] {
    let v = extractText(entity, key);
    if (v == "") [] else Array.map<Text, Text>(Iter.toArray(Text.split(v, #char ',')), func(part) { Text.trim(part, #char ' ') })
  };

  public func extractNatFromText(text: Text) : Nat {
    switch (textToNat(text)) { case (?n) n; case null 0 }
  };

  public func extractFloatFromText(text: Text) : Float {
    switch (textToFloat(text)) { case (?f) f; case null 0.0 }
  };

  // Helper function to convert text to nat
  private func textToNat(text: Text) : ?Nat {
    var result: Nat = 0;
    for (char in text.chars()) {
      if (char >= '0' and char <= '9') {
        result := result * 10 + (Nat32.toNat(Char.toNat32(char)) - 48);
      } else {
        return null;
      };
    };
    ?result
  };

  // Helper function to convert text to float
  private func textToFloat(text: Text) : ?Float {
    // Simple float parsing - in production, use a proper parser
    // For now, just convert integers to floats
    switch (textToNat(text)) {
      case (?n) ?Float.fromInt(n);
      case null null;
    }
  };

  // Helper function to convert text to int
  private func textToInt(text: Text) : ?Int {
    // Simple int parsing - convert via Nat first
    switch (textToNat(text)) {
      case (?n) ?n;
      case null null;
    }
  };

  // Simple CanDB client class
  public class CanDBClient() {
    private let db = CanDB.init();

    public func init() : async () {
      // CanDB is initialized in the constructor
    };

    // Listing operations
    public func putListing(listing: Types.Listing) : async () {
      let propertyTypeText = switch (listing.propertyType) {
        case (#Apartment) "apartment";
        case (#House) "house";
        case (#Condo) "condo";
        case (#Villa) "villa";
        case (#Cabin) "cabin";
        case (#Cottage) "cottage";
        case (#Loft) "loft";
        case (#Townhouse) "townhouse";
        case (#Guesthouse) "guesthouse";
        case (#Hotel) "hotel";
        case (#BedAndBreakfast) "bed_and_breakfast";
        case (#Hostel) "hostel";
        case (#Resort) "resort";
        case (#Boat) "boat";
        case (#Camper) "camper";
        case (#Tent) "tent";
        case (#Other) "other";
      };

      let attributes = Entity.createAttributeMapFromKVPairs([
        ("listingId", #text(listing.listingId)),
        ("title", #text(listing.title)),
        ("description", #text(listing.description)),
        ("location", #text(listing.location)),
        ("city", #text(listing.address.city)),
        ("country", #text(listing.address.country)),
        ("latitude", #float(listing.address.coordinates.latitude)),
        ("longitude", #float(listing.address.coordinates.longitude)),
        ("propertyType", #text(propertyTypeText)),
        ("bedrooms", #text(Nat.toText(listing.roomDetails.bedrooms))),
        ("bathrooms", #float(listing.roomDetails.bathrooms)),
        ("beds", #text(Nat.toText(listing.roomDetails.beds))),
        ("capacity", #text(Nat.toText(listing.capacity))),
        ("nightlyRateUSD", #text(Nat.toText(listing.nightlyRateUSD))),
        ("cleaningFeeUSD", #text(Nat.toText(listing.cleaningFeeUSD))),
        ("serviceFeeUSD", #text(Nat.toText(listing.serviceFeeUSD))),
        ("taxRatePercent", #float(listing.taxRatePercent)),
        ("images", #text(Text.join(",", listing.images.vals()))),
        ("houseRules", #text(Text.join(",", listing.houseRules.vals()))),
        ("checkInTime", #text(listing.checkInTime)),
        ("checkOutTime", #text(listing.checkOutTime)),
        ("minimumStay", #text(Nat.toText(listing.minimumStay))),
        ("maximumStay", #text(switch (listing.maximumStay) { case (?max) Nat.toText(max); case null "" })),
        ("instantBook", #text(if (listing.instantBook) "true" else "false")),
        ("hostId", #text(listing.hostId)),
        ("hostName", #text(listing.hostName)),
        ("hostSince", #text(listing.hostSince)),
        ("hostResponseRate", #text(switch (listing.hostResponseRate) { case (?rate) Float.toText(rate); case null "" })),
        ("hostResponseTime", #text(switch (listing.hostResponseTime) { case (?time) time; case null "" })),
        ("rating", #text(switch (listing.rating) { case (?r) Float.toText(r); case null "" })),
        ("reviewCount", #text(Nat.toText(listing.reviewCount))),
        ("createdAt", #int(listing.createdAt)),
        ("updatedAt", #int(listing.updatedAt)),
      ]);

      ignore CanDB.replace(db, {
        pk = Keys.PK_LISTINGS;
        sk = Keys.SK_LISTING(listing.listingId);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getListing(listingId: Text) : async ?Types.Listing {
      switch (CanDB.get(db, { pk = Keys.PK_LISTINGS; sk = Keys.SK_LISTING(listingId) })) {
        case (?entity) ?entityToListing(entity);
        case null null;
      }
    };

    public func scanListings(limit: ?Nat, cursor: ?Text) : async {
      listings: [Types.Listing];
      nextCursor: ?Text;
    } {
      let lower = switch (cursor) { case (?c) c; case null "!" };
      let result = CanDB.scan(db, {
        pk = Keys.PK_LISTINGS;
        skLowerBound = lower;
        skUpperBound = "~";
        limit = switch (limit) { case (?l) l; case null 20 };
        ascending = ?true;
      });

      let listings = Array.mapFilter<Entity.Entity, Types.Listing>(result.entities, func(entity) {
        ?entityToListing(entity)
      });

      {
        listings = listings;
        nextCursor = result.nextKey;
      }
    };

    // User operations
    public func putUser(user: Types.User) : async () {
      let attributes = Entity.createAttributeMapFromKVPairs([
        ("userId", #text(user.userId)),
        ("name", #text(user.name)),
        ("salt", #text(user.salt)),
        ("passwordHash", #text(user.passwordHash)),
        ("createdAt", #text(Int.toText(user.createdAt)))
      ]);
      ignore CanDB.replace(db, {
        pk = Keys.PK_USERS;
        sk = Keys.SK_USER(user.userId);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getUser(userId: Text) : async ?Types.User {
      switch (CanDB.get(db, { pk = Keys.PK_USERS; sk = Keys.SK_USER(userId) })) {
        case (?entity) {
          ?{
            userId = extractText(entity, "userId");
            name = extractText(entity, "name");
            salt = extractText(entity, "salt");
            passwordHash = extractText(entity, "passwordHash");
            createdAt = switch (textToInt(extractText(entity, "createdAt"))) { case (?n) n; case null 0 };
          }
        };
        case null null;
      }
    };

    // Token operations
    public func putToken(token: Types.AuthToken) : async () {
      let attributes = Entity.createAttributeMapFromKVPairs([
        ("userId", #text(token.userId)),
        ("token", #text(token.token)),
        ("issuedAt", #text(Int.toText(token.issuedAt))),
        ("expiresAt", #text(Int.toText(token.expiresAt)))
      ]);
      ignore CanDB.replace(db, {
        pk = Keys.PK_TOKENS;
        sk = Keys.SK_TOKEN(token.token);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getToken(token: Text) : async ?Types.AuthToken {
      switch (CanDB.get(db, { pk = Keys.PK_TOKENS; sk = Keys.SK_TOKEN(token) })) {
        case (?entity) {
          ?{
            userId = extractText(entity, "userId");
            token = extractText(entity, "token");
            issuedAt = switch (textToInt(extractText(entity, "issuedAt"))) { case (?n) n; case null 0 };
            expiresAt = switch (textToInt(extractText(entity, "expiresAt"))) { case (?n) n; case null 0 };
          }
        };
        case null null;
      }
    };

    public func deleteToken(token: Text) : async () {
      CanDB.delete(db, { pk = Keys.PK_TOKENS; sk = Keys.SK_TOKEN(token) });
    };

    // Reservation operations
    public func putReservation(reservation: Types.Reservation) : async () {
      let statusText = switch (reservation.status) {
        case (#QUOTE) "QUOTE";
        case (#HOLD) "HOLD";
        case (#CONFIRMED) "CONFIRMED";
        case (#CANCELLED) "CANCELLED";
        case (#EXPIRED) "EXPIRED";
      };
      let holdExpiresAtText = switch (reservation.holdExpiresAt) {
        case (?expires) Int.toText(expires);
        case null "0";
      };
      let attributes = Entity.createAttributeMapFromKVPairs([
        ("reservationId", #text(reservation.reservationId)),
        ("listingId", #text(reservation.listingId)),
        ("guestId", #text(reservation.guestId)),
        ("checkIn", #text(reservation.checkIn)),
        ("checkOut", #text(reservation.checkOut)),
        ("guests", #text(Nat.toText(reservation.guests))),
        ("status", #text(statusText)),
        ("holdExpiresAt", #text(holdExpiresAtText)),
        ("totalUSD", #text(Nat.toText(reservation.totalUSD))),
        ("idempotencyKey", #text(reservation.idempotencyKey)),
        ("createdAt", #text(Int.toText(reservation.createdAt))),
      ]);

      ignore CanDB.replace(db, {
        pk = Keys.PK_RES;
        sk = Keys.SK_RES(reservation.reservationId);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getReservation(reservationId: Text) : async ?Types.Reservation {
      switch (CanDB.get(db, { pk = Keys.PK_RES; sk = Keys.SK_RES(reservationId) })) {
        case (?entity) ?entityToReservation(entity);
        case null null;
      }
    };

    // Calendar operations
    public func putCalendarDay(listingId: Text, day: Types.CalendarDay) : async () {
      let reservationIdText = switch (day.reservationId) { case (?id) id; case null "" };
      let holdExpiresAtText = switch (day.holdExpiresAt) { case (?exp) Int.toText(exp); case null "0" };
      let attributes = Entity.createAttributeMapFromKVPairs([
        ("date", #text(day.date)),
        ("priceUSD", #text(Nat.toText(day.priceUSD))),
        ("isBlocked", #text(if (day.isBlocked) "true" else "false")),
        ("reservationId", #text(reservationIdText)),
        ("holdExpiresAt", #text(holdExpiresAtText)),
      ]);

      ignore CanDB.replace(db, {
        pk = Keys.PK_CALENDAR(listingId);
        sk = Keys.SK_CAL(day.date);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getCalendarDay(listingId: Text, date: Text) : async ?Types.CalendarDay {
      switch (CanDB.get(db, { pk = Keys.PK_CALENDAR(listingId); sk = Keys.SK_CAL(date) })) {
        case (?entity) ?entityToCalendarDay(entity);
        case null null;
      }
    };

    public func scanCalendarDays(listingId: Text, startDate: ?Text, endDate: ?Text) : async [Types.CalendarDay] {
      let result = CanDB.scan(db, {
        pk = Keys.PK_CALENDAR(listingId);
        skLowerBound = switch (startDate) { case (?d) d; case null "cal#" };
        skUpperBound = switch (endDate) { case (?d) d; case null "cal#~" };
        limit = 100;
        ascending = ?true;
      });

      Array.mapFilter<Entity.Entity, Types.CalendarDay>(result.entities, func(entity) {
        ?entityToCalendarDay(entity)
      })
    };

    // Idempotency operations
    public func putIdempotencyRecord(guestId: Text, key: Text, reservationId: Text) : async () {
      let attributes = Entity.createAttributeMapFromKVPairs([
        ("reservationId", #text(reservationId))
      ]);
      ignore CanDB.replace(db, {
        pk = Keys.PK_IDEMP(guestId);
        sk = Keys.SK_IDEMP(key);
        attributes = Entity.extractKVPairsFromAttributeMap(attributes);
      });
    };

    public func getIdempotencyRecord(guestId: Text, key: Text) : async ?Types.IdempotencyRecord {
      switch (CanDB.get(db, { pk = Keys.PK_IDEMP(guestId); sk = Keys.SK_IDEMP(key) })) {
        case (?entity) {
          ?{
            reservationId = extractText(entity, "reservationId");
          }
        };
        case null null;
      }
    };

    // Generic scan for user reservations
    public func scan(pk: Text, skLowerBound: ?Text, skUpperBound: ?Text, limit: ?Nat, ascending: ?Bool) : async {
      entities: [Entity.Entity];
      nextKey: ?Text;
    } {
      CanDB.scan(db, {
        pk = pk;
        skLowerBound = switch (skLowerBound) { case (?s) s; case null "!" };
        skUpperBound = switch (skUpperBound) { case (?s) s; case null "~" };
        limit = switch (limit) { case (?l) l; case null 100 };
        ascending = ascending;
      })
    };
  };

  // Convert entity to listing
  public func entityToListing(entity: Entity.Entity) : Types.Listing {
    {
      listingId = extractText(entity, "listingId");
      title = extractText(entity, "title");
      description = extractText(entity, "description");
      location = extractText(entity, "location");
      address = {
        street = null; // Not stored in simple version
        city = extractText(entity, "city");
        state = null; // Not stored in simple version
        country = extractText(entity, "country");
        postalCode = null; // Not stored in simple version
        coordinates = {
          latitude = extractFloat(entity, "latitude");
          longitude = extractFloat(entity, "longitude");
        };
      };
      propertyType = switch (extractText(entity, "propertyType")) {
        case "apartment" #Apartment;
        case "house" #House;
        case "condo" #Condo;
        case "villa" #Villa;
        case "cabin" #Cabin;
        case "cottage" #Cottage;
        case "loft" #Loft;
        case "townhouse" #Townhouse;
        case "guesthouse" #Guesthouse;
        case "hotel" #Hotel;
        case "bed_and_breakfast" #BedAndBreakfast;
        case "hostel" #Hostel;
        case "resort" #Resort;
        case "boat" #Boat;
        case "camper" #Camper;
        case "tent" #Tent;
        case _ #Other;
      };
      roomDetails = {
        bedrooms = extractNat(entity, "bedrooms");
        bathrooms = extractFloat(entity, "bathrooms");
        beds = extractNat(entity, "beds");
      };
      capacity = extractNat(entity, "capacity");
      nightlyRateUSD = extractNat(entity, "nightlyRateUSD");
      cleaningFeeUSD = extractNat(entity, "cleaningFeeUSD");
      serviceFeeUSD = extractNat(entity, "serviceFeeUSD");
      taxRatePercent = extractFloat(entity, "taxRatePercent");
      images = extractArrayText(entity, "images");
      amenities = []; // TODO: Parse amenities from entity
      houseRules = extractArrayText(entity, "houseRules");
      checkInTime = extractText(entity, "checkInTime");
      checkOutTime = extractText(entity, "checkOutTime");
      minimumStay = extractNat(entity, "minimumStay");
      maximumStay = switch (extractText(entity, "maximumStay")) {
        case "" null;
        case t ?extractNatFromText(t);
      };
      instantBook = extractText(entity, "instantBook") == "true";
      hostId = extractText(entity, "hostId");
      hostName = extractText(entity, "hostName");
      hostSince = extractText(entity, "hostSince");
      hostResponseRate = switch (extractText(entity, "hostResponseRate")) {
        case "" null;
        case t ?extractFloatFromText(t);
      };
      hostResponseTime = switch (extractText(entity, "hostResponseTime")) {
        case "" null;
        case t ?t;
      };
      rating = switch (extractText(entity, "rating")) {
        case "" null;
        case t ?extractFloatFromText(t);
      };
      reviewCount = extractNat(entity, "reviewCount");
      createdAt = extractInt(entity, "createdAt");
      updatedAt = extractInt(entity, "updatedAt");
    }
  };

  // Convert entity to reservation
  public func entityToReservation(entity: Entity.Entity) : Types.Reservation {
    let statusText = extractText(entity, "status");
    let status = switch (statusText) {
      case ("QUOTE") #QUOTE;
      case ("HOLD") #HOLD;
      case ("CONFIRMED") #CONFIRMED;
      case ("CANCELLED") #CANCELLED;
      case ("EXPIRED") #EXPIRED;
      case _ #QUOTE;
    };
    let holdExpiresAtText = extractText(entity, "holdExpiresAt");
    let holdExpiresAt = if (holdExpiresAtText == "0") null else switch (textToNat(holdExpiresAtText)) { case (?n) ?n; case null null };
    let createdAtText = extractText(entity, "createdAt");
    let createdAt = switch (textToNat(createdAtText)) { case (?n) n; case null 0 };

    {
      reservationId = extractText(entity, "reservationId");
      listingId = extractText(entity, "listingId");
      guestId = extractText(entity, "guestId");
      checkIn = extractText(entity, "checkIn");
      checkOut = extractText(entity, "checkOut");
      guests = extractNat(entity, "guests");
      status = status;
      holdExpiresAt = holdExpiresAt;
      totalUSD = extractNat(entity, "totalUSD");
      idempotencyKey = extractText(entity, "idempotencyKey");
      createdAt = createdAt;
    }
  };

  // Convert entity to calendar day
  public func entityToCalendarDay(entity: Entity.Entity) : Types.CalendarDay {
    let reservationIdText = extractText(entity, "reservationId");
    let reservationId = if (reservationIdText == "") null else ?reservationIdText;
    let holdExpiresAtText = extractText(entity, "holdExpiresAt");
    let holdExpiresAt = if (holdExpiresAtText == "0") null else switch (textToInt(holdExpiresAtText)) { case (?n) ?n; case null null };
    let isBlockedText = extractText(entity, "isBlocked");
    let isBlocked = isBlockedText == "true";

    {
      date = extractText(entity, "date");
      priceUSD = extractNat(entity, "priceUSD");
      isBlocked = isBlocked;
      reservationId = reservationId;
      holdExpiresAt = holdExpiresAt;
    }
  };
}
