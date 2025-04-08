/*
-- Pattern: B2B Account Target Tracking with Tiered KPI Multipliers
-- Technology: PostgreSQL (View Function)
-- Complexity: Expert - Dynamic View Creation, Tiered Calculations, Multi-Vertical Aggregation
--
-- Description:
--   This function creates a view that tracks B2B account manager performance against 
--   monthly targets across multiple verticals (hotels, domestic flights, international 
--   flights). It calculates:
--   - Progress against targets for room nights, margins, and tickets
--   - Tiered KPI multipliers based on achievement levels (90%, 100%, 110%, 120%+)
--   - Team-level aggregate targets
--   - Net-add (new accounts) metrics
--
-- Business Context:
--   B2B sales teams in OTAs work with corporate accounts and travel agencies. Performance 
--   tracking with tiered bonuses motivates sales teams while ensuring alignment with 
--   company revenue goals. Different achievement tiers (90%, 100%, 110%, 120%) have 
--   different multipliers to encourage exceeding targets.
--
-- Schema Dependencies:
--   - dim_b2b_targets: Target definitions from planning system
--   - fact_b2b_performance: B2B transaction aggregates
*/

CREATE OR REPLACE FUNCTION xenlotravel.vw_b2b_target_tracking() RETURNS INTEGER
    LANGUAGE plpgsql
