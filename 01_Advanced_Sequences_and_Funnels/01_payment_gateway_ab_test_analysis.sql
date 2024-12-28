/*
-- Pattern: A/B Test Conversion Analysis with Multi-Variant Payment Experiments
-- Technology: ClickHouse
-- Complexity: Advanced - Nested CTEs, Window Functions, Cross Joins, Cohort Analysis
--
-- Description:
--   This pattern demonstrates how to evaluate the impact of different payment gateway 
--   markup pricing strategies on user conversion rates in an OTA context. The analysis 
--   tracks user journeys from payment gateway selection through fulfillment, measuring 
--   conversion rates, uplift, and potential cannibalization effects across different 
--   experiment cohorts.
--
-- Business Context:
--   Online travel agencies often partner with third-party payment providers (buy-now-pay-later,
--   installment options) that charge service fees. This pattern helps determine the optimal 
--   fee structure that maximizes both conversion and revenue while minimizing cannibalization 
--   of organic payment methods.
--
-- Schema Dependencies:
--   - log_search_events: User tracking events with experiment keys
--   - fact_bookings: Aggregated booking data with payment gateway info
*/

WITH main_table AS (
    WITH markup_low AS (
        SELECT 'low_markup'                                                    AS markup_exp,
               date,
               payment_on,
               fulfilled_other_gateways,
               fulfilled_partner_gateway,
               (fulfilled_other_gateways + fulfilled_partner_gateway) / payment_on AS conversion_rate
        FROM (
            SELECT date,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_low') AND
                            log_type = 'payment_gateway'
                       THEN session_id END) AS payment_on,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_low') AND
                            fulfilled = TRUE AND fulfilled_gateway <> 'partner_pay'
                       THEN session_id END) AS fulfilled_other_gateways,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_low') AND
                            fulfilled = TRUE AND fulfilled_gateway = 'partner_pay'
                       THEN session_id END) AS fulfilled_partner_gateway
            FROM (
                SELECT toDate(event_timestamp)                                              AS date,
                       toHour(event_timestamp)                                              AS hour,
                       log_type,
                       session_id,
                       channel,
                       gateways,
                       first_value(experiment_keys) OVER (
                           PARTITION BY session_id 
                           ORDER BY CASE WHEN hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high']) THEN 1 ELSE 2 END
                       ) AS experiment_keys,
                       lagInFrame(log_type) OVER (PARTITION BY session_id ORDER BY event_timestamp DESC) AS next_log
                FROM (
                    SELECT kafka_timestamp AS event_timestamp,
                           log_type,
                           session_id,
                           channel,
                           CASE WHEN has(gateways, 'partner_pay') THEN 'partner_pay' ELSE 'other' END AS gateways,
                           experiment_keys
                    FROM xenlotravel.log_search_events
                    WHERE session_id IS NOT NULL
                      AND log_type IN ('payment_gateway', 'fulfilled')
                      AND toDate(kafka_timestamp) >= '2024-04-29' -- experiment release date
                ) sub
            ) events
            LEFT JOIN (
                SELECT DISTINCT session_id,
                       TRUE            AS fulfilled,
                       payment_gateway AS fulfilled_gateway
                FROM xenlotravel.fact_bookings
                WHERE log_type = 'fulfilled'
            ) fulfilled ON events.session_id = fulfilled.session_id
            GROUP BY date
        ) installment
    ),
    
    markup_high AS (
        SELECT 'high_markup'                                                   AS markup_exp,
               date,
               payment_on,
               fulfilled_other_gateways,
               fulfilled_partner_gateway,
               (fulfilled_other_gateways + fulfilled_partner_gateway) / payment_on AS conversion_rate
        FROM (
            SELECT date,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_high') AND
                            log_type = 'payment_gateway'
                       THEN session_id END) AS payment_on,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_high') AND
                            fulfilled = TRUE AND fulfilled_gateway <> 'partner_pay'
                       THEN session_id END) AS fulfilled_other_gateways,
                   count(DISTINCT CASE
                       WHEN has(experiment_keys, 'partner_markup_high') AND
                            fulfilled = TRUE AND fulfilled_gateway = 'partner_pay'
                       THEN session_id END) AS fulfilled_partner_gateway
            FROM (
                SELECT toDate(event_timestamp)                                              AS date,
                       toHour(event_timestamp)                                              AS hour,
                       log_type,
                       session_id,
                       channel,
                       gateways,
                       first_value(experiment_keys) OVER (
                           PARTITION BY session_id 
                           ORDER BY CASE WHEN hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high']) THEN 1 ELSE 2 END
                       ) AS experiment_keys,
                       lagInFrame(log_type) OVER (PARTITION BY session_id ORDER BY event_timestamp DESC) AS next_log
                FROM (
                    SELECT kafka_timestamp AS event_timestamp,
                           log_type,
                           session_id,
                           channel,
                           CASE WHEN has(gateways, 'partner_pay') THEN 'partner_pay' ELSE 'other' END AS gateways,
                           experiment_keys
                    FROM xenlotravel.log_search_events
                    WHERE session_id IS NOT NULL
                      AND log_type IN ('payment_gateway', 'fulfilled')
                      AND toDate(kafka_timestamp) >= '2024-04-29' -- experiment release date
                ) sub
            ) events
            LEFT JOIN (
                SELECT DISTINCT session_id,
                       TRUE            AS fulfilled,
                       payment_gateway AS fulfilled_gateway
                FROM xenlotravel.fact_bookings
                WHERE log_type = 'fulfilled'
            ) fulfilled ON events.session_id = fulfilled.session_id
            GROUP BY date
        ) installment
    ),
    
    control_group AS (
        SELECT 'control'                                                       AS markup_exp,
               date,
               payment_on,
               fulfilled_other_gateways,
               fulfilled_partner_gateway,
               (fulfilled_other_gateways + fulfilled_partner_gateway) / payment_on AS conversion_rate
        FROM (
            SELECT date,
                   count(DISTINCT CASE
                       WHEN (log_type = 'payment_gateway') AND 
                            (NOT hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high']))
                       THEN session_id END) AS payment_on,
                   count(DISTINCT CASE
                       WHEN (log_type = 'fulfilled') AND 
                            (NOT hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high'])) AND 
                            fulfilled_gateway <> 'partner_pay'
                       THEN session_id END) AS fulfilled_other_gateways,
                   count(DISTINCT CASE
                       WHEN (log_type = 'fulfilled') AND 
                            (NOT hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high'])) AND 
                            fulfilled_gateway = 'partner_pay'
                       THEN session_id END) AS fulfilled_partner_gateway
            FROM (
                SELECT toDate(event_timestamp)                                              AS date,
                       toHour(event_timestamp)                                              AS hour,
                       log_type,
                       session_id,
                       channel,
                       first_value(gateways) OVER (PARTITION BY session_id ORDER BY event_timestamp ASC) AS gateways,
                       first_value(experiment_keys) OVER (
                           PARTITION BY session_id 
                           ORDER BY CASE WHEN hasAny(experiment_keys, ['partner_markup_low', 'partner_markup_high']) THEN 1 ELSE 2 END
                       ) AS experiment_keys,
                       lagInFrame(log_type) OVER (PARTITION BY session_id ORDER BY event_timestamp DESC) AS next_log
                FROM (
                    SELECT kafka_timestamp AS event_timestamp,
                           log_type,
                           session_id,
                           channel,
                           CASE WHEN has(gateways, 'partner_pay') THEN 'partner_pay' ELSE 'other' END AS gateways,
                           experiment_keys
                    FROM xenlotravel.log_search_events
                    WHERE session_id IS NOT NULL
                      AND log_type IN ('payment_gateway', 'fulfilled')
                      AND toDate(kafka_timestamp) >= '2024-04-29' -- experiment release date
                ) sub
            ) events
            LEFT JOIN (
                SELECT DISTINCT session_id,
                       TRUE            AS fulfilled,
                       payment_gateway AS fulfilled_gateway
                FROM xenlotravel.fact_bookings
                WHERE log_type = 'fulfilled'
            ) fulfilled ON events.session_id = fulfilled.session_id
            GROUP BY date
        ) installment
    )

    SELECT *, (fulfilled_partner_gateway + fulfilled_other_gateways) / payment_on AS conversion_rate
    FROM (
        SELECT markup_exp, 
               sum(payment_on) AS payment_on, 
               sum(fulfilled_other_gateways) AS fulfilled_other_gateways, 
               sum(fulfilled_partner_gateway) AS fulfilled_partner_gateway
        FROM (
            SELECT markup_exp, date, payment_on, fulfilled_other_gateways, fulfilled_partner_gateway, conversion_rate
            FROM markup_low
            UNION ALL
            SELECT markup_exp, date, payment_on, fulfilled_other_gateways, fulfilled_partner_gateway, conversion_rate
            FROM markup_high
            UNION ALL
            SELECT markup_exp, date, payment_on, fulfilled_other_gateways, fulfilled_partner_gateway, conversion_rate
            FROM control_group
        ) final_data
        GROUP BY markup_exp
        ORDER BY markup_exp
    ) sub
)

SELECT *
FROM main_table
CROSS JOIN (
    SELECT
        (a.fulfilled_other_gateways + a.fulfilled_partner_gateway +
         b.fulfilled_other_gateways + b.fulfilled_partner_gateway) -
        (c.fulfilled_other_gateways + c.fulfilled_partner_gateway) AS uplift,
        (a.fulfilled_other_gateways + b.fulfilled_other_gateways) -
        (c.fulfilled_other_gateways) AS cannibalization
    FROM (SELECT * FROM main_table WHERE markup_exp='low_markup') a
    CROSS JOIN (SELECT * FROM main_table WHERE markup_exp='high_markup') b
    CROSS JOIN (SELECT * FROM main_table WHERE markup_exp='control') c
) upcan;
