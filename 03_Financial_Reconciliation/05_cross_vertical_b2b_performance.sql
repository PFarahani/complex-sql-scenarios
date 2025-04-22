/*
-- Pattern: Cross-Vertical B2B Performance Analysis with FULL OUTER JOIN
-- Technology: PostgreSQL
-- Complexity: Advanced - CTEs, FULL OUTER JOIN, Multi-Vertical Aggregation
--
-- Description:
--   This query aggregates B2B sales performance across all product verticals 
--   (hotels, domestic flights, international flights) to understand account-level 
--   contribution and identify high-value partnerships. The FULL OUTER JOIN pattern 
--   captures accounts active in any vertical.
--
-- Business Context:
--   B2B accounts often book across multiple verticals. Understanding cross-sell 
--   performance helps with account management, partnership negotiations, and 
--   identifying growth opportunities.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions by vertical
--   - dim_accounts: Account reference data
*/

WITH hotel_counts AS (
    -- Hotel B2B Sales by Account
    SELECT 
        account_id,
        count(account_id) AS hotel_count_of_sells,
        registered_date::DATE AS date
    FROM xenlotravel.fact_bookings
    WHERE fulfilled = 1
      AND account_id IS NOT NULL
      AND channel ILIKE '%b2b%'
      AND reservation_type <> 'b2c'
      AND product_type = 'hotel'
    GROUP BY account_id, registered_date::DATE
),

dom_flight_counts AS (
    -- Domestic Flight B2B Sales by Account
    SELECT 
        account_id,
        count(account_id) AS dom_flight_count_of_sells,
        created_date::DATE AS date
    FROM xenlotravel.fact_bookings
    WHERE product_type = 'domestic_flight'
      AND channel ILIKE '%b2b%'
    GROUP BY account_id, created_date::DATE
),

int_flight_counts AS (
    -- International Flight B2B Sales by Account
    SELECT 
        accounts.account_id::INT,
        count(accounts.account_id) AS int_flight_count_of_sells,
        bookings.booking_date::DATE AS date
    FROM xenlotravel.fact_bookings AS bookings
    LEFT JOIN xenlotravel.dim_accounts AS accounts
        ON trim(accounts.account_name)::TEXT = bookings.company_name::TEXT
    WHERE payment_status = 'CONFIRM_SUCCEED'
      AND issue_status = 'SUCCESSFUL'
      AND is_telesales = FALSE
      AND bookings.channel = 'b2b'
      AND bookings.company_name IS NOT NULL
      AND bookings.product_type = 'international_flight'
    GROUP BY accounts.account_id, bookings.booking_date::DATE
)

-- Full outer join to capture all account activity across verticals
SELECT 
    coalesce(
        hotel_counts.account_id, 
        dom_flight_counts.account_id,
        int_flight_counts.account_id
    )::SMALLINT AS account_id,
    coalesce(
        hotel_counts.date, 
        dom_flight_counts.date, 
        int_flight_counts.date
    )::DATE AS date,
    coalesce(hotel_counts.hotel_count_of_sells, 0)::SMALLINT AS hotel_count_of_sells,
    coalesce(dom_flight_counts.dom_flight_count_of_sells, 0)::SMALLINT AS dom_flight_count_of_sells,
    coalesce(int_flight_counts.int_flight_count_of_sells, 0)::SMALLINT AS int_flight_count_of_sells
FROM hotel_counts
FULL OUTER JOIN dom_flight_counts
    ON hotel_counts.account_id = dom_flight_counts.account_id
   AND hotel_counts.date = dom_flight_counts.date
FULL OUTER JOIN int_flight_counts
    ON dom_flight_counts.account_id = int_flight_counts.account_id
   AND dom_flight_counts.date = int_flight_counts.date;
