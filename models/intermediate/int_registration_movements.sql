-- Each registration's effect on the paid count and revenue, on the day it happened.
-- A payment adds one paid registrant; a cancellation after payment takes one away and refunds it.
-- A cancellation before payment never counted, so it moves nothing.
-- Grain: one row per registration per movement.

with

-- imports

registrations as (

    select * from {{ ref('stg_events__registrations') }}

),

payments as (

    select
        registration_id,
        event_id,
        paid_at::date as movement_date,
        'paid' as movement,
        1 as paid_change,
        amount as revenue_change
    from registrations
    where paid_at is not null

),

refunds as (

    select
        registration_id,
        event_id,
        cancelled_at::date as movement_date,
        'cancelled_after_payment' as movement,
        -1 as paid_change,
        -amount as revenue_change
    from registrations
    where cancelled_at is not null
      and paid_at is not null
      and cancelled_at >= paid_at

),

sign_ups as (

    select
        registration_id,
        event_id,
        registered_at::date as movement_date,
        'registered' as movement,
        0 as paid_change,
        0 as revenue_change
    from registrations

),

final as (

    select * from payments
    union all
    select * from refunds
    union all
    select * from sign_ups

)

select * from final
