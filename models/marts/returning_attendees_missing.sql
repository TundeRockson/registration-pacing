-- People who paid for the last edition of a series but haven't registered for the one on sale now.
-- The list the events team works through to close the gap.
-- Grain: one row per event on sale and missing attendee.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

registrations as (

    select * from {{ ref('stg_events__registrations') }}

),

attendees as (

    select * from {{ ref('stg_events__attendees') }}

),

on_sale as (

    select *
    from events
    where start_date > {{ as_of_date() }}
      and registration_opens <= {{ as_of_date() }}

),

paid_attendance as (

    select
        registrations.attendee_id,
        events.series,
        events.edition_year,
        events.event_id
    from registrations
    inner join events
        on events.event_id = registrations.event_id
    where registrations.paid_at is not null
      and registrations.cancelled_at is null

),

editions_attended as (

    select
        attendee_id,
        series,
        count(*) as editions_attended,
        max(edition_year) as last_attended_year
    from paid_attendance
    group by 1, 2

),

missing as (

    select
        on_sale.event_id,
        on_sale.event_name,
        on_sale.series,
        last_time.attendee_id
    from on_sale
    inner join paid_attendance as last_time
        on last_time.series = on_sale.series
       and last_time.edition_year = on_sale.edition_year - 1
    where not exists (
        select 1
        from registrations
        where registrations.event_id = on_sale.event_id
          and registrations.attendee_id = last_time.attendee_id
    )

),

final as (

    select
        missing.event_id,
        missing.event_name,
        missing.attendee_id,
        attendees.first_name,
        attendees.last_name,
        attendees.organization,
        editions_attended.editions_attended,
        editions_attended.last_attended_year
    from missing
    inner join attendees
        on attendees.attendee_id = missing.attendee_id
    inner join editions_attended
        on editions_attended.attendee_id = missing.attendee_id
       and editions_attended.series = missing.series

)

select * from final
