"""Claude Code status line command that records usage limits.

Reads the status line JSON from stdin, appends new readings to
~/.ai-session-limit-viewer/readings.jsonl and prints a one-line summary.
The file format is described in docs/readings-format.md.

The installers run it with --connect to make it the status line of Claude Code, and the
uninstallers with --disconnect to undo that.
"""

import json
import os
import sys
import time
from pathlib import Path

FILE = Path.home() / ".ai-session-limit-viewer" / "readings.jsonl"

# Claude Code field, our limit id, label, window length in seconds
LIMITS = [
    ("five_hour", "session", "Session", 5 * 3600),
    ("seven_day", "week", "Week", 7 * 86400),
]

SAME_WINDOW = 300   # reset times this close (seconds) belong to the same window
REPEAT_AFTER = 300  # record an unchanged value again after this many seconds
TAIL_BYTES = 65536  # how much of the end of the file to search for the last readings


def parse_input(data, now):
    """Turn the status line JSON into readings, skipping missing or expired windows."""
    rate_limits = data.get("rate_limits") or {}
    readings = []
    for field, limit, _, window in LIMITS:
        entry = rate_limits.get(field) or {}
        used, resets_at = entry.get("used_percentage"), entry.get("resets_at")
        if used is None or resets_at is None or resets_at <= now:
            continue
        readings.append({"t": now, "provider": "claude", "limit": limit,
                         "used": used, "resets_at": resets_at, "window": window})
    return readings


def read_tail():
    """Return the end of the file as bytes, or b"" if there is no file yet."""
    try:
        with open(FILE, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - TAIL_BYTES))
            return f.read()
    except FileNotFoundError:
        return b""


def last_readings(tail):
    """Return the most recent Claude reading for each limit."""
    last = {}
    for line in tail.splitlines():
        try:
            reading = json.loads(line)
            if reading["provider"] == "claude":
                last[reading["limit"]] = reading
        except (ValueError, KeyError, TypeError):
            continue  # cut-off or damaged line
    return last


def is_news(reading, last):
    """Decide whether to record a reading. Idle sessions can report old numbers."""
    if last is None:
        return True
    difference = reading["resets_at"] - last["resets_at"]
    if abs(difference) > SAME_WINDOW:
        return difference > 0
    if reading["used"] == last["used"]:
        return reading["t"] - last["t"] >= REPEAT_AFTER
    return reading["used"] > last["used"]


def append(readings, tail):
    FILE.parent.mkdir(parents=True, exist_ok=True)
    text = "".join(json.dumps(r, separators=(",", ":")) + "\n" for r in readings)
    if tail and not tail.endswith(b"\n"):
        text = "\n" + text  # the previous write was cut off
    with open(FILE, "ab", buffering=0) as f:
        f.write(text.encode())


def time_left(seconds):
    minutes = int(seconds // 60)
    days, hours, minutes = minutes // 1440, minutes // 60 % 24, minutes % 60
    if days:
        return f"{days}d{hours}h"
    return f"{hours}h{minutes:02}m" if hours else f"{minutes}m"


def summary(last, now):
    parts = [f"{label} {last[limit]['used']:.0f}% ({time_left(last[limit]['resets_at'] - now)})"
             for _, limit, label, _ in LIMITS
             if limit in last and last[limit]["resets_at"] > now]
    return " | ".join(parts) or "Usage limits: no data yet"


def main():
    now = int(time.time())
    data = json.loads(sys.stdin.buffer.read())
    tail = read_tail()
    last = last_readings(tail)
    news = [r for r in parse_input(data, now) if is_news(r, last.get(r["limit"]))]
    if news:
        append(news, tail)
        last.update((r["limit"], r) for r in news)
    print(summary(last, now))


def settings_files():
    """Return the settings file of Claude Code and the copy made before changing it."""
    folder = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    return folder / "settings.json", folder / "settings.json.before-ai-session-limit-viewer"


def read_settings(file):
    """Return the settings and the command of their status line, or raise ValueError."""
    text = file.read_text(encoding="utf-8-sig") if file.exists() else ""
    try:
        settings = json.loads(text) if text.strip() else {}
        return settings, (settings.get("statusLine") or {}).get("command")
    except AttributeError:
        raise ValueError("not a settings file") from None


def write_settings(file, settings):
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(json.dumps(settings, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def connect(python):
    """Make this file the status line of Claude Code, run with the given Python command.

    Returns an exit code: 0 when connected, 3 when the user keeps another status line.
    """
    command = f'{python} "{Path(os.path.abspath(__file__)).as_posix()}"'
    settings_file, backup = settings_files()
    try:
        settings, old = read_settings(settings_file)
    except ValueError:
        print(f"Error: {settings_file} is not valid, so it was left alone. Fix it and run this again.")
        return 1

    if old == command:
        print("Already connected to Claude Code.")
        return 0
    if old and "collector.py" not in old:
        print(f"Claude Code already has a status line, and it can have only one:\n  {old}")
        try:
            answer = input("Replace it? Without it there are no readings to show. [y/N] ")
        except EOFError:
            answer = ""
            print()
        if answer.strip().lower() not in ("y", "yes"):
            print("Left it as it was.")
            return 3

    if settings and not backup.exists():
        backup.write_bytes(settings_file.read_bytes())
        print(f"Saved the previous settings as {backup}")
    settings["statusLine"] = {"type": "command", "command": command}
    write_settings(settings_file, settings)
    print(f"Connected to Claude Code in {settings_file}")
    return 0


def disconnect():
    """Undo connect: put back the status line from before, if there was one.

    Returns an exit code: 0 when the collector is no longer the status line.
    """
    settings_file, backup = settings_files()
    try:
        settings, old = read_settings(settings_file)
    except ValueError:
        print(f"Error: {settings_file} is not valid, so it was left alone. Fix it and run this again.")
        return 1

    if old and "collector.py" in old:
        try:
            before, command = read_settings(backup)
        except ValueError:
            before, command = {}, None
        if command and "collector.py" not in command:
            settings["statusLine"] = before["statusLine"]
            print(f"Put back the previous status line of Claude Code:\n  {command}")
        else:
            del settings["statusLine"]
            print("Disconnected from Claude Code.")
        write_settings(settings_file, settings)
    else:
        print("Claude Code was not connected.")
    backup.unlink(missing_ok=True)  # it would be out of date after installing again
    return 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--connect"]:
        sys.exit(connect(sys.argv[2]))
    if sys.argv[1:2] == ["--disconnect"]:
        sys.exit(disconnect())
    main()
