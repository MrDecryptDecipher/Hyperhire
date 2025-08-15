# Hyperhire API Specification

## Base URL
```
http://localhost:4943/?canisterId={CANISTER_ID}&path=
```

## Authentication
Most endpoints require Bearer token authentication:
```
Authorization: Bearer {token}
```

## Content Type
All POST/PUT requests should use:
```
Content-Type: application/json
```

## Response Format
All responses are JSON with consistent structure:

**Success Response:**
```json
{
  "data": { ... }
}
```

**Error Response:**
```json
{
  "error": "Human readable error message",
  "code": "MACHINE_READABLE_CODE"
}
```

---

## Authentication Endpoints

### POST /auth/signup
Create a new user account.

**Request Body:**
```json
{
  "userId": "USR-123",
  "name": "John Doe",
  "password": "securepassword123"
}
```

**Response (200):**
```json
{
  "ok": true
}
```

**Errors:**
- `409 USER_EXISTS` - User ID already taken
- `400 BAD_REQUEST` - Invalid input format

### POST /auth/login
Authenticate user and receive access token.

**Request Body:**
```json
{
  "userId": "USR-123",
  "password": "securepassword123"
}
```

**Response (200):**
```json
{
  "token": "tok_abc123...",
  "expiresAt": 1703123456789
}
```

**Errors:**
- `401 UNAUTHORIZED` - Invalid credentials

---

## Listing Endpoints

### GET /listings
Retrieve paginated list of all listings.

**Query Parameters:**
- `limit` (optional): Number of items (default: 20, max: 50)
- `cursor` (optional): Pagination cursor from previous response

**Response (200):**
```json
{
  "listings": [
    {
      "listingId": "1253445943519139032",
      "title": "Stunning Mountain Cabin with Hot Tub",
      "location": "Asheville, NC",
      "capacity": 6,
      "nightlyRateUSD": 150,
      "cleaningFeeUSD": 50,
      "images": ["https://example.com/cabin1.jpg", "https://example.com/cabin2.jpg"]
    }
  ],
  "nextCursor": "cursor_string_or_null"
}
```

### GET /listings/{listingId}
Get details for a specific listing.

**Response (200):**
```json
{
  "listingId": "1253445943519139032",
  "title": "Stunning Mountain Cabin with Hot Tub",
  "location": "Asheville, NC",
  "capacity": 6,
  "nightlyRateUSD": 150,
  "cleaningFeeUSD": 50,
  "images": ["https://example.com/cabin1.jpg", "https://example.com/cabin2.jpg"]
}
```

**Errors:**
- `404 LISTING_NOT_FOUND` - Listing does not exist

---

## Availability Endpoint

### GET /availability
Check availability and pricing for a date range.

**Query Parameters:**
- `listingId` (required): Listing identifier
- `checkIn` (required): Check-in date (YYYY-MM-DD)
- `checkOut` (required): Check-out date (YYYY-MM-DD)
- `guests` (required): Number of guests

**Response (200):**
```json
{
  "listingId": "LST-1",
  "checkIn": "2024-12-01",
  "checkOut": "2024-12-03",
  "nights": [
    {
      "date": "2024-12-01",
      "priceUSD": 49,
      "blocked": false
    },
    {
      "date": "2024-12-02",
      "priceUSD": 49,
      "blocked": false
    }
  ],
  "subtotalUSD": 98,
  "fees": {
    "cleaning": 15
  },
  "totalUSD": 113,
  "blockReasons": []
}
```

**Errors:**
- `404 LISTING_NOT_FOUND` - Listing does not exist
- `422 INVALID_DATE` - Invalid date format
- `422 INVALID_RANGE` - Invalid date range
- `422 MAX_NIGHTS` - Exceeds 30 night limit
- `422 OVER_CAPACITY` - Too many guests for listing

---

## Reservation Endpoints (Auth Required)

### POST /reservations/hold
Create a hold on specific dates.

**Request Body:**
```json
{
  "listingId": "LST-1",
  "checkIn": "2024-12-01",
  "checkOut": "2024-12-03",
  "guests": 2,
  "holdMinutes": 10,
  "idempotencyKey": "unique-key-123"
}
```

**Response (200):**
```json
{
  "reservationId": "RES-123456",
  "listingId": "LST-1",
  "checkIn": "2024-12-01",
  "checkOut": "2024-12-03",
  "holdExpiresAt": 1703123456789,
  "totalUSD": 113,
  "status": "HOLD"
}
```