AS $$
BEGIN
    DROP VIEW IF EXISTS xenlotravel.vw_b2b_target_tracking;
    
    CREATE VIEW xenlotravel.vw_b2b_target_tracking (
        month, account_manager, 
        hotel_room_night_progress, hotel_room_night_kpi, 
        hotel_margin_progress, hotel_margin_kpi, 
        dom_ticket_progress, dom_ticket_kpi, 
        dom_ticket_margin_progress, dom_ticket_margin_kpi, 
        int_ticket_progress, int_ticket_kpi, 
        int_ticket_margin_progress, int_ticket_margin_kpi, 
        netadd_progress, netadd_kpi, 
        team_total_rn, team_total_rn_progress, team_total_rn_kpi, 
        team_total_ticket, team_total_ticket_progress, team_total_ticket_kpi
    ) AS
    
    WITH kpi AS (
        -- Parse target definitions from planning system
        SELECT
            to_date(month, 'Mon YYYY'::TEXT) AS month,
            split_part(account_manager, ' '::TEXT, 1) AS account_manager_name,
            split_part(hotel_rn_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS hotel_rn_weight,
            split_part(replace(hotel_rn_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS hotel_rn_target,
            split_part(hotel_margin_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS hotel_margin_weight,
            split_part(replace(hotel_margin_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS hotel_margin_target,
            split_part(int_hotel_rn_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS int_hotel_rn_weight,
            split_part(replace(int_hotel_rn_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS int_hotel_rn_target,
            split_part(int_hotel_margin_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS int_hotel_margin_weight,
            split_part(replace(int_hotel_margin_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS int_hotel_margin_target,
            split_part(dom_flight_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS dom_flight_weight,
            split_part(replace(dom_flight_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS dom_flight_target,
            split_part(dom_flight_margin_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS dom_flight_margin_weight,
            split_part(replace(dom_flight_margin_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS dom_flight_margin_target,
            split_part(int_flight_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS int_flight_weight,
            split_part(replace(int_flight_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS int_flight_target,
            split_part(int_flight_margin_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS int_flight_margin_weight,
            split_part(replace(int_flight_margin_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS int_flight_margin_target,
            split_part(netadd_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS netadd_weight,
            split_part(replace(netadd_target, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS netadd_target,
            split_part(team_target_weight, '%'::TEXT, 1)::DOUBLE PRECISION / 100.0 AS team_target_weight,
            split_part(replace(team_target_rn, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS team_target_rn,
            split_part(replace(team_target_ticket, ','::TEXT, ''::TEXT), ' '::TEXT, 1)::DOUBLE PRECISION AS team_target_ticket
        FROM xenlotravel.dim_b2b_targets
        WHERE to_date(month, 'Mon YYYY'::TEXT) >= '2024-02-01'
    )

    SELECT 
        month,
        account_manager,
        hotel_room_night_progress,
        -- KPI calculation with tiered multipliers based on achievement level
        CASE
            WHEN hotel_room_night_progress < 0.9 THEN 0
            WHEN hotel_room_night_progress >= 0.9 AND hotel_room_night_progress < 1 
                THEN hotel_room_night_progress * hotel_rn_weight * 0.75
            WHEN hotel_room_night_progress = 1 
                THEN hotel_room_night_progress * hotel_rn_weight * 1
            WHEN hotel_room_night_progress > 1 AND hotel_room_night_progress <= 1.1 
                THEN hotel_room_night_progress * hotel_rn_weight * 2
            WHEN hotel_room_night_progress > 1.1 AND hotel_room_night_progress <= 1.2 
                THEN hotel_room_night_progress * hotel_rn_weight * 3
            WHEN hotel_room_night_progress > 1.2 
                THEN hotel_room_night_progress * hotel_rn_weight * 5
        END AS hotel_room_night_kpi,
        
        hotel_margin_progress,
        CASE
            WHEN hotel_margin_progress < 0.9 THEN 0
            WHEN hotel_margin_progress >= 0.9 AND hotel_margin_progress < 1 
                THEN hotel_margin_progress * hotel_margin_weight * 0.75
            WHEN hotel_margin_progress = 1 
                THEN hotel_margin_progress * hotel_margin_weight * 1
            WHEN hotel_margin_progress > 1 AND hotel_margin_progress <= 1.1 
                THEN hotel_margin_progress * hotel_margin_weight * 2
            WHEN hotel_margin_progress > 1.1 AND hotel_margin_progress <= 1.2 
                THEN hotel_margin_progress * hotel_margin_weight * 3
            WHEN hotel_margin_progress > 1.2 
                THEN hotel_margin_progress * hotel_margin_weight * 5
        END AS hotel_margin_kpi,
        
        dom_ticket_progress,
        CASE
            WHEN dom_ticket_progress < 0.9 THEN 0
            WHEN dom_ticket_progress >= 0.9 AND dom_ticket_progress < 1 
                THEN dom_ticket_progress * dom_flight_weight * 0.75
            WHEN dom_ticket_progress = 1 
                THEN dom_ticket_progress * dom_flight_weight * 1
            WHEN dom_ticket_progress > 1 AND dom_ticket_progress <= 1.1 
                THEN dom_ticket_progress * dom_flight_weight * 2
            WHEN dom_ticket_progress > 1.1 AND dom_ticket_progress <= 1.2 
                THEN dom_ticket_progress * dom_flight_weight * 3
            WHEN dom_ticket_progress > 1.2 
                THEN dom_ticket_progress * dom_flight_weight * 5
        END AS dom_ticket_kpi,
        
        dom_ticket_margin_progress,
        CASE
            WHEN dom_ticket_margin_progress < 0.9 THEN 0
            WHEN dom_ticket_margin_progress >= 0.9 AND dom_ticket_margin_progress < 1 
                THEN dom_ticket_margin_progress * dom_flight_margin_weight * 0.75
            WHEN dom_ticket_margin_progress = 1 
                THEN dom_ticket_margin_progress * dom_flight_margin_weight * 1
            WHEN dom_ticket_margin_progress > 1 AND dom_ticket_margin_progress <= 1.1 
                THEN dom_ticket_margin_progress * dom_flight_margin_weight * 2
            WHEN dom_ticket_margin_progress > 1.1 AND dom_ticket_margin_progress <= 1.2 
                THEN dom_ticket_margin_progress * dom_flight_margin_weight * 3
            WHEN dom_ticket_margin_progress > 1.2 
                THEN dom_ticket_margin_progress * dom_flight_margin_weight * 5
        END AS dom_ticket_margin_kpi,
        
        int_ticket_progress,
        CASE
            WHEN int_ticket_progress < 0.9 THEN 0
            WHEN int_ticket_progress >= 0.9 AND int_ticket_progress < 1 
                THEN int_ticket_progress * int_flight_weight * 0.75
            WHEN int_ticket_progress = 1 
                THEN int_ticket_progress * int_flight_weight * 1
            WHEN int_ticket_progress > 1 AND int_ticket_progress <= 1.1 
                THEN int_ticket_progress * int_flight_weight * 2
            WHEN int_ticket_progress > 1.1 AND int_ticket_progress <= 1.2 
                THEN int_ticket_progress * int_flight_weight * 3
            WHEN int_ticket_progress > 1.2 
                THEN int_ticket_progress * int_flight_weight * 5
        END AS int_ticket_kpi,
        
        int_ticket_margin_progress,
        CASE
            WHEN int_ticket_margin_progress < 0.9 THEN 0
            WHEN int_ticket_margin_progress >= 0.9 AND int_ticket_margin_progress < 1 
                THEN int_ticket_margin_progress * int_flight_margin_weight * 0.75
            WHEN int_ticket_margin_progress = 1 
                THEN int_ticket_margin_progress * int_flight_margin_weight * 1
            WHEN int_ticket_margin_progress > 1 AND int_ticket_margin_progress <= 1.1 
                THEN int_ticket_margin_progress * int_flight_margin_weight * 2
            WHEN int_ticket_margin_progress > 1.1 AND int_ticket_margin_progress <= 1.2 
                THEN int_ticket_margin_progress * int_flight_margin_weight * 3
            WHEN int_ticket_margin_progress > 1.2 
                THEN int_ticket_margin_progress * int_flight_margin_weight * 5
        END AS int_ticket_margin_kpi,
        
        netadd_progress,
        CASE
            WHEN netadd_progress < 0.9 THEN 0
            WHEN netadd_progress >= 0.9 AND netadd_progress < 1 
                THEN netadd_progress * netadd_weight * 0.75
            WHEN netadd_progress = 1 
                THEN netadd_progress * netadd_weight * 1
            WHEN netadd_progress > 1 AND netadd_progress <= 1.1 
                THEN netadd_progress * netadd_weight * 2
            WHEN netadd_progress > 1.1 AND netadd_progress <= 1.2 
                THEN netadd_progress * netadd_weight * 3
            WHEN netadd_progress > 1.2 
                THEN netadd_progress * netadd_weight * 5
        END AS netadd_kpi,
        
        team_total_rn,
        team_total_rn_progress,
        CASE
            WHEN team_total_rn_progress < 0.9 THEN 0
            WHEN team_total_rn_progress >= 0.9 AND team_total_rn_progress < 1 
                THEN team_total_rn_progress * team_target_weight * 0.75
            WHEN team_total_rn_progress = 1 
                THEN team_total_rn_progress * team_target_weight * 1
            WHEN team_total_rn_progress > 1 AND team_total_rn_progress <= 1.1 
                THEN team_total_rn_progress * team_target_weight * 2
            WHEN team_total_rn_progress > 1.1 AND team_total_rn_progress <= 1.2 
                THEN team_total_rn_progress * team_target_weight * 3
            WHEN team_total_rn_progress > 1.2 
                THEN team_total_rn_progress * team_target_weight * 5
        END AS team_total_rn_kpi,
        
        team_total_ticket,
        team_total_ticket_progress,
        CASE
            WHEN team_total_ticket_progress < 0.9 THEN 0
            WHEN team_total_ticket_progress >= 0.9 AND team_total_ticket_progress < 1 
                THEN team_total_ticket_progress * team_target_weight * 0.75
            WHEN team_total_ticket_progress = 1 
                THEN team_total_ticket_progress * team_target_weight * 1
            WHEN team_total_ticket_progress > 1 AND team_total_ticket_progress <= 1.1 
                THEN team_total_ticket_progress * team_target_weight * 2
            WHEN team_total_ticket_progress > 1.1 AND team_total_ticket_progress <= 1.2 
                THEN team_total_ticket_progress * team_target_weight * 3
            WHEN team_total_ticket_progress > 1.2 
                THEN team_total_ticket_progress * team_target_weight * 5
        END AS team_total_ticket_kpi
        
    FROM (
        SELECT 
            b2b.month::DATE AS month,
            b2b.account_manager AS account_manager,
            -- Hotel metrics
            b2b.total_room_nights::DOUBLE PRECISION / kpi.hotel_rn_target::DOUBLE PRECISION AS hotel_room_night_progress,
            kpi.hotel_rn_weight,
            b2b.total_hotel_margin / kpi.hotel_margin_target AS hotel_margin_progress,
            kpi.hotel_margin_weight,
            -- Domestic Flight metrics
            b2b.total_tickets_domestic::DOUBLE PRECISION / kpi.dom_flight_target::DOUBLE PRECISION AS dom_ticket_progress,
            kpi.dom_flight_weight,
            b2b.total_dom_flight_margin / kpi.dom_flight_margin_target AS dom_ticket_margin_progress,
            kpi.dom_flight_margin_weight,
            -- International Flight metrics
            b2b.total_tickets_international::DOUBLE PRECISION / kpi.int_flight_target::DOUBLE PRECISION AS int_ticket_progress,
            kpi.int_flight_weight,
            b2b.total_int_flight_margin / kpi.int_flight_margin_target AS int_ticket_margin_progress,
            kpi.int_flight_margin_weight,
            -- Net Add metrics
            b2b.netadd::DOUBLE PRECISION / kpi.netadd_target::DOUBLE PRECISION AS netadd_progress,
            kpi.netadd_weight,
            -- Team aggregate metrics
            sum(b2b.total_room_nights) OVER (PARTITION BY b2b.month) AS team_total_rn,
            sum(b2b.total_room_nights) OVER (PARTITION BY b2b.month) / kpi.team_target_rn::NUMERIC AS team_total_rn_progress,
            sum(b2b.total_tickets_domestic + b2b.total_tickets_international) OVER (PARTITION BY b2b.month) AS team_total_ticket,
            sum(b2b.total_tickets_domestic + b2b.total_tickets_international) OVER (PARTITION BY b2b.month) / kpi.team_target_ticket::NUMERIC AS team_total_ticket_progress,
            kpi.team_target_weight
        FROM (
            -- Aggregate B2B performance by account manager
            SELECT 
                date_trunc('month'::TEXT, performance.date::TIMESTAMP WITH TIME ZONE) AS month,
                performance.account_manager,
                coalesce(sum(performance.total_room_nights) 
                    FILTER (WHERE performance.product_type = 'hotel'::TEXT), 0::NUMERIC) AS total_room_nights,
                coalesce(sum(performance.margin_after) 
                    FILTER (WHERE performance.product_type = 'hotel'::TEXT), 0::DOUBLE PRECISION) AS total_hotel_margin,
                coalesce(sum(performance.total_tickets) 
                    FILTER (WHERE performance.product_type = 'domestic_flight'::TEXT), 0::NUMERIC) AS total_tickets_domestic,
                coalesce(sum(performance.margin_after) 
                    FILTER (WHERE performance.product_type = 'domestic_flight'::TEXT), 0::DOUBLE PRECISION) AS total_dom_flight_margin,
                coalesce(sum(performance.total_tickets) 
                    FILTER (WHERE performance.product_type = 'international_flight'::TEXT), 0::NUMERIC) AS total_tickets_international,
                coalesce(sum(performance.margin_after) 
                    FILTER (WHERE performance.product_type = 'international_flight'::TEXT), 0::DOUBLE PRECISION) AS total_int_flight_margin,
                count(DISTINCT performance.account_id) FILTER (WHERE
                    date_trunc('month'::TEXT, performance.date::TIMESTAMP WITH TIME ZONE) =
                    date_trunc('month'::TEXT, current_date::TIMESTAMP WITH TIME ZONE) AND
                    NOT (performance.account_id IN (
                        SELECT perf2.account_id
                        FROM xenlotravel.fact_b2b_performance perf2
                        WHERE date_trunc('month'::TEXT, perf2.date::TIMESTAMP WITH TIME ZONE) =
                            (date_trunc('month'::TEXT, current_date::TIMESTAMP WITH TIME ZONE) - '1 mon'::INTERVAL)
                    ))
                ) AS netadd
            FROM xenlotravel.fact_b2b_performance performance
            GROUP BY 
                date_trunc('month'::TEXT, performance.date::TIMESTAMP WITH TIME ZONE),
                performance.account_manager
        ) b2b
        JOIN kpi ON kpi.month = b2b.month AND kpi.account_manager_name = b2b.account_manager
    ) final;
    
    RETURN 1;
END;
$$;
