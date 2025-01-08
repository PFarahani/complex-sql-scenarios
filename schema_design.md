# Schema Design: Xenlo Travel Travel Data Model

This document defines the standardized schema used throughout the SQL patterns in this repository. The schema represents a typical Online Travel Agency (OTA) data warehouse with fact and dimension tables following dimensional modeling best practices.

## Entity Relationship Overview

```
                    ┌─────────────────┐
                    │   dim_users     │
                    └────────┬────────┘
                             │
    ┌──────────────┐         │         ┌──────────────┐
    │  dim_hotels  │◄────────┼────────►│ dim_cities   │
    └──────┬───────┘         │         └──────────────┘
           │                 │
           ▼                 ▼
    ┌──────────────────────────────────┐
    │         fact_bookings            │
    └──────────────┬───────────────────┘
                   │
    ┌──────────────┼──────────────────┐
    │              │                  │
    ▼              ▼                  ▼
┌──────────┐ ┌───────────────┐ ┌────────────────┐
│fact_ledger│ │log_search_events│ │dim_booking_events│
└──────────┘ └───────────────┘ └────────────────┘
```

## Core Fact Tables

### fact_bookings

The central transaction table containing all booking types (hotels, flights, ground transport).

```sql
CREATE TABLE xenlotravel.fact_bookings (
    -- Primary Key
    booking_id              BIGINT PRIMARY KEY,
    
    -- Business Keys
    random_id               VARCHAR(64),          -- Public-facing booking reference
    booking_reference       VARCHAR(32),          -- Airline/supplier reference
    
    -- Foreign Keys
    user_id                 BIGINT,
    hotel_id                BIGINT,
    room_id                 BIGINT,
    city_id                 INTEGER,
    account_id              INTEGER,              -- B2B account reference
    
    -- Product Classification
    product_type            VARCHAR(32),          -- 'hotel', 'domestic_flight', 'international_flight', 'bus', 'train'
    channel                 VARCHAR(32),          -- 'native_app', 'web', 'b2b', 'partner_app'
    booking_type            VARCHAR(32),          -- 'instant', 'request_based'
    reservation_type        VARCHAR(16),          -- 'b2c', 'b2b'
    
    -- Timestamps
    registered_date         TIMESTAMP,
    created_date            TIMESTAMP,
    booking_date            TIMESTAMP,
    date_from               DATE,                 -- Check-in / departure
    date_to                 DATE,                 -- Check-out / return
    
    -- Status Fields
    fulfilled               SMALLINT DEFAULT 0,
    booking_status          VARCHAR(32),
    payment_status          VARCHAR(32),
    issue_status            VARCHAR(32),
    cancellation_status     VARCHAR(32),
    cancellation_type       VARCHAR(32),
    refund_status           VARCHAR(32),
    refund_date             TIMESTAMP,
    cancellation_requested_at TIMESTAMP,
    
    -- Payment Information
    payment_gateway         VARCHAR(32),
    payment_on              SMALLINT DEFAULT 0,
    payment_verified        SMALLINT DEFAULT 0,
    payment_failed          SMALLINT DEFAULT 0,
    payment_refunded        SMALLINT DEFAULT 0,
    payment_fee             BIGINT,
    
    -- Financial Metrics
    booking_price           DECIMAL(15,2),
    buy_price               DECIMAL(15,2),
    final_price             DECIMAL(15,2),
    margin_before           DECIMAL(15,2),
    margin_before_percent   DECIMAL(5,4),
    nmv                     DECIMAL(15,2),        -- Net Merchandise Value
    
    -- Hotel-specific
    room_nights             INTEGER,
    is_over                 SMALLINT DEFAULT 0,   -- Overbooking flag
    
    -- Flight-specific
    route_code              VARCHAR(32),
    ticket_id               BIGINT,
    
    -- User Information
    phone_number            VARCHAR(20),
    guest_phone_number      VARCHAR(20),
    company_name            VARCHAR(128),
    
    -- Attribution
    regional_lead_name      VARCHAR(64),
    account_manager         VARCHAR(64),
    agent_name              VARCHAR(64),
    
    -- Experiment Tracking
    experiment_keys         TEXT[],
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Indexes for common query patterns
CREATE INDEX idx_fact_bookings_registered_date ON fact_bookings(registered_date);
CREATE INDEX idx_fact_bookings_product_type ON fact_bookings(product_type);
CREATE INDEX idx_fact_bookings_user_id ON fact_bookings(user_id);
CREATE INDEX idx_fact_bookings_hotel_id ON fact_bookings(hotel_id);
CREATE INDEX idx_fact_bookings_fulfilled ON fact_bookings(fulfilled);
```

