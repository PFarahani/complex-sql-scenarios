/*
-- Pattern: Channel Cannibalization ETL with Multi-Source Aggregation
-- Technology: PostgreSQL (ETL Function)
-- Complexity: Expert - ETL Function, Multi-Table Aggregations, Channel Attribution
--
-- Description:
--   This ETL function creates an aggregated daily report comparing multiple booking channels.
--   The analysis tracks:
--   - New customer acquisition by channel
--   - Total orders and tickets per channel
--   - Cost efficiency and NMV (Net Merchandise Value) by channel
--   - User cannibalization metrics (users switching between channels)
--   - Abandoned cart analysis by channel
--
-- Business Context:
--   OTAs often operate multiple booking channels (native app, partner apps, white-label).
--   Understanding cannibalization effects between channels helps determine the true 
--   incremental value each channel provides and informs strategic decisions about 
--   channel investment and marketing spend allocation.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions with channel attribution
--   - dim_channel_users: User channel behavior history
--   - dim_booking_status: Booking status reference
--   - etl_audit_log: ETL execution logging table
*/

CREATE FUNCTION update_channel_cannibalization_report() RETURNS INTEGER
    LANGUAGE plpgsql
AS $$
DECLARE 
    affected_rows INTEGER := 0;
    start TIMESTAMP := now();
