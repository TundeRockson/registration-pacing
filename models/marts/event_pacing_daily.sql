-- Running paid registrants and revenue for every event, every day it was on sale.
-- Completed events also carry their final count, so each day can be read as a share of the final.
-- Grain: one row per event per day.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

event_days as (

    select * from {{ ref('int_event_days') }}

),

movements as (

    select * from {{ ref('int_registration_movements') }}

),

daily_movements as (

    select
        event_id,
        movement_date,
        sum(paid_change) as paid_change,
        sum(revenue_change) as revenue_change,
        count(*) filter (where movement = 'paid') as new_paid,
        count(*) filter (where movement = 'registered') as new_registrations
    from movements
    group by 1, 2

),

running as (

    select
        event_days.event_id,
        event_days.calendar_date,
        event_days.days_out,
        event_days.weeks_out,
        coalesce(daily_movements.new_registrations, 0) as new_registrations,
        coalesce(daily_movements.new_paid, 0) as new_paid,
        sum(coalesce(daily_movements.paid_change, 0)) over event_to_date as net_paid_registrants,
        sum(coalesce(daily_movements.revenue_change, 0)) over event_to_date as net_revenue,
        avg(coalesce(daily_movements.new_paid, 0)) over (
            partition by event_days.event_id order by event_days.calendar_date
            rows between 6 preceding and current row
        ) as new_paid_7_day_avg
    from event_days
    left join daily_movements
        on daily_movements.event_id = event_days.event_id
       and daily_movements.movement_date = event_days.calendar_date
    window event_to_date as (partition by event_days.event_id order by event_days.calendar_date)

),

finals as (

    select event_id, net_paid_registrants as final_paid_registrants
    from running
    where days_out = 0

),

final as (

    select
        running.event_id,
        events.event_name,
        events.series,
        events.edition_year,
        running.calendar_date,
        running.days_out,
        running.weeks_out,
        running.new_registrations,
        running.new_paid,
        running.new_paid_7_day_avg,
        running.net_paid_registrants,
        running.net_revenue,
        events.attendance_target,
        finals.final_paid_registrants,
        running.net_paid_registrants / nullif(finals.final_paid_registrants, 0) as share_of_final,
        finals.event_id is not null as is_complete,
        not events.is_virtual as is_comparable
    from running
    inner join events
        on events.event_id = running.event_id
    left join finals
        on finals.event_id = running.event_id

)

select * from final
