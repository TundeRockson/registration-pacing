-- A projection may only learn from editions that had finished before the target went on sale.
-- Recomputes each target's curve sources and fails on any that started too late.

with

events as (

    select * from {{ ref('stg_events__events') }}

)

select target.event_id, prior.event_id as leaked_event_id
from events as target
inner join events as prior
    on prior.series = target.series
   and prior.start_date < target.start_date
   and prior.start_date >= target.registration_opens
inner join {{ ref('event_pace_projection') }} as projection
    on projection.event_id = target.event_id
where projection.curve_editions > (
    select count(*)
    from events as eligible
    where eligible.series = target.series
      and eligible.start_date < target.registration_opens
      and not eligible.is_virtual
)
