// src/models/types.mo
import Time "mo:base/Time";

module {
  // Core data types for the Airbnb-style reservation system

  // User management types
  public type UserId = Text;
  public type User = {
    userId: UserId;
    name: Text;
    salt: Text;
    passwordHash: Text;
    createdAt: Int;
  };

  // Authentication types
  public type Token = Text;
  public type AuthToken = {
    userId: UserId;
    token: Token;
    issuedAt: Int;
    expiresAt: Int;
  };

  // Listing types
  public type ListingId = Text;

  public type PropertyType = {
    #Apartment;
    #House;
    #Condo;
    #Villa;
    #Cabin;
    #Cottage;
    #Loft;
    #Townhouse;
    #Guesthouse;
    #Hotel;
    #BedAndBreakfast;
    #Hostel;
    #Resort;
    #Boat;
    #Camper;
    #Tent;
    #Other;
  };

  public type Coordinates = {
    latitude: Float;
    longitude: Float;
  };

  public type Address = {
    street: ?Text;
    city: Text;
    state: ?Text;
    country: Text;
    postalCode: ?Text;
    coordinates: Coordinates;
  };

  public type Amenity = {
    #WiFi;
    #Kitchen;
    #Parking;
    #Pool;
    #HotTub;
    #AirConditioning;
    #Heating;
    #Washer;
    #Dryer;
    #TV;
    #Fireplace;
    #Gym;
    #Balcony;
    #Garden;
    #PetFriendly;
    #SmokingAllowed;
    #Elevator;
    #Wheelchair;
    #BeachAccess;
    #SkiAccess;
    #Other: Text;
  };

  public type RoomDetails = {
    bedrooms: Nat;
    bathrooms: Float; // Can be 1.5, 2.5, etc.
    beds: Nat;
  };

  public type Listing = {
    listingId: ListingId;
    title: Text;
    description: Text;
    location: Text; // Human-readable location
    address: Address;
    propertyType: PropertyType;
    roomDetails: RoomDetails;
    capacity: Nat; // Max guests
    nightlyRateUSD: Nat;
    cleaningFeeUSD: Nat;
    serviceFeeUSD: Nat;
    taxRatePercent: Float;
    images: [Text]; // URLs to images
    amenities: [Amenity];
    houseRules: [Text];
    checkInTime: Text; // e.g., "3:00 PM"
    checkOutTime: Text; // e.g., "11:00 AM"
    minimumStay: Nat; // Minimum nights
    maximumStay: ?Nat; // Maximum nights (optional)
    instantBook: Bool;
    hostId: Text;
    hostName: Text;
    hostSince: DateISO;
    hostResponseRate: ?Float; // 0.0 to 1.0
    hostResponseTime: ?Text; // e.g., "within an hour"
    rating: ?Float; // 0.0 to 5.0
    reviewCount: Nat;
    createdAt: Int;
    updatedAt: Int;
  };

  // Calendar and availability types
  public type DateISO = Text; // YYYY-MM-DD format
  public type CalendarDay = {
    date: DateISO;
    priceUSD: Nat;
    isBlocked: Bool;
    reservationId: ?ReservationId;
    holdExpiresAt: ?Int;
  };

  // Reservation types
  public type ReservationId = Text;
  public type ReservationStatus = {
    #QUOTE;
    #HOLD;
    #CONFIRMED;
    #CANCELLED;
    #EXPIRED;
  };

  public type Reservation = {
    reservationId: ReservationId;
    listingId: ListingId;
    guestId: UserId;
    checkIn: DateISO;
    checkOut: DateISO;
    guests: Nat;
    status: ReservationStatus;
    holdExpiresAt: ?Int;
    totalUSD: Nat;
    idempotencyKey: Text;
    createdAt: Int;
  };

  // Idempotency tracking
  public type IdempotencyRecord = {
    reservationId: ReservationId;
  };

  // API request/response types
  public type SignupRequest = {
    userId: UserId;
    name: Text;
    password: Text;
  };

  public type LoginRequest = {
    userId: UserId;
    password: Text;
  };

  public type AuthResponse = {
    token: Token;
    expiresAt: Int;
  };

  // Search and filtering types
  public type SearchFilters = {
    location: ?Text; // City, region, or address
    coordinates: ?{
      center: Coordinates;
      radiusKm: Float;
    };
    checkIn: ?DateISO;
    checkOut: ?DateISO;
    guests: ?Nat;
    propertyTypes: ?[PropertyType];
    priceMin: ?Nat; // Per night in USD
    priceMax: ?Nat; // Per night in USD
    amenities: ?[Amenity];
    instantBook: ?Bool;
    minRating: ?Float;
    bedrooms: ?Nat;
    bathrooms: ?Float;
  };

  public type SortOption = {
    #Price; // Low to high
    #PriceDesc; // High to low
    #Rating; // High to low
    #Distance; // Near to far (requires coordinates)
    #Newest; // Recently added
    #Popular; // Most booked
  };

  public type SearchRequest = {
    filters: SearchFilters;
    sort: ?SortOption;
    limit: ?Nat;
    cursor: ?Text;
  };

  public type ListingsResponse = {
    listings: [Listing];
    nextCursor: ?Text;
    totalCount: ?Nat;
    searchMetadata: ?{
      appliedFilters: SearchFilters;
      resultCount: Nat;
      searchTime: Float; // milliseconds
    };
  };

  public type AvailabilityRequest = {
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
    guests: Nat;
  };

  public type NightInfo = {
    date: DateISO;
    priceUSD: Nat;
    blocked: Bool;
  };

  public type AvailabilityResponse = {
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
    nights: [NightInfo];
    subtotalUSD: Nat;
    fees: { cleaning: Nat };
    totalUSD: Nat;
    blockReasons: [Text];
  };

  public type HoldRequest = {
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
    guests: Nat;
    holdMinutes: ?Nat;
    idempotencyKey: Text;
  };

  public type HoldResponse = {
    reservationId: ReservationId;
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
    holdExpiresAt: Int;
    totalUSD: Nat;
    status: ReservationStatus;
  };

  public type ConfirmRequest = {
    reservationId: ReservationId;
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
  };

  public type CancelRequest = {
    reservationId: ReservationId;
    listingId: ListingId;
    checkIn: DateISO;
    checkOut: DateISO;
  };

  public type ReservationResponse = {
    reservationId: ReservationId;
    status: ReservationStatus;
  };

  // Error types
  public type ErrorCode = {
    #BAD_REQUEST;
    #UNAUTHORIZED;
    #NOT_FOUND;
    #LISTING_NOT_FOUND;
    #USER_EXISTS;
    #OVERLAP;
    #HOLD_EXPIRED;
    #INVALID_STATE;
    #INVALID_DATE;
    #INVALID_RANGE;
    #MAX_NIGHTS;
    #OVER_CAPACITY;
    #MISSING_FIELD;
    #BAD_JSON;
  };

  public type ApiError = {
    error: Text;
    code: ErrorCode;
  };

  // HTTP response wrapper
  public type ApiResponse<T> = {
    #Ok: T;
    #Err: ApiError;
  };

  // Pagination types
  public type PaginationParams = {
    limit: ?Nat;
    cursor: ?Text;
  };

  // Metrics types
  public type Metrics = {
    holdsExpired: Nat;
    reservationsCreated: Nat;
    reservationsConfirmed: Nat;
    reservationsCancelled: Nat;
  };

  // Utility functions for type conversion
  public func statusToText(status: ReservationStatus) : Text {
    switch (status) {
      case (#QUOTE) "QUOTE";
      case (#HOLD) "HOLD";
      case (#CONFIRMED) "CONFIRMED";
      case (#CANCELLED) "CANCELLED";
      case (#EXPIRED) "EXPIRED";
    }
  };

  public func errorCodeToText(code: ErrorCode) : Text {
    switch (code) {
      case (#BAD_REQUEST) "BAD_REQUEST";
      case (#UNAUTHORIZED) "UNAUTHORIZED";
      case (#NOT_FOUND) "NOT_FOUND";
      case (#LISTING_NOT_FOUND) "LISTING_NOT_FOUND";
      case (#USER_EXISTS) "USER_EXISTS";
      case (#OVERLAP) "OVERLAP";
      case (#HOLD_EXPIRED) "HOLD_EXPIRED";
      case (#INVALID_STATE) "INVALID_STATE";
      case (#INVALID_DATE) "INVALID_DATE";
      case (#INVALID_RANGE) "INVALID_RANGE";
      case (#MAX_NIGHTS) "MAX_NIGHTS";
      case (#OVER_CAPACITY) "OVER_CAPACITY";
      case (#MISSING_FIELD) "MISSING_FIELD";
      case (#BAD_JSON) "BAD_JSON";
    }
  };

  // Constants
  public let DEFAULT_HOLD_MINUTES : Nat = 10;
  public let MAX_NIGHTS : Nat = 30;
  public let DEFAULT_PAGE_LIMIT : Nat = 20;
  public let MAX_PAGE_LIMIT : Nat = 50;
  public let TOKEN_EXPIRY_HOURS : Nat = 3;
}
