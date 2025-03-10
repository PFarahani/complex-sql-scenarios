/*
-- Pattern: Data Lake Funnel Analysis with Multi-Stage Reconstruction
-- Technology: HDFS/Trino (Hive)
-- Complexity: Expert - Cross-System Joins, Partitioned Data, Multi-Stage Funnel
--
-- Description:
--   This query joins multiple funnel stage tables to reconstruct complete user 
--   journeys for hotel bookings in the data lake. The data is partitioned by 
--   year_month for efficient querying, and the view supports cross-functional 
--   analysis combining search behavior, booking intent, hotel visits, payment 
--   events, and fulfillment outcomes.
--
-- Business Context:
--   Long-term user journey analytics requires joining multiple event tables that 
--   capture different stages of the booking funnel. This pattern is designed for 
--   data lake environments where tables are partitioned for performance.
--
-- Schema Dependencies:
--   - log_city_funnel: City search events (HDFS partitioned)
--   - log_draft_funnel: Draft booking events (HDFS partitioned)
--   - log_hotel_funnel: Hotel selection events (HDFS partitioned)
--   - log_payment_funnel: Payment events (HDFS partitioned)
--   - log_visit_funnel: Hotel visit events (HDFS partitioned)
*/

-- Complete User Journey Reconstruction
SELECT *
FROM (
    SELECT 
        a.timestamp,
        cast(a.timestamp AS DATE) AS date, 
        a.user_tracking_key, 
        a.channel,
        a.city,
        a.experiment_id, 
        a.year_month,
        b.status AS booking_status,
        b.random_book_id,
        c.hotel,
        c.city_id,
        d.booking_random_id,
        d.payment_status,
        e.hotel_id AS visited_hotel_id,
        e.experiment_id AS visit_experiment_id
    FROM (
        -- City funnel: Initial search/discovery stage
        SELECT 
            "timestamp" AS timestamp, 
            cast("timestamp" AS DATE) AS date, 
            user_tracking_key, 
            channel, 
            city, 
            experiment_id, 
            year_month
        FROM hive.xenlotravel.log_city_funnel
        WHERE year_month = '2024-02' 
          AND user_tracking_key IS NOT NULL
    ) a
    LEFT JOIN (
        -- Draft booking funnel: Intent to book stage
        SELECT 
            "timestamp" AS timestamp, 
            cast("timestamp" AS DATE) AS date, 
            user_tracking_key, 
            channel, 
            status, 
            random_book_id, 
            year_month
        FROM hive.xenlotravel.log_draft_funnel
        WHERE year_month = '2024-02' 
          AND user_tracking_key IS NOT NULL
    ) b ON b.year_month = a.year_month 
       AND b.date = a.date 
       AND b.user_tracking_key = a.user_tracking_key 
       AND b.channel = a.channel
    LEFT JOIN (
        -- Hotel funnel: Hotel selection stage
        SELECT 
            "timestamp" AS timestamp, 
            cast("timestamp" AS DATE) AS date, 
            user_tracking_key, 
            channel, 
            hotel, 
            city_id, 
            year_month
        FROM hive.xenlotravel.log_hotel_funnel
        WHERE year_month = '2024-02' 
          AND user_tracking_key IS NOT NULL
    ) c ON c.year_month = a.year_month 
       AND c.date = a.date 
       AND c.user_tracking_key = a.user_tracking_key 
       AND c.channel = a.channel
    LEFT JOIN (
        -- Payment funnel: Transaction stage
        SELECT 
            "timestamp" AS timestamp, 
            cast("timestamp" AS DATE) AS date, 
            user_tracking_key, 
            channel, 
            booking_random_id, 
            payment_status, 
            year_month
        FROM hive.xenlotravel.log_payment_funnel
        WHERE year_month = '2024-02' 
          AND user_tracking_key IS NOT NULL
    ) d ON d.year_month = a.year_month 
       AND d.date = a.date 
       AND d.user_tracking_key = a.user_tracking_key 
       AND d.channel = a.channel
    LEFT JOIN (
        -- Hotel visit funnel: Engagement stage
        SELECT 
            "timestamp" AS timestamp, 
            cast("timestamp" AS DATE) AS date, 
            user_tracking_key, 
            channel, 
            hotel_id, 
            experiment_id, 
            year_month
        FROM hive.xenlotravel.log_visit_funnel
        WHERE year_month = '2024-02' 
          AND user_tracking_key IS NOT NULL
    ) e ON e.year_month = a.year_month 
       AND e.date = a.date 
       AND e.user_tracking_key = a.user_tracking_key 
       AND e.channel = a.channel
) user_journey
WHERE user_tracking_key = 'SAMPLE_TRACKING_KEY'; -- Sample filter


