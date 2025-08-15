// Search and filtering engine for Airbnb-style property discovery
import Debug "mo:base/Debug";
import Text "mo:base/Text";
import Array "mo:base/Array";
import Iter "mo:base/Iter";
import Float "mo:base/Float";
import Nat "mo:base/Nat";
import Int "mo:base/Int";
import Time "mo:base/Time";

import Property "../models/property";
import CanDBClient "../store/candb_client";

module {
  // Search parameters from URL query
  public type SearchParams = {
    location: ?Text;           // "New York, NY" or coordinates
    checkIn: ?Text;            // YYYY-MM-DD
    checkOut: ?Text;           // YYYY-MM-DD
    adults: ?Nat;
    children: ?Nat;
    infants: ?Nat;
    pets: ?Nat;
    priceMin: ?Nat;            // In cents
    priceMax: ?Nat;            // In cents
    propertyTypes: ?[Text];    // ["house", "apartment"]
    amenities: ?[Text];        // ["wifi", "pool", "kitchen"]
    instantBook: ?Bool;
    superhost: ?Bool;
    minRating: ?Float;
    bedrooms: ?Nat;
    beds: ?Nat;
    bathrooms: ?Float;
    page: ?Nat;                // For pagination
    limit: ?Nat;               // Results per page
    sortBy: ?Text;             // "price", "rating", "distance"
    sortOrder: ?Text;          // "asc", "desc"
  };

  // Processed search filters
  public type SearchFilters = {
    location: LocationFilter;
    dates: DateFilter;
    guests: Property.GuestCounts;
    pricing: PriceFilter;
    features: FeatureFilter;
    sorting: SortOptions;
    pagination: PaginationOptions;
  };

  public type LocationFilter = {
    query: ?Text;
    latitude: ?Float;
    longitude: ?Float;
    radius: ?Float;            // Search radius in km
    country: ?Text;
    state: ?Text;
    city: ?Text;
  };

  public type DateFilter = {
    checkIn: ?Text;
    checkOut: ?Text;
    nights: ?Nat;
    flexibleDates: Bool;       // Allow +/- 3 days
  };

  public type PriceFilter = {
    minPrice: ?Nat;
    maxPrice: ?Nat;
    currency: Text;
    includesFees: Bool;        // Whether price includes service fees
  };

  public type FeatureFilter = {
    propertyTypes: [Property.PropertyType];
    amenities: [Text];
    instantBook: ?Bool;
    superhost: ?Bool;
    minRating: ?Float;
    accessibility: [Text];     // Accessibility features
    houseRules: HouseRuleFilter;
  };

  public type HouseRuleFilter = {
    petsAllowed: ?Bool;
    smokingAllowed: ?Bool;
    partiesAllowed: ?Bool;
  };

  public type SortOptions = {
    sortBy: SortField;
    order: SortOrder;
  };

  public type SortField = {
    #Price;
    #Rating;
    #Distance;
    #Newest;
    #Reviews;
    #Relevance;
  };

  public type SortOrder = {
    #Ascending;
    #Descending;
  };

  public type PaginationOptions = {
    page: Nat;
    limit: Nat;
    offset: Nat;
  };

  // Search result with relevance scoring
  public type SearchResult = {
    property: Property.PropertySearchResult;
    relevanceScore: Float;
    distance: ?Float;          // Distance from search location
    matchedAmenities: [Text];  // Which amenities matched the search
    priceMatch: Bool;          // Whether price is within range
    availabilityConfirmed: Bool; // Whether dates are actually available
  };

  // Complete search response
  public type SearchResponse = {
    results: [SearchResult];
    totalCount: Nat;
    hasMore: Bool;
    nextPage: ?Nat;
    filters: SearchFilters;
    searchTime: Int;           // Time taken to search
    suggestions: [Text];       // Alternative search suggestions
  };

  // Parse search parameters from query string
  public func parseSearchParams(params: [(Text, Text)]) : SearchParams {
    var location: ?Text = null;
    var checkIn: ?Text = null;
    var checkOut: ?Text = null;
    var adults: ?Nat = null;
    var children: ?Nat = null;
    var infants: ?Nat = null;
    var pets: ?Nat = null;
    var priceMin: ?Nat = null;
    var priceMax: ?Nat = null;
    var propertyTypes: ?[Text] = null;
    var amenities: ?[Text] = null;
    var instantBook: ?Bool = null;
    var superhost: ?Bool = null;
    var minRating: ?Float = null;
    var bedrooms: ?Nat = null;
    var beds: ?Nat = null;
    var bathrooms: ?Float = null;
    var page: ?Nat = null;
    var limit: ?Nat = null;
    var sortBy: ?Text = null;
    var sortOrder: ?Text = null;

    for ((key, value) in params.vals()) {
      switch (key) {
        case "location" location := ?value;
        case "check_in" checkIn := ?value;
        case "check_out" checkOut := ?value;
        case "adults" adults := Nat.fromText(value);
        case "children" children := Nat.fromText(value);
        case "infants" infants := Nat.fromText(value);
        case "pets" pets := Nat.fromText(value);
        case "price_min" priceMin := Nat.fromText(value);
        case "price_max" priceMax := Nat.fromText(value);
        case "property_types" propertyTypes := ?Text.split(value, #char ',');
        case "amenities" amenities := ?Text.split(value, #char ',');
        case "instant_book" instantBook := parseBool(value);
        case "superhost" superhost := parseBool(value);
        case "min_rating" minRating := parseFloat(value);
        case "bedrooms" bedrooms := Nat.fromText(value);
        case "beds" beds := Nat.fromText(value);
        case "bathrooms" bathrooms := parseFloat(value);
        case "page" page := Nat.fromText(value);
        case "limit" limit := Nat.fromText(value);
        case "sort_by" sortBy := ?value;
        case "sort_order" sortOrder := ?value;
        case _ {}; // Ignore unknown parameters
      };
    };

    {
      location = location;
      checkIn = checkIn;
      checkOut = checkOut;
      adults = adults;
      children = children;
      infants = infants;
      pets = pets;
      priceMin = priceMin;
      priceMax = priceMax;
      propertyTypes = propertyTypes;
      amenities = amenities;
      instantBook = instantBook;
      superhost = superhost;
      minRating = minRating;
      bedrooms = bedrooms;
      beds = beds;
      bathrooms = bathrooms;
      page = page;
      limit = limit;
      sortBy = sortBy;
      sortOrder = sortOrder;
    }
  };

  // Convert search parameters to structured filters
  public func buildSearchFilters(params: SearchParams) : SearchFilters {
    let guests = {
      adults = switch (params.adults) { case (?n) n; case null 1; };
      children = switch (params.children) { case (?n) n; case null 0; };
      infants = switch (params.infants) { case (?n) n; case null 0; };
      pets = switch (params.pets) { case (?n) n; case null 0; };
    };

    let location = {
      query = params.location;
      latitude = null; // Would be geocoded from location query
      longitude = null;
      radius = ?50.0; // Default 50km radius
      country = null;
      state = null;
      city = null;
    };

    let dates = {
      checkIn = params.checkIn;
      checkOut = params.checkOut;
      nights = calculateNights(params.checkIn, params.checkOut);
      flexibleDates = false; // Could be a parameter
    };

    let pricing = {
      minPrice = params.priceMin;
      maxPrice = params.priceMax;
      currency = "USD"; // Default currency
      includesFees = false;
    };

    let features = {
      propertyTypes = parsePropertyTypes(params.propertyTypes);
      amenities = switch (params.amenities) { case (?a) a; case null []; };
      instantBook = params.instantBook;
      superhost = params.superhost;
      minRating = params.minRating;
      accessibility = [];
      houseRules = {
        petsAllowed = if (guests.pets > 0) ?true else null;
        smokingAllowed = null;
        partiesAllowed = null;
      };
    };

    let sorting = {
      sortBy = parseSortField(params.sortBy);
      order = parseSortOrder(params.sortOrder);
    };

    let pagination = {
      page = switch (params.page) { case (?p) p; case null 1; };
      limit = switch (params.limit) { case (?l) l; case null 20; };
      offset = (switch (params.page) { case (?p) p; case null 1; } - 1) * 
               (switch (params.limit) { case (?l) l; case null 20; });
    };

    {
      location = location;
      dates = dates;
      guests = guests;
      pricing = pricing;
      features = features;
      sorting = sorting;
      pagination = pagination;
    }
  };

  // Helper functions
  private func parseBool(value: Text) : ?Bool {
    switch (value) {
      case "true" ?true;
      case "false" ?false;
      case _ null;
    }
  };

  private func parseFloat(value: Text) : ?Float {
    // Simplified float parsing - in production would use proper parser
    switch (value) {
      case "4.5" ?4.5;
      case "4.0" ?4.0;
      case "3.5" ?3.5;
      case _ null;
    }
  };

  private func calculateNights(checkIn: ?Text, checkOut: ?Text) : ?Nat {
    switch (checkIn, checkOut) {
      case (?cin, ?cout) {
        // Simplified calculation - would use proper date library
        ?5; // Default to 5 nights
      };
      case _ null;
    }
  };

  private func parsePropertyTypes(types: ?[Text]) : [Property.PropertyType] {
    switch (types) {
      case (?typeList) {
        Array.mapFilter<Text, Property.PropertyType>(typeList, func(t) {
          switch (t) {
            case "house" ?#House;
            case "apartment" ?#Apartment;
            case "cabin" ?#Cabin;
            case "villa" ?#Villa;
            case _ null;
          }
        })
      };
      case null [];
    }
  };

  private func parseSortField(sortBy: ?Text) : SortField {
    switch (sortBy) {
      case (?"price") #Price;
      case (?"rating") #Rating;
      case (?"distance") #Distance;
      case (?"newest") #Newest;
      case (?"reviews") #Reviews;
      case _ #Relevance;
    }
  };

  private func parseSortOrder(order: ?Text) : SortOrder {
    switch (order) {
      case (?"asc") #Ascending;
      case (?"desc") #Descending;
      case _ #Descending; // Default to descending
    }
  };
}
