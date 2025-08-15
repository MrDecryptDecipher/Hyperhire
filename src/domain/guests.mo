// Guest validation and management for Airbnb-style booking
import Debug "mo:base/Debug";
import Text "mo:base/Text";
import Nat "mo:base/Nat";
import Result "mo:base/Result";

import Property "../models/property";

module {
  public type ValidationError = {
    field: Text;
    message: Text;
    code: Text;
  };

  public type ValidationResult<T> = Result.Result<T, [ValidationError]>;

  // Guest count limits based on Airbnb rules
  private let MAX_ADULTS = 16;
  private let MAX_CHILDREN = 16;
  private let MAX_INFANTS = 5;
  private let MAX_PETS = 5;
  private let MAX_TOTAL_GUESTS = 16; // Adults + Children (infants don't count toward capacity)

  // Validate guest counts according to Airbnb rules
  public func validateGuestCounts(guests: Property.GuestCounts) : ValidationResult<Property.GuestCounts> {
    var errors: [ValidationError] = [];

    // Validate adults (required, at least 1)
    if (guests.adults == 0) {
      errors := Array.append(errors, [{
        field = "adults";
        message = "At least 1 adult is required";
        code = "ADULTS_REQUIRED";
      }]);
    };

    if (guests.adults > MAX_ADULTS) {
      errors := Array.append(errors, [{
        field = "adults";
        message = "Maximum " # Nat.toText(MAX_ADULTS) # " adults allowed";
        code = "ADULTS_EXCEEDED";
      }]);
    };

    // Validate children
    if (guests.children > MAX_CHILDREN) {
      errors := Array.append(errors, [{
        field = "children";
        message = "Maximum " # Nat.toText(MAX_CHILDREN) # " children allowed";
        code = "CHILDREN_EXCEEDED";
      }]);
    };

    // Validate infants
    if (guests.infants > MAX_INFANTS) {
      errors := Array.append(errors, [{
        field = "infants";
        message = "Maximum " # Nat.toText(MAX_INFANTS) # " infants allowed";
        code = "INFANTS_EXCEEDED";
      }]);
    };

    // Validate pets
    if (guests.pets > MAX_PETS) {
      errors := Array.append(errors, [{
        field = "pets";
        message = "Maximum " # Nat.toText(MAX_PETS) # " pets allowed";
        code = "PETS_EXCEEDED";
      }]);
    };

    // Validate total guest capacity (adults + children)
    let totalGuests = guests.adults + guests.children;
    if (totalGuests > MAX_TOTAL_GUESTS) {
      errors := Array.append(errors, [{
        field = "total";
        message = "Maximum " # Nat.toText(MAX_TOTAL_GUESTS) # " guests allowed (adults + children)";
        code = "TOTAL_GUESTS_EXCEEDED";
      }]);
    };

    // Return result
    if (errors.size() == 0) {
      #ok(guests)
    } else {
      #err(errors)
    }
  };

  // Check if guest count fits property capacity
  public func validatePropertyCapacity(guests: Property.GuestCounts, property: Property.Property) : ValidationResult<Property.GuestCounts> {
    let totalGuests = guests.adults + guests.children;
    
    if (totalGuests > property.maxGuests) {
      #err([{
        field = "capacity";
        message = "This property accommodates up to " # Nat.toText(property.maxGuests) # " guests";
        code = "PROPERTY_CAPACITY_EXCEEDED";
      }])
    } else {
      #ok(guests)
    }
  };

  // Check if pets are allowed at property
  public func validatePetsAllowed(guests: Property.GuestCounts, property: Property.Property) : ValidationResult<Property.GuestCounts> {
    if (guests.pets > 0 and not property.houseRules.petsAllowed) {
      #err([{
        field = "pets";
        message = "Pets are not allowed at this property";
        code = "PETS_NOT_ALLOWED";
      }])
    } else {
      #ok(guests)
    }
  };

  // Get guest count display text (like Airbnb)
  public func getGuestDisplayText(guests: Property.GuestCounts) : Text {
    var parts: [Text] = [];

    // Adults
    if (guests.adults == 1) {
      parts := Array.append(parts, ["1 adult"]);
    } else {
      parts := Array.append(parts, [Nat.toText(guests.adults) # " adults"]);
    };

    // Children
    if (guests.children > 0) {
      if (guests.children == 1) {
        parts := Array.append(parts, ["1 child"]);
      } else {
        parts := Array.append(parts, [Nat.toText(guests.children) # " children"]);
      };
    };

    // Infants
    if (guests.infants > 0) {
      if (guests.infants == 1) {
        parts := Array.append(parts, ["1 infant"]);
      } else {
        parts := Array.append(parts, [Nat.toText(guests.infants) # " infants"]);
      };
    };

    // Pets
    if (guests.pets > 0) {
      if (guests.pets == 1) {
        parts := Array.append(parts, ["1 pet"]);
      } else {
        parts := Array.append(parts, [Nat.toText(guests.pets) # " pets"]);
      };
    };

    // Join with commas
    Text.join(", ", parts.vals())
  };

  // Get guest count for capacity calculation (adults + children only)
  public func getCapacityCount(guests: Property.GuestCounts) : Nat {
    guests.adults + guests.children
  };

  // Create default guest counts (1 adult)
  public func defaultGuestCounts() : Property.GuestCounts {
    {
      adults = 1;
      children = 0;
      infants = 0;
      pets = 0;
    }
  };

  // Parse guest counts from query parameters
  public func parseGuestCounts(adultsText: ?Text, childrenText: ?Text, infantsText: ?Text, petsText: ?Text) : Property.GuestCounts {
    let adults = switch (adultsText) {
      case (?text) {
        switch (Nat.fromText(text)) {
          case (?n) n;
          case null 1; // Default to 1 adult
        }
      };
      case null 1;
    };

    let children = switch (childrenText) {
      case (?text) {
        switch (Nat.fromText(text)) {
          case (?n) n;
          case null 0;
        }
      };
      case null 0;
    };

    let infants = switch (infantsText) {
      case (?text) {
        switch (Nat.fromText(text)) {
          case (?n) n;
          case null 0;
        }
      };
      case null 0;
    };

    let pets = switch (petsText) {
      case (?text) {
        switch (Nat.fromText(text)) {
          case (?n) n;
          case null 0;
        }
      };
      case null 0;
    };

    {
      adults = adults;
      children = children;
      infants = infants;
      pets = pets;
    }
  };

  // Get age group descriptions (for UI)
  public func getAgeGroupDescriptions() : {
    adults: Text;
    children: Text;
    infants: Text;
    pets: Text;
  } {
    {
      adults = "Ages 13 or above";
      children = "Ages 2–12";
      infants = "Under 2";
      pets = "Bringing a service animal?";
    }
  };

  // Validate complete guest information for booking
  public func validateGuestInfo(guestInfo: Reservation.GuestInfo) : ValidationResult<Reservation.GuestInfo> {
    var errors: [ValidationError] = [];

    // Validate first name
    if (Text.size(guestInfo.firstName) == 0) {
      errors := Array.append(errors, [{
        field = "firstName";
        message = "First name is required";
        code = "FIRST_NAME_REQUIRED";
      }]);
    };

    // Validate last name
    if (Text.size(guestInfo.lastName) == 0) {
      errors := Array.append(errors, [{
        field = "lastName";
        message = "Last name is required";
        code = "LAST_NAME_REQUIRED";
      }]);
    };

    // Validate email format (basic check)
    if (Text.size(guestInfo.email) == 0) {
      errors := Array.append(errors, [{
        field = "email";
        message = "Email is required";
        code = "EMAIL_REQUIRED";
      }]);
    } else if (not Text.contains(guestInfo.email, #char '@')) {
      errors := Array.append(errors, [{
        field = "email";
        message = "Please enter a valid email address";
        code = "EMAIL_INVALID";
      }]);
    };

    // Return result
    if (errors.size() == 0) {
      #ok(guestInfo)
    } else {
      #err(errors)
    }
  };
}
