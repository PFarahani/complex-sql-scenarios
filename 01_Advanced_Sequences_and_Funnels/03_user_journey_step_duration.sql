/*
-- Pattern: Funnel Step Duration Analysis with Session Reconstruction
-- Technology: ClickHouse
-- Complexity: Advanced - Window Functions, LAG, Session-Based Analytics
--
-- Description:
--   This pattern calculates the time duration between consecutive funnel steps to identify 
--   friction points and optimization opportunities. The analysis tracks:
--   - Draft page to confirm info (consideration phase)
--   - Confirm info to pre-payment (commitment phase)  
--   - Pre-payment to fulfillment (transaction phase)
--
-- Business Context:
--   Understanding how long users spend at each step of the booking funnel helps product 
--   teams identify where users struggle or hesitate. Unusually long step durations often 
--   indicate UX issues, missing information, or trust barriers that can be addressed to 
--   improve conversion rates.
--
-- Schema Dependencies:
--   - log_search_events: User tracking events with timestamps and log types
*/

-- Step Duration Analysis with City and Experiment Segmentation
WITH main AS (
    SELECT 
        toDate(event_timestamp) AS date,
        tracking_code,
        channel,
        concatWithSeparator(' to ',
            lagInFrame(log_type) OVER (PARTITION BY (date, tracking_code) ORDER BY event_timestamp ASC),
            log_type
        ) AS prev_log_type,
        lagInFrame(event_timestamp) OVER (PARTITION BY (date, tracking_code) ORDER BY event_timestamp ASC) AS prev_step_timestamp,
        age('second', prev_step_timestamp, event_timestamp) AS duration,
        CASE
            WHEN isNull(coalesce(city_ids[1], nullIf(city_id, 0)))
            THEN last_value(coalesce(city_ids[1], nullIf(city_id, 0))) OVER (
                PARTITION BY toDate(event_timestamp), tracking_code 
                ORDER BY event_timestamp 
                ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
            )
            ELSE coalesce(city_ids[1], nullIf(city_id, 0))
        END AS city_id_resolved,
        CASE
            WHEN experiment_keys[1] = 'booking' THEN 'booking'
            ELSE 'other'
        END AS experiment_keys
    FROM xenlotravel.log_search_events
    WHERE log_type IN ('draft_page', 'confirm_info_success', 'pre_payment_stage')
      AND event_timestamp >= now() - INTERVAL '15 day'
      AND ((tracking_code IS NOT NULL AND notEmpty(tracking_code) = 1) AND (tracking_code <> '') 
           OR session_id IS NOT NULL)
)

SELECT 
    date,
    prev_log_type,
    avg(duration_seconds) AS avg_duration_seconds,
    cast(city_id_resolved AS varchar) AS city_id,
    experiment_keys,
    tracking_code
FROM (
    SELECT 
        date,
        prev_log_type,
        sum(duration) AS duration_seconds,
        tracking_code,
        experiment_keys,
        city_id_resolved
    FROM main
    WHERE prev_log_type IN ('confirm_info_success to pre_payment_stage', 'draft_page to confirm_info_success')
    GROUP BY date, tracking_code, prev_log_type, city_id_resolved, experiment_keys
) sub
GROUP BY date, prev_log_type, city_id_resolved, experiment_keys, tracking_code
ORDER BY date;


-- Aggregated Daily Step Duration Analysis by Channel
WITH main AS (
    SELECT 
        toDate(event_timestamp) AS date,
        tracking_code,
        channel,
        concatWithSeparator(' to ',
            lagInFrame(log_type) OVER (PARTITION BY (date, tracking_code) ORDER BY event_timestamp ASC),
            log_type
        ) AS prev_log_type,
        lagInFrame(event_timestamp) OVER (PARTITION BY (date, tracking_code) ORDER BY event_timestamp ASC) AS prev_step_timestamp,
        age('second', prev_step_timestamp, event_timestamp) AS duration
    FROM xenlotravel.log_search_events
    WHERE log_type IN ('draft_page', 'confirm_info_success', 'fulfilled')
      AND toDate(event_timestamp) >= toDate(today()) - INTERVAL '30 day'
      AND ((tracking_code IS NOT NULL AND notEmpty(tracking_code) = 1) AND (tracking_code <> '') 
           OR session_id IS NOT NULL)
)

SELECT 
    date, 
    prev_log_type, 
    avg(duration_seconds) AS avg_duration_seconds, 
    channel
FROM (
    SELECT 
        date,
        prev_log_type,
        sum(duration) AS duration_seconds,
        tracking_code,
        channel,
        CASE
            WHEN prev_log_type = 'draft_page to confirm_info_success' THEN 1
            WHEN prev_log_type = 'confirm_info_success to fulfilled' THEN 2
        END AS steps_order
    FROM main
    WHERE prev_log_type IN ('draft_page to confirm_info_success', 'confirm_info_success to fulfilled')
    GROUP BY date, tracking_code, prev_log_type, channel, steps_order
) sub
GROUP BY date, prev_log_type, channel, steps_order
ORDER BY date, steps_order;
