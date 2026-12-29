-- Paid registrants for each event on sale and its last edition at the same day out,
-- by region and by whether the person or their organization has come before.
-- Shows where this year's gap to last year comes from.
-- Grain: one row per event on sale, edition, region and returning status.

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

pace_summary as (

    select * from {{ ref('event_pace_summary') }}

),

paid as (

    select
        registrations.registration_id,
        registrations.attendee_id,
        registrations.paid_at,
        registrations.cancelled_at,
        events.event_id,
        events.series,
        events.edition_year,
        events.start_date,
        attendees.organization,
        attendees.region
    from registrations
    inner join events
        on events.event_id = registrations.event_id
    inner join attendees
        on attendees.attendee_id = registrations.attendee_id
    where registrations.paid_at is not null

),

-- the two editions compared, at the day out the event on sale has reached
compared as (

    select
        pace_summary.event_id as on_sale_event_id,
        case when paid.event_id = pace_summary.event_id then 'this_edition' else 'last_edition' end as edition,
        paid.*
    from pace_summary
    inner join paid
        on paid.series = pace_summary.series
       and paid.edition_year in (extract(year from pace_summary.start_date), extract(year from pace_summary.start_date) - 1)
    where paid.paid_at::date <= paid.start_date - pace_summary.days_out::int
      and not coalesce(paid.cancelled_at::date <= paid.start_date - pace_summary.days_out::int
                       and paid.cancelled_at >= paid.paid_at, false)

),

history as (

    select distinct series, edition_year, attendee_id, organization
    from paid
    where cancelled_at is null

),

labelled as (

    select
        compared.*,
        case
            when exists (
                select 1 from history
                where history.series = compared.series
                  and history.edition_year < compared.edition_year
                  and history.attendee_id = compared.attendee_id
            ) then 'Returning attendee'
            when exists (
                select 1 from history
                where history.series = compared.series
                  and history.edition_year < compared.edition_year
                  and history.organization = compared.organization
            ) then 'New attendee, returning organization'
            else 'New organization'
        end as returning_status
    from compared

),

final as (

    select
        on_sale_event_id as event_id,
        region,
        returning_status,
        count(*) filter (where edition = 'this_edition') as paid_this_edition,
        count(*) filter (where edition = 'last_edition') as paid_last_edition,
        count(*) filter (where edition = 'this_edition') - count(*) filter (where edition = 'last_edition') as change_vs_last_edition
    from labelled
    group by 1, 2, 3

)

select * from final
