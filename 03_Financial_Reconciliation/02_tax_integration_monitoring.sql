/*
-- Pattern: Tax Integration Status Monitoring with JSON Parsing
-- Technology: PostgreSQL
-- Complexity: Advanced - JSON Parsing, Error Analysis, Cross-Database Queries
--
-- Description:
--   This query analyzes tax API integration success/failure rates to ensure regulatory 
--   compliance. The analysis tracks:
--   - Failed tax submissions by product vertical
--   - API response analysis including error messages
--   - Time-based failure patterns for operational alerting
--
-- Business Context:
--   OTAs must integrate with national tax authorities for invoice registration. This 
--   monitoring helps maintain tax compliance and reduces the risk of penalties from 
--   unregistered transactions. Understanding failure patterns enables proactive 
--   resolution of integration issues.
--
-- Schema Dependencies:
--   - fact_ledger: Tax status monitoring records
--   - dim_tax_api_logs: Tax API request/response logs
*/

-- Failed Tax Submissions Analysis with Response Details
SELECT 
    response,
    ((((response::json ->> 'result')::json ->> 'data')::json -> 0)::json ->> 'data')::json ->> 'error'   AS response_error,
    ((((response::json ->> 'result')::json ->> 'data')::json -> 0)::json ->> 'data')::json ->> 'warning' AS response_warning,
    ((((response::json ->> 'result')::json ->> 'data')::json -> 0)::json ->> 'data')::json ->> 'success' AS response_success_status,
    tax_monitoring.*
FROM (
    SELECT tax_monitoring.*
    FROM xenlotravel.fact_ledger tax_monitoring
    WHERE created_at::DATE >= current_date - 14
      AND (product_type LIKE '%bus%' OR product_type LIKE '%train%')
      AND tax_status = 'failed'
) tax_monitoring
LEFT JOIN (
    SELECT *
    FROM (
        SELECT 
            tax_raw_id,
            logged_at,
            response,
            row_number() OVER (PARTITION BY tax_raw_id ORDER BY logged_at DESC) AS rn
        FROM xenlotravel.dim_tax_api_logs
        WHERE api_name = 'INQUIRY_BY_REFERENCE_NUMBER'
          AND is_json(response) = TRUE
    ) a
    WHERE rn = 1
) AS b ON tax_monitoring.record_id = b.tax_raw_id
WHERE (response::json -> 'result' -> 'data' -> 0 -> 'data' -> 'success')::TEXT = 'false';


-- Overall Failed Tax Status Count by Failure Type
SELECT count(*)
FROM xenlotravel.fact_ledger
WHERE (
    (tax_status = 'failed'
        AND status_code = 200
        AND api_name <> 'SendInvoice'
        AND NOT response LIKE '%IN_PROGRESS%'
        AND NOT response LIKE '%PENDING%')
    OR 
    (status_code = 400
        AND tax_status = 'failed'
        AND NOT response LIKE '%IN_PROGRESS%'
        AND NOT response LIKE '%PENDING%'
        AND api_name = 'INQUIRY_BY_REFERENCE_NUMBER')
);


-- Tax Process Failure Investigation
-- Retrieve detailed request/response data for failed tax processes
SELECT 
    id,
    tax_raw_id,
    tax_process_id,
    api_name,
    request_unique_id,
    logged_at,
    url,
    status_code,
    request,
    response,
    error_message
FROM xenlotravel.dim_tax_api_logs
WHERE tax_process_id IN (
    SELECT id
    FROM xenlotravel.dim_tax_processes
    WHERE created_at > '2024-01-18 00:01'
      AND created_at < '2024-01-18 23:59'
      AND status = 'failed'
)
AND api_name = 'SendInvoice';


-- Long-running Connection Cleanup (Operational)
-- Terminate idle database connections to maintain performance
WITH inactive_connections AS (
    SELECT 
        pid,
        rank() OVER (PARTITION BY client_addr ORDER BY backend_start ASC) AS rank
    FROM pg_stat_activity
    WHERE pid <> pg_backend_pid()
      AND application_name !~ '(?:psql)|(?:pgAdmin.+)'
      AND datname = current_database()
      AND usename = current_user
      AND state IN ('idle', 'idle in transaction', 'idle in transaction (aborted)', 'disabled')
      AND current_timestamp - state_change > INTERVAL '5 minutes'
)
SELECT pg_terminate_backend(pid)
FROM inactive_connections
WHERE rank > 1;


/*
-- NOTE: Cross-database query pattern for tax monitoring
-- When querying from a different database, use dblink:

SELECT *
FROM dblink(
    'dbname=db port=5432 host=REDACTED_HOST user=REDACTED_USER password=REDACTED_PASSWORD', 
    'SELECT * FROM xenlotravel.fact_ledger'
) AS ledger_monitoring(
    id bigint,
    product_type text,
    created_at timestamp without time zone,
    tax_status character varying,
    tax_id character varying,
    internal_trn character varying,
    trn text,
    indatim timestamp without time zone,
    inty text,
    inp text,
    ins text,
    tinb text,
    tins text,
    tob text,
    tprdis text,
    tdis text,
    tadis text,
    tvam text,
    todam text,
    tbill text,
    setm text,
    sstid text,
    am text,
    fee text,
    prdis text,
    dis text,
    adis text,
    vra text,
    vam text,
    tsstam text,
    cap text,
    tax_raw_id bigint,
    tax_org_reference_id character varying
);
*/
