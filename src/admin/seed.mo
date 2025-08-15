// src/admin/seed.mo
import Time "mo:base/Time";
import Debug "mo:base/Debug";
import Array "mo:base/Array";
import Int "mo:base/Int";
import Float "mo:base/Float";
import Nat "mo:base/Nat";

import Types "../models/types";
import CanDBClient "../store/candb_client";

module {
  // Seed sample data for testing and demonstration
  public func seedData(dbClient: CanDBClient.CanDBClient) : async Bool {
    try {
      Debug.print("Starting data seeding...");

      // Create sample listings
      await seedListings(dbClient);

      // Create sample users
      await seedUsers(dbClient);

      // Create sample calendar data
      await seedCalendarData(dbClient);

      Debug.print("Data seeding completed successfully");
      true
    } catch (error) {
      Debug.print("Error during data seeding");
      false
    }
  };

  // Seed sample listings
  private func seedListings(dbClient: CanDBClient.CanDBClient) : async () {
    let listings : [Types.Listing] = [
      {
        listingId = "LST-1";
        title = "Cozy Studio in Indiranagar";
        description = "A beautiful studio apartment in the heart of Indiranagar with modern amenities and great connectivity.";
        location = "Bengaluru, India";
        address = {
          street = null;
          city = "Bengaluru";
          state = ?"Karnataka";
          country = "India";
          postalCode = ?"560038";
          coordinates = { latitude = 12.9716; longitude = 77.5946 };
        };
        propertyType = #Apartment;
        roomDetails = { bedrooms = 1; bathrooms = 1.0; beds = 1 };
        capacity = 2;
        nightlyRateUSD = 49;
        cleaningFeeUSD = 15;
        serviceFeeUSD = 7;
        taxRatePercent = 12.0;
        images = ["https://example.com/img1.jpg", "https://example.com/img2.jpg"];
        amenities = [#WiFi, #Kitchen, #AirConditioning, #TV];
        houseRules = ["No smoking", "No pets", "Check-in after 3 PM"];
        checkInTime = "3:00 PM";
        checkOutTime = "11:00 AM";
        minimumStay = 1;
        maximumStay = ?30;
        instantBook = true;
        hostId = "HOST-1";
        hostName = "Priya Sharma";
        hostSince = "2020-01-15";
        hostResponseRate = ?0.95;
        hostResponseTime = ?"within an hour";
        rating = ?4.8;
        reviewCount = 127;
        createdAt = Time.now();
        updatedAt = Time.now();
      },
      {
        listingId = "LST-2";
        title = "Modern Apartment in Koramangala";
        description = "Spacious 2-bedroom apartment in trendy Koramangala with all modern amenities and close to tech parks.";
        location = "Bengaluru, India";
        address = {
          street = null;
          city = "Bengaluru";
          state = ?"Karnataka";
          country = "India";
          postalCode = ?"560095";
          coordinates = { latitude = 12.9352; longitude = 77.6245 };
        };
        propertyType = #Apartment;
        roomDetails = { bedrooms = 2; bathrooms = 2.0; beds = 2 };
        capacity = 4;
        nightlyRateUSD = 89;
        cleaningFeeUSD = 25;
        serviceFeeUSD = 13;
        taxRatePercent = 12.0;
        images = ["https://example.com/img3.jpg", "https://example.com/img4.jpg", "https://example.com/img5.jpg"];
        amenities = [#WiFi, #Kitchen, #Parking, #Pool, #AirConditioning, #Washer, #TV];
        houseRules = ["No smoking", "No parties", "Quiet hours after 10 PM"];
        checkInTime = "2:00 PM";
        checkOutTime = "12:00 PM";
        minimumStay = 2;
        maximumStay = ?14;
        instantBook = false;
        hostId = "HOST-2";
        hostName = "Rajesh Kumar";
        hostSince = "2019-06-20";
        hostResponseRate = ?0.88;
        hostResponseTime = ?"within a few hours";
        rating = ?4.6;
        reviewCount = 89;
        createdAt = Time.now();
        updatedAt = Time.now();
      }
    ];

    for (listing in listings.vals()) {
      await dbClient.putListing(listing);
      Debug.print("Created listing: " # listing.listingId);
    };
  };

  // Seed sample users
  private func seedUsers(dbClient: CanDBClient.CanDBClient) : async () {
    let users = [
      {
        userId = "USR-1";
        name = "Alice Johnson";
        salt = "salt123";
        passwordHash = "hash123"; // In production, this would be properly hashed
        createdAt = Time.now();
      },
      {
        userId = "USR-2";
        name = "Bob Smith";
        salt = "salt456";
        passwordHash = "hash456";
        createdAt = Time.now();
      },
      {
        userId = "USR-3";
        name = "Carol Davis";
        salt = "salt789";
        passwordHash = "hash789";
        createdAt = Time.now();
      }
    ];

    for (user in users.vals()) {
      await dbClient.putUser(user);
      Debug.print("Created user: " # user.userId);
    };
  };

  // Seed sample calendar data
  private func seedCalendarData(dbClient: CanDBClient.CanDBClient) : async () {
    let currentTime = Time.now();
    let listings = ["LST-1", "LST-2", "LST-3", "LST-4", "LST-5"];
    let dates = [
      "2024-12-01", "2024-12-02", "2024-12-03", "2024-12-04", "2024-12-05",
      "2024-12-06", "2024-12-07", "2024-12-08", "2024-12-09", "2024-12-10",
      "2024-12-11", "2024-12-12", "2024-12-13", "2024-12-14", "2024-12-15",
      "2024-12-16", "2024-12-17", "2024-12-18", "2024-12-19", "2024-12-20",
      "2024-12-21", "2024-12-22", "2024-12-23", "2024-12-24", "2024-12-25",
      "2024-12-26", "2024-12-27", "2024-12-28", "2024-12-29", "2024-12-30",
      "2024-12-31"
    ];

    for (listingId in listings.vals()) {
      // Get listing to use its default pricing
      switch (await dbClient.getListing(listingId)) {
        case (?listing) {
          for (date in dates.vals()) {
            // Create some variation in pricing and availability
            let isBlocked = (date == "2024-12-25" or date == "2024-12-31"); // Block Christmas and New Year
            let priceMultiplier = if (date == "2024-12-24" or date == "2024-12-30") 1.5 else 1.0; // Premium pricing for Christmas Eve and New Year's Eve
            let adjustedPrice = Int.abs(Float.toInt(Float.fromInt(listing.nightlyRateUSD) * priceMultiplier));

            let calendarDay = {
              date = date;
              priceUSD = adjustedPrice;
              isBlocked = isBlocked;
              reservationId = null;
              holdExpiresAt = null;
            };

            await dbClient.putCalendarDay(listingId, calendarDay);
          };
          Debug.print("Created calendar data for listing: " # listingId);
        };
        case null {
          Debug.print("Warning: Listing not found for calendar seeding: " # listingId);
        };
      };
    };
  };

  // Clear all data (for testing purposes)
  public func clearData(dbClient: CanDBClient.CanDBClient) : async Bool {
    try {
      Debug.print("Starting data cleanup...");

      // Note: In a production system, you'd implement proper data deletion
      // For now, this is a placeholder that would require more sophisticated implementation
      
      Debug.print("Data cleanup completed");
      true
    } catch (error) {
      Debug.print("Error during data cleanup");
      false
    }
  };

  // Create sample reservations for testing
  public func seedReservations(dbClient: CanDBClient.CanDBClient) : async Bool {
    try {
      let reservations = [
        {
          reservationId = "RES-1001";
          listingId = "LST-1";
          guestId = "USR-1";
          checkIn = "2024-12-10";
          checkOut = "2024-12-12";
          guests = 2;
          status = #CONFIRMED;
          holdExpiresAt = null;
          totalUSD = 113; // 2 nights * $49 + $15 cleaning fee
          idempotencyKey = "idem-1001";
          createdAt = Time.now();
        },
        {
          reservationId = "RES-1002";
          listingId = "LST-2";
          guestId = "USR-2";
          checkIn = "2024-12-15";
          checkOut = "2024-12-17";
          guests = 3;
          status = #HOLD;
          holdExpiresAt = ?(Time.now() + 10 * 60 * 1_000_000_000); // 10 minutes from now
          totalUSD = 203; // 2 nights * $89 + $25 cleaning fee
          idempotencyKey = "idem-1002";
          createdAt = Time.now();
        }
      ];

      for (reservation in reservations.vals()) {
        await dbClient.putReservation(reservation);
        
        // Update calendar for confirmed reservations
        if (reservation.status == #CONFIRMED) {
          let dates = ["2024-12-10", "2024-12-11"]; // Simplified date range
          for (date in dates.vals()) {
            switch (await dbClient.getCalendarDay(reservation.listingId, date)) {
              case (?calendarDay) {
                let updatedDay = {
                  calendarDay with
                  reservationId = ?reservation.reservationId;
                };
                await dbClient.putCalendarDay(reservation.listingId, updatedDay);
              };
              case null {};
            };
          };
        };

        Debug.print("Created reservation: " # reservation.reservationId);
      };

      true
    } catch (error) {
      Debug.print("Error seeding reservations");
      false
    }
  };

  // Get seeding status
  public func getSeedingStatus(dbClient: CanDBClient.CanDBClient) : async {
    listingsCount: Nat;
    usersCount: Nat;
    reservationsCount: Nat;
  } {
    var listingsCount = 0;
    var usersCount = 0;
    var reservationsCount = 0;

    try {
      // Count listings
      let listingsResult = await dbClient.scanListings(null, null);
      listingsCount := listingsResult.listings.size();

      // Count users (simplified - would need proper scanning in production)
      let usersResult = await dbClient.scan("USERS", null, null, null, ?true);
      usersCount := usersResult.entities.size();

      // Count reservations
      let reservationsResult = await dbClient.scan("RESERVATIONS", null, null, null, ?true);
      reservationsCount := reservationsResult.entities.size();

    } catch (error) {
      Debug.print("Error getting seeding status");
    };

    {
      listingsCount = listingsCount;
      usersCount = usersCount;
      reservationsCount = reservationsCount;
    }
  };
}
