// src/store/keys.mo
import Text "mo:base/Text";

module {
  // Partition key constants for CanDB organization
  public let PK_USERS     : Text = "USERS";
  public let PK_TOKENS    : Text = "TOKENS";
  public let PK_LISTINGS  : Text = "LISTINGS";
  public let PK_RES       : Text = "RESERVATIONS";

  // Dynamic partition key generators
  public func PK_CALENDAR(listingId : Text) : Text { "CAL#" # listingId };
  public func PK_IDEMP(guestId : Text) : Text { "IDEMP#" # guestId };

  // Sort key generators for different entity types
  public func SK_USER(userId : Text) : Text { userId };
  public func SK_TOKEN(token : Text) : Text { token };
  public func SK_LISTING(listingId : Text) : Text { listingId };
  public func SK_CAL(dateISO : Text) : Text { dateISO };
  public func SK_RES(resId : Text) : Text { resId };
  public func SK_IDEMP(key : Text) : Text { key };

  // Utility functions for key validation and parsing
  public func isValidDateISO(date : Text) : Bool {
    // Basic validation for YYYY-MM-DD format
    date.size() == 10 and 
    Text.contains(date, #char '-') and
    // Additional validation would be done in validation module
    true
  };

  public func isValidUserId(userId : Text) : Bool {
    userId.size() > 0 and userId.size() <= 50
  };

  public func isValidListingId(listingId : Text) : Bool {
    listingId.size() > 0 and listingId.size() <= 50
  };

  public func isValidReservationId(resId : Text) : Bool {
    resId.size() > 0 and resId.size() <= 50
  };
}
