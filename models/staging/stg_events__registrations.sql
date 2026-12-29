with

source as (

    select * from {{ source('events', 'registrations') }}

),

model_fields as (

    select
        -- ids
        registration_id,
        event_id,
        attendee_id,

        -- strings
        ticket_type,
        status as registration_status,

        -- numerics
        amount::decimal(10, 2) as amount,

        -- timestamps
        registered_at::timestamp as registered_at,
        paid_at::timestamp as paid_at,
        cancelled_at::timestamp as cancelled_at

    from source

)

select * from model_fields
