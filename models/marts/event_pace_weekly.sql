-- Week by week view of each event on sale: paid so far, the target for that week, last edition,
-- and the projected range for the weeks still ahead.
-- Target for a week = final target x the median share recent editions had reached by then.
-- Grain: one row per event on sale per week out.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

pacing_daily as (

    select * from {{ ref('event_pacing_daily') }}

),

pace_summary as (

    select * from {{ ref('event_pace_summary') }}

),

on_sale as (

    select
        pace_summary.*,
        events.registration_opens,
        events.edition_year
    from pace_summary
    inner join events
        on events.event_id = pace_summary.event_id

),

-- each week's snapshot day; the current week is read as of today
weeks as (

    select
        on_sale.event_id,
        week_numbers.weeks_out,
        case
            when week_numbers.weeks_out = on_sale.weeks_out then on_sale.days_out
            else week_numbers.weeks_out * 7
        end as days_out,
        week_numbers.weeks_out = on_sale.weeks_out as is_current_week,
        week_numbers.weeks_out < on_sale.weeks_out as is_future
    from on_sale
    cross join range(0, 27) as week_numbers (weeks_out)
    where week_numbers.weeks_out * 7 <= date_diff('day', on_sale.registration_opens, on_sale.start_date)

),

prior_editions as (

    select
        on_sale.event_id,
        prior.event_id as prior_event_id,
        row_number() over (partition by on_sale.event_id order by prior.start_date desc) as editions_back
    from on_sale
    inner join events as prior
        on prior.series = on_sale.series
       and prior.start_date < on_sale.registration_opens
       and not prior.is_virtual

),

curve as (

    select
        weeks.event_id,
        weeks.weeks_out,
        median(prior_days.share_of_final) as median_share
    from weeks
    inner join prior_editions
        on prior_editions.event_id = weeks.event_id
       and prior_editions.editions_back <= {{ var('curve_editions') }}
    inner join pacing_daily as prior_days
        on prior_days.event_id = prior_editions.prior_event_id
       and prior_days.days_out = weeks.days_out
    group by 1, 2

),

joined as (

    select
        weeks.*,
        on_sale.event_name,
        on_sale.attendance_target,
        case when not weeks.is_future then actual.net_paid_registrants end as paid_to_date,
        last_edition.net_paid_registrants as last_edition_paid,
        curve.median_share,
        round(on_sale.attendance_target * curve.median_share) as target_to_date,
        case when weeks.is_future then round(on_sale.projected_final * curve.median_share) end as projected,
        case when weeks.is_future then round(on_sale.projected_final_low * curve.median_share) end as projected_low,
        case when weeks.is_future then round(on_sale.projected_final_high * curve.median_share) end as projected_high
    from weeks
    inner join on_sale
        on on_sale.event_id = weeks.event_id
    left join pacing_daily as actual
        on actual.event_id = weeks.event_id
       and actual.days_out = weeks.days_out
    left join pacing_daily as last_edition
        on last_edition.series = on_sale.series
       and last_edition.edition_year = on_sale.edition_year - 1
       and last_edition.days_out = weeks.days_out
    left join curve
        on curve.event_id = weeks.event_id
       and curve.weeks_out = weeks.weeks_out

),

final as (

    select
        event_id,
        event_name,
        weeks_out,
        days_out,
        is_current_week,
        is_future,
        paid_to_date,
        paid_to_date - lead(paid_to_date) over (partition by event_id order by weeks_out) as new_paid_in_week,
        target_to_date,
        paid_to_date / nullif(target_to_date, 0) as pace_vs_target,
        median_share as typical_share_of_final,
        last_edition_paid,
        paid_to_date - last_edition_paid as change_vs_last_edition,
        projected,
        projected_low,
        projected_high
    from joined

)

select * from final
