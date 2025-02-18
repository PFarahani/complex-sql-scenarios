/*
-- Pattern: A/B Test ETL with First-Time vs Returning User Segmentation
-- Technology: PostgreSQL (ETL Function)
-- Complexity: Expert - ETL Function, User Segmentation, Experiment Analysis
--
-- Description:
--   This ETL function creates a daily analysis comparing conversion rates across 
--   experiment cohorts, segmented by:
--   - First-time vs returning users
--   - Payment gateway selection
--   - Different experiment groups
--
-- Business Context:
--   A/B testing payment options requires careful segmentation to avoid confounding 
--   factors. First-time users behave differently from returning users, so this ETL 
--   separates the analysis to provide cleaner experiment results.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions with payment info
--   - dim_experiment_users: User experiment assignment
--   - etl_audit_log: ETL execution logging table
*/

CREATE OR REPLACE FUNCTION update_payment_ab_test_analysis() RETURNS INTEGER
    LANGUAGE plpgsql
AS $$
DECLARE
    affected_rows INTEGER   := 0;
    start         TIMESTAMP := now();
BEGIN
    BEGIN
        RAISE NOTICE 'create table payment_ab_test_analysis_temp as STARTED at %', timeofday()::TIMESTAMP;

        CREATE TABLE payment_ab_test_analysis_temp AS (
            SELECT 
                date,
                -- Control group metrics
                control_first_payment_on,
                control_first_payment_verified_other_gateways,
                control_first_payment_verified_partner,
                (control_first_payment_verified_other_gateways + control_first_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(control_first_payment_on, 0) AS control_first_cr,
                control_returning_payment_on,
                control_returning_payment_verified_other_gateways,
                control_returning_payment_verified_partner,
                (control_returning_payment_verified_other_gateways + control_returning_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(control_returning_payment_on, 0) AS control_returning_cr,
                
                -- Variant A experiment group
                variant_a_first_payment_on,
                variant_a_first_payment_verified_other_gateways,
                variant_a_first_payment_verified_partner,
                (variant_a_first_payment_verified_other_gateways + variant_a_first_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(variant_a_first_payment_on, 0) AS variant_a_first_cr,
                variant_a_returning_payment_on,
                variant_a_returning_payment_verified_other_gateways,
                variant_a_returning_payment_verified_partner,
                (variant_a_returning_payment_verified_other_gateways + variant_a_returning_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(variant_a_returning_payment_on, 0) AS variant_a_returning_cr,
                (variant_a_first_payment_on)::DOUBLE PRECISION /
                    nullif((variant_a_first_payment_on + variant_a_returning_payment_on), 0) AS variant_a_uplift,
                
                -- Variant B experiment group
                variant_b_first_payment_on,
                variant_b_first_payment_verified_other_gateways,
                variant_b_first_payment_verified_partner,
                (variant_b_first_payment_verified_other_gateways + variant_b_first_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(variant_b_first_payment_on, 0) AS variant_b_first_cr,
                variant_b_returning_payment_on,
                variant_b_returning_payment_verified_other_gateways,
                variant_b_returning_payment_verified_partner,
                (variant_b_returning_payment_verified_other_gateways + variant_b_returning_payment_verified_partner)::DOUBLE PRECISION /
                    nullif(variant_b_returning_payment_on, 0) AS variant_b_returning_cr,
                (variant_b_first_payment_on)::DOUBLE PRECISION /
                    nullif((variant_b_first_payment_on + variant_b_returning_payment_on), 0) AS variant_b_uplift

            FROM (
                SELECT 
                    registered_date::DATE AS date,
                    -- Control group (no experiment)
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NULL AND experiment IS NULL) AS control_first_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NULL AND experiment IS NULL) AS control_first_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NULL AND experiment IS NULL) AS control_first_payment_verified_partner,
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NOT NULL AND experiment IS NULL) AS control_returning_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NOT NULL AND experiment IS NULL) AS control_returning_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NOT NULL AND experiment IS NULL) AS control_returning_payment_verified_partner,
                    
                    -- Variant A experiment
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NULL AND experiment = 'variant_a') AS variant_a_first_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NULL AND experiment = 'variant_a') AS variant_a_first_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NULL AND experiment = 'variant_a') AS variant_a_first_payment_verified_partner,
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NOT NULL AND experiment = 'variant_a') AS variant_a_returning_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NOT NULL AND experiment = 'variant_a') AS variant_a_returning_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NOT NULL AND experiment = 'variant_a') AS variant_a_returning_payment_verified_partner,
                    
                    -- Variant B experiment
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NULL AND experiment = 'variant_b') AS variant_b_first_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NULL AND experiment = 'variant_b') AS variant_b_first_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NULL AND experiment = 'variant_b') AS variant_b_first_payment_verified_partner,
                    count(DISTINCT booking_id) FILTER (WHERE payment_on = 1 AND prev_activity IS NOT NULL AND experiment = 'variant_b') AS variant_b_returning_payment_on,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway <> 'partner_pay' AND prev_activity IS NOT NULL AND experiment = 'variant_b') AS variant_b_returning_payment_verified_other_gateways,
                    count(DISTINCT booking_id) FILTER (WHERE payment_verified = 1 AND payment_gateway = 'partner_pay' AND prev_activity IS NOT NULL AND experiment = 'variant_b') AS variant_b_returning_payment_verified_partner
                    
                FROM (
                    SELECT 
                        booking_id,
                        payment_on,
                        payment_verified,
                        registered_date,
                        lag(registered_date::DATE) OVER (PARTITION BY phone_number ORDER BY registered_date) AS prev_activity,
                        phone_number,
                        experiment,
                        payment_gateway
                    FROM (
                        SELECT 
                            *,
                            -- Normalize phone number format
                            CASE
                                WHEN left(user_phone, 1) = '0' THEN concat('1', substring(user_phone, 2))
                                WHEN left(user_phone, 2) = '+1' THEN substring(user_phone, 2)
                                WHEN left(user_phone, 1) = '9' THEN concat('1', user_phone)
                                ELSE user_phone 
                            END AS phone_number,
                            row_number() OVER (
                                PARTITION BY concat(user_phone, ' ', registered_date::DATE) 
                                ORDER BY registered_date
                            ) AS rn
                        FROM xenlotravel.fact_bookings
                        WHERE registered_date::DATE >= '2024-06-09'
                          AND payment_on <> 0
                    ) bookings
                    LEFT JOIN (
                        -- Experiment assignment from segmentation
                        SELECT 
                            CASE
                                WHEN left(identifier, 1) = '0' THEN concat('1', substring(identifier, 2))
                                WHEN left(identifier, 2) = '+1' THEN substring(identifier, 2)
                                WHEN left(identifier, 1) = '9' THEN concat('1', identifier)
                                ELSE identifier
                            END AS phone,
                            CASE
                                WHEN segment_id = 203 THEN 'variant_b'
                                WHEN segment_id = 204 THEN 'variant_a'
                            END AS experiment
                        FROM xenlotravel.dim_experiment_users
                        WHERE segment_id IN (203, 204)
                    ) users ON bookings.phone_number = users.phone
                    WHERE registered_date >= '2024-06-09'
                ) sub
                GROUP BY registered_date::DATE
            ) calc
        );

        GET DIAGNOSTICS affected_rows = ROW_COUNT;
    EXCEPTION
        WHEN OTHERS THEN
            affected_rows := -1;
            RAISE NOTICE '% % %', SQLERRM, SQLSTATE, 'Error occurred';
            INSERT INTO xenlotravel.etl_audit_log VALUES (
                timeofday()::TIMESTAMP, affected_rows, concat(SQLERRM), 
                'update_payment_ab_test_analysis', timeofday()::TIMESTAMP - start
            );
            RETURN affected_rows;
    END;
    
    RAISE NOTICE 'create table as payment_ab_test_analysis_temp FINISHED';
    DROP TABLE IF EXISTS payment_ab_test_analysis CASCADE;
    ALTER TABLE payment_ab_test_analysis_temp RENAME TO payment_ab_test_analysis;

    INSERT INTO xenlotravel.etl_audit_log VALUES (
        timeofday()::TIMESTAMP, affected_rows, NULL, 
        'update_payment_ab_test_analysis', timeofday()::TIMESTAMP - start
    );
    RAISE NOTICE 'update_payment_ab_test_analysis completed successfully at %', timeofday()::TIMESTAMP;
    RETURN affected_rows;
END;
$$;
