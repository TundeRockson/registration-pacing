-- Paid registrants by ticket type for each event on sale, against its last edition at the same day out.
-- Grain: one row per event on sale per ticket type.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

registrations as (

    select * from {{ ref('stg_events__registrations') }}

),

on_sale as (

    select
        *,
        date_diff('day', {{ as_of_date() }}, start_date)::int as days_out_today
    from events
    where start_date > {{ as_of_date() }}
      and registration_opens <= {{ as_of_date() }}

),

-- paid and not cancelled, as of a given number of days before an event
paid_as_of as (

    select
        on_sale.event_id as on_sale_event_id,
        case when events.event_id = on_sale.event_id then 'this_edition' else 'last_edition' end as edition,
        registrations.ticket_type,
        count(*) as paid_registrants
    from on_sale
    inner join events
        on events.series = on_sale.series
       and events.edition_year in (on_sale.edition_year, on_sale.edition_year - 1)
    inner join registrations
        on registrations.event_id = events.event_id
    where registrations.paid_at::date <= events.start_date - on_sale.days_out_today::int
      and not coalesce(registrations.cancelled_at::date <= events.start_date - on_sale.days_out_today::int
                       and registrations.cancelled_at >= registrations.paid_at, false)
    group by 1, 2, 3

),

pivoted as (

    select
        on_sale_event_id as event_id,
        ticket_type,
        sum(paid_registrants) filter (where edition = 'this_edition') as paid_registrants,
        sum(paid_registrants) filter (where edition = 'last_edition') as last_edition_paid
    from paid_as_of
    group by 1, 2

),

final as (

    select
        pivoted.event_id,
        on_sale.event_name,
        pivoted.ticket_type,
        coalesce(pivoted.paid_registrants, 0) as paid_registrants,
        coalesce(pivoted.last_edition_paid, 0) as last_edition_paid,
        coalesce(pivoted.paid_registrants, 0) - coalesce(pivoted.last_edition_paid, 0) as change_vs_last_edition,
        coalesce(pivoted.paid_registrants, 0) / sum(coalesce(pivoted.paid_registrants, 0)) over (partition by pivoted.event_id)
            as share_of_paid
    from pivoted
    inner join on_sale
        on on_sale.event_id = pivoted.event_id

)

select * from final
