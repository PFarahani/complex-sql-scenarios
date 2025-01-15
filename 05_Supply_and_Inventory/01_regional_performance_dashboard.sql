/*
-- Pattern: Regional Performance Dashboard with Multi-Source Aggregation
-- Technology: PostgreSQL (ETL Function)
-- Complexity: Expert - Multi-CTE ETL, Price Competitiveness, Occupancy Analysis
--
-- Description:
--   This ETL function aggregates data from crawlers, availability systems, and 
--   booking data to create a single source of truth for regional performance 
--   tracking. The metrics include:
--   - Price competitiveness (best price rate vs competitors)
--   - Inventory penetration and availability
--   - Occupancy rates and booking volumes
--   - Revenue margins and NMV
--
-- Business Context:
--   Regional managers in OTAs manage hotel inventory and pricing for specific 
--   geographic areas. They need a consolidated view of their portfolio's 
--   performance to make real-time decisions on pricing and inventory allocation.
--
-- Schema Dependencies:
--   - dim_crawler_data: Competitor price crawler results
--   - dim_inventory_assignment: Regional assignment mapping
--   - dim_rooms: Room and hotel reference data
--   - dim_availability: Room availability metrics
--   - fact_bookings: Booking financial data
--   - etl_audit_log: ETL execution logging table
*/

CREATE FUNCTION update_regional_performance_data() RETURNS INTEGER
    LANGUAGE plpgsql
AS $$
DECLARE
    affected_rows INTEGER   := 0;
    start         TIMESTAMP := now();
BEGIN
    BEGIN
        RAISE NOTICE 'create table regional_performance_data_temp as STARTED at %', timeofday()::TIMESTAMP;
        
        CREATE TABLE regional_performance_data_temp AS (
            WITH crawler AS (
                -- Price competitiveness from crawler data
                SELECT 
                    crawled_at_date::DATE AS crawled_at_date,
                    gs.operator_name,
                    city_name,
                    crawl.hotel_id,
                    1 - (sum(loser_room)::FLOAT / nullif(sum(total_room), 0)) AS best_price_rate
                FROM xenlotravel.dim_crawler_data crawl
                LEFT JOIN (
                    SELECT DISTINCT hotel_id::INT, operator_name
                    FROM xenlotravel.dim_inventory_assignment
                ) gs ON crawl.hotel_id = gs.hotel_id
                LEFT JOIN (
                    SELECT DISTINCT 
                        hotel_id,
                        room_id,
                        hotel_status,
                        room_status,
                        city_name_en,
                        city_name
                    FROM xenlotravel.dim_rooms
                ) hotel_state ON crawl.room_id = hotel_state.room_id
                WHERE hotel_status AND room_status
                GROUP BY operator_name, city_name, crawl.hotel_id, crawled_at_date::DATE
            ),

            availability AS (
                -- Room availability and occupancy metrics
                SELECT 
                    city_name,
                    hotel_id,
                    operator_name,
                    update_time,
                    CASE
                        WHEN sum(total_rooms) = 0 THEN 0
                        ELSE sum(available_room)::FLOAT / sum(total_rooms)
                    END AS sla_available_to_total,
                    sum(total_rooms)::FLOAT / sum(hotel_total_quantity) AS penetration_rate,
                    sum(total_rooms) AS total_rooms,
                    sum(available_room) AS available_room,
                    sum(booked_rooms) AS booked_rooms,
                    sum(hotel_total_quantity) AS total_quantity,
                    sum(booked_rooms)::FLOAT / sum(hotel_total_quantity) AS occupancy_rate
                FROM (
                    SELECT 
                        avail.hotel_id,
                        operator_name,
                        hotel_name,
                        city_name,
                        update_time::DATE AS update_time,
                        sum(available_room) AS available_room,
                        sum(booked_rooms) AS booked_rooms,
                        sum(total_rooms) AS total_rooms,
                        max(hotel_total_quantity) AS hotel_total_quantity
                    FROM xenlotravel.dim_availability avail
                    LEFT JOIN (
                        SELECT DISTINCT hotel_id::INT, operator_name
                        FROM xenlotravel.dim_inventory_assignment
                    ) gs ON avail.hotel_id = gs.hotel_id
                    GROUP BY avail.hotel_id, hotel_name, city_name, operator_name, update_time::DATE
                ) hotel_ava
                GROUP BY hotel_id, city_name, operator_name, update_time::DATE
            ),
            
            booking_metrics AS (
                -- Revenue and margin metrics from bookings
                SELECT 
                    regional_lead_name,
                    hotel_id,
                    sum(margin_before) AS sum_margin_before,
                    avg(margin_before_percent) AS avg_margin_before_percent,
                    sum(nmv) AS sum_nmv,
                    city_name,
                    update_date::DATE AS update_date
                FROM xenlotravel.fact_bookings
                WHERE product_type = 'hotel'
                GROUP BY hotel_id, regional_lead_name, city_name, update_date::DATE
            )

            -- Final aggregation joining all data sources
            SELECT 
                crawled_at_date AS date,
                c.city_name,
                c.hotel_id,
                regional_lead_name,
                best_price_rate,
                total_quantity,
                total_rooms,
                penetration_rate,
                available_room,
                booked_rooms,
                sla_available_to_total,
                occupancy_rate,
                sum_margin_before,
                avg_margin_before_percent,
                sum_nmv
            FROM crawler c
            LEFT JOIN availability a ON c.hotel_id = a.hotel_id 
                AND c.crawled_at_date = a.update_time
            LEFT JOIN booking_metrics e ON e.hotel_id = c.hotel_id 
                AND e.update_date = c.crawled_at_date
        );

        GET DIAGNOSTICS affected_rows = ROW_COUNT;
    EXCEPTION
        WHEN OTHERS THEN
            affected_rows := -1;
            RAISE NOTICE '% % %', SQLERRM, SQLSTATE, 'Error occurred';
            INSERT INTO xenlotravel.etl_audit_log VALUES (
                timeofday()::TIMESTAMP, affected_rows, concat(SQLERRM), 
                'update_regional_performance_data', timeofday()::TIMESTAMP - start
            );
            RETURN affected_rows;
    END;
    
    RAISE NOTICE 'create table as regional_performance_data_temp FINISHED';
    RAISE NOTICE 'drop table regional_performance_data STARTED';
    DROP TABLE IF EXISTS regional_performance_data CASCADE;
    RAISE NOTICE 'drop table regional_performance_data FINISHED';
    
    RAISE NOTICE 'rename regional_performance_data_temp STARTED';
    ALTER TABLE regional_performance_data_temp RENAME TO regional_performance_data;
    RAISE NOTICE 'rename regional_performance_data_temp FINISHED';

    INSERT INTO xenlotravel.etl_audit_log VALUES (
        timeofday()::TIMESTAMP, affected_rows, NULL, 
        'update_regional_performance_data', timeofday()::TIMESTAMP - start
    );
    RAISE NOTICE 'update_regional_performance_data completed successfully at %', timeofday()::TIMESTAMP;
    RETURN affected_rows;
END;
$$;
