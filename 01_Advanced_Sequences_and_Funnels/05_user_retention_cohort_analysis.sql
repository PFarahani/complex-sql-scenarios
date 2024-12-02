/*
-- Pattern: User Retention Analysis Using Cohort and FILTER Aggregations
-- Technology: PostgreSQL
-- Complexity: Intermediate - FILTER Clause, Subqueries, Cohort Analysis
--
-- Description:
--   This pattern analyzes user behavior with specific payment options, focusing on 
--   retention and repeat purchase patterns. The analysis identifies:
--   - Total users who have used a feature at least once
--   - Users who made only one purchase vs repeat purchasers  
--   - First-time users by month (new user acquisition)
--   - Returning vs completely new users
--
-- Business Context:
--   Understanding repeat purchase patterns and retention helps OTAs evaluate the 
--   effectiveness of specific features or payment partnerships. High repeat rates 
--   indicate strong product-market fit, while low retention may signal UX issues 
--   or unmet expectations.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions with payment gateway and user info
--   - dim_booking_markers: Reference table for date-based filtering
*/

-- User Retention Analysis: One-time vs Repeat Purchasers
SELECT 
    count(phone_number) AS total_users,
    count(phone_number) FILTER (WHERE count_fulfilled = 1)::DOUBLE PRECISION / count(phone_number) AS fulfilled_once,
    count(phone_number) FILTER (WHERE count_fulfilled > 1)::DOUBLE PRECISION / count(phone_number) AS fulfilled_more_than_once
FROM (
    SELECT 
        guest_phone_number AS phone_number, 
        count(fulfilled) AS count_fulfilled
    FROM xenlotravel.fact_bookings
    WHERE payment_gateway = 'partner_pay'
      AND fulfilled = 1
      AND booking_id >= (
        SELECT min(booking_id)
        FROM xenlotravel.dim_booking_markers
        WHERE product_type = 'hotel'
          AND marker_type = 'booking_id'
          AND marker_date >= '2024-02-29'
      )
    GROUP BY guest_phone_number
) mcf;


-- New vs Returning User Analysis (Year-over-Year)
SELECT 
    count(DISTINCT guest_phone_number) AS total_users_last_year,
    count(DISTINCT guest_phone_number) FILTER (
        WHERE guest_phone_number NOT IN (
            SELECT DISTINCT guest_phone_number AS phone_number
            FROM xenlotravel.fact_bookings
            WHERE payment_gateway = 'partner_pay'
              AND fulfilled = 1
              AND booking_id >= (
                SELECT min(booking_id)
                FROM xenlotravel.dim_booking_markers
                WHERE product_type = 'hotel'
                  AND marker_type = 'booking_id'
                  AND marker_date >= '2024-02-29'
              )
        )
    ) AS first_user_ever
FROM xenlotravel.fact_bookings
WHERE booking_id BETWEEN (
    SELECT min(booking_id)
    FROM xenlotravel.dim_booking_markers
    WHERE product_type = 'hotel'
      AND marker_type = 'booking_id'
      AND marker_date >= '2023-03-10'
) AND (
    SELECT min(booking_id)
    FROM xenlotravel.dim_booking_markers
    WHERE product_type = 'hotel'
      AND marker_type = 'booking_id'
      AND marker_date >= '2024-02-28'
);


-- Monthly New User Acquisition
SELECT 
    count(*) FILTER (WHERE prev_activity IS NULL) AS first_users_per_month, 
    registered_date AS date
FROM (
    SELECT 
        phone_number,
        registered_date,
        lag(registered_date) OVER (PARTITION BY phone_number ORDER BY registered_date) AS prev_activity
    FROM (
        SELECT 
            guest_phone_number AS phone_number, 
            date_trunc('month', registered_date::DATE) AS registered_date
        FROM xenlotravel.fact_bookings
        WHERE payment_gateway = 'partner_pay'
          AND fulfilled = 1
          AND booking_id >= (
            SELECT min(booking_id)
            FROM xenlotravel.dim_booking_markers
            WHERE product_type = 'hotel'
              AND marker_type = 'booking_id'
              AND marker_date >= '2024-02-29'
          )
    ) mrd
) mrdpa
GROUP BY registered_date;
