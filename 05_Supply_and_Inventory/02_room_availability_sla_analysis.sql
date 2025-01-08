/*
-- Pattern: Room Availability SLA Analysis with Calendar Integration
-- Technology: PostgreSQL
-- Complexity: Advanced - Calendar Integration, Occupancy Calculations, Seasonality
--
-- Description:
--   This query analyzes historical room availability data including:
--   - Service Level Agreement (SLA) metrics - percentage of time at 100% availability
--   - Penetration rate (rooms offered vs hotel capacity)
--   - Occupancy trends correlated with holidays and day-of-week patterns
--
-- Business Context:
--   Revenue managers need to monitor availability patterns to optimize inventory 
--   allocation and identify potential revenue opportunities. Understanding how 
--   availability varies by day of week, season, and holidays helps with pricing 
--   and inventory decisions.
--
-- Schema Dependencies:
--   - dim_rooms_historical: Historical room availability snapshots
--   - dim_holidays: Holiday calendar
--   - dim_calendar: Calendar dimension with weekday info
*/

SELECT 
    cal.year,
    room_data.*,
    CASE
        WHEN vacation.holiday IS NOT NULL THEN 1
        ELSE 0 
    END AS is_holiday,
    CASE
        WHEN cal.weekday IN (6, 0, 5) THEN 1  -- Weekend (Fri, Sat, Sun)
        WHEN cal.weekday IN (1, 2) THEN 2     -- Early week (Mon, Tue)
        WHEN cal.weekday IN (3, 4) THEN 3     -- Mid week (Wed, Thu)
    END AS week_day_type,
    cal.quarter,
    cal.month
FROM (
    SELECT DISTINCT 
        availability_date::DATE AS date_from,
        room_id,
        room_type_name,
        room_title,
        hotel_id,
        hotel_name,
        city_name,
        -- Handle data quality: booked rooms shouldn't exceed total rooms
        CASE
            WHEN total_rooms < booked_rooms
            THEN booked_rooms
            ELSE total_rooms 
        END AS total_room,
        booked_rooms AS booked_room,
        -- SLA 100%: Flag when fully booked
        CASE
            WHEN booked_rooms / nullif(
                CASE
                    WHEN total_rooms < booked_rooms
                    THEN booked_rooms
                    ELSE total_rooms 
                END, 0
            ) = 1 THEN 1
            ELSE 0 
        END AS sla_100,
        -- Occupancy rate calculation
        coalesce(
            booked_rooms / nullif(
                CASE
                    WHEN total_rooms < booked_rooms
                    THEN booked_rooms
                    ELSE total_rooms 
                END, 0
            ), 0
        ) AS sla,
        -- Zero penetration flag
        CASE
            WHEN (
                CASE
                    WHEN total_rooms < booked_rooms
                    THEN booked_rooms
                    ELSE total_rooms 
                END
            ) = 0 THEN 1
            ELSE 0 
        END AS penetration_0
    FROM xenlotravel.dim_rooms_historical
    WHERE availability_date::DATE BETWEEN '2021-01-01' AND current_date
) room_data
LEFT JOIN xenlotravel.dim_holidays vacation ON room_data.date_from = vacation.holiday_date
LEFT JOIN xenlotravel.dim_calendar cal ON room_data.date_from = cal.date
ORDER BY date_from DESC;
