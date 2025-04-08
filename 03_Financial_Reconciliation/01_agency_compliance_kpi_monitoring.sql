/*
-- Pattern: Agency Penalty KPI Monitoring with Rolling Window Analysis
-- Technology: PostgreSQL
-- Complexity: Advanced - Rolling Averages, Window Functions, Series Generation
--
-- Description:
--   This query set calculates compliance KPIs for financial reconciliation processes 
--   that require manual agent intervention. The analysis tracks:
--   1. Count of refunded transactions with missing penalty fields
--   2. Daily rate of properly filled fields vs total transactions
--   3. 14-day rolling average of compliance rates
--   4. Average time to complete reconciliation tasks
--   5. Weekly performance by agency for accountability
--
-- Business Context:
--   After cancellations that involve penalties, operations teams must fill specific 
--   fields for accurate financial reconciliation. This monitoring helps track process 
--   adherence and identify agencies/periods with compliance issues for targeted 
--   training and process improvement.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions with cancellation info
--   - fact_ledger: Financial reconciliation records
*/

-- Base CTE: Join booking data with finance records for cancellations
WITH reconciliation_kpi AS (
    SELECT
        bookings.ticket_id,
        bookings.refund_date,
        bookings.refund_status,
        bookings.cancellation_type,
        ledger.online_refund_datetime,
        ledger.penalty_update_date,
        bookings.agent_name
    FROM (
        SELECT
            ticket_id,
            refund_status,
            refund_date,
            cancellation_type,
            agent_name
        FROM xenlotravel.fact_bookings
        WHERE product_type = 'charter_flight'
          AND refund_date > '2022-01-01'
          AND (cancellation_type = 'WITH_PENALTY' OR cancellation_type = 'NO_SHOW')
    ) bookings
    LEFT JOIN (
        SELECT
            ticket_id,
            penalty_update_date,
            online_refund_datetime,
            online_refund_state
        FROM xenlotravel.fact_ledger
        WHERE product_type = 'charter_flight'
          AND cancellation_date > '2022-01-01'
          AND (cancellation_type = 'WITH_PENALTY' OR cancellation_type = 'NO_SHOW')
          AND online_refund_state = 'succeed'
    ) ledger ON bookings.ticket_id = ledger.ticket_id
    WHERE online_refund_datetime IS NOT NULL
)


-- TASK 1: Count of refunded transactions with null penalty field
SELECT
    count(ticket_id) AS count_null_penalty_field
FROM reconciliation_kpi
WHERE refund_status = 'refunded-wait-for-penalty';


-- TASK 2: 14-day rolling compliance rate analysis
SELECT
    refund_date,
    not_null_penalty,
    all_refunded,
    sum_all_refunded_last_14_day,
    (not_null_penalty::FLOAT / sum_all_refunded_last_14_day::FLOAT) AS not_null_penalty_ratio
FROM (
    SELECT
        *,
        sum(not_null_penalty_prv) OVER (PARTITION BY refund_date) AS sum_not_null_penalty_last_14_day,
        sum(all_refunded_prv) OVER (PARTITION BY refund_date) AS sum_all_refunded_last_14_day,
        row_number() OVER (PARTITION BY refund_date) AS rw
    FROM (
        SELECT
            t3.*,
            t4.not_null_penalty_prv,
            t4.all_refunded_prv
        FROM (
            SELECT *
            FROM (
                -- Generate previous 14 dates for each day
                SELECT
                    *,
                    GENERATE_SERIES(
                        refund_date::DATE - INTERVAL '14' DAY, 
                        refund_date::DATE,
                        INTERVAL '1' DAY
                    )::DATE AS refund_date_prv
                FROM (
                    -- Daily counts
                    SELECT
                        refund_date::DATE,
                        count(penalty_update_date) AS not_null_penalty,
                        count(ticket_id) AS all_refunded
                    FROM reconciliation_kpi
                    WHERE refund_date::DATE BETWEEN '2022-01-01' AND current_date
                    GROUP BY refund_date::DATE
                    ORDER BY refund_date::DATE
                ) t1
            ) t2
            WHERE refund_date_prv <> refund_date
        ) t3
        LEFT JOIN (
            -- Historical data for 14-day lookback
            SELECT
                refund_date::DATE,
                count(penalty_update_date) AS not_null_penalty_prv,
                count(ticket_id) AS all_refunded_prv
            FROM reconciliation_kpi
            WHERE refund_date::DATE >= '2022-01-01'::DATE - INTERVAL '14' DAY
            GROUP BY refund_date::DATE
        ) t4 ON t3.refund_date_prv = t4.refund_date
    ) t5
) t6
WHERE rw = 1 AND sum_not_null_penalty_last_14_day IS NOT NULL;


-- TASK 3: Weekly average time to complete reconciliation
SELECT
    kpi.date,
    AVG(extract(DAY FROM penalty_update_date::TIMESTAMP - online_refund_datetime::TIMESTAMP)) AS avg_filled_interval
FROM (
    SELECT
        (date_trunc('week', online_refund_datetime) - INTERVAL '2' DAY)::DATE AS date,
        online_refund_datetime::DATE,
        penalty_update_date::DATE
    FROM reconciliation_kpi
    WHERE penalty_update_date IS NOT NULL
) kpi
GROUP BY date
ORDER BY date DESC;


-- TASK 4: Weekly average time by agency for accountability
SELECT 
    date, 
    agency, 
    avg_filled_interval
FROM (
    SELECT
        date,
        agency,
        AVG(EXTRACT(DAY FROM penalty_update_date::TIMESTAMP - online_refund_datetime::TIMESTAMP)) OVER W AS avg_filled_interval,
        row_number() OVER W AS rn
    FROM (
        SELECT
            (date_trunc('week', online_refund_datetime) - INTERVAL '2' DAY)::DATE AS date,
            online_refund_datetime::DATE,
            penalty_update_date::DATE,
            agent_name AS agency
        FROM xenlotravel.fact_ledger
        WHERE penalty_update_date IS NOT NULL
    ) kpi
    WINDOW W AS (PARTITION BY date, agency ORDER BY date DESC)
) t1
WHERE t1.rn = 1;
