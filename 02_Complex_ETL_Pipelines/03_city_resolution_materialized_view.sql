/*
-- Pattern: User Tracking ETL with City ID Resolution Using Window Functions
-- Technology: ClickHouse (DDL/ETL)
-- Complexity: Expert - Materialized Views, Window Functions, Data Quality Resolution
--
-- Description:
--   This ETL pipeline creates a materialized view that resolves missing city_id values 
--   using window functions based on the user's session context. Raw event data often has 
--   missing or inconsistent city_id values depending on which stage of the funnel the 
--   user is in. The solution uses ClickHouse's MergeTree engine for efficient 
--   incremental updates.
--
-- Business Context:
--   Consistent geographic attribution is essential for regional performance analysis, 
--   localized pricing strategies, and marketing campaign effectiveness measurement. 
--   This pattern solves the common data quality issue where city information is 
--   captured at some funnel stages but not others.
--
-- Schema Dependencies:
--   - log_search_events: Raw user tracking events
*/

-- Create the target table with resolved city_id
CREATE TABLE xenlotravel.log_search_events_city_resolved
(
    `event_timestamp`    DateTime64(3, 'UTC'),
    `kafka_offset`       Nullable(UInt64),
    `kafka_partition`    Nullable(UInt64),
    `session_id`         Nullable(String),
    `tracking_code`      Nullable(String),
    `log_type`           Nullable(String),
    `method`             Nullable(String),
    `random_id`          Nullable(String),
    `channel`            Nullable(String),
    `date_of_check_in`   Nullable(Date),
    `date_of_check_out`  Nullable(Date),
    `city_ids`           Array(Nullable(Int32)),
    `city_id`            Nullable(Int32),
    `city_id_resolved`   Nullable(Int32),
    `response_hotel_ids` Array(Nullable(Int32)),
    `response_room_ids`  Array(Nullable(Int32)),
    `hotel_id`           Nullable(Int32),
    `auth_user_id`       Nullable(String),
    `host`               Nullable(String),
    `stage`              Nullable(String),
    `payment_fee`        Nullable(Int64),
    `final_price`        Nullable(Float64),
    `gateways`           Array(Nullable(String)),
    `message`            Nullable(String),
    `search_term`        Nullable(String),
    `status_code`        Nullable(Int32),
    `utm_source`         Nullable(String),
    `utm_key`            Nullable(String),
    `utm_service_type`   Nullable(String),
    `booking_id`         Nullable(Int32),
    `duration`           Nullable(Int32),
    `experiment_keys`    Array(Nullable(String)),
    `source_table`       Nullable(String)
)
ENGINE = MergeTree
ORDER BY event_timestamp
SETTINGS index_granularity = 8192
AS
SELECT 
    event_timestamp,
    kafka_offset,
    kafka_partition,
    session_id,
    tracking_code,
    log_type,
    method,
    random_id,
    channel,
    date_of_check_in,
    date_of_check_out,
    city_ids,
    city_id,
    -- Resolve missing city_id using window function over user session
    CASE
        WHEN isNull(coalesce(city_ids[1], nullIf(city_id, 0)))
        THEN last_value(coalesce(city_ids[1], nullIf(city_id, 0))) OVER (
            PARTITION BY toDate(event_timestamp), tracking_code 
            ORDER BY event_timestamp 
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        )
        ELSE coalesce(city_ids[1], nullIf(city_id, 0))
    END AS city_id_resolved,
    response_hotel_ids,
    response_room_ids,
    hotel_id,
    auth_user_id,
    host,
    stage,
    payment_fee,
    final_price,
    gateways,
    message,
    search_term,
    status_code,
    utm_source,
    utm_key,
    utm_service_type,
    booking_id,
    duration,
    experiment_keys,
    source_table
FROM xenlotravel.log_search_events;


-- Create materialized view for incremental updates
CREATE MATERIALIZED VIEW mv_log_search_events_city_resolved
TO xenlotravel.log_search_events_city_resolved
AS
SELECT 
    event_timestamp,
    kafka_offset,
    kafka_partition,
    session_id,
    tracking_code,
    log_type,
    method,
    random_id,
    channel,
    date_of_check_in,
    date_of_check_out,
    city_ids,
    city_id,
    CASE
        WHEN isNull(coalesce(city_ids[1], nullIf(city_id, 0)))
        THEN last_value(coalesce(city_ids[1], nullIf(city_id, 0))) OVER (
            PARTITION BY toDate(event_timestamp), tracking_code 
            ORDER BY event_timestamp 
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        )
        ELSE coalesce(city_ids[1], nullIf(city_id, 0))
    END AS city_id_resolved,
    response_hotel_ids,
    response_room_ids,
    hotel_id,
    auth_user_id,
    host,
    stage,
    payment_fee,
    final_price,
    gateways,
    message,
    search_term,
    status_code,
    utm_source,
    utm_key,
    utm_service_type,
    booking_id,
    duration,
    experiment_keys,
    source_table
FROM xenlotravel.log_search_events;


-- Verify data integrity
SELECT count(*) AS new FROM log_search_events_city_resolved
UNION ALL
SELECT count(*) AS main FROM log_search_events;


-- Check city_id resolution effectiveness
SELECT 
    countIf(event_timestamp, city_id_resolved IS NULL AND log_type = 'fulfilled') /
    countIf(event_timestamp, log_type = 'fulfilled') AS null_city_rate_at_fulfillment
FROM xenlotravel.log_search_events_city_resolved
WHERE event_timestamp >= today() - INTERVAL '20 minute';