-- Aggregated Funnel View for Dashboard
CREATE VIEW hive.xenlotravel.vw_hotel_funnel_daily_channel SECURITY DEFINER AS
SELECT
    date,
    (CASE WHEN channel = 'GLOBETROTTER_APP' THEN 'native_app' ELSE channel END) AS channel,
    action_sum,
    funnel_stage
FROM (
    -- Total Search Stage
    SELECT
        date,
        channel,
        total_search AS action_sum,
        'total_search' AS funnel_stage
    FROM (
        SELECT
            hotel_search.date,
            hotel_search.channel,
            (hotel_search + city_search) AS total_search,
            hotel_search,
            city_search
        FROM (
            SELECT 
                cast(timestamp AS DATE) AS date,
                channel,
                count(user_tracking_key) AS hotel_search
            FROM hive.xenlotravel.log_hotel_funnel
            WHERE cast(timestamp AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
              AND year_month >= date_format((current_date - INTERVAL '1' MONTH), '%Y-%m')
              AND city_id IS NULL
            GROUP BY cast(timestamp AS DATE), channel
        ) hotel_search
        FULL JOIN (
            SELECT 
                cast(timestamp AS DATE) AS date,
                channel,
                count(user_tracking_key) AS city_search
            FROM hive.xenlotravel.log_city_funnel
            WHERE cast(timestamp AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
              AND year_month >= date_format((current_date - INTERVAL '1' MONTH), '%Y-%m')
              AND city <> 'None'
            GROUP BY cast(timestamp AS DATE), channel
        ) city_search ON hotel_search.date = city_search.date AND hotel_search.channel = city_search.channel
    ) search
    
    UNION ALL
    
    -- Hotel Visit Stage
    SELECT
        cast(timestamp AS DATE) AS date,
        channel,
        count(user_tracking_key) AS action_sum,
        'hotel_visit' AS funnel_stage
    FROM hive.xenlotravel.log_visit_funnel
    WHERE cast(timestamp AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
      AND year_month >= date_format((current_date - INTERVAL '1' MONTH), '%Y-%m')
    GROUP BY cast(timestamp AS DATE), channel
    
    UNION ALL
    
    -- Request Confirmed Stage
    SELECT
        cast(timestamp AS DATE) AS date,
        channel,
        count(DISTINCT random_book_id) AS action_sum,
        'request_confirmed' AS funnel_stage
    FROM hive.xenlotravel.log_draft_funnel
    WHERE cast(timestamp AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
      AND year_month >= date_format((current_date - INTERVAL '1' MONTH), '%Y-%m')
    GROUP BY cast(timestamp AS DATE), channel
    
    UNION ALL
    
    -- Payment Success Stage
    SELECT
        cast(registered_date AS DATE) AS date,
        (CASE WHEN channel = 'native_app' THEN 'GLOBETROTTER_APP' ELSE channel END) AS channel,
        (count(CASE WHEN payment_on = 1 THEN 1 ELSE NULL END) - 
         (count(CASE WHEN payment_failed = 1 THEN 1 ELSE NULL END) + 
          count(CASE WHEN payment_refunded = 1 THEN 1 ELSE NULL END))) AS action_sum,
        'payment_succeed' AS funnel_stage
    FROM postgresql.xenlotravel.fact_bookings
    WHERE cast(registered_date AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
      AND product_type = 'international_hotel'
    GROUP BY cast(registered_date AS DATE), channel
    
    UNION ALL
    
    -- Fulfilled Stage
    SELECT
        cast(registered_date AS DATE) AS date,
        (CASE WHEN channel = 'native_app' THEN 'GLOBETROTTER_APP' ELSE channel END) AS channel,
        count(booking_random_id) AS action_sum,
        'fulfilled' AS funnel_stage
    FROM postgresql.xenlotravel.fact_bookings
    WHERE fulfilled = 1
      AND cast(registered_date AS DATE) BETWEEN (current_date - INTERVAL '1' MONTH) AND current_date
      AND product_type = 'international_hotel'
    GROUP BY cast(registered_date AS DATE), channel
) final
ORDER BY date ASC, channel ASC, funnel_stage ASC;
