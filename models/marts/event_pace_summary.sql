-- Where each event still on sale stands today: the numbers the events team opens first.
-- Grain: one row per event still on sale.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

projection as (

    select * from {{ ref('event_pace_projection') }}

),

pacing_daily as (

    select * from {{ ref('event_pacing_daily') }}

),

today as (

    select *
    from projection
    where calendar_date = {{ as_of_date() }}
      and not is_complete

),

last_7_days as (

    select
        event_id,
        sum(new_paid) as new_paid_last_7_days
    from pacing_daily
    where calendar_date > {{ as_of_date() }} - interval 7 day
    group by 1

),

final as (

    select
        today.event_id,
        today.event_name,
        today.series,
        events.start_date,
        today.days_out,
        today.weeks_out,
        today.net_paid_registrants,
        today.attendance_target,
        today.net_paid_registrants / today.attendance_target as share_of_target,
        today.last_edition_paid,
        today.change_vs_last_edition,
        today.change_vs_last_edition / nullif(today.last_edition_paid, 0) as pct_change_vs_last_edition,
        today.net_revenue,
        today.last_edition_revenue,
        last_7_days.new_paid_last_7_days,
        today.projected_final,
        today.projected_final_low,
        today.projected_final_high,
        case
            when today.projected_final is null then 'Not enough history'
            when today.projected_final >= today.attendance_target then 'On pace'
            when today.projected_final >= today.attendance_target * (1 - {{ var('close_to_target_pct') }}) then 'Close'
            else 'Behind'
        end as pace_status
    from today
    inner join events
        on events.event_id = today.event_id
    left join last_7_days
        on last_7_days.event_id = today.event_id

)

select * from final
