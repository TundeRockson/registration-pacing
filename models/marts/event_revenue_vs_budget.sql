-- Net revenue against budget for every edition; editions still on sale show progress so far.
-- Grain: one row per event.

with

-- imports

events as (

    select * from {{ ref('stg_events__events') }}

),

pacing_daily as (

    select * from {{ ref('event_pacing_daily') }}

),

latest as (

    select event_id, net_revenue, is_complete
    from pacing_daily
    qualify row_number() over (partition by event_id order by calendar_date desc) = 1

),

final as (

    select
        events.event_id,
        events.event_name,
        events.series,
        events.edition_year,
        events.start_date,
        not latest.is_complete as is_in_progress,
        latest.net_revenue,
        events.revenue_budget,
        case when latest.is_complete then latest.net_revenue - events.revenue_budget end as gap_to_budget,
        latest.net_revenue / events.revenue_budget as share_of_budget
    from events
    inner join latest
        on latest.event_id = events.event_id

)

select * from final
