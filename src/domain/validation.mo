// src/domain/validation.mo
import Text "mo:base/Text";
import Nat "mo:base/Nat";
import Nat32 "mo:base/Nat32";
import Int "mo:base/Int";
import Array "mo:base/Array";
import Iter "mo:base/Iter";
import Char "mo:base/Char";
import Debug "mo:base/Debug";

import Types "../models/types";

module {
  // Date validation utilities
  public func isValidDateISO(date: Text) : Bool {
    // Check basic format: YYYY-MM-DD (10 characters)
    if (date.size() != 10) return false;
    
    // Check dash positions
    let chars = Text.toArray(date);
    if (chars[4] != '-' or chars[7] != '-') return false;
    
    // Extract year, month, day
    let yearChars = Array.subArray(chars, 0, 4);
    let monthChars = Array.subArray(chars, 5, 2);
    let dayChars = Array.subArray(chars, 8, 2);
    let yearText = Text.fromIter(yearChars.vals());
    let monthText = Text.fromIter(monthChars.vals());
    let dayText = Text.fromIter(dayChars.vals());
    
    // Validate numeric components
    switch (textToNat(yearText), textToNat(monthText), textToNat(dayText)) {
      case (?year, ?month, ?day) {
        isValidDate(year, month, day)
      };
      case _ false;
    }
  };

  private func textToNat(text: Text) : ?Nat {
    var result : Nat = 0;
    for (char in text.chars()) {
      if (not Char.isDigit(char)) return null;
      let digit = Char.toNat32(char) - Char.toNat32('0');
      result := result * 10 + Nat32.toNat(digit);
    };
    ?result
  };

  private func isValidDate(year: Nat, month: Nat, day: Nat) : Bool {
    // Basic range checks
    if (year < 2020 or year > 2030) return false;
    if (month < 1 or month > 12) return false;
    if (day < 1 or day > 31) return false;
    
    // Days per month (non-leap year)
    let daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    var maxDays = daysInMonth[month - 1];
    
    // Handle leap year for February
    if (month == 2 and isLeapYear(year)) {
      maxDays := 29;
    };
    
    day <= maxDays
  };

  private func isLeapYear(year: Nat) : Bool {
    (year % 4 == 0 and year % 100 != 0) or (year % 400 == 0)
  };

  public func isValidDateRange(checkIn: Text, checkOut: Text) : Bool {
    if (not isValidDateISO(checkIn) or not isValidDateISO(checkOut)) return false;
    compareDates(checkIn, checkOut) < 0
  };

  private func compareDates(date1: Text, date2: Text) : Int {
    // Simple lexicographic comparison works for YYYY-MM-DD format
    switch (Text.compare(date1, date2)) {
      case (#less) -1;
      case (#equal) 0;
      case (#greater) 1;
    }
  };

  public func calculateNights(checkIn: Text, checkOut: Text) : ?Nat {
    if (not isValidDateRange(checkIn, checkOut)) return null;
    
    // Parse dates
    switch (parseDate(checkIn), parseDate(checkOut)) {
      case (?inDate, ?outDate) {
        let daysDiff = daysBetween(inDate, outDate);
        if (daysDiff > 0 and daysDiff <= Types.MAX_NIGHTS) ?daysDiff else null
      };
      case _ null;
    }
  };

  private type ParsedDate = {
    year: Nat;
    month: Nat;
    day: Nat;
  };

  private func parseDate(date: Text) : ?ParsedDate {
    let chars = Text.toArray(date);
    let yearChars = Array.subArray(chars, 0, 4);
    let monthChars = Array.subArray(chars, 5, 2);
    let dayChars = Array.subArray(chars, 8, 2);
    let yearText = Text.fromIter(yearChars.vals());
    let monthText = Text.fromIter(monthChars.vals());
    let dayText = Text.fromIter(dayChars.vals());
    
    switch (textToNat(yearText), textToNat(monthText), textToNat(dayText)) {
      case (?year, ?month, ?day) {
        ?{ year = year; month = month; day = day }
      };
      case _ null;
    }
  };

  private func daysBetween(date1: ParsedDate, date2: ParsedDate) : Nat {
    // Simplified calculation - convert to day number since epoch
    let days1 = dateToEpochDays(date1);
    let days2 = dateToEpochDays(date2);
    if (days2 > days1) days2 - days1 else 0
  };

  private func dateToEpochDays(date: ParsedDate) : Nat {
    // Simplified epoch calculation (days since 2020-01-01)
    var days = 0;
    
    // Add days for complete years
    if (date.year > 2020) {
      for (year in Iter.range(2020, date.year - 1)) {
        days += if (isLeapYear(year)) 366 else 365;
      };
    };
    
    // Add days for complete months in current year
    let daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (date.month > 1) {
      for (month in Iter.range(1, date.month - 1)) {
        let monthIndex = month - 1;
        days += daysInMonth[monthIndex];
        if (monthIndex == 1 and isLeapYear(date.year)) days += 1; // February leap day
      };
    };
    
    // Add days in current month
    days + date.day - 1
  };

  public func expandDateRange(checkIn: Text, checkOut: Text) : [Text] {
    switch (calculateNights(checkIn, checkOut)) {
      case (?nights) {
        var dates = Array.init<Text>(nights, "");
        var currentDate = checkIn;

        for (i in Iter.range(0, nights - 1)) {
          dates[i] := currentDate;
          currentDate := addDays(currentDate, 1);
        };
        Array.freeze(dates)
      };
      case null [];
    }
  };

  private func addDays(date: Text, days: Nat) : Text {
    switch (parseDate(date)) {
      case (?parsed) {
        let newEpochDays = dateToEpochDays(parsed) + days;
        epochDaysToDate(newEpochDays)
      };
      case null date; // Return original if parsing fails
    }
  };

  private func epochDaysToDate(epochDays: Nat) : Text {
    // Convert epoch days back to YYYY-MM-DD format
    var remainingDays = epochDays;
    var year = 2020;
    
    // Find the year
    var continueLoop = true;
    while (continueLoop) {
      let daysInYear = if (isLeapYear(year)) 366 else 365;
      if (remainingDays < daysInYear) {
        continueLoop := false;
      } else {
        remainingDays -= daysInYear;
        year += 1;
      };
    };
    
    // Find the month
    let daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    var month = 1;
    var continueMonthLoop = true;
    while (month <= 12 and continueMonthLoop) {
      var maxDays = daysInMonth[month - 1];
      if (month == 2 and isLeapYear(year)) maxDays := 29;

      if (remainingDays < maxDays) {
        continueMonthLoop := false;
      } else {
        remainingDays -= maxDays;
        month += 1;
      };
    };
    
    let day = remainingDays + 1;
    
    // Format as YYYY-MM-DD
    Nat.toText(year) # "-" # 
    (if (month < 10) "0" else "") # Nat.toText(month) # "-" #
    (if (day < 10) "0" else "") # Nat.toText(day)
  };

  // Capacity validation
  public func isValidCapacity(guests: Nat, listingCapacity: Nat) : Bool {
    guests > 0 and guests <= listingCapacity
  };

  // Input sanitization
  public func sanitizeText(input: Text) : Text {
    // Remove potentially dangerous characters and limit length
    let maxLength = 1000;
    let cleaned = Text.replace(input, #text("<"), "");
    let cleaned2 = Text.replace(cleaned, #text(">"), "");
    let cleaned3 = Text.replace(cleaned2, #text("\""), "");
    
    if (cleaned3.size() > maxLength) {
      let chars = Text.toArray(cleaned3);
      let truncatedChars = Array.subArray(chars, 0, maxLength);
      Text.fromIter(truncatedChars.vals())
    } else {
      cleaned3
    }
  };

  public func isValidUserId(userId: Text) : Bool {
    userId.size() > 0 and userId.size() <= 50 and isAlphanumeric(userId)
  };

  public func isValidListingId(listingId: Text) : Bool {
    listingId.size() > 0 and listingId.size() <= 50 and isAlphanumeric(listingId)
  };

  public func isValidReservationId(resId: Text) : Bool {
    resId.size() > 0 and resId.size() <= 50 and isAlphanumeric(resId)
  };

  private func isAlphanumeric(text: Text) : Bool {
    for (char in text.chars()) {
      if (not (Char.isAlphabetic(char) or Char.isDigit(char) or char == '-' or char == '_')) {
        return false;
      };
    };
    true
  };

  // Pagination validation
  public func validatePaginationLimit(limit: ?Nat) : Nat {
    switch (limit) {
      case (?l) {
        if (l > Types.MAX_PAGE_LIMIT) Types.MAX_PAGE_LIMIT
        else if (l == 0) Types.DEFAULT_PAGE_LIMIT
        else l
      };
      case null Types.DEFAULT_PAGE_LIMIT;
    }
  };

  // Price validation
  public func isValidPrice(price: Nat) : Bool {
    price > 0 and price <= 10000 // Max $10,000 per night
  };

  // Hold duration validation
  public func validateHoldMinutes(holdMinutes: ?Nat) : Nat {
    switch (holdMinutes) {
      case (?minutes) {
        if (minutes > 0 and minutes <= 1440) minutes // Max 24 hours
        else Types.DEFAULT_HOLD_MINUTES
      };
      case null Types.DEFAULT_HOLD_MINUTES;
    }
  };
}
