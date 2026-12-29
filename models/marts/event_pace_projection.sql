-- Projects each event's final paid count from where it stands at a given point before the doors open.
-- The pacing curve: what share of their final count recent comparable editions of the same series
-- had reached by the same day out. Projected final = paid so far / median share,
-- with a range from the slowest and fastest of those editions.
-- Only editions that finished before the event started are used, so past rows are honest backtests.
-- Grain: one row per event per weekly snapshot (plus today, for events still on sale).

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

pacing_daily as (

    select * from {{ ref('event_pacing_daily') }}

),

snapshots as (

    select *
    from pacing_daily
    where days_out % 7 = 0
       or calendar_date = {{ as_of_date() }}

),

prior_editions as (

    select
        target.event_id,
        prior.event_id as prior_event_id,
        row_number() over (partition by target.event_id order by prior.start_date desc) as editions_back
    from events as target
    inner join events as prior
        on prior.series = target.series
       and prior.start_date < target.start_date
       and not prior.is_virtual
       -- finished before the target opened for sale, so the forecast could have known it
       and prior.start_date < target.registration_opens

),

curve as (

    select
        snapshots.event_id,
        snapshots.days_out,
        count(*) as curve_editions,
        median(prior_days.share_of_final) as median_share,
        min(prior_days.share_of_final) as low_share,
        max(prior_days.share_of_final) as high_share
    from snapshots
    inner join prior_editions
        on prior_editions.event_id = snapshots.event_id
       and prior_editions.editions_back <= {{ var('curve_editions') }}
    inner join pacing_daily as prior_days
        on prior_days.event_id = prior_editions.prior_event_id
       and prior_days.days_out = snapshots.days_out
    group by 1, 2

),

last_edition as (

    select
        snapshots.event_id,
        snapshots.days_out,
        previous.net_paid_registrants as last_edition_paid,
        previous.net_revenue as last_edition_revenue,
        previous.final_paid_registrants as last_edition_final
    from snapshots
    inner join pacing_daily as previous
        on previous.series = snapshots.series
       and previous.edition_year = snapshots.edition_year - 1
       and previous.days_out = snapshots.days_out

),

projected as (

    select
        snapshots.*,
        curve.curve_editions,
        curve.median_share,
        round(snapshots.net_paid_registrants / nullif(curve.median_share, 0)) as projected_final,
        round(snapshots.net_paid_registrants / nullif(curve.high_share, 0)) as projected_final_low,
        round(snapshots.net_paid_registrants / nullif(curve.low_share, 0)) as projected_final_high,
        last_edition.last_edition_paid,
        last_edition.last_edition_revenue,
        last_edition.last_edition_final
    from snapshots
    left join curve
        on curve.event_id = snapshots.event_id
       and curve.days_out = snapshots.days_out
    left join last_edition
        on last_edition.event_id = snapshots.event_id
       and last_edition.days_out = snapshots.days_out

),

final as (

    select
        event_id,
        event_name,
        series,
        edition_year,
        calendar_date,
        days_out,
        weeks_out,
        is_complete,
        is_comparable,
        net_paid_registrants,
        net_revenue,
        attendance_target,
        last_edition_paid,
        net_paid_registrants - last_edition_paid as change_vs_last_edition,
        last_edition_revenue,
        last_edition_final,
        curve_editions,
        median_share,
        -- a curve from fewer than three editions is too thin to trust
        case when curve_editions >= 3 then projected_final end as projected_final,
        case when curve_editions >= 3 then projected_final_low end as projected_final_low,
        case when curve_editions >= 3 then projected_final_high end as projected_final_high,
        final_paid_registrants,
        case when curve_editions >= 3 and is_complete
             then abs(projected_final - final_paid_registrants) / final_paid_registrants end as abs_pct_error,
        case when curve_editions >= 3 and is_complete
             then final_paid_registrants between projected_final_low and projected_final_high end as final_within_range
    from projected

)

select * from final
