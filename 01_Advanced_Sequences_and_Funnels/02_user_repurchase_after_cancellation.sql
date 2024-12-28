/*
-- Pattern: Customer Repurchase Behavior Analysis Using Window Functions
-- Technology: PostgreSQL
-- Complexity: Intermediate - LAG Window Function, Self-Referential Analysis
--
-- Description:
--   This pattern identifies customers who cancelled their flight bookings and subsequently 
--   repurchased tickets for the same route within a short time interval. Understanding this 
--   repurchase pattern helps identify potential issues with the booking flow that may lead 
--   to unnecessary cancellations.
--
-- Business Context:
--   In online travel, cancellation followed by immediate rebooking on the same route often 
--   indicates price sensitivity, UX friction, or payment issues rather than genuine travel 
--   changes. This analysis helps OTAs develop targeted retention campaigns and optimize 
--   the cancellation/rebooking flow.
--
-- Schema Dependencies:
--   - fact_bookings: Flight ticket transactions with cancellation status
*/

SELECT
    *,
    date_part('day', cancelled.created_date - cancelled.previous_cancellation_requested_at)::INTEGER AS time_until_next_purchase
FROM (
    SELECT
        user_id,
        phone_number,
        route_code,
        created_date,
        ticket_id,
        booking_reference,
        lag(cancellation_requested_at, 1) OVER (
            PARTITION BY user_id, route_code
            ORDER BY created_date DESC
        ) AS previous_cancellation_requested_at
    FROM xenlotravel.fact_bookings
    WHERE created_date >= '2022-08-01'
      AND cancellation_status = 'cancelled'
      AND product_type = 'flight'
) cancelled
WHERE cancelled.created_date IS NOT NULL
  AND cancelled.previous_cancellation_requested_at IS NOT NULL
ORDER BY cancelled.created_date DESC;