**Errors:**
- `401 UNAUTHORIZED` - Authentication required
- `404 LISTING_NOT_FOUND` - Listing does not exist
- `409 OVERLAP` - Dates already reserved or held
- `422 OVER_CAPACITY` - Too many guests
- `422 INVALID_RANGE` - Invalid date range

### POST /reservations/confirm
Confirm an existing hold.

**Request Body:**
```json
{
  "reservationId": "RES-123456",
  "listingId": "LST-1",
  "checkIn": "2024-12-01",
  "checkOut": "2024-12-03"
}
```

**Response (200):**
```json
{
  "reservationId": "RES-123456",
  "status": "CONFIRMED"
}
```

**Errors:**
- `401 UNAUTHORIZED` - Authentication required
- `404 NOT_FOUND` - Reservation not found
- `409 HOLD_EXPIRED` - Hold has expired
- `409 INVALID_STATE` - Cannot confirm in current state

### DELETE /reservations/cancel
Cancel a reservation.

**Request Body:**
```json
{
  "reservationId": "RES-123456",
  "listingId": "LST-1",
  "checkIn": "2024-12-01",
  "checkOut": "2024-12-03"
}
```

**Response (200):**
```json
{
  "reservationId": "RES-123456",
  "status": "CANCELLED"
}
```

**Errors:**
- `401 UNAUTHORIZED` - Authentication required
- `404 NOT_FOUND` - Reservation not found
- `409 INVALID_STATE` - Cannot cancel in current state

---

## Admin Endpoints (Auth Required)

### GET /admin/seed
Populate database with sample data for testing.

**Response (200):**
```json
{
  "ok": true,
  "message": "Sample data created successfully"
}
```

### GET /admin/run-tests
Execute end-to-end test suite.

**Response (200):**
```json
{
  "tests": "passed",
  "summary": "All tests completed successfully",
  "details": {
    "totalTests": 15,
    "passed": 15,
    "failed": 0
  }
}
```

---

## Operational Endpoints

### GET /health
Health check endpoint.

**Response (200):**
```json
{
  "status": "healthy",
  "timestamp": 1703123456789,
  "initialized": true
}
```

### GET /metrics
Prometheus-format operational metrics.

**Response (200):**
```
# TYPE hyperhire_holds_expired counter
hyperhire_holds_expired 5

# TYPE hyperhire_reservations_created counter
hyperhire_reservations_created 23

# TYPE hyperhire_reservations_confirmed counter
hyperhire_reservations_confirmed 18

# TYPE hyperhire_reservations_cancelled counter
hyperhire_reservations_cancelled 2
```

### GET /info
Get canister information.

**Response (200):**
```json
{
  "name": "Hyperhire Backend",
  "version": "1.0.0",
  "description": "Production-quality Airbnb-style reservation backend"
}
```

---

## Error Codes Reference

| HTTP | Code | Description |
|------|------|-------------|
| 400 | BAD_REQUEST | Invalid request format |
| 400 | MISSING_FIELD | Required field missing |
| 400 | BAD_JSON | Invalid JSON format |
| 401 | UNAUTHORIZED | Authentication required or invalid |
| 404 | NOT_FOUND | Resource not found |
| 404 | LISTING_NOT_FOUND | Specific listing not found |
| 409 | USER_EXISTS | User ID already taken |
| 409 | OVERLAP | Date conflict with existing reservation |
| 409 | HOLD_EXPIRED | Hold has expired |
| 409 | INVALID_STATE | Operation not allowed in current state |
| 422 | INVALID_DATE | Invalid date format |
| 422 | INVALID_RANGE | Invalid date range |
| 422 | MAX_NIGHTS | Exceeds maximum stay duration |
| 422 | OVER_CAPACITY | Exceeds listing capacity |

---

## Rate Limits

- **Authentication endpoints**: No limit
- **Read endpoints**: No limit
- **Write endpoints**: Token bucket per user (20 requests/minute)

## Data Validation

### Date Format
All dates must be in ISO format: `YYYY-MM-DD`

### User ID Format
- Length: 1-50 characters
- Allowed: Letters, numbers, hyphens, underscores

### Listing ID Format
- Length: 1-50 characters
- Allowed: Letters, numbers, hyphens, underscores

### Password Requirements
- Length: 6-100 characters
- No specific character requirements (production would have stronger rules)

### Capacity Limits
- Guests: 1-20 per reservation
- Stay duration: 1-30 nights
- Listing capacity: 1-20 guests
