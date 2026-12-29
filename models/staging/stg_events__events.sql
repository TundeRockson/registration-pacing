with

source as (

    select * from {{ source('events', 'events') }}

),

model_fields as (

    select
        -- ids
        event_id,

        -- strings
        event_name,
        series,

        -- numerics
        attendance_target,
        ticket_price::decimal(10, 2) as ticket_price,
        revenue_budget::decimal(12, 2) as revenue_budget,
        extract(year from start_date::date)::int as edition_year,

        -- booleans
        is_virtual,

        -- dates
        start_date::date as start_date,
        registration_opens::date as registration_opens,
        early_bird_deadline::date as early_bird_deadline

    from source

)

select * from model_fields
