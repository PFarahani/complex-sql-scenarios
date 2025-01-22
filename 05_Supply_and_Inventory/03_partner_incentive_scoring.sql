/*
-- Pattern: Partner Incentive Program Scoring with Multiplicative KPIs
-- Technology: PostgreSQL (View)
-- Complexity: Expert - Series Generation, Multiplicative Scoring, Window Functions
--
-- Description:
--   This view calculates a composite score for each booking based on multiple 
--   performance factors for a partner incentive program:
--   1. Regular Activity Score (base score)
--   2. Early Bird Score - bookings made >10 days before check-in
--   3. Strategic Room Score - bookings for designated strategic rooms
--   4. Target Exceeded Score - when cumulative room nights exceed targets
--   5. Peak Time Score - bookings during holidays/peak periods
--   6. Overbook Penalty - deduction for overbooking situations
--
-- Business Context:
--   Partner incentive programs motivate hotels to provide better inventory and 
--   pricing. The multiplicative scoring (rather than additive) emphasizes 
--   excellence across all dimensions - a hotel must perform well in multiple 
--   areas to maximize their score.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions
--   - dim_cities: City reference data
--   - dim_booking_markers: Date-based filtering markers
--   - dim_guarantee_consumption: Room guarantee tracking
--   - dim_hotels_incentive: Hotel incentive configuration
--   - dim_peak_times: Peak period definitions by city
--   - dim_hotel_targets: Hotel-specific targets
*/

