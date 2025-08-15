// src/domain/listings.mo
import Array "mo:base/Array";
import Text "mo:base/Text";
import Result "mo:base/Result";
import Debug "mo:base/Debug";
import Char "mo:base/Char";
import Int "mo:base/Int";
import Nat "mo:base/Nat";
import Float "mo:base/Float";
import Time "mo:base/Time";
import Buffer "mo:base/Buffer";

import Types "../models/types";
import Validation "validation";
import CanDBClient "../store/candb_client";

module {
  public type ListingsService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create listings service
  public func createListingsService(dbClient: CanDBClient.CanDBClient) : ListingsService {
    { dbClient = dbClient }
  };

  // Retrieve paginated listings (legacy - for backward compatibility)
  public func getListings(
    service: ListingsService,
    params: Types.PaginationParams
  ) : async Types.ApiResponse<Types.ListingsResponse> {
    // Convert to new search format
    let searchRequest : Types.SearchRequest = {
      filters = {
        location = null;
        coordinates = null;
        checkIn = null;
        checkOut = null;
        guests = null;
        propertyTypes = null;
        priceMin = null;
        priceMax = null;
        amenities = null;
        instantBook = null;
        minRating = null;
        bedrooms = null;
        bathrooms = null;
      };
      sort = null;
      limit = params.limit;
      cursor = params.cursor;
    };
    await searchListings(service, searchRequest)
  };

  // Enhanced search with filtering and sorting
  public func searchListings(
    service: ListingsService,
    request: Types.SearchRequest
  ) : async Types.ApiResponse<Types.ListingsResponse> {
    try {
      let startTime = Float.fromInt(Int.abs(Time.now())) / 1_000_000.0; // Convert to milliseconds
      let limit = Validation.validatePaginationLimit(request.limit);

      // Get all listings first (in production, this would use database indexes)
      let allListingsResult = await service.dbClient.scanListings(null, null);
      var filteredListings = allListingsResult.listings;

      // Apply filters
      filteredListings := applySearchFilters(filteredListings, request.filters);

      // Apply sorting
      switch (request.sort) {
        case (?sortOption) {
          filteredListings := sortListings(filteredListings, sortOption);
        };
        case null {};
      };

      // Apply pagination
      let paginatedResult = paginateListings(filteredListings, limit, request.cursor);
      let endTime = Float.fromInt(Int.abs(Time.now())) / 1_000_000.0;

      #Ok({
        listings = paginatedResult.listings;
        nextCursor = paginatedResult.nextCursor;
        totalCount = ?filteredListings.size();
        searchMetadata = ?{
          appliedFilters = request.filters;
          resultCount = paginatedResult.listings.size();
          searchTime = endTime - startTime;
        };
      })
    } catch (error) {
      Debug.print("Error searching listings");
      #Err({
        error = "Failed to search listings";
        code = #BAD_REQUEST;
      })
    }
  };

  // Retrieve single listing by ID
  public func getListing(
    service: ListingsService,
    listingId: Text
  ) : async Types.ApiResponse<Types.Listing> {
    // Validate listing ID
    if (not Validation.isValidListingId(listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      switch (await service.dbClient.getListing(listingId)) {
        case (?listing) #Ok(listing);
        case null #Err({
          error = "Listing not found";
          code = #LISTING_NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error retrieving listing");
      #Err({
        error = "Failed to retrieve listing";
        code = #BAD_REQUEST;
      })
    }
  };

  // Create new listing (admin function)
  public func createListing(
    service: ListingsService,
    listing: Types.Listing
  ) : async Types.ApiResponse<Types.Listing> {
    // Validate listing data
    switch (validateListingData(listing)) {
      case (#Ok(_)) {
        try {
          await service.dbClient.putListing(listing);
          #Ok(listing)
        } catch (error) {
          Debug.print("Error creating listing");
          #Err({
            error = "Failed to create listing";
            code = #BAD_REQUEST;
          })
        }
      };
      case (#Err(errorMsg)) #Err({
        error = errorMsg;
        code = #BAD_REQUEST;
      });
    }
  };

  // Update existing listing (admin function)
  public func updateListing(
    service: ListingsService,
    listingId: Text,
    updates: Types.Listing
  ) : async Types.ApiResponse<Types.Listing> {
    // Validate listing ID
    if (not Validation.isValidListingId(listingId)) {
      return #Err({
        error = "Invalid listing ID format";
        code = #BAD_REQUEST;
      });
    };

    // Ensure the listing exists
    switch (await service.dbClient.getListing(listingId)) {
      case (?existingListing) {
        // Validate updated data
        switch (validateListingData(updates)) {
          case (#Ok(_)) {
            try {
              await service.dbClient.putListing(updates);
              #Ok(updates)
            } catch (error) {
              Debug.print("Error updating listing");
              #Err({
                error = "Failed to update listing";
                code = #BAD_REQUEST;
              })
            }
          };
          case (#Err(errorMsg)) #Err({
            error = errorMsg;
            code = #BAD_REQUEST;
          });
        }
      };
      case null #Err({
        error = "Listing not found";
        code = #LISTING_NOT_FOUND;
      });
    }
  };



  // Get listings by capacity
  public func getListingsByCapacity(
    service: ListingsService,
    minCapacity: Nat,
    params: Types.PaginationParams
  ) : async Types.ApiResponse<Types.ListingsResponse> {
    switch (await getListings(service, params)) {
      case (#Ok(response)) {
        let filteredListings = Array.filter<Types.Listing>(response.listings, func(listing) {
          listing.capacity >= minCapacity
        });
        
        #Ok({
          listings = filteredListings;
          nextCursor = response.nextCursor;
          totalCount = ?filteredListings.size();
          searchMetadata = null;
        })
      };
      case (#Err(error)) #Err(error);
    }
  };

  // Get listings by price range
  public func getListingsByPriceRange(
    service: ListingsService,
    minPrice: Nat,
    maxPrice: Nat,
    params: Types.PaginationParams
  ) : async Types.ApiResponse<Types.ListingsResponse> {
    switch (await getListings(service, params)) {
      case (#Ok(response)) {
        let filteredListings = Array.filter<Types.Listing>(response.listings, func(listing) {
          listing.nightlyRateUSD >= minPrice and listing.nightlyRateUSD <= maxPrice
        });
        
        #Ok({
          listings = filteredListings;
          nextCursor = response.nextCursor;
          totalCount = ?filteredListings.size();
          searchMetadata = null;
        })
      };
      case (#Err(error)) #Err(error);
    }
  };

  // Validate listing data
  private func validateListingData(listing: Types.Listing) : {#Ok: (); #Err: Text} {
    // Validate listing ID
    if (not Validation.isValidListingId(listing.listingId)) {
      return #Err("Invalid listing ID format");
    };

    // Validate title
    if (listing.title.size() == 0 or listing.title.size() > 200) {
      return #Err("Title must be between 1 and 200 characters");
    };

    // Validate location
    if (listing.location.size() == 0 or listing.location.size() > 100) {
      return #Err("Location must be between 1 and 100 characters");
    };

    // Validate capacity
    if (listing.capacity == 0 or listing.capacity > 20) {
      return #Err("Capacity must be between 1 and 20 guests");
    };

    // Validate pricing
    if (not Validation.isValidPrice(listing.nightlyRateUSD)) {
      return #Err("Invalid nightly rate");
    };

    if (listing.cleaningFeeUSD > 1000) {
      return #Err("Cleaning fee cannot exceed $1000");
    };

    // Validate images
    if (listing.images.size() > 10) {
      return #Err("Maximum 10 images allowed");
    };

    for (image in listing.images.vals()) {
      if (image.size() == 0 or image.size() > 500) {
        return #Err("Image URL must be between 1 and 500 characters");
      };
    };

    #Ok(())
  };

  // Get listing statistics (admin function)
  public func getListingStats(
    service: ListingsService
  ) : async Types.ApiResponse<{
    totalListings: Nat;
    averagePrice: Nat;
    averageCapacity: Float;
  }> {
    try {
      let allListings = await service.dbClient.scanListings(null, null);
      let total = allListings.listings.size();
      
      if (total == 0) {
        return #Ok({
          totalListings = 0;
          averagePrice = 0;
          averageCapacity = 0.0;
        });
      };

      let totalPrice = Array.foldLeft<Types.Listing, Nat>(
        allListings.listings, 
        0, 
        func(acc, listing) { acc + listing.nightlyRateUSD }
      );
      
      let totalCapacity = Array.foldLeft<Types.Listing, Nat>(
        allListings.listings, 
        0, 
        func(acc, listing) { acc + listing.capacity }
      );

      #Ok({
        totalListings = total;
        averagePrice = totalPrice / total;
        averageCapacity = Float.fromInt(totalCapacity) / Float.fromInt(total);
      })
    } catch (error) {
      Debug.print("Error getting listing stats");
      #Err({
        error = "Failed to retrieve listing statistics";
        code = #BAD_REQUEST;
      })
    }
  };

  // Check if listing exists
  public func listingExists(
    service: ListingsService,
    listingId: Text
  ) : async Bool {
    switch (await service.dbClient.getListing(listingId)) {
      case (?_) true;
      case null false;
    }
  };

  // Apply search filters to listings
  private func applySearchFilters(listings: [Types.Listing], filters: Types.SearchFilters) : [Types.Listing] {
    Array.filter<Types.Listing>(listings, func(listing) {
      // Location filter
      switch (filters.location) {
        case (?location) {
          if (not Text.contains(listing.location, #text location) and
              not Text.contains(listing.address.city, #text location) and
              not Text.contains(listing.address.country, #text location)) {
            return false;
          };
        };
        case null {};
      };

      // Coordinate-based distance filter
      switch (filters.coordinates) {
        case (?coordFilter) {
          let distance = calculateDistance(
            listing.address.coordinates,
            coordFilter.center
          );
          if (distance > coordFilter.radiusKm) {
            return false;
          };
        };
        case null {};
      };

      // Guest capacity filter
      switch (filters.guests) {
        case (?guests) {
          if (listing.capacity < guests) {
            return false;
          };
        };
        case null {};
      };

      // Property type filter
      switch (filters.propertyTypes) {
        case (?types) {
          switch (Array.find<Types.PropertyType>(types, func(t) { t == listing.propertyType })) {
            case null { return false; };
            case (?_) {};
          };
        };
        case null {};
      };

      // Price range filter
      switch (filters.priceMin) {
        case (?minPrice) {
          if (listing.nightlyRateUSD < minPrice) {
            return false;
          };
        };
        case null {};
      };

      switch (filters.priceMax) {
        case (?maxPrice) {
          if (listing.nightlyRateUSD > maxPrice) {
            return false;
          };
        };
        case null {};
      };

      // Amenities filter
      switch (filters.amenities) {
        case (?requiredAmenities) {
          for (amenity in requiredAmenities.vals()) {
            switch (Array.find<Types.Amenity>(listing.amenities, func(a) { a == amenity })) {
              case null { return false; };
              case (?_) {};
            };
          };
        };
        case null {};
      };

      // Instant book filter
      switch (filters.instantBook) {
        case (?instantBook) {
          if (listing.instantBook != instantBook) {
            return false;
          };
        };
        case null {};
      };

      // Rating filter
      switch (filters.minRating) {
        case (?minRating) {
          switch (listing.rating) {
            case (?rating) {
              if (rating < minRating) {
                return false;
              };
            };
            case null {
              return false; // No rating, doesn't meet minimum
            };
          };
        };
        case null {};
      };

      // Bedroom filter
      switch (filters.bedrooms) {
        case (?bedrooms) {
          if (listing.roomDetails.bedrooms < bedrooms) {
            return false;
          };
        };
        case null {};
      };

      // Bathroom filter
      switch (filters.bathrooms) {
        case (?bathrooms) {
          if (listing.roomDetails.bathrooms < bathrooms) {
            return false;
          };
        };
        case null {};
      };

      true // Passed all filters
    })
  };

  // Calculate distance between two coordinates (Haversine formula)
  private func calculateDistance(coord1: Types.Coordinates, coord2: Types.Coordinates) : Float {
    let earthRadiusKm = 6371.0;
    let dLat = (coord2.latitude - coord1.latitude) * Float.pi / 180.0;
    let dLon = (coord2.longitude - coord1.longitude) * Float.pi / 180.0;

    let lat1Rad = coord1.latitude * Float.pi / 180.0;
    let lat2Rad = coord2.latitude * Float.pi / 180.0;

    let a = Float.sin(dLat / 2.0) * Float.sin(dLat / 2.0) +
            Float.cos(lat1Rad) * Float.cos(lat2Rad) *
            Float.sin(dLon / 2.0) * Float.sin(dLon / 2.0);

    let c = 2.0 * Float.arctan2(Float.sqrt(a), Float.sqrt(1.0 - a));
    earthRadiusKm * c
  };

  // Sort listings based on sort option
  private func sortListings(listings: [Types.Listing], sortOption: Types.SortOption) : [Types.Listing] {
    let sortedArray = Array.sort<Types.Listing>(listings, func(a, b) {
      switch (sortOption) {
        case (#Price) {
          Int.compare(a.nightlyRateUSD, b.nightlyRateUSD)
        };
        case (#PriceDesc) {
          Int.compare(b.nightlyRateUSD, a.nightlyRateUSD)
        };
        case (#Rating) {
          switch (a.rating, b.rating) {
            case (?ratingA, ?ratingB) {
              Float.compare(ratingB, ratingA) // Higher rating first
            };
            case (?_, null) #less; // Rated listings first
            case (null, ?_) #greater;
            case (null, null) #equal;
          }
        };
        case (#Newest) {
          Int.compare(b.createdAt, a.createdAt) // Newer first
        };
        case (#Distance) {
          // For distance sorting, we'd need a reference point
          // For now, just sort by listing ID
          Text.compare(a.listingId, b.listingId)
        };
        case (#Popular) {
          Int.compare(b.reviewCount, a.reviewCount) // More reviews = more popular
        };
      }
    });
    sortedArray
  };

  // Paginate listings
  private func paginateListings(
    listings: [Types.Listing],
    limit: Nat,
    cursor: ?Text
  ) : { listings: [Types.Listing]; nextCursor: ?Text } {
    let startIndex : Nat = switch (cursor) {
      case (?c) {
        // Find the index of the cursor listing
        var foundIndex : Nat = 0;
        for (i in listings.keys()) {
          if (listings[i].listingId == c) {
            foundIndex := i + 1;
          };
        };
        foundIndex
      };
      case null 0;
    };

    let endIndex = Nat.min(startIndex + limit, listings.size());
    let pageListings = Array.subArray<Types.Listing>(listings, startIndex, endIndex - startIndex);

    let nextCursor = if (endIndex < listings.size() and pageListings.size() > 0) {
      ?pageListings[pageListings.size() - 1].listingId
    } else null;

    { listings = pageListings; nextCursor = nextCursor }
  };
}
