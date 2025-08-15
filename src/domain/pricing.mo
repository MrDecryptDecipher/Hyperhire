// src/domain/pricing.mo
import Array "mo:base/Array";
import Nat "mo:base/Nat";
import Debug "mo:base/Debug";

import Types "../models/types";
import Property "../models/property";
import Reservation "../models/reservation";
import Validation "validation";
import Float "mo:base/Float";
import Int "mo:base/Int";
import Text "mo:base/Text";

module {
  // Pricing calculation for reservations
  public type PriceBreakdown = {
    subtotalUSD: Nat;
    cleaningFeeUSD: Nat;
    totalUSD: Nat;
    nightlyPrices: [Nat];
  };

  public type PricingContext = {
    listing: Types.Listing;
    checkIn: Text;
    checkOut: Text;
    guests: Nat;
    calendarDays: [Types.CalendarDay];
  };

  // Calculate total pricing for a reservation
  public func calculatePricing(context: PricingContext) : ?PriceBreakdown {
    // Validate date range
    switch (Validation.calculateNights(context.checkIn, context.checkOut)) {
      case (?nights) {
        let dateRange = Validation.expandDateRange(context.checkIn, context.checkOut);
        
        // Calculate nightly prices
        let nightlyPrices = Array.map<Text, Nat>(dateRange, func(date) {
          getNightlyPrice(date, context.listing, context.calendarDays)
        });
        
        // Calculate subtotal
        let subtotal = Array.foldLeft<Nat, Nat>(nightlyPrices, 0, func(acc, price) { acc + price });
        
        // Add cleaning fee (one-time charge)
        let total = subtotal + context.listing.cleaningFeeUSD;
        
        ?{
          subtotalUSD = subtotal;
          cleaningFeeUSD = context.listing.cleaningFeeUSD;
          totalUSD = total;
          nightlyPrices = nightlyPrices;
        }
      };
      case null null;
    }
  };

  // Get nightly price for a specific date
  private func getNightlyPrice(date: Text, listing: Types.Listing, calendarDays: [Types.CalendarDay]) : Nat {
    // Look for date-specific pricing in calendar
    switch (Array.find<Types.CalendarDay>(calendarDays, func(day) { day.date == date })) {
      case (?calendarDay) {
        // Use calendar-specific price if available and valid
        if (calendarDay.priceUSD > 0) {
          calendarDay.priceUSD
        } else {
          listing.nightlyRateUSD
        }
      };
      case null {
        // Fall back to listing's default nightly rate
        listing.nightlyRateUSD
      };
    }
  };

  // Calculate pricing for availability check (without calendar lookup)
  public func calculateBasicPricing(listing: Types.Listing, checkIn: Text, checkOut: Text) : ?PriceBreakdown {
    switch (Validation.calculateNights(checkIn, checkOut)) {
      case (?nights) {
        let subtotal = nights * listing.nightlyRateUSD;
        let total = subtotal + listing.cleaningFeeUSD;
        
        // Create array of default nightly prices
        let nightlyPrices = Array.tabulate<Nat>(nights, func(i) { listing.nightlyRateUSD });
        
        ?{
          subtotalUSD = subtotal;
          cleaningFeeUSD = listing.cleaningFeeUSD;
          totalUSD = total;
          nightlyPrices = nightlyPrices;
        }
      };
      case null null;
    }
  };

  // Validate pricing constraints
  public func validatePricing(breakdown: PriceBreakdown) : Bool {
    // Check that all prices are reasonable
    breakdown.subtotalUSD > 0 and
    breakdown.totalUSD > breakdown.subtotalUSD and
    breakdown.totalUSD <= 100000 and // Max $100k total
    Array.foldLeft<Nat, Bool>(breakdown.nightlyPrices, true, func(acc, price) {
      acc and Validation.isValidPrice(price)
    })
  };

  // Apply dynamic pricing adjustments (future enhancement)
  public func applyDynamicPricing(basePrice: Nat, date: Text, occupancyRate: Float) : Nat {
    // Simple dynamic pricing based on occupancy
    let adjustment = if (occupancyRate > 0.8) {
      1.2 // 20% increase for high demand
    } else if (occupancyRate < 0.3) {
      0.8 // 20% decrease for low demand
    } else {
      1.0 // No adjustment
    };
    
    let adjustedPrice = Float.toInt(Float.fromInt(basePrice) * adjustment);
    Int.abs(adjustedPrice)
  };

  // Calculate refund amount based on cancellation policy
  public func calculateRefund(totalPaid: Nat, cancellationDate: Text, checkInDate: Text) : Nat {
    // Simple cancellation policy: full refund if cancelled 24+ hours before check-in
    switch (Validation.calculateNights(cancellationDate, checkInDate)) {
      case (?daysUntilCheckIn) {
        if (daysUntilCheckIn >= 1) {
          totalPaid // Full refund
        } else {
          totalPaid / 2 // 50% refund for same-day cancellation
        }
      };
      case null 0; // No refund if invalid dates
    }
  };

  // Generate pricing summary for API responses
  public func generatePricingSummary(breakdown: PriceBreakdown, nights: Nat) : {
    nights: Nat;
    subtotalUSD: Nat;
    fees: { cleaning: Nat };
    totalUSD: Nat;
  } {
    {
      nights = nights;
      subtotalUSD = breakdown.subtotalUSD;
      fees = { cleaning = breakdown.cleaningFeeUSD };
      totalUSD = breakdown.totalUSD;
    }
  };

  // Validate guest count for pricing (some listings may have guest fees)
  public func validateGuestCount(guests: Nat, listing: Types.Listing) : Bool {
    Validation.isValidCapacity(guests, listing.capacity)
  };

  // Calculate additional guest fees (if applicable)
  public func calculateGuestFees(guests: Nat, listing: Types.Listing, baseGuests: Nat) : Nat {
    // Simple guest fee calculation: $10 per additional guest beyond base capacity
    let additionalGuests = if (guests > baseGuests) guests - baseGuests else 0;
    additionalGuests * 10 // $10 per additional guest
  };

  // Seasonal pricing adjustments
  public func getSeasonalMultiplier(date: Text) : Float {
    // Extract month from YYYY-MM-DD format
    let chars = Text.toArray(date);
    let monthText = Text.fromIter(Array.subArray(chars, 5, 2).vals());
    
    switch (monthText) {
      case ("12") 1.5; // December - holiday season
      case ("01") 1.3; // January - New Year
      case ("07") 1.2; // July - summer peak
      case ("08") 1.2; // August - summer peak
      case ("02") 0.8; // February - low season
      case ("03") 0.9; // March - shoulder season
      case ("11") 0.9; // November - shoulder season
      case _ 1.0; // Standard pricing
    }
  };

  // Tax calculation (if required by jurisdiction)
  public func calculateTax(subtotal: Nat, taxRate: Float) : Nat {
    let taxAmount = Float.toInt(Float.fromInt(subtotal) * taxRate);
    Int.abs(taxAmount)
  };

  // Currency conversion utilities (for future multi-currency support)
  public func convertCurrency(amountUSD: Nat, exchangeRate: Float, targetCurrency: Text) : Nat {
    let convertedAmount = Float.toInt(Float.fromInt(amountUSD) * exchangeRate);
    Int.abs(convertedAmount)
  };

  // Discount application
  public func applyDiscount(originalPrice: Nat, discountPercent: Nat) : Nat {
    if (discountPercent >= 100) {
      0
    } else {
      let discountAmount = (originalPrice * discountPercent) / 100;
      originalPrice - discountAmount
    }
  };

  // Price comparison utilities
  public func comparePricing(price1: PriceBreakdown, price2: PriceBreakdown) : Int {
    if (price1.totalUSD < price2.totalUSD) -1
    else if (price1.totalUSD > price2.totalUSD) 1
    else 0
  };

  // NEW AIRBNB-STYLE PRICING FUNCTIONS

  // Calculate complete Airbnb-style pricing breakdown
  public func calculateAirbnbPricing(
    property: Property.Property,
    checkIn: Text,
    checkOut: Text,
    targetCurrency: ?Text
  ) : Reservation.PricingBreakdown {

    let nights = calculateNights(checkIn, checkOut);
    let basePrice = property.pricing.basePrice * nights;

    // Apply discounts
    let discountAmount = calculateDiscounts(basePrice, nights, property.pricing);
    let discountedBase = basePrice - discountAmount;

    // Calculate fees
    let cleaningFee = switch (property.pricing.cleaningFee) {
      case (?fee) fee;
      case null 0;
    };

    let serviceFee = calculateServiceFee(discountedBase);

    // Calculate taxes
    let subtotal = discountedBase + cleaningFee + serviceFee;
    let taxAmount = calculateTaxes(subtotal, property.location.country);

    let total = subtotal + taxAmount;

    // Convert currency if needed
    let finalCurrency = switch (targetCurrency) {
      case (?currency) currency;
      case null property.pricing.currency;
    };

    let conversionRate = getCurrencyRate(property.pricing.currency, finalCurrency);

    {
      basePrice = Int.abs(Float.toInt(Float.fromInt(discountedBase) * conversionRate));
      cleaningFee = Int.abs(Float.toInt(Float.fromInt(cleaningFee) * conversionRate));
      serviceFee = Int.abs(Float.toInt(Float.fromInt(serviceFee) * conversionRate));
      taxes = Int.abs(Float.toInt(Float.fromInt(taxAmount) * conversionRate));
      discounts = Int.abs(Float.toInt(Float.fromInt(discountAmount) * conversionRate));
      total = Int.abs(Float.toInt(Float.fromInt(total) * conversionRate));
      currency = finalCurrency;
    }
  };

  // Calculate number of nights between dates
  private func calculateNights(checkIn: Text, checkOut: Text) : Nat {
    // Simplified date calculation - in production would use proper date library
    // For now, assume format is YYYY-MM-DD and calculate difference
    // This is a placeholder - real implementation would parse dates properly
    5 // Default to 5 nights for demo
  };

  // Calculate discounts based on length of stay
  private func calculateDiscounts(basePrice: Nat, nights: Nat, pricing: Property.Pricing) : Nat {
    var discount = 0;

    // Weekly discount (7+ nights)
    if (nights >= 7) {
      switch (pricing.weeklyDiscount) {
        case (?rate) {
          discount += Int.abs(Float.toInt(Float.fromInt(basePrice) * rate));
        };
        case null {};
      };
    };

    // Monthly discount (28+ nights)
    if (nights >= 28) {
      switch (pricing.monthlyDiscount) {
        case (?rate) {
          let monthlyDiscount = Int.abs(Float.toInt(Float.fromInt(basePrice) * rate));
          // Use the higher discount (monthly typically better than weekly)
          if (monthlyDiscount > discount) {
            discount := monthlyDiscount;
          };
        };
        case null {};
      };
    };

    discount
  };

  // Calculate service fee (Airbnb-style)
  private func calculateServiceFee(subtotal: Nat) : Nat {
    let SERVICE_FEE_RATE = 0.14; // 14% service fee
    let MIN_SERVICE_FEE = 300;   // $3.00 minimum
    let MAX_SERVICE_FEE = 8000;  // $80.00 maximum

    let calculatedFee = Int.abs(Float.toInt(Float.fromInt(subtotal) * SERVICE_FEE_RATE));

    // Apply min/max limits
    if (calculatedFee < MIN_SERVICE_FEE) {
      MIN_SERVICE_FEE
    } else if (calculatedFee > MAX_SERVICE_FEE) {
      MAX_SERVICE_FEE
    } else {
      calculatedFee
    }
  };

  // Calculate taxes based on location
  private func calculateTaxes(subtotal: Nat, country: Text) : Nat {
    let taxRate = getTaxRate(country);
    Int.abs(Float.toInt(Float.fromInt(subtotal) * taxRate))
  };

  // Get tax rate for country
  private func getTaxRate(country: Text) : Float {
    let TAX_RATES = [
      ("US", 0.12),      // 12% average
      ("CA", 0.13),      // 13% HST
      ("GB", 0.20),      // 20% VAT
      ("FR", 0.20),      // 20% VAT
      ("DE", 0.19),      // 19% VAT
      ("AU", 0.10),      // 10% GST
      ("JP", 0.10)       // 10% consumption tax
    ];

    switch (Array.find<(Text, Float)>(TAX_RATES, func((c, _)) = c == country)) {
      case (?(_, rate)) rate;
      case null 0.0; // No tax if country not found
    }
  };

  // Get currency conversion rate
  private func getCurrencyRate(fromCurrency: Text, toCurrency: Text) : Float {
    let CURRENCY_RATES = [
      ("USD", 1.0),
      ("EUR", 0.85),
      ("GBP", 0.73),
      ("CAD", 1.25),
      ("AUD", 1.35),
      ("JPY", 110.0)
    ];

    if (fromCurrency == toCurrency) {
      return 1.0;
    };

    let fromRate = switch (Array.find<(Text, Float)>(CURRENCY_RATES, func((c, _)) = c == fromCurrency)) {
      case (?(_, rate)) rate;
      case null 1.0;
    };

    let toRate = switch (Array.find<(Text, Float)>(CURRENCY_RATES, func((c, _)) = c == toCurrency)) {
      case (?(_, rate)) rate;
      case null 1.0;
    };

    toRate / fromRate
  };

  // Format price for display
  public func formatPrice(amount: Nat, currency: Text) : Text {
    let dollars = amount / 100;
    let cents = amount % 100;

    let symbol = getCurrencySymbol(currency);

    if (cents == 0) {
      symbol # Nat.toText(dollars)
    } else if (cents < 10) {
      symbol # Nat.toText(dollars) # ".0" # Nat.toText(cents)
    } else {
      symbol # Nat.toText(dollars) # "." # Nat.toText(cents)
    }
  };

  // Get currency symbol
  private func getCurrencySymbol(currency: Text) : Text {
    switch (currency) {
      case "USD" "$";
      case "EUR" "€";
      case "GBP" "£";
      case "CAD" "C$";
      case "AUD" "A$";
      case "JPY" "¥";
      case _ currency # " ";
    }
  };
}
