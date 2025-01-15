/*
-- Pattern: Non-Instant Booking Performance Analysis with Event Timing
-- Technology: PostgreSQL
-- Complexity: Advanced - Window Functions, Event Timing, Funnel Analysis
--
-- Description:
--   This analysis monitors the performance of non-instant (request-based) hotel 
--   bookings that require manual availability confirmation. The metrics include:
--   - Confirmation rates (properties that confirm vs reject availability)
--   - Average response times for availability checks
--   - Archived bookings (those that timeout without response)
--   - Overall conversion funnel for request-based bookings
--
-- Business Context:
--   Request-based bookings have longer conversion cycles and require property 
--   engagement. Understanding which properties have poor response rates helps 
--   with training and process improvement, and supports decisions about which 
--   properties should be upgraded to instant booking status.
--
-- Schema Dependencies:
--   - fact_bookings: Booking transactions
--   - dim_booking_events: Booking event timeline
--   - dim_hotels: Hotel reference data
--   - dim_booking_markers: Date-based filtering markers
*/

-- Daily Conversion Rates with Processing Time by Hotel/Room
SELECT 
    date,
    hotel_id,
    hotel_name,
    room_id,
    total_books,
    count_availability_confirmed,
    cr_confirmed,
    count_availability_rejected,
    cr_rejected,
    count_archived,
    cr_archived,
    total_books - (count_availability_confirmed + count_availability_rejected + count_archived) AS count_no_action,
    (total_books - (count_availability_confirmed + count_availability_rejected + count_archived)) / total_books AS cr_no_action,
    average_cs_action_time,
    average_pending_time
FROM (
    SELECT 
        date,
        hotel_id,
        hotel_name,
        room_id,
        count(*) AS total_books,
        count(*) FILTER (WHERE last_event IN ('availability_confirmed', 'fulfilled', 'payment_verified')) AS count_availability_confirmed,
        count(*) FILTER (WHERE last_event IN ('availability_confirmed', 'fulfilled', 'payment_verified'))::DOUBLE PRECISION / count(*) AS cr_confirmed,
        count(*) FILTER (WHERE last_event = 'availability_rejected') AS count_availability_rejected,
        count(*) FILTER (WHERE last_event = 'availability_rejected')::DOUBLE PRECISION / count(*) AS cr_rejected,
        count(*) FILTER (WHERE eta_from_pending >= '30 MINUTE') AS count_archived,
        count(*) FILTER (WHERE eta_from_pending >= '30 MINUTE')::DOUBLE PRECISION / count(*) AS cr_archived,
        coalesce(avg(eta), '0'::INTERVAL) AS average_cs_action_time,
        coalesce(avg(eta_from_pending), '0'::INTERVAL) AS average_pending_time
    FROM (
        SELECT *
        FROM (
            SELECT 
                booking_events.registered_date::DATE AS date,
                booking_events.booking_id,
                booking.random_id,
                booking.hotel_id,
                hotel.hotel_name,
                booking_detail.room_id,
                booking.booking_type,
                -- Time from first action to final status
                (max(CASE WHEN event_type IN ('availability_confirmed', 'availability_rejected', 'payment_on', 'payment_verified', 'fulfilled') 
                    THEN event_timestamp END) OVER (PARTITION BY booking_events.booking_id) -
                 min(CASE WHEN event_type IN ('availability_confirmed', 'availability_rejected', 'payment_on') 
                    THEN event_timestamp END) OVER (PARTITION BY booking_events.booking_id)) AS eta,
                -- Time from pending to final status
                (max(event_timestamp) OVER (PARTITION BY booking_events.booking_id) -
                 min(CASE WHEN event_type IN ('availability_pending') THEN event_timestamp END) OVER (PARTITION BY booking_events.booking_id)) AS eta_from_pending,
                -- Last event for each booking
                first_value(event_type) OVER (PARTITION BY booking_events.booking_id ORDER BY update_date DESC) AS last_event,
                first_value(update_date) OVER (PARTITION BY booking_events.booking_id ORDER BY update_date DESC) AS last_event_timestamp,
                row_number() OVER (PARTITION BY booking_events.booking_id ORDER BY update_date DESC) AS rn
            FROM (
                SELECT registered_date, booking_id, event_type, event_timestamp, update_date
                FROM xenlotravel.dim_booking_events
                WHERE event_id >= (
                    SELECT min(event_id)
                    FROM xenlotravel.dim_booking_markers
                    WHERE product_type = 'hotel'
                      AND marker_type = 'booking_event_id'
                      AND marker_date >= '2024-06-19'
                )
            ) AS booking_events
            INNER JOIN (
                SELECT booking_id, random_id, hotel_id, booking_type
                FROM xenlotravel.fact_bookings
                WHERE booking_type = 'request_based'
                  AND booking_id >= (
                    SELECT min(booking_id)
                    FROM xenlotravel.dim_booking_markers
                    WHERE product_type = 'hotel'
                      AND marker_type = 'booking_id'
                      AND marker_date >= '2024-06-19'
                )
            ) AS booking ON booking_events.booking_id = booking.booking_id
            INNER JOIN (
                SELECT booking_id, room_id
                FROM xenlotravel.dim_booking_details
                WHERE booking_id >= (
                    SELECT min(booking_id)
                    FROM xenlotravel.dim_booking_markers
                    WHERE product_type = 'hotel'
                      AND marker_type = 'booking_id'
                      AND marker_date >= '2024-06-19'
                )
            ) AS booking_detail ON booking_detail.booking_id = booking.booking_id
            LEFT JOIN (SELECT hotel_id, hotel_name FROM xenlotravel.dim_hotels) hotel ON booking.hotel_id = hotel.hotel_id
        ) sub
        WHERE rn = 1
    ) sub2
    GROUP BY date, hotel_id, hotel_name, room_id, booking_type
) noninstant;


