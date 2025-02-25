/*
-- Pattern: Flight Segment ETL with Inbound/Outbound Separation
-- Technology: PostgreSQL (ETL Function)
-- Complexity: Expert - Table Swap Pattern, Multi-Join Aggregation, Route Segmentation
--
-- Description:
--   This ETL function extracts and transforms data from the flight booking system, 
--   separating route information into outbound and inbound legs with corresponding 
--   departure/arrival dates and aircraft types. The resulting table supports financial 
--   reporting, revenue analysis, and ticket status tracking.
--
-- Business Context:
--   Flight bookings often contain multiple segments (outbound and return). Separating 
--   these segments is essential for accurate revenue recognition, route performance 
--   analysis, and reconciliation with airline partners.
--
-- Schema Dependencies:
--   - fact_bookings: Flight booking transactions
--   - dim_flight_routes: Route segment details
--   - dim_flight_segments: Individual flight segments
--   - dim_flight_issues: Ticket issuance status
--   - etl_audit_log: ETL execution logging table
*/

CREATE FUNCTION update_flight_segment_report() RETURNS INTEGER
    LANGUAGE plpgsql
AS $$
DECLARE 
    affected_rows INTEGER := 0;
    start TIMESTAMP := now();
BEGIN
    BEGIN
        RAISE NOTICE 'create table flight_segment_report as STARTED at %', timeofday()::TIMESTAMP;
        
        CREATE TABLE flight_segment_report_temp AS (
            /*
            Route segmentation: Extract route info from booking system by joining
            booking, booking_routes, and booking_segments tables.
            This enables inbound/outbound distinction for financial reporting
            with separated departure and arrival dates.
            */
            WITH route_bound_date AS (
                SELECT
                    book.booking_id AS book_id,
                    departure_datetime AS departure_date,
                    arrival_datetime AS arrival_date,
                    departure_airport_code,
                    row_number() OVER (
                        PARTITION BY route_id 
                        ORDER BY departure_datetime
                    ) AS rn
                FROM xenlotravel.fact_bookings book 
                JOIN xenlotravel.dim_flight_routes route ON book.booking_id = route.booking_id 
                JOIN xenlotravel.dim_flight_segments segment ON segment.route_id = route.route_id
                WHERE book.product_type = 'international_flight'
            ),
            
            route AS (
                SELECT 
                    row_number() OVER (PARTITION BY book_id ORDER BY departure_date) AS bound_label, 
                    *
                FROM route_bound_date
                WHERE rn = 1
            ),
            
            bound_label AS (
                SELECT
                    CASE 
                        WHEN bound_label = 1 THEN 'outbound'
                        WHEN bound_label = 2 THEN 'inbound' 
                    END AS bound,
                    book_id,
                    departure_date,
                    arrival_date,
                    departure_airport_code
                FROM route
            )

            SELECT 
                outbound_table.book_id AS book_id_int_flight,
                outbound_table.status AS ticket_status_int_flight,
                outbound_table.unique_id AS booking_reference,
                outbound_table.created_at AS ticket_created_at_int_flight,
                outbound_table.transaction_id AS transaction_id_int_flight,
                outbound_table.issue_status AS issue_status_int_flight,
                -- Outbound segment details
                outbound_table.departure_airport_code AS outbound_departure_airport_code,
                outbound_table.departure_date AS outbound_departure_date,
                outbound_table.arrival_date AS outbound_arrival_date,
                outbound_table.air_equipment_type AS outbound_air_equipment_type,
                -- Inbound segment details
                inbound_table.departure_airport_code AS inbound_departure_airport_code,
                inbound_table.departure_date AS inbound_departure_date,
                inbound_table.arrival_date AS inbound_arrival_date,
                inbound_table.air_equipment_type AS inbound_air_equipment_type
            FROM (
                -- Outbound flight details
                SELECT 
                    t.*,
                    r.air_equipment_type
                FROM (
                    SELECT 
                        o.order_id AS id,
                        o.booking_id AS book_id,
                        o.status,
                        o.unique_id,
                        o.created_at,
                        b.bound,
                        b.departure_airport_code,
                        b.departure_date,
                        b.arrival_date,
                        i.transaction_id,
                        i.issue_status
                    FROM xenlotravel.fact_bookings o
                    LEFT JOIN bound_label b ON o.booking_id = b.book_id
                    LEFT JOIN xenlotravel.dim_flight_issues i ON o.booking_id = i.booking_id
                    WHERE b.bound = 'outbound'
                      AND o.product_type = 'international_flight'
                ) t
                LEFT JOIN xenlotravel.dim_flight_segments r 
                    ON t.id = r.order_id 
                   AND t.departure_airport_code = r.departure_airport_code 
                   AND t.departure_date = r.departure_datetime
            ) outbound_table
            LEFT JOIN (
                -- Inbound flight details
                SELECT 
                    t.*,
                    r.air_equipment_type
                FROM (
                    SELECT 
                        o.order_id AS id,
                        o.booking_id AS book_id,
                        o.status,
                        o.unique_id,
                        o.created_at,
                        b.bound,
                        b.departure_airport_code,
                        b.departure_date,
                        b.arrival_date,
                        i.transaction_id,
                        i.issue_status
                    FROM xenlotravel.fact_bookings o
                    LEFT JOIN bound_label b ON o.booking_id = b.book_id
                    LEFT JOIN xenlotravel.dim_flight_issues i ON o.booking_id = i.booking_id
                    WHERE b.bound = 'inbound'
                      AND o.product_type = 'international_flight'
                ) t
                LEFT JOIN xenlotravel.dim_flight_segments r 
                    ON t.id = r.order_id 
                   AND t.departure_airport_code = r.departure_airport_code 
                   AND t.departure_date = r.departure_datetime
            ) inbound_table ON outbound_table.id = inbound_table.id
        );

        GET DIAGNOSTICS affected_rows = ROW_COUNT;
    EXCEPTION
        WHEN OTHERS THEN
            affected_rows := -1;
            RAISE NOTICE '% % %', SQLERRM, SQLSTATE, 'Error occurred';
            INSERT INTO xenlotravel.etl_audit_log VALUES (
                timeofday()::TIMESTAMP, affected_rows, CONCAT(SQLERRM), 
                'update_flight_segment_report', timeofday()::TIMESTAMP - start
            );
            RETURN affected_rows;
    END;
    
    RAISE NOTICE 'create table as FINISHED';
    RAISE NOTICE 'drop table flight_segment_report STARTED';
    DROP TABLE IF EXISTS flight_segment_report;
    RAISE NOTICE 'drop table flight_segment_report FINISHED';
    
    RAISE NOTICE 'rename flight_segment_report STARTED';
    ALTER TABLE flight_segment_report_temp RENAME TO flight_segment_report;
    RAISE NOTICE 'rename flight_segment_report_temp FINISHED';
    
    INSERT INTO xenlotravel.etl_audit_log VALUES (
        timeofday()::TIMESTAMP, affected_rows, NULL, 
        'update_flight_segment_report', timeofday()::TIMESTAMP - start
    );
    RAISE NOTICE 'update_flight_segment_report completed successfully at %', timeofday()::TIMESTAMP;
    RETURN affected_rows;
END;
$$;
