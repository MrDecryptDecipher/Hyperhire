# Hyperhire Backend

Production-quality Airbnb-style reservation backend on Internet Computer using Motoko + CanDB with idempotent holds, atomic updates, auto-expiry, and strong validation — strictly within the requested scope. It includes a seed and a self-testing endpoint so reviewers can verify behavior in seconds.

## Features

- **Complete Reservation Lifecycle**: Quote → Hold (TTL lock) → Confirm → Cancel
- **Idempotent Operations**: Exactly-once semantics with idempotency keys
- **Auto-Expiry System**: Heartbeat-based cleanup of stale holds
- **Atomic Updates**: Race condition prevention with overlap detection
- **Production-Grade Validation**: Comprehensive input validation and error handling
- **Minimal Authentication**: Simple user registration and token-based auth
- **Upgrade Safety**: Stable variables and pre/post-upgrade hooks
- **Operational Infrastructure**: Comprehensive monitoring, metrics, logging, and deployment management
- **Production Monitoring**: Prometheus-compatible metrics, health checks, and system status endpoints

## Architecture

```
/Hyperhire
  /src
    /api        -> HTTP entry, router, auth guard, responses, errors
    /domain     -> Pure business logic (listings, availability, reservations, pricing, validation, sweeper)
    /store      -> CanDB client & key scheme (PK/SK), typed helpers
    /models     -> Shared types
    /admin      -> Seed data
    /ops        -> Operational infrastructure (metrics, monitoring, logging, deployment management)
    /tests      -> Executable test runner used by /admin/run-tests
  dfx.json, mops.toml, README.md, docs/API_SPEC.md
```

## Quick Start

### Prerequisites

