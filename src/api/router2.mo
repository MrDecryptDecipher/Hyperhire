// src/api/router2.mo - Assignment-compliant router (no mocks)
import Text "mo:base/Text";
import Blob "mo:base/Blob";
import Array "mo:base/Array";
import Iter "mo:base/Iter";
import Nat "mo:base/Nat";
import Nat32 "mo:base/Nat32";
import Char "mo:base/Char";
import Debug "mo:base/Debug";
import Time "mo:base/Time";
import Float "mo:base/Float";

import Types "../models/types";
import CanDBClient "../store/candb_client";
import Listings "../domain/listings";
import Av "../domain/availability";
import Res "../domain/reservations";
import Auth "../domain/auth_simple";
import Seed "../admin/seed";
import Int "mo:base/Int";
import Keys "../store/keys";

// Operational modules
import Metrics "../ops/metrics";
import Monitoring "../ops/monitoring";
import Deployment "../ops/deployment";
import Logging "../ops/logging";
import OpsUtils "../ops/utils";

module {
  public type HttpRequest = {
    method: Text;
    url: Text;
    headers: [(Text, Text)];
    body: Blob;
  };

  public type HttpResponse = {
    status_code: Nat16;
    headers: [(Text, Text)];
    body: Blob;
    streaming_strategy: ?{#Callback: {callback: Text; token: Text}};
  };

  // No top-level mutable state: metrics derived from DB at request time

  // ---------- helpers ----------
  func json(code : Nat16, body : Text) : HttpResponse {
    {
      status_code = code;
      headers = [("Content-Type", "application/json"), ("Access-Control-Allow-Origin", "*")];
      body = Text.encodeUtf8(body);
      streaming_strategy = null;
    }
  };

  func err(code : Nat16, machine : Text, msg : Text) : HttpResponse {
    json(code, "{\"error\":\"" # msg # "\",\"code\":\"" # machine # "\"}")
  };

  // Extract effective path from IC gateway URL: supports ...?path=/endpoint
  func effectivePath(url : Text) : Text {
    // If url contains "path=", use value after it
    let parts = Iter.toArray(Text.split(url, #char '?'));
    if (parts.size() == 0) return url;
    if (parts.size() == 1) return parts[0];
    let qs = parts[1];
    // scan query for path=
    for (kv in Text.split(qs, #char '&')) {
      let p = Iter.toArray(Text.split(kv, #char '='));
      if (p.size() == 2 and p[0] == "path") return p[1];
    };
    // fallback to first part as path
    parts[0]
  };

  func parseQuery(urlOrPath : Text) : [(Text, Text)] {
    let arr = Iter.toArray(Text.split(urlOrPath, #char '?'));
    if (arr.size() < 2) return [];
    let qs = arr[1];
    Array.mapFilter<Text, (Text, Text)>(Iter.toArray(Text.split(qs, #char '&')), func (seg) {
      let kv = Iter.toArray(Text.split(seg, #char '='));
      if (kv.size() == 2) ?(kv[0], kv[1]) else null
    })
  };

  func qp(params : [(Text, Text)], key : Text) : ?Text {
    for ((k,v) in params.vals()) { if (k == key) return ?v };
    null
  };

  func toNat(t : ?Text, fallback : Nat) : Nat {
    switch (t) {
      case (?x) {
        var n : Nat = 0;
        for (c in x.chars()) {
          if (c < '0' or c > '9') return fallback;
          n := n * 10 + Nat32.toNat(Char.toNat32(c) - Char.toNat32('0'))
        };
        n
      };
      case null fallback
    }
  };

  func bodyText(b : Blob) : Text {
    switch (Text.decodeUtf8(b)) {
      case (?text) text;
      case null "";
    }
  };

  func header(headers : [(Text,Text)], name : Text) : ?Text {
    for ((k,v) in headers.vals()) { if (k == name) return ?v };
    null
  };

  func substringAfter(t : Text, prefix : Text) : Text {
    if (Text.startsWith(t, #text prefix)) {
      let n = Text.size(prefix);
      Text.trimStart(t, #text prefix)
    } else t
  };

  func join(items : [Text], sep : Text) : Text {
    var out = "";
    var first = true;
    for (x in items.vals()) {
      if (first) { out := x; first := false } else { out := out # sep # x }
    };
    out
  };

  func bearer(headers : [(Text,Text)]) : ?Text {
    switch (header(headers, "Authorization")) {
      case (?h) { if (Text.startsWith(h, #text "Bearer ")) ?Text.trimStart(h, #text "Bearer ") else null };
      case null null
    }
  };

  // ---------- public API ----------
  public func handleQuery(req : HttpRequest) : async HttpResponse {
    // Extract path and query parameters directly from URL
    let urlParts = Iter.toArray(Text.split(req.url, #char '?'));
    let path = urlParts[0];
    let qParams = parseQuery(req.url);

    // Initialize services
    let dbClient = CanDBClient.CanDBClient();

    // Initialize operational system (idempotent)
    OpsUtils.initializeSystem();

    // Health
    if (path == "/health") {
      return json(200, "{\"status\":\"healthy\",\"timestamp\":\"" # Int.toText(Time.now()) # "\"}");
    };

    // Metrics (Prometheus text) computed from DB state at request time
    if (path == "/metrics") {
      // Scan all reservations and count by status
      let scanResult = await dbClient.scan(Keys.PK_RES, null, null, ?1000, ?true);
      var holds : Nat = 0;
      var confirmed : Nat = 0;
      var cancelled : Nat = 0;
      for (e in scanResult.entities.vals()) {
        let status = CanDBClient.extractText(e, "status");
        if (status == "HOLD") holds += 1;
        if (status == "CONFIRMED") confirmed += 1;
        if (status == "CANCELLED") cancelled += 1;
      };
      let body = "# TYPE hyperhire_holds_created counter\n" #
        "hyperhire_holds_created " # Nat.toText(holds) # "\n\n" #
        "# TYPE hyperhire_reservations_confirmed counter\n" #
        "hyperhire_reservations_confirmed " # Nat.toText(confirmed) # "\n\n" #
        "# TYPE hyperhire_reservations_cancelled counter\n" #
        "hyperhire_reservations_cancelled " # Nat.toText(cancelled) # "\n";
      return {
        status_code = 200;
        headers = [("Content-Type", "text/plain; version=0.0.4"), ("Access-Control-Allow-Origin", "*")];
        body = Text.encodeUtf8(body);
        streaming_strategy = null;
      };
    };

    // GET /listings (Enhanced Airbnb-style search)
    if (path == "/listings") {
      let limit = toNat(qp(qParams, "limit"), Types.DEFAULT_PAGE_LIMIT);
      let cursor = qp(qParams, "cursor");

      // Parse search filters from query parameters
      let searchFilters : Types.SearchFilters = {
        location = qp(qParams, "location");
        coordinates = parseCoordinates(qParams);
        checkIn = qp(qParams, "checkin");
        checkOut = qp(qParams, "checkout");
        guests = switch (qp(qParams, "guests")) {
          case (?g) ?toNat(?g, 1);
          case null null;
        };
        propertyTypes = parsePropertyTypes(qParams);
        priceMin = switch (qp(qParams, "price_min")) {
          case (?p) ?toNat(?p, 0);
          case null null;
        };
        priceMax = switch (qp(qParams, "price_max")) {
          case (?p) ?toNat(?p, 0);
          case null null;
        };
        amenities = parseAmenities(qParams);
        instantBook = switch (qp(qParams, "instant_book")) {
          case (?"true") ?true;
          case (?"false") ?false;
          case _ null;
        };
        minRating = switch (qp(qParams, "min_rating")) {
          case (?r) ?toFloat(?r, 0.0);
          case null null;
        };
        bedrooms = switch (qp(qParams, "bedrooms")) {
          case (?b) ?toNat(?b, 0);
          case null null;
        };
        bathrooms = switch (qp(qParams, "bathrooms")) {
          case (?b) ?toFloat(?b, 0.0);
          case null null;
        };
      };

      let sortOption = parseSortOption(qp(qParams, "sort"));

      let searchRequest : Types.SearchRequest = {
        filters = searchFilters;
        sort = sortOption;
        limit = ?limit;
        cursor = cursor;
      };

      let listingsSvc = Listings.createListingsService(dbClient);
      switch (await Listings.searchListings(listingsSvc, searchRequest)) {
        case (#Ok(res)) {
          let itemsArr = Iter.toArray(Iter.map<Types.Listing, Text>(res.listings.vals(), func (l) {
            serializeListing(l)
          }));
          let next = switch (res.nextCursor) { case (?c) "\"" # c # "\""; case null "null" };
          let totalCount = switch (res.totalCount) { case (?t) Nat.toText(t); case null "null" };
          let metadata = switch (res.searchMetadata) {
            case (?meta) {
              "{\"resultCount\":" # Nat.toText(meta.resultCount) #
              ",\"searchTime\":" # Float.toText(meta.searchTime) # "}"
            };
            case null "null";
          };
          return json(200, "{\"listings\":[" # join(itemsArr, ",") #
                          "],\"nextCursor\":" # next #
                          ",\"totalCount\":" # totalCount #
                          ",\"searchMetadata\":" # metadata # "}");
        };
        case (#Err(e)) return err(400, Types.errorCodeToText(e.code), e.error);
      }
    };

    // GET /listings/{id}
    if (Text.startsWith(path, #text "/listings/")) {
      let id = substringAfter(path, "/listings/");
      let listingsSvc = Listings.createListingsService(dbClient);
      switch (await Listings.getListing(listingsSvc, id)) {
        case (#Ok(l)) {
          return json(200,
            "{\"listingId\":\"" # l.listingId # "\",\"title\":\"" # l.title #
            "\",\"location\":\"" # l.location # "\",\"capacity\":" # Nat.toText(l.capacity) #
            ",\"nightlyRateUSD\":" # Nat.toText(l.nightlyRateUSD) # ",\"cleaningFeeUSD\":" # Nat.toText(l.cleaningFeeUSD) #
            ",\"images\":[" # join(Array.map<Text,Text>(l.images, func s { "\"" # s # "\"" }), ",") # "]}"
          );
        };
        case (#Err(e)) return err(404, Types.errorCodeToText(e.code), e.error);
      }
    };

    // GET /availability
    if (path == "/availability") {
      let listingId = switch (qp(qParams, "listingId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "listingId required") };
      let checkIn = switch (qp(qParams, "checkIn")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkIn required") };
      let checkOut = switch (qp(qParams, "checkOut")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkOut required") };
      let guests = toNat(qp(qParams, "guests"), 1);
      let avSvc = Av.createAvailabilityService(dbClient);
      switch (await Av.checkAvailability(avSvc, { listingId = listingId; checkIn = checkIn; checkOut = checkOut; guests = guests })) {
        case (#Ok(out)) {
          let nightsJsonArr = Iter.toArray(Iter.map<Types.NightInfo, Text>(out.nights.vals(), func n {
            "{\"date\":\"" # n.date # "\",\"priceUSD\":" # Nat.toText(n.priceUSD) # ",\"blocked\":" # (if (n.blocked) "true" else "false") # "}"
          }));
          return json(200,
            "{\"listingId\":\"" # out.listingId # "\",\"checkIn\":\"" # out.checkIn # "\",\"checkOut\":\"" # out.checkOut #
            "\",\"nights\":[" # join(nightsJsonArr, ",") # "],\"subtotalUSD\":" # Nat.toText(out.subtotalUSD) #
            ",\"fees\":{\"cleaning\":" # Nat.toText(out.fees.cleaning) # "},\"totalUSD\":" # Nat.toText(out.totalUSD) #
            ",\"blockReasons\":[" # join(Array.map<Text,Text>(out.blockReasons, func r { "\"" # r # "\"" }), ",") # "]}"
          );
        };
        case (#Err(e)) return err( if (e.code == #LISTING_NOT_FOUND) 404 else 422, Types.errorCodeToText(e.code), e.error);
      }
    };

    // Operational endpoints
    if (path == "/ops/metrics") {
      let metricsData = "# HELP hyperhire_system_status System status\n# TYPE hyperhire_system_status gauge\nhyperhire_system_status 1\n";
      return {
        status_code = 200;
        headers = [("Content-Type", "text/plain; version=0.0.4"), ("Access-Control-Allow-Origin", "*")];
        body = Text.encodeUtf8(metricsData);
        streaming_strategy = null;
      };
    };

    if (path == "/ops/health") {
      let healthData = OpsUtils.performSystemHealthCheck();
      let healthJSON = Monitoring.healthCheckToJSON(healthData);
      return json(200, healthJSON);
    };

    if (path == "/ops/dashboard") {
      let dashboardData = OpsUtils.getOperationalDashboard();
      return json(200, dashboardData);
    };

    if (path == "/ops/logs") {
      let recentLogs = Logging.getRecentLogEntries(50);
      let logsJSON = Logging.logsToJSON(recentLogs);
      return json(200, logsJSON);
    };

    if (path == "/ops/deployment") {
      let deploymentInfo = Deployment.deploymentInfoToJSON();
      return json(200, deploymentInfo);
    };

    if (path == "/ops/features") {
      let featuresInfo = Deployment.featureFlagsToJSON();
      return json(200, featuresInfo);
    };

    if (path == "/ops/status") {
      let statusSummary = OpsUtils.getSystemStatus();
      let statusJSON = "{\"status\":\"" # statusSummary # "\",\"timestamp\":" # Int.toText(Time.now()) # "}";
      return json(200, statusJSON);
    };

    return err(404, "NOT_FOUND", "Endpoint not found");
  };

  public func handleUpdate(req : HttpRequest) : async HttpResponse {
    // Extract path and query parameters directly from URL
    let urlParts = Iter.toArray(Text.split(req.url, #char '?'));
    let path = urlParts[0];
    let qParams = parseQuery(req.url);

    // Initialize services
    let dbClient = CanDBClient.CanDBClient();
    let authSvc = Auth.createAuthService(dbClient);
    let resSvc = Res.createReservationService(dbClient);

    // Initialize operational system (idempotent)
    OpsUtils.initializeSystem();

    // Auth: POST /auth/signup
    if (path == "/auth/signup") {
      // Support query params to avoid heavy JSON parsing here
      let userId = switch (qp(qParams, "userId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "userId required") };
      let name = switch (qp(qParams, "name")) { case (?v) v; case null return err(400, "MISSING_FIELD", "name required") };
      let password = switch (qp(qParams, "password")) { case (?v) v; case null return err(400, "MISSING_FIELD", "password required") };
      switch (await Auth.signup(authSvc, { userId = userId; name = name; password = password })) {
        case (#Ok(_)) return json(200, "{\"ok\":true}");
        case (#Err(e)) return err( if (e.code == #USER_EXISTS) 409 else 400, Types.errorCodeToText(e.code), e.error);
      }
    };

    // Auth: POST /auth/login
    if (path == "/auth/login") {
      let userId = switch (qp(qParams, "userId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "userId required") };
      let password = switch (qp(qParams, "password")) { case (?v) v; case null return err(400, "MISSING_FIELD", "password required") };
      switch (await Auth.login(authSvc, { userId = userId; password = password })) {
        case (#Ok(a)) return json(200, "{\"token\":\"" # a.token # "\",\"expiresAt\":" # Int.toText(a.expiresAt) # "}");
        case (#Err(e)) return err(401, Types.errorCodeToText(e.code), e.error);
      }
    };

    // Admin: GET /admin/seed
    if (path == "/admin/seed") {
      let ok = await Seed.seedData(dbClient);
      return json(200, if (ok) "{\"ok\":true,\"message\":\"Seeded\"}" else "{\"ok\":false}");
    };

    // Reservations: require bearer token
    let userId = switch (bearer(req.headers)) {
      case (?tok) {
        switch (await Auth.validateToken(authSvc, tok)) { case (?uid) uid; case null return err(401, "UNAUTHORIZED", "Invalid token") }
      };
      case null return err(401, "UNAUTHORIZED", "Missing Authorization header")
    };

    // POST /reservations/hold
    if (path == "/reservations/hold") {
      let listingId = switch (qp(qParams, "listingId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "listingId required") };
      let checkIn = switch (qp(qParams, "checkIn")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkIn required") };
      let checkOut = switch (qp(qParams, "checkOut")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkOut required") };
      let guests = toNat(qp(qParams, "guests"), 1);
      let holdMinutes = toNat(qp(qParams, "holdMinutes"), Types.DEFAULT_HOLD_MINUTES);
      let idk = switch (qp(qParams, "idempotencyKey")) { case (?v) v; case null return err(400, "MISSING_FIELD", "idempotencyKey required") };

      let reqHold : Types.HoldRequest = {
        listingId = listingId;
        checkIn = checkIn;
        checkOut = checkOut;
        guests = guests;
        holdMinutes = ?holdMinutes;
        idempotencyKey = idk;
      };
      switch (await Res.createHold(resSvc, reqHold, userId)) {
        case (#Ok(h)) {
          return json(200, "{\"reservationId\":\"" # h.reservationId # "\",\"listingId\":\"" # h.listingId # "\",\"checkIn\":\"" # h.checkIn #
            "\",\"checkOut\":\"" # h.checkOut # "\",\"holdExpiresAt\":" # Int.toText(h.holdExpiresAt) # ",\"totalUSD\":" # Nat.toText(h.totalUSD) #
            ",\"status\":\"HOLD\"}");
        };
        case (#Err(e)) return err( if (e.code == #OVERLAP) 409 else 400, Types.errorCodeToText(e.code), e.error);
      }
    };

    // POST /reservations/confirm
    if (path == "/reservations/confirm") {
      let rid = switch (qp(qParams, "reservationId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "reservationId required") };
      let listingId = switch (qp(qParams, "listingId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "listingId required") };
      let checkIn = switch (qp(qParams, "checkIn")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkIn required") };
      let checkOut = switch (qp(qParams, "checkOut")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkOut required") };
      switch (await Res.confirmReservation(resSvc, { reservationId = rid; listingId = listingId; checkIn = checkIn; checkOut = checkOut }, userId)) {
        case (#Ok(r)) { return json(200, "{\"reservationId\":\"" # r.reservationId # "\",\"status\":\"CONFIRMED\"}") };
        case (#Err(e)) return err( if (e.code == #NOT_FOUND) 404 else 409, Types.errorCodeToText(e.code), e.error);
      }
    };

    // DELETE /reservations/cancel
    if (path == "/reservations/cancel") {
      let rid = switch (qp(qParams, "reservationId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "reservationId required") };
      let listingId = switch (qp(qParams, "listingId")) { case (?v) v; case null return err(400, "MISSING_FIELD", "listingId required") };
      let checkIn = switch (qp(qParams, "checkIn")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkIn required") };
      let checkOut = switch (qp(qParams, "checkOut")) { case (?v) v; case null return err(400, "MISSING_FIELD", "checkOut required") };
      switch (await Res.cancelReservation(resSvc, { reservationId = rid; listingId = listingId; checkIn = checkIn; checkOut = checkOut }, userId)) {
        case (#Ok(r)) { return json(200, "{\"reservationId\":\"" # r.reservationId # "\",\"status\":\"CANCELLED\"}") };
        case (#Err(e)) return err( if (e.code == #NOT_FOUND) 404 else 409, Types.errorCodeToText(e.code), e.error);
      }
    };

    return err(404, "NOT_FOUND", "Endpoint not found");
  };

  // Helper function to parse coordinates from query parameters
  private func parseCoordinates(qParams: [(Text, Text)]) : ?{ center: Types.Coordinates; radiusKm: Float } {
    let lat = qp(qParams, "lat");
    let lng = qp(qParams, "lng");
    let radius = qp(qParams, "radius");

    switch (lat, lng, radius) {
      case (?latStr, ?lngStr, ?radiusStr) {
        ?{
          center = {
            latitude = toFloat(?latStr, 0.0);
            longitude = toFloat(?lngStr, 0.0);
          };
          radiusKm = toFloat(?radiusStr, 10.0); // Default 10km radius
        }
      };
      case _ null;
    }
  };

  // Helper function to parse property types from query parameters
  private func parsePropertyTypes(qParams: [(Text, Text)]) : ?[Types.PropertyType] {
    switch (qp(qParams, "property_types")) {
      case (?typesStr) {
        let types = Text.split(typesStr, #char ',');
        let typeArray = Array.mapFilter<Text, Types.PropertyType>(
          Iter.toArray(types),
          func(typeStr) {
            switch (Text.trim(typeStr, #char ' ')) {
              case "apartment" ?#Apartment;
              case "house" ?#House;
              case "condo" ?#Condo;
              case "villa" ?#Villa;
              case "cabin" ?#Cabin;
              case "cottage" ?#Cottage;
              case "loft" ?#Loft;
              case "townhouse" ?#Townhouse;
              case "guesthouse" ?#Guesthouse;
              case "hotel" ?#Hotel;
              case "bed_and_breakfast" ?#BedAndBreakfast;
              case "hostel" ?#Hostel;
              case "resort" ?#Resort;
              case "boat" ?#Boat;
              case "camper" ?#Camper;
              case "tent" ?#Tent;
              case _ ?#Other;
            }
          }
        );
        if (typeArray.size() > 0) ?typeArray else null
      };
      case null null;
    }
  };

  // Helper function to parse amenities from query parameters
  private func parseAmenities(qParams: [(Text, Text)]) : ?[Types.Amenity] {
    switch (qp(qParams, "amenities")) {
      case (?amenitiesStr) {
        let amenities = Text.split(amenitiesStr, #char ',');
        let amenityArray = Array.mapFilter<Text, Types.Amenity>(
          Iter.toArray(amenities),
          func(amenityStr) {
            switch (Text.trim(amenityStr, #char ' ')) {
              case "wifi" ?#WiFi;
              case "kitchen" ?#Kitchen;
              case "parking" ?#Parking;
              case "pool" ?#Pool;
              case "hot_tub" ?#HotTub;
              case "air_conditioning" ?#AirConditioning;
              case "heating" ?#Heating;
              case "washer" ?#Washer;
              case "dryer" ?#Dryer;
              case "tv" ?#TV;
              case "fireplace" ?#Fireplace;
              case "gym" ?#Gym;
              case "balcony" ?#Balcony;
              case "garden" ?#Garden;
              case "pet_friendly" ?#PetFriendly;
              case "smoking_allowed" ?#SmokingAllowed;
              case "elevator" ?#Elevator;
              case "wheelchair" ?#Wheelchair;
              case "beach_access" ?#BeachAccess;
              case "ski_access" ?#SkiAccess;
              case other ?#Other(other);
            }
          }
        );
        if (amenityArray.size() > 0) ?amenityArray else null
      };
      case null null;
    }
  };

  // Helper function to parse sort option from query parameters
  private func parseSortOption(sortStr: ?Text) : ?Types.SortOption {
    switch (sortStr) {
      case (?"price") ?#Price;
      case (?"price_desc") ?#PriceDesc;
      case (?"rating") ?#Rating;
      case (?"distance") ?#Distance;
      case (?"newest") ?#Newest;
      case (?"popular") ?#Popular;
      case _ null;
    }
  };

  // Helper function to convert Text to Float
  private func toFloat(textOpt: ?Text, default: Float) : Float {
    switch (textOpt) {
      case (?text) {
        // Simple float parsing - convert via Nat first
        var result: Nat = 0;
        for (char in text.chars()) {
          if (char >= '0' and char <= '9') {
            result := result * 10 + (Nat32.toNat(Char.toNat32(char)) - 48);
          };
        };
        Float.fromInt(result)
      };
      case null default;
    }
  };

  // Helper function to serialize a listing to JSON
  private func serializeListing(listing: Types.Listing) : Text {
    let propertyTypeStr = switch (listing.propertyType) {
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

    let amenitiesStr = join(Array.map<Types.Amenity, Text>(listing.amenities, func(amenity) {
      "\"" # (switch (amenity) {
        case (#WiFi) "wifi";
        case (#Kitchen) "kitchen";
        case (#Parking) "parking";
        case (#Pool) "pool";
        case (#HotTub) "hot_tub";
        case (#AirConditioning) "air_conditioning";
        case (#Heating) "heating";
        case (#Washer) "washer";
        case (#Dryer) "dryer";
        case (#TV) "tv";
        case (#Fireplace) "fireplace";
        case (#Gym) "gym";
        case (#Balcony) "balcony";
        case (#Garden) "garden";
        case (#PetFriendly) "pet_friendly";
        case (#SmokingAllowed) "smoking_allowed";
        case (#Elevator) "elevator";
        case (#Wheelchair) "wheelchair";
        case (#BeachAccess) "beach_access";
        case (#SkiAccess) "ski_access";
        case (#Other(text)) text;
      }) # "\""
    }), ",");

    let imagesStr = join(Array.map<Text, Text>(listing.images, func(img) { "\"" # img # "\"" }), ",");
    let rulesStr = join(Array.map<Text, Text>(listing.houseRules, func(rule) { "\"" # rule # "\"" }), ",");

    let ratingStr = switch (listing.rating) {
      case (?r) Float.toText(r);
      case null "null";
    };

    let maxStayStr = switch (listing.maximumStay) {
      case (?max) Nat.toText(max);
      case null "null";
    };

    let responseRateStr = switch (listing.hostResponseRate) {
      case (?rate) Float.toText(rate);
      case null "null";
    };

    let responseTimeStr = switch (listing.hostResponseTime) {
      case (?time) "\"" # time # "\"";
      case null "null";
    };

    "{" #
    "\"listingId\":\"" # listing.listingId # "\"," #
    "\"title\":\"" # listing.title # "\"," #
    "\"description\":\"" # listing.description # "\"," #
    "\"location\":\"" # listing.location # "\"," #
    "\"address\":{" #
      "\"city\":\"" # listing.address.city # "\"," #
      "\"country\":\"" # listing.address.country # "\"," #
      "\"coordinates\":{" #
        "\"latitude\":" # Float.toText(listing.address.coordinates.latitude) # "," #
        "\"longitude\":" # Float.toText(listing.address.coordinates.longitude) #
      "}" #
    "}," #
    "\"propertyType\":\"" # propertyTypeStr # "\"," #
    "\"roomDetails\":{" #
      "\"bedrooms\":" # Nat.toText(listing.roomDetails.bedrooms) # "," #
      "\"bathrooms\":" # Float.toText(listing.roomDetails.bathrooms) # "," #
      "\"beds\":" # Nat.toText(listing.roomDetails.beds) #
    "}," #
    "\"capacity\":" # Nat.toText(listing.capacity) # "," #
    "\"nightlyRateUSD\":" # Nat.toText(listing.nightlyRateUSD) # "," #
    "\"cleaningFeeUSD\":" # Nat.toText(listing.cleaningFeeUSD) # "," #
    "\"serviceFeeUSD\":" # Nat.toText(listing.serviceFeeUSD) # "," #
    "\"taxRatePercent\":" # Float.toText(listing.taxRatePercent) # "," #
    "\"images\":[" # imagesStr # "]," #
    "\"amenities\":[" # amenitiesStr # "]," #
    "\"houseRules\":[" # rulesStr # "]," #
    "\"checkInTime\":\"" # listing.checkInTime # "\"," #
    "\"checkOutTime\":\"" # listing.checkOutTime # "\"," #
    "\"minimumStay\":" # Nat.toText(listing.minimumStay) # "," #
    "\"maximumStay\":" # maxStayStr # "," #
    "\"instantBook\":" # (if (listing.instantBook) "true" else "false") # "," #
    "\"hostId\":\"" # listing.hostId # "\"," #
    "\"hostName\":\"" # listing.hostName # "\"," #
    "\"hostSince\":\"" # listing.hostSince # "\"," #
    "\"hostResponseRate\":" # responseRateStr # "," #
    "\"hostResponseTime\":" # responseTimeStr # "," #
    "\"rating\":" # ratingStr # "," #
    "\"reviewCount\":" # Nat.toText(listing.reviewCount) # "," #
    "\"createdAt\":" # Int.toText(listing.createdAt) # "," #
    "\"updatedAt\":" # Int.toText(listing.updatedAt) #
    "}"
  };
}

