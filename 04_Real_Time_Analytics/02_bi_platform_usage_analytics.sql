/*
-- Pattern: Dashboard Usage Analytics for Platform Optimization
-- Technology: PostgreSQL (BI Platform Internal DB)
-- Complexity: Intermediate - Self-Joins, Activity Tracking, Usage Audit
--
-- Description:
--   This query analyzes BI platform usage patterns to optimize performance and 
--   identify inactive or redundant reports. The analysis tracks:
--   - Data export patterns (who exports data, which reports, frequency)
--   - Inactive reports/dashboards that haven't been accessed recently
--   - User activity patterns for capacity planning
--   - Admin vs regular user activity segmentation
--
-- Business Context:
--   BI platforms accumulate reports over time. Understanding usage patterns helps 
--   with cleanup initiatives, license optimization, and identifying which reports 
--   provide the most business value.
--
-- Schema Dependencies:
--   - query_execution: Query execution logs
--   - core_user: User reference data
--   - view_log: Report/dashboard view events
--   - report_card: Report definitions
--   - report_dashboard: Dashboard definitions
*/

-- Daily Data Export Analysis
-- Identifies users who export data, helping track data governance and usage patterns
SELECT 
    email,
    card_id,
    count(*)          AS num_exports,
    sum(result_rows)  AS sum_result_rows,
    avg(running_time) AS avg_running_time
FROM (
    SELECT 
        query_execution.id AS query_execution_id,
        started_at,
        running_time,
        context,
        result_rows,
        executor_id,
        email,
        first_name,
        card_id
    FROM query_execution
    LEFT JOIN core_user ON query_execution.executor_id = core_user.id
    WHERE context LIKE '%download%'
      AND result_rows > 0
) q
WHERE started_at::DATE >= current_date - INTERVAL '6 MONTH'
GROUP BY email, card_id;


-- Inactive Cards and Dashboards Audit
-- Lists reports that haven't been accessed since a specific date for cleanup consideration
SELECT 
    model_id AS card_id, 
    name AS card_name, 
    max(max_timestamp) AS max_timestamp, 
    max(count_usage) AS count_usage, 
    full_name
FROM (
    SELECT
        model,
        model_id,
        max(timestamp) AS max_timestamp,
        count(timestamp) AS count_usage,
        model.name,
        archived,
        user_id
    FROM view_log log
    LEFT JOIN (
        SELECT DISTINCT id, name, archived, 'card' AS model_type FROM report_card
        UNION
        SELECT DISTINCT id, name, archived, 'dashboard' AS model_type FROM report_dashboard
    ) model ON model.id = log.model_id AND model.model_type = log.model
    -- Exclude admin users from analysis to focus on business user engagement
    WHERE user_id NOT IN (
        -- Note: Admin user IDs should be configured per environment
        1, 2, 3, 4, 5  -- Example admin user IDs
    )
    GROUP BY model_id, model, name, archived, user_id
) t
LEFT JOIN (
    SELECT
        id AS user_id,
        concat_ws(' ', first_name, last_name) AS full_name
    FROM core_user u
) u ON u.user_id = t.user_id
GROUP BY model_id, name, full_name
ORDER BY card_id, max_timestamp DESC, count_usage DESC;


-- Active Reports Analysis
-- Identifies currently active reports for understanding high-value dashboards
SELECT 
    model,
    model_id,
    max(timestamp)   AS max_timestamp,
    count(timestamp) AS count_usage,
    model.name
FROM view_log log
LEFT JOIN (
    SELECT DISTINCT id, name, 'card' AS model_type FROM report_card WHERE archived = FALSE
    UNION
    SELECT DISTINCT id, name, 'dashboard' AS model_type FROM report_dashboard WHERE archived = FALSE
) model ON model.id = log.model_id AND model.model_type = log.model
WHERE user_id NOT IN (
    1, 2, 3, 4, 5  -- Example admin user IDs
)
GROUP BY model_id, model, name
HAVING max(timestamp) >= '2024-03-12'
ORDER BY count_usage DESC, max_timestamp DESC;


-- User Activity and Access Analysis
-- Lists users with their latest activity for license and access management
SELECT
    id AS user_id,
    concat_ws(' ', first_name, last_name) AS full_name,
    is_active,
    latest_activity
FROM core_user u
LEFT JOIN (
    SELECT
        user_id,
        max(timestamp) AS latest_activity
    FROM view_log
    GROUP BY user_id
) log ON u.id = log.user_id
WHERE is_active IS TRUE
GROUP BY id, first_name, last_name, latest_activity
ORDER BY latest_activity DESC;
