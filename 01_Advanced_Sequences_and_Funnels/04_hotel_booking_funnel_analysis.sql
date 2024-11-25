/*
-- Pattern: International Hotel User Journey Funnel Analysis
-- Technology: ClickHouse
-- Complexity: Advanced - CASE Mapping, Window Functions, Funnel Stage Tracking
--
-- Description:
--   This pattern transforms raw user tracking events into a structured funnel with stages 
--   from initial city/hotel page visits through booking confirmation and fulfillment. The 
--   analysis supports A/B testing by tracking experiment cohorts and enables real-time 
--   monitoring of conversion metrics across different channels.
--
-- Business Context:
--   Understanding the complete user funnel for hotel bookings helps identify conversion 
--   bottlenecks and optimize the booking flow. The funnel stages (search → hotel visit → 
--   draft → confirmed → payment → fulfilled) each have different optimization opportunities.
--
-- Schema Dependencies:
--   - log_search_events: User tracking events with funnel stage markers
*/

-- Funnel Stage Analysis: Hotel Booking Flow
SELECT 
    count(*) AS stage_count, 
    funnel_stage
FROM (
    SELECT 
        event_timestamp,
        extract(HOUR FROM event_timestamp)       AS hour,
        formatDateTime(event_timestamp, '%Y-%m') AS year_month,
        tracking_code                            AS user_tracking_key,
        channel,
        'xenlotravel_supplier'                  AS provider,
        city_id,
        hotel_id,
        CASE
            WHEN log_type = 'city_page_visit' THEN 'total_search'
            WHEN log_type = 'hotel_page_visit' THEN 'hotel_visit'
            WHEN log_type = 'booking_confirmed' THEN 'request_confirmed'
            WHEN log_type = 'payment_confirmed' THEN 'payment_on'
            WHEN log_type = 'fulfilled' THEN 'fulfilled'
        END                                      AS funnel_stage,
        CASE
            WHEN log_type = 'city_page_visit' THEN 1
            WHEN log_type = 'hotel_page_visit' THEN 2
            WHEN log_type = 'booking_confirmed' THEN 3
            WHEN log_type = 'payment_confirmed' THEN 4
            WHEN log_type = 'fulfilled' THEN 5
        END                                      AS funnel_stage_order,
        date_of_check_in                         AS date_from,
        date_of_check_out                        AS date_to,
        final_price,
        experiment_keys[1]                       AS experiment_id,
        'clickhouse'                             AS source
    FROM xenlotravel.log_search_events
    WHERE event_timestamp::DATE = today()
      AND funnel_stage IS NOT NULL
) a
GROUP BY funnel_stage;


-- Detailed User Journey with Experiment Tracking
SELECT 
    event_timestamp,
    extract(HOUR FROM event_timestamp)       AS hour,
    formatDateTime(event_timestamp, '%Y-%m') AS year_month,
    tracking_code                            AS user_tracking_key,
    session_id,
    CASE 
        WHEN channel ILIKE 'partner%' THEN 'partner_channel' 
        ELSE channel 
    END                                      AS channel,
    'primary_supplier'                       AS provider,
    city_id,
    hotel_id,
    log_type,
    CASE
        WHEN log_type = 'city_page_visit' THEN 'total_search'
        WHEN log_type = 'hotel_page_visit' THEN 'hotel_visit'
        WHEN log_type = 'booking_draft' AND stage = 'init' THEN 'draft'
        WHEN log_type = 'booking_draft' AND stage = 'draft' THEN 'request_confirmed'
        WHEN log_type = 'payment_draft' THEN 'payment_on'
        WHEN log_type = 'booking_confirmed' THEN 'fulfilled'
    END                                      AS funnel_stage,
    CASE
        WHEN log_type = 'city_page_visit' THEN 1
        WHEN log_type = 'hotel_page_visit' THEN 2
        WHEN log_type = 'booking_draft' AND stage = 'init' THEN 3
        WHEN log_type = 'booking_draft' AND stage = 'draft' THEN 4
        WHEN log_type = 'payment_draft' THEN 5
        WHEN log_type = 'booking_confirmed' THEN 6
    END                                      AS funnel_stage_order,
    date_of_check_in                         AS date_from,
    date_of_check_out                        AS date_to,
    booking_id                               AS book_id,
    final_price,
    experiment_keys[1]                       AS experiment_id,
    'clickhouse'                             AS source
FROM xenlotravel.log_search_events
WHERE toDate(event_timestamp) >= today() - INTERVAL '3 MONTH'
  AND funnel_stage IS NOT NULL;


-- Distinct Confirmed Users Attribution Analysis
-- Tracks users who completed bookings and their initial entry point
SELECT 
    date, 
    count(DISTINCT valid_tracking_code) AS count_distinct_users, 
    first_log
FROM (
    SELECT *
    FROM (
        SELECT 
            date,
            log_type,
            valid_tracking_code,
            last_value(log_type) OVER (
                PARTITION BY valid_tracking_code 
                ORDER BY event_timestamp DESC 
                ROWS BETWEEN 1000 PRECEDING AND 1000 FOLLOWING
            ) AS first_log
        FROM (
            SELECT 
                toDate(event_timestamp) AS date,
                event_timestamp,
                log_type,
                coalesce(
                    nullIf(tracking_code, ''), 
                    last_value(tracking_code) OVER (
                        PARTITION BY session_id 
                        ORDER BY event_timestamp DESC 
                        ROWS BETWEEN 1000 PRECEDING AND 1000 FOLLOWING
                    )
                ) AS valid_tracking_code
            FROM xenlotravel.log_search_events
            WHERE log_type IN ('hotel_page_visit', 'city_page_visit', 'booking_confirmed', 'booking_draft')
        ) sub
    ) s
    WHERE log_type = 'booking_confirmed'
      AND first_log IN ('hotel_page_visit', 'city_page_visit')
) ss
GROUP BY date, first_log;
