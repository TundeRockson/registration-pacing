"""Generate synthetic event registrations for the Meridian Trade Council, a fictional association.

Three event series run every year: the Annual Congress in April, a Leadership Summit in
February and a Fall Forum in October. Each event opens registration about six months out.
Registrations come in three waves: a steady trickle, a jump before the early-bird deadline,
and a late rush in the final weeks. How big each wave is changes from year to year, which is
what makes pacing hard. People pay days or weeks after registering, some never pay, and some
cancel, including after paying.

The 2021 events were virtual and paced nothing like the others; they're flagged as not
comparable. The 2027 Leadership Summit and Annual Congress are still selling.

Nothing here comes from a real organization.
Run: python scripts/generate_data.py  (writes parquet files to data/raw/)
"""

from datetime import date, datetime, timedelta
from pathlib import Path

import numpy as np
import pandas as pd

SEED = 20270102
AS_OF = date(2026, 12, 28)
OUT = Path(__file__).resolve().parents[1] / "data" / "raw"
rng = np.random.default_rng(SEED)

SERIES = {
    # name: (month, day, base attendance, yearly growth, ticket price)
    "Annual Congress": (4, 14, 1450, 0.04, 1295.0),
    "Leadership Summit": (2, 10, 380, 0.03, 895.0),
    "Fall Forum": (10, 6, 620, 0.02, 745.0),
}


def build_events():
    rows, eid = [], 0
    for series, (month, day, base, growth, price) in SERIES.items():
        for year in range(2018, 2028):
            start = date(year, month, day)
            # move to the same weekday each year, as real events do
            start += timedelta(days=(1 - start.weekday()) % 7)
            opens = start - timedelta(weeks=26)
            if opens > AS_OF:
                continue
            eid += 1
            virtual = year == 2021
            expected = base * (1 + growth) ** (year - 2018) * (0.55 if virtual else 1.0)
            rows.append(dict(
                event_id=f"EV{eid:03d}", event_name=f"{series} {year}", series=series,
                start_date=start, registration_opens=opens,
                early_bird_deadline=start - timedelta(weeks=int(rng.integers(9, 12))),
                attendance_target=int(round(expected * rng.uniform(0.97, 1.05), -1)),
                is_virtual=virtual, ticket_price=price, expected=expected,
            ))
    return rows


def registration_days(event, n):
    """Days before the start date on which n people register."""
    opens_out = (event["start_date"] - event["registration_opens"]).days
    eb_out = (event["start_date"] - event["early_bird_deadline"]).days
    # this year's mix of trickle, early-bird jump and late rush
    if event["is_virtual"]:
        weights = np.array([0.25, 0.05, 0.70])
    else:
        weights = rng.dirichlet([33.0, 15.0, 18.0])
    kind = rng.choice(3, size=n, p=weights)
    days = np.empty(n)
    trickle = kind == 0
    days[trickle] = rng.triangular(0, opens_out * 0.55, opens_out, trickle.sum())
    early = kind == 1
    days[early] = eb_out + rng.exponential(6, early.sum())
    late = kind == 2
    days[late] = rng.exponential(10 if not event["is_virtual"] else 5, late.sum())
    return np.clip(np.round(days), 0, opens_out).astype(int)


FIRST = ["Ada", "Ben", "Carla", "Dev", "Elena", "Femi", "Grace", "Hiro", "Ines", "Jamal", "Kofi",
         "Lena", "Mateo", "Nadia", "Omar", "Priya", "Quinn", "Rosa", "Sami", "Tara", "Uche", "Vera"]
LAST = ["Abara", "Brooks", "Castillo", "Dang", "Eriksen", "Fofana", "Gupta", "Hale", "Ibe", "Jensen",
        "Kim", "Lopez", "Mensah", "Novak", "Okafor", "Patel", "Reyes", "Sato", "Tran", "Usman", "Wu"]
WORDS = ["Harbor", "Summit", "Keystone", "Bluewater", "Granite", "Northline", "Cedar", "Ironwood",
         "Lakeside", "Redfield", "Silverton", "Westbrook", "Crescent", "Pinecrest", "Riverbend", "Oakmont"]
ORGS = [f"{a} {b} {c}" for a in WORDS for b in WORDS if a != b
        for c in ["Group", "Partners", "Institute", "Labs", "Works", "Advisory", "Collective", "Associates"]]
