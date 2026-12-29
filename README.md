# Registration pacing in dbt

Is the conference on pace? This dbt project answers that the way an events team needs it answered:
paid registrations against last year at the same number of days out, against target, and a projected
final count with a range, backtested on past editions so you know how far to trust it.

**[Open the live dashboard](https://tunderockson.github.io/registration-pacing-dbt/)**

[![Registration pace dashboard](docs/dashboard.png)](https://tunderockson.github.io/registration-pacing-dbt/)

The data is synthetic. It describes three yearly events run by Company A, a placeholder
professional association, from 2018 to 2027. A seeded script creates the registrations, so anyone
can rebuild every number here.

This project is based on work I've done on the job, anonymized and rebuilt from scratch for this repo.
No employer code, data or names are included.

## At a glance

| | |
|---|---|
| **Question** | Is each event on pace for its target, and how far can the projection be trusted? |
| **Output** | Daily and weekly pacing marts, a projected final count with a range, and a live dashboard |
| **Method** | Pacing curves from recent comparable editions, compared at the same days out, backtested on every past edition |
| **Scale** | 3 event series from 2018 to 2027, 27,500 registrations from 14,000 people at 1,900 organizations |
| **Checks** | 25 dbt tests, including a reconciliation and a no-lookahead check, plus CI that rebuilds everything and fails if the dashboard data is stale |

**Tools used**

| Area | Tools |
|---|---|
| Transformation | dbt Core with the dbt-duckdb adapter, DuckDB |
| SQL | window functions, date spines, running totals, medians and quantiles, as-of joins for point-in-time comparisons |
| dbt features | Jinja, a custom generic test, singular tests, documented sources and models |
| Python | numpy, pandas and pyarrow for the synthetic data; DuckDB for the dashboard export |
| Dashboard | HTML, CSS and JavaScript with Vega-Lite charts, light and dark themes, served by GitHub Pages |
| Engineering | Git, GitHub Actions CI, Mermaid diagrams |

**Where to look first:** `models/marts/event_pace_projection.sql` for the projection,
`models/marts/pacing_backtest_accuracy.sql` for how it's scored, and `docs/index.html` for the dashboard.

## Why pacing is hard

Registrations don't arrive evenly. There's a steady trickle after sales open, a jump before the
early-bird deadline, and a rush in the last few weeks. The size of each wave changes every year, and
the early-bird deadline moves. So "we're 8% ahead of last year" sixteen weeks out can mean a great year
or just an early one. The project handles that by asking a better question: what share of their final
count did recent editions have by this point, and what final count does that imply now?

It also deals with the details that quietly break pacing numbers:

* a registration counts as paid on the day it was paid, not the day it was made
* a cancellation after payment takes the registrant back out, on the day it happened
* editions are compared at the same number of days before their start date, since dates move
* the virtual 2021 editions paced nothing like the others, so they're kept out of the curves
* a projection only learns from editions that had finished before it went on sale

## Models

```mermaid
flowchart LR
  raw[(registration exports)] --> stg[staging]
  stg --> days[int_event_days]
  stg --> mov[int_registration_movements]
  days --> daily[event_pacing_daily]
  mov --> daily
  daily --> proj[event_pace_projection]
  proj --> summary[event_pace_summary]
  proj --> acc[pacing_backtest_accuracy]
  summary --> weekly[event_pace_weekly]
  daily --> rev[event_revenue_vs_budget]
  stg --> mix[attendee_mix_vs_last_edition]
  stg --> tickets[event_pace_by_ticket_type]
  stg --> missing[returning_attendees_missing]
```

**int_registration_movements** turns each registration into dated movements: paid (+1), cancelled after
payment (−1, refunded), registered (no change to paid).

**event_pacing_daily** is the running paid count and revenue for every event, every day it was on sale,
with each completed event's final count so any day can be read as a share of the final.

**event_pace_projection** takes a weekly snapshot of every event. For each one it builds a pacing curve
from up to five recent comparable editions of the same series that had finished before this one went
on sale: the median share of final they'd reached at the same day out. Projected final is paid so far
divided by that share, with a range from the slowest and fastest of those editions. A curve from fewer
than three editions isn't trusted.

**event_pace_summary** is where each event on sale stands today: paid against last edition and target,
the projection and range, and a status of On pace, Close or Behind.

**pacing_backtest_accuracy** scores the projection on every past edition at every week out.

**event_pace_weekly** is the week-by-week view the dashboard's main chart reads: paid so far, the target
for each week (final target times the share recent editions had typically reached by then), last
edition, and the projected range for the weeks still ahead.

**attendee_mix_vs_last_edition** splits this edition and last at the same day out by region and by
whether the person, or only their organization, has come before. It shows where a gap comes from:
the Leadership Summit's shortfall this year comes from fewer first-time organizations, not from regulars staying away.

**event_revenue_vs_budget**, **event_pace_by_ticket_type** and **returning_attendees_missing** cover
revenue against budget, the ticket mix, and the named list of last year's attendees who haven't
registered yet.

## How accurate it is

On past editions it never saw finish, the median error of the projected final:

| Weeks out | 20 | 16 | 12 | 8 | 4 | 1 |
|---|---|---|---|---|---|---|
| Median error | 20% | 9% | 6% | 7% | 6% | 3% |

The bump around 9 to 11 weeks out is the early-bird deadline: one edition's deadline falls a week
before another's, so for a few weeks they aren't comparable day for day. That's the next thing I'd
fix, by aligning curves on the deadline as well as the start date.

## Tests

* the running paid count reconciles to a direct count of registrations on every event's last day
* no projection uses an edition that hadn't finished when the event went on sale
* one row per event per day, and per event per snapshot
* unique keys and valid statuses throughout

## Run it

Needs Python 3.10 or later. Everything runs locally on DuckDB, with no warehouse or credentials.

```bash
pip install -r requirements.txt
python scripts/generate_data.py      # writes data/raw/*.parquet
export DBT_PROFILES_DIR=.
dbt build
python scripts/export_dashboard.py   # refreshes docs/data.json for the dashboard
```

To view the dashboard locally, serve the docs folder (`python -m http.server -d docs`) and open
http://localhost:8000.

## About

Built by Tunde Rockson. I'm an analytics engineer working in dbt, SQL and PostgreSQL.
Also see [membership-retention-dbt](https://github.com/TundeRockson/membership-retention-dbt) and
[crm-migration-merge-dbt](https://github.com/TundeRockson/crm-migration-merge-dbt).
[LinkedIn](https://www.linkedin.com/in/akintunderockson/) · [GitHub](https://github.com/TundeRockson)

© 2026 Akintunde Rockson. All rights reserved. You're welcome to read and run this code; please ask before reusing it.
