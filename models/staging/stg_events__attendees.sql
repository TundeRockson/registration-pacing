with

source as (

    select * from {{ source('events', 'attendees') }}

),

model_fields as (

    select
        -- ids
        attendee_id,

        -- strings
        first_name,
        last_name,
        organization,
        region

    from source

)

select * from model_fields
