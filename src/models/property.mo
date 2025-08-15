// Property data models for Airbnb-style backend
import Time "mo:base/Time";

module {
  // Guest types with proper validation
  public type GuestCounts = {
    adults: Nat;      // Ages 13 or above
    children: Nat;    // Ages 2-12
    infants: Nat;     // Under 2
    pets: Nat;        // Including service animals
  };

  // Location data with coordinates
  public type Location = {
    address: Text;
    city: Text;
    state: Text;
    country: Text;
    postalCode: Text;
    latitude: Float;
    longitude: Float;
    neighborhood: ?Text;
  };

  // Property images with metadata
  public type PropertyImage = {
    id: Text;
    url: Text;
    caption: ?Text;
    isPrimary: Bool;
    order: Nat;
    width: Nat;
    height: Nat;
  };

  // Amenity categories
  public type AmenityCategory = {
    #Essential;     // WiFi, Kitchen, etc.
    #Features;      // Pool, Gym, etc.
    #Location;      // Beachfront, etc.
    #Safety;        // Smoke alarm, etc.
    #Accessibility; // Step-free access, etc.
  };

  // Individual amenity
  public type Amenity = {
    id: Text;
    name: Text;
    category: AmenityCategory;
    icon: ?Text;
    description: ?Text;
  };

  // Property type categories
  public type PropertyType = {
    #House;
    #Apartment;
    #Cabin;
    #Villa;
    #Cottage;
    #Townhouse;
    #Loft;
    #Guesthouse;
    #Hotel;
    #BedAndBreakfast;
    #Hostel;
    #Resort;
    #Boat;
    #Camper;
    #Treehouse;
    #Castle;
    #Cave;
    #Tent;
    #Other;
  };

  // Room configuration
  public type RoomInfo = {
    bedrooms: Nat;
    beds: Nat;
    bathrooms: Float; // Can be 1.5, 2.5, etc.
  };

  // Pricing structure
  public type Pricing = {
    basePrice: Nat;           // Per night in cents
    currency: Text;           // USD, EUR, etc.
    cleaningFee: ?Nat;        // One-time fee in cents
    serviceFee: ?Nat;         // Platform fee in cents
    taxRate: ?Float;          // Tax percentage
    weeklyDiscount: ?Float;   // Weekly stay discount
    monthlyDiscount: ?Float;  // Monthly stay discount
    minimumStay: Nat;         // Minimum nights
    maximumStay: ?Nat;        // Maximum nights
  };

  // Host information
  public type Host = {
    id: Text;
    name: Text;
    avatar: ?Text;
    isSuperhost: Bool;
    responseRate: ?Float;     // Percentage
    responseTime: ?Text;      // "within an hour", etc.
    yearsHosting: Nat;
    reviewCount: Nat;
    rating: ?Float;
  };

  // Property rules
  public type HouseRules = {
    checkIn: Text;            // "3:00 PM - 9:00 PM"
    checkOut: Text;           // "11:00 AM"
    smokingAllowed: Bool;
    petsAllowed: Bool;
    partiesAllowed: Bool;
    additionalRules: [Text];
  };

  // Cancellation policy
  public type CancellationPolicy = {
    #Flexible;
    #Moderate;
    #Strict;
    #SuperStrict30;
    #SuperStrict60;
    #LongTerm;
  };

  // Complete property model
  public type Property = {
    id: Text;
    title: Text;
    description: Text;
    propertyType: PropertyType;
    location: Location;
    images: [PropertyImage];
    rooms: RoomInfo;
    maxGuests: Nat;
    amenities: [Text];        // Amenity IDs
    pricing: Pricing;
    host: Host;
    houseRules: HouseRules;
    cancellationPolicy: CancellationPolicy;
    instantBook: Bool;
    rating: ?Float;
    reviewCount: Nat;
    createdAt: Int;
    updatedAt: Int;
    isActive: Bool;
  };

  // Search filters
  public type SearchFilters = {
    location: ?Text;
    checkIn: ?Text;           // YYYY-MM-DD
    checkOut: ?Text;          // YYYY-MM-DD
    guests: ?GuestCounts;
    priceMin: ?Nat;
    priceMax: ?Nat;
    propertyTypes: ?[PropertyType];
    amenities: ?[Text];
    instantBook: ?Bool;
    superhost: ?Bool;
    minRating: ?Float;
  };

  // Search result item
  public type PropertySearchResult = {
    id: Text;
    title: Text;
    propertyType: PropertyType;
    location: {
      city: Text;
      state: Text;
      country: Text;
    };
    primaryImage: ?PropertyImage;
    pricing: {
      basePrice: Nat;
      currency: Text;
      totalPrice: ?Nat;       // For specific dates
    };
    rating: ?Float;
    reviewCount: Nat;
    host: {
      isSuperhost: Bool;
    };
    instantBook: Bool;
    distance: ?Float;         // From search location
  };

  // Pagination for search results
  public type SearchResults = {
    properties: [PropertySearchResult];
    totalCount: Nat;
    hasMore: Bool;
    nextCursor: ?Text;
  };

  // Availability for a specific date
  public type DateAvailability = {
    date: Text;               // YYYY-MM-DD
    available: Bool;
    price: ?Nat;              // Price for this specific date
    minimumStay: ?Nat;        // Minimum stay starting this date
  };

  // Calendar availability
  public type AvailabilityCalendar = {
    propertyId: Text;
    dates: [DateAvailability];
    currency: Text;
  };
}
