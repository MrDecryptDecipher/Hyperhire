// Reservation models for Airbnb-style booking flow
import Time "mo:base/Time";
import Property "property";

module {
  // Reservation status
  public type ReservationStatus = {
    #Pending;         // Initial hold
    #Confirmed;       // Payment completed
    #Cancelled;       // Cancelled by guest/host
    #Completed;       // Stay completed
    #NoShow;          // Guest didn't show up
  };

  // Trip purpose
  public type TripPurpose = {
    #Leisure;
    #Business;
    #Other;
  };

  // Guest information
  public type GuestInfo = {
    firstName: Text;
    lastName: Text;
    email: Text;
    phone: ?Text;
    dateOfBirth: ?Text;      // YYYY-MM-DD
    governmentId: ?Text;     // For verification
  };

  // Payment information
  public type PaymentMethod = {
    #CreditCard: {
      last4: Text;
      brand: Text;           // Visa, Mastercard, etc.
      expiryMonth: Nat;
      expiryYear: Nat;
    };
    #PayPal: {
      email: Text;
    };
    #BankTransfer: {
      accountLast4: Text;
    };
  };

  // Pricing breakdown
  public type PricingBreakdown = {
    basePrice: Nat;          // Nightly rate × nights
    cleaningFee: Nat;
    serviceFee: Nat;
    taxes: Nat;
    discounts: Nat;          // Weekly/monthly discounts
    total: Nat;
    currency: Text;
  };

  // Special requests
  public type SpecialRequests = {
    earlyCheckIn: ?Text;     // Requested time
    lateCheckOut: ?Text;     // Requested time
    accessibilityNeeds: ?Text;
    additionalRequests: ?Text;
  };

  // Reservation details
  public type Reservation = {
    id: Text;
    propertyId: Text;
    guestId: Text;
    status: ReservationStatus;
    
    // Dates and guests
    checkIn: Text;           // YYYY-MM-DD
    checkOut: Text;          // YYYY-MM-DD
    nights: Nat;
    guests: Property.GuestCounts;
    
    // Trip details
    purpose: TripPurpose;
    specialRequests: ?SpecialRequests;
    
    // Guest information
    primaryGuest: GuestInfo;
    additionalGuests: [GuestInfo];
    
    // Pricing
    pricing: PricingBreakdown;
    
    // Payment
    paymentMethod: ?PaymentMethod;
    paymentStatus: PaymentStatus;
    
    // Timestamps
    createdAt: Int;
    confirmedAt: ?Int;
    cancelledAt: ?Int;
    expiresAt: ?Int;         // For pending reservations
    
    // Communication
    hostMessage: ?Text;      // Message to host
    guestMessage: ?Text;     // Message from host
    
    // Metadata
    source: Text;            // "web", "mobile", etc.
    confirmationCode: ?Text;
  };

  // Payment status
  public type PaymentStatus = {
    #Pending;
    #Authorized;
    #Captured;
    #Failed;
    #Refunded;
    #PartiallyRefunded;
  };

  // Booking request (before confirmation)
  public type BookingRequest = {
    propertyId: Text;
    checkIn: Text;
    checkOut: Text;
    guests: Property.GuestCounts;
    purpose: TripPurpose;
    primaryGuest: GuestInfo;
    specialRequests: ?SpecialRequests;
    hostMessage: ?Text;
    agreedToRules: Bool;
    agreedToPolicy: Bool;
  };

  // Booking response
  public type BookingResponse = {
    reservationId: Text;
    status: ReservationStatus;
    pricing: PricingBreakdown;
    expiresAt: ?Int;         // When the hold expires
    paymentRequired: Bool;
    nextSteps: [Text];       // Instructions for guest
  };

  // Cancellation request
  public type CancellationRequest = {
    reservationId: Text;
    reason: ?Text;
    requestedBy: Text;       // "guest" or "host"
  };

  // Cancellation response
  public type CancellationResponse = {
    success: Bool;
    refundAmount: ?Nat;
    refundCurrency: ?Text;
    refundTimeline: ?Text;   // "3-5 business days"
    cancellationFee: ?Nat;
  };

  // Review data
  public type Review = {
    id: Text;
    reservationId: Text;
    reviewerId: Text;
    revieweeId: Text;        // Host or guest being reviewed
    reviewerType: ReviewerType;
    
    // Ratings (1-5 stars)
    overallRating: Float;
    cleanlinessRating: ?Float;
    accuracyRating: ?Float;
    checkInRating: ?Float;
    communicationRating: ?Float;
    locationRating: ?Float;
    valueRating: ?Float;
    
    // Written review
    comment: ?Text;
    
    // Metadata
    createdAt: Int;
    isPublic: Bool;
    language: Text;
  };

  public type ReviewerType = {
    #Guest;
    #Host;
  };

  // Inquiry (before booking)
  public type Inquiry = {
    id: Text;
    propertyId: Text;
    guestId: Text;
    checkIn: Text;
    checkOut: Text;
    guests: Property.GuestCounts;
    message: Text;
    createdAt: Int;
    respondedAt: ?Int;
    hostResponse: ?Text;
  };
}
