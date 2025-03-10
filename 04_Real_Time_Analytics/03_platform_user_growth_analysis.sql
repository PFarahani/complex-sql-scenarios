/*
-- Pattern: Cross-Vertical Platform User Growth Analysis
-- Technology: PostgreSQL
-- Complexity: Expert - Multi-Vertical UNION, YoY Comparison, Fiscal Calendar Alignment
--
-- Description:
--   This analysis provides a comprehensive view of platform growth measured by unique 
--   active users across all product verticals (flights, hotels, ground transport). 
--   The analysis is aligned with fiscal calendar years and provides:
--   - Year-over-year unique user counts
--   - Breakdown by vertical and B2B vs B2C channels
--   - Both fulfilled (successful) transactions and all registered users
--
-- Business Context:
--   Executive leadership and investors need to understand overall platform growth 
--   across all business lines. This metric is essential for strategic planning, 
--   resource allocation, and growth trajectory analysis.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions across all verticals
*/

-- Unique Users by Fiscal Year (Successful Transactions Only)
SELECT count(DISTINCT total_users) AS total
FROM (
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE < '2020-03-20'
      AND booking_status = 'issue-succeeded'
      AND product_type = 'domestic_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE booking_date::DATE < '2020-03-20'
      AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL'
      AND product_type = 'international_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE < '2020-03-20'
      AND payment_status = 'payment-succeed' AND ticket_status = 'SUCCESS'
      AND product_type = 'bus'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE < '2020-03-20'
      AND issue_status = 'SUCCESSFUL'
      AND product_type = 'train'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE < '2020-03-20'
      AND fulfilled = 1
      AND product_type = 'hotel'
    UNION ALL
    SELECT DISTINCT replace(phone_number, '+1', '0') AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE < '2020-03-20'
      AND fulfilled = 1
      AND product_type = 'international_hotel'
) prior_to_y_2020

UNION ALL

SELECT count(DISTINCT total_users) AS total
FROM (
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND booking_status = 'issue-succeeded'
      AND product_type = 'domestic_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE booking_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL'
      AND product_type = 'international_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND payment_status = 'payment-succeed' AND ticket_status = 'SUCCESS'
      AND product_type = 'bus'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND issue_status = 'SUCCESSFUL'
      AND product_type = 'train'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND fulfilled = 1
      AND product_type = 'hotel'
    UNION ALL
    SELECT DISTINCT replace(phone_number, '+1', '0') AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2020-03-20' AND '2021-03-20'
      AND fulfilled = 1
      AND product_type = 'international_hotel'
) y_2020

UNION ALL

SELECT count(DISTINCT total_users) AS total
FROM (
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND booking_status = 'issue-succeeded'
      AND product_type = 'domestic_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE booking_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL'
      AND product_type = 'international_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND payment_status = 'payment-succeed' AND ticket_status = 'SUCCESS'
      AND product_type = 'bus'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND issue_status = 'SUCCESSFUL'
      AND product_type = 'train'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND fulfilled = 1
      AND product_type = 'hotel'
    UNION ALL
    SELECT DISTINCT replace(phone_number, '+1', '0') AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20'
      AND fulfilled = 1
      AND product_type = 'international_hotel'
) y_2021

UNION ALL

SELECT count(DISTINCT total_users) AS total
FROM (
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND booking_status = 'issue-succeeded'
      AND product_type = 'domestic_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE booking_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL'
      AND product_type = 'international_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND payment_status = 'payment-succeed' AND ticket_status = 'SUCCESS'
      AND product_type = 'bus'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND issue_status = 'SUCCESSFUL'
      AND product_type = 'train'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND fulfilled = 1
      AND product_type = 'hotel'
    UNION ALL
    SELECT DISTINCT replace(phone_number, '+1', '0') AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20'
      AND fulfilled = 1
      AND product_type = 'international_hotel'
) y_2022

UNION ALL