-- Aggregate Request-Based Booking Funnel Statistics
SELECT 
    request_books_count,
    confirmed,
    availability_confirmed,
    availability_reject,
    availability_pending,
    payment_on,
    payment_verified,
    archived,
    unsuccessful,
    confirmed - (availability_confirmed + availability_reject + archived) AS no_action,
    availability_confirmed_rate,
    availability_reject_rate,
    payment_verified_rate,
    (confirmed - (availability_confirmed + availability_reject + archived))::FLOAT / confirmed AS no_action_rate,
    availability_from_confirmed_avg_time
FROM (
    SELECT 
        count(booking_id) AS request_books_count,
        count(user_confirmed_info_time) AS confirmed,
        count(availability_confirmed_time) AS availability_confirmed,
        count(availability_rejected_time) AS availability_reject,
        count(availability_pending_time) AS availability_pending,
        count(payment_on_time) AS payment_on,
        count(payment_verified_time) AS payment_verified,
        count(*) FILTER (WHERE max_update_date - payment_on_time >= '30 MINUTE') AS archived,
        count(booking_id) - count(payment_verified_time) AS unsuccessful,
        count(availability_confirmed_time)::FLOAT / nullif(count(user_confirmed_info_time), 0) AS availability_confirmed_rate,
        count(availability_rejected_time)::FLOAT / nullif(count(user_confirmed_info_time), 0) AS availability_reject_rate,
        count(payment_verified_time)::FLOAT / nullif(count(user_confirmed_info_time), 0) AS payment_verified_rate,
        avg(availability_confirmed_time - user_confirmed_info_time) AS availability_from_confirmed_avg_time
    FROM (
        SELECT 
            booking.booking_id,
            booking.registered_date,
            booking.state,
            max(CASE WHEN event_type = 'draft' THEN booking_events.update_date ELSE NULL END) AS draft_time,
            max(CASE WHEN event_type = 'user_confirmed_info' THEN booking_events.update_date ELSE NULL END) AS user_confirmed_info_time,
            max(CASE WHEN event_type = 'availability_confirmed' THEN booking_events.update_date ELSE NULL END) AS availability_confirmed_time,
            max(CASE WHEN event_type = 'availability_rejected' THEN booking_events.update_date ELSE NULL END) AS availability_rejected_time,
            max(CASE WHEN event_type = 'availability_pending' THEN booking_events.update_date ELSE NULL END) AS availability_pending_time,
            max(CASE WHEN event_type = 'trash' THEN booking_events.update_date ELSE NULL END) AS trash_time,
            max(CASE WHEN event_type = 'payment_on' THEN booking_events.update_date ELSE NULL END) AS payment_on_time,
            max(CASE WHEN event_type = 'payment_verified' THEN booking_events.update_date ELSE NULL END) AS payment_verified_time,
            max(CASE WHEN event_type = 'avail_expired' THEN booking_events.update_date ELSE NULL END) AS avail_expired_time,
            max(booking_events.update_date) AS max_update_date
        FROM xenlotravel.fact_bookings booking
        LEFT JOIN xenlotravel.dim_booking_events booking_events ON booking.booking_id = booking_events.booking_id
        WHERE booking_type = 'request_based'
          AND booking.booking_id >= 17201518
          AND booking.registered_date::DATE BETWEEN '2024-06-25' AND '2024-06-30'
          AND hotel_id != 1  -- Exclude test hotel
        GROUP BY booking.booking_id, booking.registered_date, booking.state, reservation_type
        ORDER BY booking.booking_id
    ) t
) t2;