### fact_ledger

Financial transactions for reconciliation, tax reporting, and commission tracking.

```sql
CREATE TABLE xenlotravel.fact_ledger (
    -- Primary Key
    record_id               BIGINT PRIMARY KEY,
    
    -- Foreign Keys
    booking_id              BIGINT,
    ticket_id               BIGINT,
    
    -- Classification
    product_type            VARCHAR(32),
    transaction_type        VARCHAR(32),
    
    -- Tax Integration
    tax_status              VARCHAR(32),
    tax_id                  VARCHAR(64),
    api_name                VARCHAR(64),
    status_code             INTEGER,
    response                TEXT,
    
    -- Reconciliation Fields
    online_refund_datetime  TIMESTAMP,
    online_refund_state     VARCHAR(32),
    penalty_update_date     TIMESTAMP,
    cancellation_date       DATE,
    cancellation_type       VARCHAR(32),
    
    -- Financial Amounts
    amount                  DECIMAL(15,2),
    tax_amount              DECIMAL(15,2),
    commission              DECIMAL(15,2),
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    agent_name              VARCHAR(64)
);

CREATE INDEX idx_fact_ledger_booking_id ON fact_ledger(booking_id);
CREATE INDEX idx_fact_ledger_tax_status ON fact_ledger(tax_status);
```

## Dimension Tables

### dim_users

Customer dimension with profile and preference information.