SELECT count(DISTINCT total_users) AS total
FROM (
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND booking_status = 'issue-succeeded'
      AND product_type = 'domestic_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE booking_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL'
      AND product_type = 'international_flight'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND payment_status = 'payment-succeed' AND ticket_status = 'SUCCESS'
      AND product_type = 'bus'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE created_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND issue_status = 'SUCCESSFUL'
      AND product_type = 'train'
    UNION ALL
    SELECT DISTINCT phone_number AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND fulfilled = 1
      AND product_type = 'hotel'
    UNION ALL
    SELECT DISTINCT replace(phone_number, '+1', '0') AS total_users
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE BETWEEN '2023-03-21' AND '2024-03-19'
      AND fulfilled = 1
      AND product_type = 'international_hotel'
) y_2023;


-- Detailed Vertical-Level User Analysis with B2B/B2C Split
SELECT
    'domestic_flight' AS vertical,
    count(DISTINCT phone_number) AS total_users,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel <> 'b2b') AS total_b2c_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel <> 'b2b') AS total_b2c_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2023-03-21' AND current_date AND channel <> 'b2b') AS total_b2c_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel = 'b2b') AS total_b2b_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel = 'b2b') AS total_b2b_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2023-03-21' AND current_date AND channel = 'b2b') AS total_b2b_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND booking_status = 'issue-succeeded' AND channel <> 'b2b') AS total_b2c_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND booking_status = 'issue-succeeded' AND channel <> 'b2b') AS total_b2c_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2023-03-21' AND current_date AND booking_status = 'issue-succeeded' AND channel <> 'b2b') AS total_b2c_users_2023_successful,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND booking_status = 'issue-succeeded' AND channel = 'b2b') AS total_b2b_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND booking_status = 'issue-succeeded' AND channel = 'b2b') AS total_b2b_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE created_date::DATE BETWEEN '2023-03-21' AND current_date AND booking_status = 'issue-succeeded' AND channel = 'b2b') AS total_b2b_users_2023_successful
FROM xenlotravel.fact_bookings
WHERE product_type = 'domestic_flight'

UNION ALL

SELECT
    'international_flight' AS vertical,
    count(DISTINCT phone_number) AS total_users,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel <> 'b2b') AS total_b2c_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel <> 'b2b') AS total_b2c_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2023-03-21' AND current_date AND channel <> 'b2b') AS total_b2c_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel = 'b2b') AS total_b2b_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel = 'b2b') AS total_b2b_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2023-03-21' AND current_date AND channel = 'b2b') AS total_b2b_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel <> 'b2b') AS total_b2c_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel <> 'b2b') AS total_b2c_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2023-03-21' AND current_date AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel <> 'b2b') AS total_b2c_users_2023_successful,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel = 'b2b') AS total_b2b_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel = 'b2b') AS total_b2b_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE booking_date::DATE BETWEEN '2023-03-21' AND current_date AND payment_status = 'CONFIRM_SUCCEED' AND issue_status = 'SUCCESSFUL' AND channel = 'b2b') AS total_b2b_users_2023_successful
FROM xenlotravel.fact_bookings
WHERE product_type = 'international_flight'

UNION ALL

SELECT
    'hotel' AS vertical,
    count(DISTINCT phone_number) AS total_users,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2023-03-21' AND current_date AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND channel ILIKE '%b2b%') AS total_b2b_users_2021,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND channel ILIKE '%b2b%') AS total_b2b_users_2022,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2023-03-21' AND current_date AND channel ILIKE '%b2b%') AS total_b2b_users_2023,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND fulfilled = 1 AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND fulfilled = 1 AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2023-03-21' AND current_date AND fulfilled = 1 AND channel NOT ILIKE '%b2b%') AS total_b2c_users_2023_successful,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2021-03-21' AND '2022-03-20' AND fulfilled = 1 AND channel ILIKE '%b2b%') AS total_b2b_users_2021_successful,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2022-03-21' AND '2023-03-20' AND fulfilled = 1 AND channel ILIKE '%b2b%') AS total_b2b_users_2022_successful,
    count(DISTINCT phone_number) FILTER (WHERE registered_date::DATE BETWEEN '2023-03-21' AND current_date AND fulfilled = 1 AND channel ILIKE '%b2b%') AS total_b2b_users_2023_successful
FROM xenlotravel.fact_bookings
WHERE product_type = 'hotel';
