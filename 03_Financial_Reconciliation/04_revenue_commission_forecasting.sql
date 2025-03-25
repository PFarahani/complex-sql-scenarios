/*
-- Pattern: Revenue Commission Forecasting with Holiday Seasonality
-- Technology: PostgreSQL
-- Complexity: Intermediate - Holiday Integration, Commission Modeling
--
-- Description:
--   This analysis tracks daily revenue and commission metrics accounting for 
--   seasonality and holiday effects. The data feeds into financial forecasting 
--   models and helps understand the cost/benefit trade-off of payment partnerships.
--
-- Business Context:
--   Revenue forecasting in the travel industry must account for significant 
--   seasonality driven by holidays, school breaks, and cultural events. This 
--   pattern separates organic revenue from partner-driven revenue to understand 
--   true acquisition costs.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions with payment and financial info
--   - dim_holidays: Holiday calendar for seasonality analysis
*/

SELECT 
    registered_date::DATE AS date,
    coalesce(sum(room_nights) FILTER (WHERE gateway = 'organic'), 0) AS organic_actual_rn,
    coalesce(sum(final_price - buy_price - partner_commission) FILTER (WHERE gateway = 'organic'), 0) AS organic_net_commission,
    coalesce(sum(room_nights) FILTER (WHERE gateway = 'partner_pay'), 0) AS partner_pay_actual_rn,
    coalesce(sum(final_price - buy_price - partner_commission) FILTER (WHERE gateway = 'partner_pay'), 0) AS partner_pay_net_commission,
    coalesce(is_holiday, 0) AS is_holiday,
    holiday_description
FROM (
    SELECT 
        booking_id,
        registered_date,
        date_trunc('month', registered_date) AS year_month,
        room_nights,
        CASE WHEN payment_gateway = 'partner_pay' THEN 'partner_pay' ELSE 'organic' END AS gateway,
        -- Use payment fee for partner transactions, booking price otherwise
        CASE
            WHEN payment_gateway = 'partner_pay' THEN payment_fee::FLOAT / 10
            ELSE booking_price 
        END AS final_price,
        buy_price,
        -- Partner commission rate: 5% of transaction
        CASE
            WHEN payment_gateway = 'partner_pay' THEN (0.05 * (payment_fee::FLOAT / 10))
            ELSE 0 
        END AS partner_commission
    FROM xenlotravel.fact_bookings
    WHERE registered_date::DATE >= '2023-01-01'
      AND fulfilled = 1
      AND product_type = 'hotel'
) e
LEFT JOIN (
    SELECT 
        holiday_date::DATE AS date, 
        1 AS is_holiday, 
        holiday_name AS holiday_description 
    FROM xenlotravel.dim_holidays
) h ON h.date = e.registered_date::DATE
GROUP BY registered_date::DATE, is_holiday, holiday_description
ORDER BY registered_date::DATE;