```sql
CREATE TABLE xenlotravel.dim_users (
    -- Primary Key
    user_id                 BIGINT PRIMARY KEY,
    
    -- Profile
    phone_number            VARCHAR(20) UNIQUE,
    email                   VARCHAR(128),
    first_name              VARCHAR(64),
    last_name               VARCHAR(64),
    
    -- Segmentation
    user_segment            VARCHAR(32),
    first_booking_date      DATE,
    first_touch_channel     VARCHAR(32),
    
    -- Preferences
    preferred_language      VARCHAR(8),
    preferred_currency      VARCHAR(8),
    
    -- Status
    is_active               BOOLEAN DEFAULT TRUE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### dim_hotels

Hotel/property dimension with attributes and classification.

```sql
CREATE TABLE xenlotravel.dim_hotels (
    -- Primary Key
    hotel_id                BIGINT PRIMARY KEY,
    
    -- Basic Info
    hotel_name              VARCHAR(256),
    hotel_name_local        VARCHAR(256),
    star_rating             SMALLINT,
    
    -- Location
    city_id                 INTEGER,
    city_name               VARCHAR(128),
    country_code            VARCHAR(3),
    latitude                DECIMAL(10,7),
    longitude               DECIMAL(10,7),
    
    -- Classification
    property_type           VARCHAR(32),          -- 'hotel', 'apartment', 'hostel'
    chain_id                INTEGER,
    
    -- Inventory
    total_rooms             INTEGER,
    
    -- Status
    hotel_status            BOOLEAN DEFAULT TRUE,
    is_instant_booking      BOOLEAN DEFAULT FALSE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### dim_rooms

Room type dimension with pricing and availability attributes.

```sql
CREATE TABLE xenlotravel.dim_rooms (
    -- Primary Key
    room_id                 BIGINT PRIMARY KEY,
    
    -- Foreign Keys
    hotel_id                BIGINT,
    
    -- Room Info
    room_type_name          VARCHAR(128),
    room_title              VARCHAR(256),
    max_occupancy           SMALLINT,
    
    -- Status
    room_status             BOOLEAN DEFAULT TRUE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### dim_cities

Geographic dimension for city-level analysis.

```sql
CREATE TABLE xenlotravel.dim_cities (
    -- Primary Key
    city_id                 INTEGER PRIMARY KEY,
    
    -- Names
    city_name               VARCHAR(128),
    city_name_local         VARCHAR(128),
    
    -- Geography
    country_code            VARCHAR(3),
    region                  VARCHAR(64),
    timezone                VARCHAR(64),
    
    -- Classification
    is_major_city           BOOLEAN DEFAULT FALSE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

## Event and Log Tables

### log_search_events

User tracking events for funnel and journey analysis (ClickHouse optimized).

```sql
CREATE TABLE xenlotravel.log_search_events (
    -- Event Identification
    event_timestamp         DateTime64(3, 'UTC'),
    kafka_offset            UInt64,
    kafka_partition         UInt16,
    
    -- Session & User
    session_id              String,
    tracking_code           String,
    auth_user_id            String,
    
    -- Event Details
    log_type                String,               -- 'city_page_visit', 'hotel_page_visit', 'booking_draft', etc.
    stage                   String,
    channel                 String,
    
    -- Context
    city_id                 Int32,
    city_ids                Array(Int32),
    hotel_id                Int32,
    booking_id              Int32,
    
    -- Search Parameters
    date_of_check_in        Date,
    date_of_check_out       Date,
    search_term             String,
    
    -- Response Data
    response_hotel_ids      Array(Int32),
    response_room_ids       Array(Int32),
    final_price             Float64,
    gateways                Array(String),
    
    -- Experiment Tracking
    experiment_keys         Array(String),
    
    -- Attribution
    utm_source              String,
    utm_key                 String,
    utm_service_type        String,
    
    -- Metadata
    host                    String,
    status_code             Int32,
    duration                Int32,
    message                 String,
    source_table            String
) ENGINE = MergeTree()
ORDER BY (event_timestamp, session_id)
PARTITION BY toYYYYMM(event_timestamp);
```

### dim_booking_events

Booking state transitions and lifecycle tracking.

```sql
CREATE TABLE xenlotravel.dim_booking_events (
    -- Primary Key
    event_id                BIGINT PRIMARY KEY,
    
    -- Foreign Key
    booking_id              BIGINT,
    
    -- Event Details
    event_type              VARCHAR(64),          -- 'draft', 'user_confirmed_info', 'availability_pending', etc.
    event_timestamp         TIMESTAMP,
    
    -- Metadata
    registered_date         TIMESTAMP,
    update_date             TIMESTAMP
);

CREATE INDEX idx_dim_booking_events_booking_id ON dim_booking_events(booking_id);
```

## Reference Tables

### dim_holidays

Holiday calendar for seasonality analysis.

```sql
CREATE TABLE xenlotravel.dim_holidays (
    -- Primary Key
    holiday_date            DATE PRIMARY KEY,
    
    -- Details
    holiday_name            VARCHAR(128),
    holiday_type            VARCHAR(32),          -- 'national', 'religious', 'school_break'
    country_code            VARCHAR(3),
    
    -- Flags
    is_major_holiday        BOOLEAN DEFAULT FALSE
);
```

### dim_calendar

Calendar dimension with date attributes.

```sql
CREATE TABLE xenlotravel.dim_calendar (
    -- Primary Key
    date                    DATE PRIMARY KEY,
    
    -- Date Parts
    year                    SMALLINT,
    quarter                 SMALLINT,
    month                   SMALLINT,
    week                    SMALLINT,
    day_of_month            SMALLINT,
    day_of_week             SMALLINT,             -- 0=Sunday, 6=Saturday
    weekday                 SMALLINT,             -- Alias for day_of_week
    
    -- Fiscal Calendar (if different from calendar year)
    fiscal_year             SMALLINT,
    fiscal_quarter          SMALLINT,
    
    -- Flags
    is_weekend              BOOLEAN,
    is_month_start          BOOLEAN,
    is_month_end            BOOLEAN
);
```

### dim_booking_markers

Incremental processing markers for ETL operations.

```sql
CREATE TABLE xenlotravel.dim_booking_markers (
    -- Primary Key
    marker_id               SERIAL PRIMARY KEY,
    
    -- Marker Details
    product_type            VARCHAR(32),
    marker_type             VARCHAR(32),          -- 'booking_id', 'booking_event_id', etc.
    marker_date             DATE,
    
    -- Values
    booking_id              BIGINT,
    event_id                BIGINT,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_dim_booking_markers_lookup 
ON dim_booking_markers(product_type, marker_type, marker_date);
```

### etl_audit_log

ETL execution logging for monitoring and debugging.

```sql
CREATE TABLE xenlotravel.etl_audit_log (
    -- Execution Details
    execution_timestamp     TIMESTAMP,
    rows_affected           INTEGER,
    error_message           TEXT,
    function_name           VARCHAR(128),
    execution_duration      INTERVAL
);
```

## B2B and Partner Tables

### dim_accounts

B2B account reference data.

```sql
CREATE TABLE xenlotravel.dim_accounts (
    -- Primary Key
    account_id              INTEGER PRIMARY KEY,
    
    -- Account Info
    account_name            VARCHAR(256),
    account_type            VARCHAR(32),          -- 'travel_agency', 'corporate', 'consolidator'
    
    -- Relationship
    account_manager         VARCHAR(64),
    region                  VARCHAR(64),
    
    -- Status
    is_active               BOOLEAN DEFAULT TRUE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### dim_b2b_targets

B2B account manager targets for KPI tracking.

```sql
CREATE TABLE xenlotravel.dim_b2b_targets (
    -- Primary Key
    target_id               SERIAL PRIMARY KEY,
    
    -- Target Period
    month                   VARCHAR(16),          -- 'Jan 2024' format for parsing
    
    -- Account Manager
    account_manager         VARCHAR(64),
    
    -- Hotel Targets
    hotel_rn_target         VARCHAR(32),
    hotel_rn_weight         VARCHAR(8),
    hotel_margin_target     VARCHAR(32),
    hotel_margin_weight     VARCHAR(8),
    int_hotel_rn_target     VARCHAR(32),
    int_hotel_rn_weight     VARCHAR(8),
    int_hotel_margin_target VARCHAR(32),
    int_hotel_margin_weight VARCHAR(8),
    
    -- Flight Targets
    dom_flight_target       VARCHAR(32),
    dom_flight_weight       VARCHAR(8),
    dom_flight_margin_target VARCHAR(32),
    dom_flight_margin_weight VARCHAR(8),
    int_flight_target       VARCHAR(32),
    int_flight_weight       VARCHAR(8),
    int_flight_margin_target VARCHAR(32),
    int_flight_margin_weight VARCHAR(8),
    
    -- Other Targets
    netadd_target           VARCHAR(32),
    netadd_weight           VARCHAR(8),
    team_target_rn          VARCHAR(32),
    team_target_ticket      VARCHAR(32),
    team_target_weight      VARCHAR(8)
);
```

## Inventory and Incentive Tables

### dim_hotels_incentive

Hotel configuration for partner incentive programs.

```sql
CREATE TABLE xenlotravel.dim_hotels_incentive (
    -- Primary Key
    hotel_id                BIGINT PRIMARY KEY,
    
    -- Incentive Configuration
    strategic_room_ids      BIGINT[],
    target_room_nights      INTEGER,
    
    -- Status
    is_active               BOOLEAN DEFAULT TRUE,
    
    -- Metadata
    created_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### dim_peak_times

Peak period definitions for incentive calculations.

```sql
CREATE TABLE xenlotravel.dim_peak_times (
    -- Primary Key
    peak_time_id            SERIAL PRIMARY KEY,
    
    -- Period
    from_date               DATE,
    to_date                 DATE,
    
    -- Classification
    peak_type               VARCHAR(32),          -- 'holiday', 'high_season', 'event'
    description             VARCHAR(256),
    
    -- Metadata
    deleted_at              TIMESTAMP
);
```

### dim_city_peak_times

City-specific peak period mapping.

```sql
CREATE TABLE xenlotravel.dim_city_peak_times (
    -- Foreign Keys
    city_id                 INTEGER,
    peak_time_id            INTEGER,
    
    -- Metadata
    deleted_at              TIMESTAMP,
    
    PRIMARY KEY (city_id, peak_time_id)
);
```

## Usage Notes

1. **Schema Namespace**: All tables use the `xenlotravel` schema prefix
2. **Naming Convention**: Snake_case for table and column names
3. **Primary Keys**: Use `_id` suffix for primary key columns
4. **Foreign Keys**: Reference tables use the same column name as the source
5. **Timestamps**: Use `TIMESTAMP` for point-in-time, `DATE` for calendar dates
6. **Status Fields**: Use `BOOLEAN` for binary flags, `VARCHAR` for multi-state

## Adapting to Your Schema

When using these SQL patterns with your own data:

1. Replace `xenlotravel.` with your schema name
2. Map column names to your naming convention
3. Adjust data types as needed for your database engine
4. Add/remove indexes based on your query patterns
