-- On each event's last tracked day, the running paid count must equal a direct count
-- of registrations paid and not cancelled by then.

with

last_day as (

    select event_id, max(calendar_date) as calendar_date
    from {{ ref('event_pacing_daily') }}
    group by 1

),

running as (

    select daily.event_id, daily.net_paid_registrants
    from {{ ref('event_pacing_daily') }} as daily
    inner join last_day
        on last_day.event_id = daily.event_id
       and last_day.calendar_date = daily.calendar_date

),

direct as (

    select
        registrations.event_id,
        count(*) filter (
            where registrations.paid_at::date <= last_day.calendar_date
              and not coalesce(registrations.cancelled_at::date <= last_day.calendar_date
                               and registrations.cancelled_at >= registrations.paid_at, false)
        ) as paid_count
    from {{ ref('stg_events__registrations') }} as registrations
    inner join last_day
        on last_day.event_id = registrations.event_id
    group by 1

)

select running.event_id, running.net_paid_registrants, direct.paid_count
from running
inner join direct
    on direct.event_id = running.event_id
where running.net_paid_registrants != direct.paid_count