REGIONS = ["Americas", "Europe", "Asia Pacific", "Middle East and Africa"]
# each organization sits in one region; a separate generator keeps the main draws unchanged
_region_rng = np.random.default_rng(SEED + 7)
ORG_REGION = {org: REGIONS[_region_rng.choice(4, p=[0.5, 0.22, 0.18, 0.1])] for org in ORGS}
# about a quarter of first-time attendees come from an organization that has never attended
_fresh_orgs = list(ORGS)
_region_rng.shuffle(_fresh_orgs)
_seen_orgs = []


def pick_org(index):
    if not _seen_orgs or (_fresh_orgs and _region_rng.random() < 0.25):
        org = _fresh_orgs.pop()
        _seen_orgs.append(org)
        return org
    return _seen_orgs[index % len(_seen_orgs)]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    events = build_events()
    regs, rid = [], 0
    attendees, past = [], {}   # past: series -> attendee ids at the previous edition

    def new_attendee():
        aid = f"P{len(attendees) + 1:06d}"
        org = pick_org(int(rng.integers(0, len(ORGS))))
        attendees.append(dict(attendee_id=aid, first_name=rng.choice(FIRST), last_name=rng.choice(LAST),
                              organization=org, region=ORG_REGION[org]))
        return aid

    for e in sorted(events, key=lambda x: x["start_date"]):
        returning_pool = list(past.get(e["series"], []))
        rng.shuffle(returning_pool)
        this_edition = []
        final_paid = int(rng.normal(e["expected"], e["expected"] * 0.06))
        n = int(final_paid / 0.9)  # some never pay or cancel
        for days_out in registration_days(e, n):
            registered = e["start_date"] - timedelta(days=int(days_out))
            created = datetime(registered.year, registered.month, registered.day,
                               int(rng.integers(7, 23)), int(rng.integers(0, 60)))
            if registered > AS_OF:
                continue
            rid += 1
            if returning_pool and rng.random() < 0.55:
                attendee_id = returning_pool.pop()
            else:
                attendee_id = new_attendee()
            this_edition.append(attendee_id)
            ticket = rng.choice(["member", "nonmember", "student", "speaker"], p=[0.62, 0.25, 0.08, 0.05])
            early = registered <= e["early_bird_deadline"]
            price = 0.0 if ticket == "speaker" else e["ticket_price"] * (
                {"member": 1.0, "nonmember": 1.35, "student": 0.4}[ticket]) * (0.85 if early else 1.0)

            paid_at = cancelled_at = None
            roll = rng.random()
            if ticket == "speaker":
                paid_at = created
            elif roll < 0.05:
                pass  # never paid
            else:
                # people who register close to the event pay sooner
                paid_at = created + timedelta(days=float(rng.exponential(min(6.0, days_out / 4 + 0.5))))
                paid_at = min(paid_at, datetime.combine(e["start_date"], datetime.min.time()) - timedelta(hours=1))
            if rng.random() < 0.06:
                lower = paid_at or created
                end = datetime.combine(e["start_date"], datetime.min.time())
                if lower < end:
                    cancelled_at = lower + (end - lower) * float(rng.random())
            # nothing after the as-of date has happened yet
            if paid_at and paid_at.date() > AS_OF:
                paid_at = None
            if cancelled_at and cancelled_at.date() > AS_OF:
                cancelled_at = None
            regs.append(dict(
                registration_id=f"R{rid:07d}", event_id=e["event_id"], attendee_id=attendee_id, ticket_type=ticket,
                registered_at=created, paid_at=paid_at, cancelled_at=cancelled_at,
                amount=round(price, 2), status="cancelled" if cancelled_at else ("paid" if paid_at else "pending"),
            ))

        past[e["series"]] = this_edition

    events_df = pd.DataFrame(events).drop(columns=["expected"])
    events_df["revenue_budget"] = (events_df.attendance_target * events_df.ticket_price * 0.93).round(-3)
    regs_df = pd.DataFrame(regs)
    events_df.to_parquet(OUT / "events.parquet", index=False)
    regs_df.to_parquet(OUT / "registrations.parquet", index=False)
    pd.DataFrame(attendees).to_parquet(OUT / "attendees.parquet", index=False)
    print(f"attendees       {len(attendees):>7,} rows")
    print(f"events          {len(events_df):>7,} rows")
    print(f"registrations   {len(regs_df):>7,} rows")


if __name__ == "__main__":
    main()
