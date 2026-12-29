-- Every day each event was on sale, from registration opening to the start date (or today).
-- Grain: one row per event per day.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

days as (

    select
        events.event_id,
        sale_days.day::date as calendar_date
    from events
    cross join lateral generate_series(
        events.registration_opens,
        least(events.start_date, {{ as_of_date() }}),
        interval 1 day
    ) as sale_days (day)

),

final as (

    select
        days.event_id,
        days.calendar_date,
        date_diff('day', days.calendar_date, events.start_date) as days_out,
        -- week 0 is the final week before the doors open
        floor(date_diff('day', days.calendar_date, events.start_date) / 7)::int as weeks_out
    from days
    inner join events
        on events.event_id = days.event_id

)

select * from final