CREATE OR REPLACE VIEW vw_incentive_calculations_per_book AS (
    SELECT 
        first_date_of_week,
        book_id,
        hotel_id,
        room_id,
        sum(regular_activity_score) AS total_regular_activity_score,
        sum(early_bird_score) AS total_early_bird_score,
        sum(strategic_room_score) AS total_strategic_room_score,
        sum(target_exceeded_score) AS total_target_exceeded_score,
        sum(peak_time_score) AS total_peak_time_score,
        sum(overbook_score) AS overbook_penalty,
        
        -- Multiplicative total score calculation
        round(sum(
            (CASE WHEN regular_activity_score = 0 THEN 1 ELSE regular_activity_score END) *
            (CASE WHEN early_bird_score = 0 THEN 1 ELSE early_bird_score END) *
            (CASE WHEN strategic_room_score = 0 THEN 1 ELSE strategic_room_score END) *
            (CASE WHEN target_exceeded_score = 0 THEN 1 ELSE target_exceeded_score END) *
            (CASE WHEN peak_time_score = 0 THEN 1 ELSE peak_time_score END) *
            (CASE
                WHEN is_over = 1 AND overbook_score = 0 THEN 0
                WHEN is_over = 1 AND overbook_score <> 0 THEN overbook_score
                ELSE 1 
            END)
        )) AS total_score

    FROM (
        SELECT 
            booking_id AS book_id,
            cast(date_trunc('week', room_night_date) + INTERVAL '5' DAY AS DATE) AS first_date_of_week,
            sub.hotel_id,
            sub.room_id,
            
            -- Regular activity: default score, excludes overbooked rooms
            CASE WHEN is_over = 0 THEN 1 ELSE 0 END AS regular_activity_score,
            
            -- Early bird: bonus for advance bookings (>10 days)
            CASE
                WHEN is_over = 0 AND registered_date + INTERVAL '10 day' <= date_from THEN 2
                ELSE 0 
            END AS early_bird_score,
            
            -- Strategic room: bonus for selling designated strategic inventory
            CASE
                WHEN is_over = 0 AND is_strategic = 1 THEN 3
                ELSE 0 
            END AS strategic_room_score,
            
            -- Target exceeded: bonus when cumulative room nights surpass target
            CASE
                WHEN is_over = 0 AND cum_sum_rn > target THEN 4
                ELSE 0 
            END AS target_exceeded_score,
            
            -- Peak time: bonus for selling during holidays/peak periods
            CASE
                WHEN is_over = 0 AND is_holiday = 1 THEN 5
                ELSE 0 
            END AS peak_time_score,
            
            -- Overbook penalty: applied only once per overbooked booking
            CASE
                WHEN is_over = 1 AND row_number() OVER (PARTITION BY booking_id ORDER BY room_night_date) = 1 THEN -100
                ELSE 0 
            END AS overbook_score,
            is_over
            
        FROM (
            SELECT 
                *,
                sum(count_room) OVER (
                    PARTITION BY hotel_id, date_trunc('week', room_night_date + INTERVAL '2 day') 
                    ORDER BY room_night_date 
                    ROWS UNBOUNDED PRECEDING
                ) AS cum_sum_rn
            FROM (
                SELECT *
                FROM (
                    -- Expand each booking into individual room nights
                    SELECT 
                        generate_series(date_from, date_to - INTERVAL '1 day', '1 day')::DATE AS room_night_date,
                        registered_date::DATE AS registered_date,
                        booking_id,
                        is_over,
                        random_id,
                        city.city_id,
                        hotel_id,
                        room_id,
                        1 AS count_room,
                        date_from,
                        date_to
                    FROM xenlotravel.fact_bookings
                    INNER JOIN (
                        SELECT city_name, city_id
                        FROM xenlotravel.dim_cities
                    ) city ON fact_bookings.city_name = city.city_name
                    WHERE booking_id >= (
                        SELECT min(booking_id)
                        FROM xenlotravel.dim_booking_markers
                        WHERE product_type = 'hotel'
                          AND marker_type = 'booking_id'
                          AND cast(date_trunc('month', marker_date) AS DATE) = '2024-06-01'
                    )
                    AND fulfilled = 1
                    AND product_type = 'hotel'
                ) bookings
                -- Exclude guaranteed rooms from incentive calculations
                LEFT JOIN (
                    SELECT 
                        client_book_id AS random_id,
                        guarantee_date
                    FROM xenlotravel.dim_guarantee_consumption AS bgc
                    LEFT JOIN xenlotravel.dim_guarantees g ON bgc.guarantee_id = g.guarantee_id
                    WHERE canceled = FALSE
                ) guarantee ON bookings.random_id = guarantee.random_id 
                    AND bookings.room_night_date = guarantee.guarantee_date
                WHERE guarantee_date IS NULL
            ) bookings_without_guarantee
        ) sub
        
        -- Join strategic rooms configuration
        LEFT JOIN (
            SELECT 
                hotel_id, 
                unnest(strategic_room_ids) AS strategic_room_id, 
                1 AS is_strategic
            FROM xenlotravel.dim_hotels_incentive
            WHERE is_active = TRUE
        ) strat ON sub.room_id = strat.strategic_room_id
        
        -- Join peak times by city
        LEFT JOIN (
            SELECT 
                city_id,
                generate_series(from_date, to_date - INTERVAL '1 day', '1 day')::DATE AS peak_date,
                1 AS is_holiday
            FROM xenlotravel.dim_peak_times peak
            JOIN xenlotravel.dim_city_peak_times city_peak ON peak.peak_time_id = city_peak.peak_time_id
            WHERE peak.deleted_at IS NULL
              AND city_peak.deleted_at IS NULL
        ) peak ON sub.room_night_date = peak.peak_date AND sub.city_id = peak.city_id
        
        -- Join hotel targets
        LEFT JOIN (
            SELECT 
                target_id,
                hotel_id,
                generate_series(from_date, to_date - INTERVAL '1 day', '1 day')::DATE AS target_date,
                from_date AS target_start_date,
                to_date AS target_end_date,
                target
            FROM xenlotravel.dim_hotel_targets
        ) target ON sub.hotel_id = target.hotel_id AND sub.room_night_date = target.target_date
    ) AS incentive_data

    GROUP BY first_date_of_week, hotel_id, room_id, book_id
);
