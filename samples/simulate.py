"""Writes samples/sample.jsonl: made-up readings that end now, 35 days unless given.

Working days are busy, evenings and the weekend are light, and the last few hours are
always active. Every reading goes through the collector's own rules.
"""

import json
import random
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "collector"))
sys.dont_write_bytecode = True
import collector

HOUR, DAY = 3600, 86400
SESSION, WEEK = 5 * HOUR, 7 * DAY
WEEK_SHARE = 0.13  # how much of the weekly limit a full session uses

rng = random.Random(7)


def chance_of_reply(t, now):
    """Chance of a reply in a given minute, by local time."""
    if now - t < 3 * HOUR:
        return 0.6
    local = time.localtime(t)
    if local.tm_wday >= 5:
        return 0.25 if 15 <= local.tm_hour < 18 else 0
    if 8 <= local.tm_hour < 12 or 13 <= local.tm_hour < 18:
        return 0.55
    return 0.2 if 20 <= local.tm_hour < 22 else 0


def simulate(now, days):
    last_reset = now - now % HOUR + 2 * DAY  # so the weekly limit last reset five days ago
    week_reset, week_used, week_load = 0, 0.0, 1.0
    session_reset, session_used = 0, 0.0
    busy, last, lines = 1.0, {}, []

    for t in range(now - days * DAY, now + 1, 60):
        if t >= week_reset:
            week_reset = last_reset - (last_reset - t - 1) // WEEK * WEEK
            week_used, week_load = 0.0, rng.uniform(0.5, 1.4)  # some weeks are busier
        if t % (30 * 60) < 60:
            busy = rng.choice([0, 0.4, 0.8, 1.2, 1.8])  # some tasks use far more than others
        if rng.random() >= chance_of_reply(t, now):
            continue
        if t >= session_reset:  # the first reply starts a session, at the full hour
            session_reset, session_used = t - t % HOUR + SESSION, 0.0
        used = min(rng.uniform(0.2, 1) * busy * week_load, 100 - session_used)
        session_used += used
        week_used = min(week_used + used * WEEK_SHARE, 100)

        data = {"rate_limits": {
            "five_hour": {"used_percentage": round(session_used), "resets_at": session_reset},
            "seven_day": {"used_percentage": round(week_used), "resets_at": week_reset},
        }}
        for reading in collector.parse_input(data, t):
            if collector.is_news(reading, last.get(reading["limit"])):
                last[reading["limit"]] = reading
                lines.append(json.dumps(reading, separators=(",", ":")))
    return lines


if __name__ == "__main__":
    days = int(sys.argv[1]) if len(sys.argv) > 1 else 35
    lines = simulate(int(time.time()) // 60 * 60, days)
    (HERE / "sample.jsonl").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(lines)} readings written to {HERE / 'sample.jsonl'}")
