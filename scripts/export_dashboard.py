"""Export the marts the dashboard reads to docs/data.json.

Run after `dbt build`: python scripts/export_dashboard.py
The dashboard itself is docs/index.html, served by GitHub Pages.
"""

import json
from datetime import date, datetime
from decimal import Decimal
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
con = duckdb.connect(str(ROOT / "registration_pacing.duckdb"), read_only=True)


def rows(sql, *params):
    cur = con.execute(sql, params)
    cols = [d[0] for d in cur.description]
    return [dict(zip(cols, r)) for r in cur.fetchall()]


def clean(value):
    if isinstance(value, (date, datetime)):
        return value.isoformat()[:10]
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, float):
        return round(value, 4)
    return value


def tidy(obj):
    if isinstance(obj, list):
        return [tidy(v) for v in obj]
    if isinstance(obj, dict):
        return {k: tidy(v) for k, v in obj.items()}
    return clean(obj)


as_of = rows("select max(calendar_date) as d from main.event_pacing_daily where not is_complete")[0]["d"]
events = []
for s in rows("select * from main.event_pace_summary order by start_date"):
    eid, series = s["event_id"], s["series"]
    year = int(s["event_name"][-4:])
    events.append({
        **s,
        "cumulative": rows("""
            select edition_year as edition, days_out, net_paid_registrants as paid
            from main.event_pacing_daily
            where series = ? and edition_year in (?, ?)
            order by edition_year, days_out desc""", series, year, year - 1),
        "daily": rows("""
            select calendar_date as date, new_paid, round(new_paid_7_day_avg, 2) as avg7
            from main.event_pacing_daily
            where event_id = ?
            order by calendar_date""", eid),
        "editions": rows("""
            select edition_year as year, final_paid_registrants as final, attendance_target as target,
                   not is_comparable as is_virtual
            from main.event_pacing_daily
            where series = ? and days_out = 0
            order by edition_year""", series),
        "tickets": rows("""
            select ticket_type, paid_registrants, last_edition_paid, change_vs_last_edition, share_of_paid
            from main.event_pace_by_ticket_type where event_id = ? order by paid_registrants desc""", eid),
        "missing_count": rows("select count(*) as n from main.returning_attendees_missing where event_id = ?", eid)[0]["n"],
        "missing": rows("""
            select first_name || ' ' || last_name as name, organization, editions_attended, last_attended_year
            from main.returning_attendees_missing where event_id = ?
            order by editions_attended desc, last_name, first_name, attendee_id limit 40""", eid),
        "weekly": rows("""
            select weeks_out, is_current_week, is_future, paid_to_date, new_paid_in_week, target_to_date,
                   pace_vs_target, typical_share_of_final, last_edition_paid, change_vs_last_edition,
                   projected, projected_low, projected_high
            from main.event_pace_weekly where event_id = ? order by weeks_out desc""", eid),
        "mix": rows("""
            select region, returning_status, paid_this_edition, paid_last_edition, change_vs_last_edition
            from main.attendee_mix_vs_last_edition where event_id = ? order by region, returning_status""", eid),
        "overall_daily_avg": rows("""
            select round(avg(new_paid), 2) as v from main.event_pacing_daily where event_id = ?""", eid)[0]["v"],
        "accuracy": rows("""
            select weeks_out, median_abs_pct_error as error, share_within_range as within, editions_scored
            from main.pacing_backtest_accuracy where series = ? order by weeks_out desc""", series),
    })

revenue = rows("""
    select event_name, series, start_date, is_in_progress, net_revenue, revenue_budget, gap_to_budget, share_of_budget
    from main.event_revenue_vs_budget where edition_year >= 2022 order by start_date desc""")
attendance = rows("""
    select series, edition_year, final_paid_registrants as paid, false as to_date
    from main.event_pacing_daily where days_out = 0
    union all
    select series, edition_year, net_paid_registrants, true
    from main.event_pacing_daily where not is_complete and calendar_date = ?::date
    order by 1, 2""", as_of)

out = ROOT / "docs" / "data.json"
out.write_text(json.dumps(tidy({"as_of": as_of, "events": events, "revenue": revenue, "attendance": attendance}), separators=(",", ":")))
print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size / 1024:.0f} KB), {len(events)} events")