BEGIN
    BEGIN
        RAISE NOTICE 'create table channel_cannibalization_report as STARTED at %', timeofday()::TIMESTAMP;
        
        CREATE TABLE channel_cannibalization_report_temp AS (
            SELECT
                frc1.paid_day,
                
                -- Total new customers
                all_new_customers AS total_new_customers,
                all_new_partner_customers AS total_partner_new_customers,
                all_new_affiliate_customers AS total_affiliate_new_customers,
                
                -- Customer acquisition effect
                round((coalesce(all_new_partner_customers, 0)::DOUBLE PRECISION / all_new_customers)::NUMERIC, 2) AS partner_new_customer_ratio,
                round((coalesce(all_new_affiliate_customers, 0)::DOUBLE PRECISION / all_new_customers)::NUMERIC, 2) AS affiliate_new_customer_ratio,
                
                -- Total orders
                Total_orders,
                Total_partner_orders,
                Total_affiliate_orders,
                round((coalesce(Total_partner_orders, 0)::DOUBLE PRECISION / Total_orders)::NUMERIC, 2) AS partner_orders_ratio,
                round((coalesce(Total_affiliate_orders, 0)::DOUBLE PRECISION / Total_orders)::NUMERIC, 2) AS affiliate_orders_ratio,
                
                -- Total tickets
                Total_tickets,
                Total_partner_tickets,
                Total_affiliate_tickets,
                round((coalesce(Total_partner_tickets, 0)::NUMERIC / Total_tickets)::NUMERIC, 2) AS partner_tickets_ratio,
                round((coalesce(Total_affiliate_tickets, 0)::NUMERIC / Total_tickets)::NUMERIC, 2) AS affiliate_tickets_ratio,
                
                -- Total costs
                Total_costs,
                Total_partner_costs,
                Total_affiliate_costs,
                round((coalesce(Total_partner_costs, 0)::NUMERIC / nullif(Total_costs, 0))::NUMERIC, 2) AS partner_cost_ratio,
                round((coalesce(Total_affiliate_costs, 0)::NUMERIC / nullif(Total_costs, 0))::NUMERIC, 2) AS affiliate_cost_ratio,
                
                -- Total NMV (Net Merchandise Value)
                Total_NMV,
                Total_partner_NMV,
                Total_affiliate_NMV,
                round((coalesce(Total_partner_NMV, 0)::NUMERIC / NULLIF(Total_NMV, 0))::NUMERIC, 2) AS partner_NMV_ratio,
                round((coalesce(Total_affiliate_NMV, 0)::NUMERIC / NULLIF(Total_NMV, 0))::NUMERIC, 2) AS affiliate_NMV_ratio,
                
                -- Total gross conversion
                Total_Gross,
                Total_partner_gross,
                Total_affiliate_gross,
                round((coalesce(Total_orders, 0)::DOUBLE PRECISION / nullif(Total_Gross, 0))::NUMERIC, 2) AS net_to_gross_ratio,
                round((coalesce(Total_partner_orders, 0)::DOUBLE PRECISION / nullif(Total_partner_gross, 0))::NUMERIC, 2) AS partner_net_to_gross_ratio,
                round((coalesce(Total_affiliate_orders, 0)::DOUBLE PRECISION / nullif(Total_affiliate_gross, 0))::NUMERIC, 2) AS affiliate_net_to_gross_ratio,
                
                -- Abandoned cart analysis
                Total_Abandoned_cart,
                Total_partner_Abandoned_cart,
                Total_affiliate_Abandoned_cart,
                round((coalesce(Total_partner_Abandoned_cart, 0)::DOUBLE PRECISION / nullif(Total_Abandoned_cart, 0))::NUMERIC, 2) AS partner_Abandoned_cart_ratio,
                round((coalesce(Total_affiliate_Abandoned_cart, 0)::DOUBLE PRECISION / nullif(Total_Abandoned_cart, 0))::NUMERIC, 2) AS affiliate_Abandoned_cart_ratio,
                
                -- User cannibalization metrics
                partner_users_cannibalized_from_others,
                affiliate_users_cannibalized_from_others,
                partner_users_cannibalized_from_affiliate,
                affiliate_users_cannibalized_from_partner,
                round((coalesce(partner_users_cannibalized_from_others, 0)::DOUBLE PRECISION / nullif(Total_partner_new_users, 0))::NUMERIC, 2) AS partner_cannibalized_to_total_new_partner_ratio,
                round((coalesce(affiliate_users_cannibalized_from_others, 0)::DOUBLE PRECISION / nullif(Total_affiliate_new_users, 0))::NUMERIC, 2) AS affiliate_cannibalized_to_total_new_affiliate_ratio,
                
                -- Active users cross-channel behavior
                orders_from_affiliate_active_users,
                partner_orders_from_affiliate_active_users,
                round((coalesce(partner_orders_from_affiliate_active_users, 0)::DOUBLE PRECISION / nullif(orders_from_affiliate_active_users, 0))::NUMERIC, 2) AS partner_from_affiliate_activeusers_ratio,
                
                -- First touch attribution
                orders_from_first_touch_in_partner,
                affiliate_orders_from_first_touch_in_partner,
                round((coalesce(affiliate_orders_from_first_touch_in_partner, 0)::DOUBLE PRECISION / nullif(orders_from_first_touch_in_partner, 0))::NUMERIC, 2) AS affiliate_from_first_in_partner_ratio

            FROM (
                -- Cannibalization analysis subquery
                SELECT
                    can1.paid_day,
                    count(DISTINCT can1.phone_number) FILTER (WHERE can1.user_type IN ('affiliate_android', 'affiliate_ios')
                        AND can1.first_touch_channel NOT IN ('affiliate_android', 'affiliate_ios')
                        AND can2.user_type NOT IN ('affiliate_android', 'affiliate_ios')) AS affiliate_users_cannibalized_from_others,
                    count(DISTINCT can1.phone_number) FILTER (WHERE can1.user_type IN ('affiliate_android', 'affiliate_ios')
                        AND can1.first_touch_channel NOT IN ('affiliate_android', 'affiliate_ios')
                        AND can2.user_type IN ('partner_app', 'partner_native')) AS affiliate_users_cannibalized_from_partner,
                    count(DISTINCT can1.phone_number) FILTER (WHERE can1.user_type IN ('partner_app', 'partner_native')
                        AND can1.first_touch_channel NOT IN ('partner_app', 'partner_native')
                        AND can2.user_type NOT IN ('partner_app', 'partner_native')) AS partner_users_cannibalized_from_others,
                    count(DISTINCT can1.phone_number) FILTER (WHERE can1.user_type IN ('partner_app', 'partner_native')
                        AND can1.first_touch_channel NOT IN ('partner_app', 'partner_native')
                        AND can2.user_type IN ('affiliate_android', 'affiliate_ios')) AS partner_users_cannibalized_from_affiliate
                FROM xenlotravel.dim_channel_users can1
                JOIN xenlotravel.dim_channel_users can2 ON can2.phone_number = can1.phone_number
                WHERE can1.paid_day >= current_date - 30
                    AND can1.user_returning_in_channel = 'New_user'
                    AND can1.paid_day - can2.paid_day BETWEEN 1 AND (6*30)+1
                GROUP BY can1.paid_day
            ) frc1
            
            JOIN (
                -- Orders and customer metrics subquery
                SELECT
                    paid_day,
                    sum(CASE WHEN paid_day >= current_date - 30 AND user_returning_in_channel = 'New_user' AND user_type IN ('affiliate_android', 'affiliate_ios') THEN 1 ELSE 0 END) AS Total_affiliate_new_users,
                    sum(CASE WHEN paid_day >= current_date - 30 AND user_returning_in_channel = 'New_user' AND user_type IN ('partner_app', 'partner_native') THEN 1 ELSE 0 END) AS Total_partner_new_users,
                    count(invoice_id) FILTER (WHERE phone_number IN (
                        SELECT DISTINCT phone_number FROM xenlotravel.dim_channel_users
                        WHERE user_type IN ('affiliate_android', 'affiliate_ios') AND paid_day >= current_date - 180
                    )) AS orders_from_affiliate_active_users,
                    count(invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND user_type IN ('affiliate_android', 'affiliate_ios')) AS affiliate_orders_from_affiliate_active_users,
                    count(invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND user_type IN ('partner_app', 'partner_native') AND phone_number IN (
                        SELECT DISTINCT phone_number FROM xenlotravel.dim_channel_users
                        WHERE user_type IN ('affiliate_android', 'affiliate_ios') AND paid_day >= current_date - 180
                    )) AS partner_orders_from_affiliate_active_users,
                    count(invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND user_type IN ('affiliate_android', 'affiliate_ios') AND phone_number IN (
                        SELECT DISTINCT phone_number FROM xenlotravel.dim_channel_users
                        WHERE first_touch_channel IN ('partner_app', 'partner_native')
                    )) AS affiliate_orders_from_first_touch_in_partner,
                    count(invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND first_touch_channel IN ('partner_app', 'partner_native')) AS orders_from_first_touch_in_partner,
                    count(DISTINCT phone_number) FILTER (WHERE paid_day >= current_date - 30 AND user_returning_in_channel = 'New_user') AS all_new_customers,
                    count(DISTINCT phone_number) FILTER (WHERE paid_day >= current_date - 30 AND user_returning_in_channel = 'New_user' AND user_type IN ('partner_app', 'partner_native')) AS all_new_partner_customers,
                    count(DISTINCT phone_number) FILTER (WHERE paid_day >= current_date - 30 AND user_returning_in_channel = 'New_user' AND user_type IN ('affiliate_android', 'affiliate_ios')) AS all_new_affiliate_customers,
                    count(DISTINCT invoice_id) FILTER (WHERE paid_day >= current_date - 30) AS Total_orders,
                    count(DISTINCT invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND user_type IN ('partner_app', 'partner_native')) AS Total_partner_orders,
                    count(DISTINCT invoice_id) FILTER (WHERE paid_day >= current_date - 30 AND user_type IN ('affiliate_android', 'affiliate_ios')) AS Total_affiliate_orders
                FROM xenlotravel.dim_channel_users
                WHERE paid_day >= current_date - 180
                GROUP BY paid_day
            ) frc2 ON frc1.paid_day = frc2.paid_day
            
            JOIN (
                -- Abandoned cart and gross metrics
                SELECT
                    reserved_at::DATE,
                    count(*) AS Total_Abandoned_cart,
                    count(*) FILTER (WHERE channel IN ('partner_app', 'partner_native')) AS Total_partner_Abandoned_cart,
                    count(*) FILTER (WHERE channel = 'b2b_affiliate') AS Total_affiliate_Abandoned_cart,
                    count(*) FILTER (WHERE booking_status NOT IN ('reservation-pending', 'reservation-failed')) AS Total_Gross,
                    count(*) FILTER (WHERE channel IN ('partner_app', 'partner_native') AND booking_status NOT IN ('reservation-pending', 'reservation-failed')) AS Total_partner_gross,
                    count(*) FILTER (WHERE channel = 'b2b_affiliate' AND booking_status NOT IN ('reservation-pending', 'reservation-failed')) AS Total_affiliate_gross
                FROM xenlotravel.dim_booking_status
                WHERE reserved_at::DATE >= current_date - 30
                GROUP BY reserved_at::DATE
            ) bd ON bd.reserved_at = frc1.paid_day
            
            JOIN (
                -- Ticket and revenue metrics
                SELECT
                    paid_date::DATE,
                    count(ticket_id) AS Total_tickets,
                    count(ticket_id) FILTER (WHERE user_type IN ('partner_app', 'partner_native')) AS Total_partner_tickets,
                    count(ticket_id) FILTER (WHERE user_type IN ('affiliate_android', 'affiliate_ios')) AS Total_affiliate_tickets,
                    sum(ticket_original_price - ticket_total_price) AS Total_costs,
                    sum(ticket_original_price - ticket_total_price) FILTER (WHERE user_type IN ('partner_app', 'partner_native')) AS Total_partner_costs,
                    sum(ticket_original_price - ticket_total_price) FILTER (WHERE user_type IN ('affiliate_android', 'affiliate_ios')) AS Total_affiliate_costs,
                    sum(ticket_total_price) AS Total_NMV,
                    sum(ticket_total_price) FILTER (WHERE user_type IN ('partner_app', 'partner_native')) AS Total_partner_NMV,
                    sum(ticket_total_price) FILTER (WHERE user_type IN ('affiliate_android', 'affiliate_ios')) AS Total_affiliate_NMV
                FROM xenlotravel.fact_bookings
                WHERE paid_date >= current_date - 30
                  AND product_type = 'flight'
                GROUP BY paid_date::DATE
            ) rev ON rev.paid_date = frc1.paid_day
        );

        GET DIAGNOSTICS affected_rows = ROW_COUNT;
    EXCEPTION
        WHEN OTHERS THEN
            affected_rows := -1;
            RAISE NOTICE '% % %', SQLERRM, SQLSTATE, 'Error occurred';
            INSERT INTO xenlotravel.etl_audit_log VALUES (
                timeofday()::TIMESTAMP, affected_rows, CONCAT(SQLERRM), 
                'update_channel_cannibalization_report', timeofday()::TIMESTAMP - start
            );
            RETURN affected_rows;
    END;
    
    RAISE NOTICE 'create table as FINISHED';
    DROP TABLE IF EXISTS channel_cannibalization_report;
    ALTER TABLE channel_cannibalization_report_temp RENAME TO channel_cannibalization_report;
    
    INSERT INTO xenlotravel.etl_audit_log VALUES (
        timeofday()::TIMESTAMP, affected_rows, NULL, 
        'update_channel_cannibalization_report', timeofday()::TIMESTAMP - start
    );
    RAISE NOTICE 'update_channel_cannibalization_report completed successfully at %', timeofday()::TIMESTAMP;
    RETURN affected_rows;
END;
$$;
