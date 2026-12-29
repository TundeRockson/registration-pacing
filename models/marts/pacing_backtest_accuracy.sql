-- How close the projection came, by weeks out, on past editions it never saw finish.
-- Grain: one row per series ('All series' included) per weeks out.

with

-- imports

projection as (

    select * from {{ ref('event_pace_projection') }}

),

scored as (

    select *
    from projection
    where is_complete
      and is_comparable
      and projected_final is not null
      and days_out % 7 = 0
      and weeks_out <= 24

),

by_series as (

    select series, weeks_out, abs_pct_error, final_within_range from scored
    union all
    select 'All series' as series, weeks_out, abs_pct_error, final_within_range from scored

),

final as (

    select
        series,
        weeks_out,
        count(*) as editions_scored,
        median(abs_pct_error) as median_abs_pct_error,
        avg(abs_pct_error) as mean_abs_pct_error,
        avg(final_within_range::int) as share_within_range
    from by_series
    group by 1, 2

)

select * from final