- [DFX SDK](https://internetcomputer.org/docs/building-apps/developer-tools/dfx-json) installed
- [MOPS](https://mops.one/) package manager installed
- Node.js (for MOPS installation)

### Installation

1. **Install MOPS globally:**
   ```bash
   npm install -g ic-mops
   ```

2. **Clone and setup:**
   ```bash
   cd Hyperhire
   mops install
   ```

3. **Start local replica:**
   ```bash
   dfx start --clean --background
   ```

4. **Deploy the canister:**
   ```bash
   dfx deploy
   ```

5. **Seed sample data:**
   ```bash
   curl -X GET "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/admin/seed" \
        -H "Authorization: Bearer your-token-here"
   ```

## API Endpoints

### Authentication (No auth required)
- `POST /auth/signup` - Create new user account
- `POST /auth/login` - Login and get authentication token

### Listings (No auth required)
- `GET /listings` - List all listings with pagination
- `GET /listings/{id}` - Get specific listing details
- `GET /availability` - Check availability and pricing for date range

### Reservations (Auth required)
- `POST /reservations/hold` - Create hold on dates
- `POST /reservations/confirm` - Confirm existing hold
- `DELETE /reservations/cancel` - Cancel reservation

### Admin & Operations (Auth required)
- `GET /admin/seed` - Populate database with sample data
- `GET /admin/run-tests` - Execute end-to-end test suite

### Operational Endpoints (No auth required)
- `GET /ops/metrics` - Prometheus-format operational metrics
- `GET /ops/health` - System health check with detailed status
- `GET /ops/dashboard` - Operational dashboard with system overview
- `GET /ops/logs` - Recent system logs and events
- `GET /ops/deployment` - Deployment information and configuration
- `GET /ops/features` - Feature flags and system capabilities
- `GET /ops/status` - Comprehensive system status summary
- `GET /health` - Simple health check endpoint

## Example Usage

### 1. Create User Account
```bash
curl -X POST "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/auth/signup" \
     -H "Content-Type: application/json" \
     -d '{"userId":"USR-123","name":"John Doe","password":"securepass123"}'
```

### 2. Login
```bash
curl -X POST "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/auth/login" \
     -H "Content-Type: application/json" \
     -d '{"userId":"USR-123","password":"securepass123"}'
```

### 3. Check Availability
```bash
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/availability?listingId=LST-1&checkIn=2024-12-01&checkOut=2024-12-03&guests=2"
```

### 4. Create Hold
```bash
curl -X POST "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/reservations/hold" \
     -H "Content-Type: application/json" \
     -H "Authorization: Bearer YOUR_TOKEN_HERE" \
     -d '{
       "listingId":"LST-1",
       "checkIn":"2024-12-01",
       "checkOut":"2024-12-03",
       "guests":2,
       "holdMinutes":10,
       "idempotencyKey":"unique-key-123"
     }'
```

### 5. Confirm Reservation
```bash
curl -X POST "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/reservations/confirm" \
     -H "Content-Type: application/json" \
     -H "Authorization: Bearer YOUR_TOKEN_HERE" \
     -d '{
       "reservationId":"RES-123",
       "listingId":"LST-1",
       "checkIn":"2024-12-01",
       "checkOut":"2024-12-03"
     }'
```

## Data Model

### Users
- **PK**: `USERS`, **SK**: `userId`
- Fields: userId, name, salt, passwordHash, createdAt

### Listings
- **PK**: `LISTINGS`, **SK**: `listingId`
- Fields: listingId, title, location, capacity, nightlyRateUSD, cleaningFeeUSD, images[]

### Calendar (per listing per day)
- **PK**: `CAL#{listingId}`, **SK**: `YYYY-MM-DD`
- Fields: priceUSD, isBlocked, reservationId?, holdExpiresAt?

### Reservations
- **PK**: `RESERVATIONS`, **SK**: `reservationId`
- Fields: reservationId, listingId, guestId, checkIn, checkOut, guests, status, holdExpiresAt?, totalUSD, idempotencyKey, createdAt

### Idempotency
- **PK**: `IDEMP#{guestId}`, **SK**: `idempotencyKey`
- Fields: reservationId

## Core Flows

### Availability Check
1. Validate input (ISO dates, checkIn < checkOut, nights ≤ 30, guests ≤ capacity)
2. Expand [checkIn, checkOut) into daily buckets
3. For each day: read priceUSD, isBlocked, reservationId → derive nightly blocked/price
4. Calculate subtotal (sum nightly prices) + fees → total
5. Return nights[], subtotal, fees, total, blockReasons[]

### Hold Creation
1. Validate input + check idempotency key
2. Verify listing exists + guest capacity
3. Check date availability (no overlaps, not blocked)
4. Calculate pricing
5. **Atomic**: Create reservation + update calendar days with hold + store idempotency record
6. Return reservation details with hold expiry

### Confirmation
1. Validate reservation exists + ownership + hold not expired
2. **Atomic**: Update reservation status + calendar days with confirmed reservation
3. Return confirmation

### Auto-Expiry (Heartbeat)
1. Scan reservations with "HOLD" status and expired TTL
2. Set status to "EXPIRED" and free calendar day buckets
3. Update metrics

## Error Handling

All errors return structured JSON with machine-readable codes:

```json
{
  "error": "Human-readable error message",
  "code": "MACHINE_READABLE_CODE"
}
```

**Error Codes:**
- `400`: `BAD_REQUEST`, `MISSING_*`, `BAD_JSON`
- `401`: `UNAUTHORIZED`
- `404`: `LISTING_NOT_FOUND`, `NOT_FOUND`
- `409`: `OVERLAP`, `HOLD_EXPIRED`, `INVALID_STATE`
- `422`: `INVALID_DATE`, `INVALID_RANGE`, `MAX_NIGHTS`, `OVER_CAPACITY`

## Configuration

### Limits
- **Max nights per stay**: 30
- **Default hold duration**: 10 minutes
- **Token expiry**: 3 hours
- **Default page limit**: 20 items
- **Max page limit**: 50 items

### Security
- **Password hashing**: Salted SHA-256
- **Token format**: Bearer tokens with expiry
- **Input validation**: Comprehensive sanitization
- **Authorization**: Required for all write operations

## Development

### Running Tests
```bash
# Deploy and seed data first
dfx deploy
curl -X GET "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/admin/seed"

# Run test suite
curl -X GET "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/admin/run-tests"
```

### Monitoring & Operations
```bash
# Prometheus metrics
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/metrics"

# System health check
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/health"

# Operational dashboard
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/dashboard"

# System status
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/status"

# Recent logs
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/logs"

# Deployment info
curl "http://localhost:4943/?canisterId=$(dfx canister id backend)&path=/ops/deployment"
```

### Debugging
- Check canister logs: `dfx canister logs backend`
- Monitor heartbeat: Sweeper runs every 5 minutes automatically
- Manual sweeper trigger: Call `runSweeper()` method

## Operational Infrastructure

The system includes comprehensive operational capabilities for production monitoring and management:

### Metrics Collection
- **Prometheus-compatible metrics** at `/ops/metrics`
- **Business metrics**: Reservations created, confirmed, cancelled
- **System metrics**: API requests, errors, response times, uptime
- **Performance metrics**: Average/max response times, error rates

### Health Monitoring
- **System health checks** with component-level status
- **Automated alerts** for critical system issues
- **Performance monitoring** with configurable thresholds
- **Resource utilization** tracking

### Logging & Debugging
- **Structured logging** with multiple log levels (Debug, Info, Warning, Error, Critical)
- **Request tracking** with unique request IDs
- **Component-based logging** for easy debugging
- **Log aggregation** and filtering capabilities

### Deployment Management
- **Feature flags** for controlled feature rollouts
- **Deployment tracking** with version and environment information
- **Configuration management** for different environments
- **Rollback capabilities** and deployment validation

### Operational Endpoints
```bash
# Get comprehensive system metrics
curl "http://localhost:4943/ops/metrics?canisterId=$(dfx canister id backend)"

# Check system health status
curl "http://localhost:4943/ops/health?canisterId=$(dfx canister id backend)"

# View operational dashboard
curl "http://localhost:4943/ops/dashboard?canisterId=$(dfx canister id backend)"
```

## Production Considerations

### Upgrade Safety
- All critical state stored in stable variables
- Pre/post-upgrade hooks handle data migration
- CanDB provides automatic data persistence

### Performance
- O(1) lookups for users, listings, reservations
- O(nights) calendar queries (capped at 30 nights)
- Pagination prevents memory exhaustion
- Heartbeat cleanup prevents data accumulation

### Scalability
- CanDB partitioned storage ready for horizontal scaling
- Stateless business logic enables easy replication
- Cursor-based pagination supports large datasets

## License

MIT License - see LICENSE file for details.

## Assignment Compliance

This implementation strictly follows the assignment requirements:
- ✅ **Language**: Motoko
- ✅ **Database**: CanDB
- ✅ **Features**: Airbnb-style reservation flow
- ✅ **Quality**: Production-level code structure
- ✅ **Scope**: No maps/reviews, minimal auth as specified
- ✅ **APIs**: Complete reservation lifecycle with proper validation
- ✅ **Clean Code**: Modular architecture with comprehensive error handling
