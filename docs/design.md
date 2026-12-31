# Design

Updated 2026-12-31.

    Claude Code -> collector.py -> readings.jsonl -> front end

As few parts as possible: one script, one text file, and front ends that read it.
No database and no background service.

## Data source

Claude Code runs a "status line" command and sends it JSON, including the percentage
used and reset time of the 5-hour and 7-day limits.
Source: <https://code.claude.com/docs/en/statusline>

- The limits appear only on paid claude.ai plans, after the first response in a
  session.
- The command runs on events such as a new message, not while Claude Code is idle.
- The limits are for the whole account, but usage from the phone, the web or another
  PC only shows up after the next Claude Code response on this PC. Until then the
  numbers are too low.
- The VS Code extension does not run the status line (version 2.1.354), so its usage also
  shows up late.

**Decided against for now:** polling. `claude -p "/usage"` prints the current limits without
using tokens or touching the login token, so it is the option to use if the delay becomes a
problem. Its output is text for people and may change.

## Collector

`collector/collector.py` runs once per status line update and exits:

1. Read the JSON from stdin.
2. Compare each limit with its last line in the file.
3. Append a line if there is something new.
4. Print a summary, which Claude Code shows as its status line.

A reading is recorded when:

- a new window started (later reset time), or
- usage went up, or
- the value is unchanged and the last line is at least 5 minutes old.

Anything lower in the same window is ignored, because an idle session could report old
numbers. If a limit is ever lowered mid-window, the display stays too high until the
reset, or until the history is cleared.

All readings are kept. A line is about 100 bytes, so daily use adds about 10 MB a year at
most.

Several sessions can append at the same time without a lock. In the worst case a line
is damaged, front ends skip it, and the next reading corrects it.

`collector.py --connect <python command>` makes the collector the status line of Claude Code.
Both installers use it: `windows/install.cmd` and `install-omarchy.sh`. It never replaces
another status line without asking, and leaves a damaged settings file alone. `--disconnect`
undoes it, for `uninstall.ps1` and `uninstall-omarchy.sh`.

## Display

For each limit:

- Percentage used and time until reset.
- **Pace marker:** where usage would be if spread evenly over the window:
  `100 * (1 - (resets_at - now) / window)`. Past the marker means too fast.
- Age of the last reading, since numbers can be outdated.
- History, from 24 hours to 5 weeks. Nothing is drawn where nothing is known: after a
  reset, or more than an hour after the last reading.
- After a reset, the limit shows only its label until the next reading.

### History graph

The front end does the scaling. The percentage axis is linear. On the time axis, recent time
gets the most room and the whole range still fits:

- **The last hour is linear:** one minute per dot. Narrow graphs use two, and the small graph
  in the Omarchy bar four.
- **Older time** goes on at the same pace and then slows down, close to a logarithmic scale.
- **Height is the highest usage of a column, never an average.** A column on the left covers
  hours or days, and peaks would vanish otherwise.

Each column covers a block of time that is fixed on the clock: 1, 2, 4, 8... minutes. Once a
block is complete, its value never changes; it only moves to the left. Columns measured back
from now would be simpler, but readings then hop between neighboring columns and the graph
wobbles.

Because the graph ends on a whole block, the range is approximate: 2 weeks can be half a day
longer.

Grid lines with labels make the scale clear. The ones that do not fit are left out, least
useful first.

### Style

Modeled on [btop](https://github.com/aristocratos/btop), with colors based on its default
theme.

- A grid of character cells in a monospace font. Boxes and dots are drawn as shapes,
  because fonts leave gaps between them.
- One rounded box for the limits and one for the history, with titles in the top border.
  The time labels sit in the bottom border of the history box.
- Meters are three dots high, with the same dots as the history. The pace is a white column
  with a gap on each side.
- Session blends from green over yellow to red, week from blue to red.
- The history is drawn with dots, like braille characters. With both limits, session
  grows up from the middle and week grows down. Alone, either one uses the whole graph.
  Zero usage is one dot high, so it differs from no data.
- The percentage turns yellow at 75% or when usage is more than 10 points ahead of pace,
  and red at 90%.
- Session is labeled S and week is labeled W. Bars and graphs can be turned on and off
  separately for each.
- The age of the last reading is shown in the top border.

## Front ends

| OS | Technology | Result |
|---|---|---|
| Windows | .NET 10, WPF | Transparent, click-through, always-on-top overlay with a tray icon |
| Omarchy | Omarchy shell plugin (Quickshell, QML) | Widget in the bar, panel with limits and history on click |
| Ubuntu | GNOME Shell extension | Top bar text, click-through overlay, or both |

The Windows overlay moves back above the taskbar when the taskbar is clicked. While the
Start menu is open, Windows draws the taskbar above all normal windows, so any part of the
overlay on the taskbar is hidden until Start closes.

The Omarchy widget is described in [omarchy.md](omarchy.md).

## Next steps

1. Try the Omarchy widget on a real machine, see [omarchy.md](omarchy.md#still-to-check).
2. Ubuntu extension.
3. Other AI providers, writing to the same file with their own `provider` name.
4. Projection ("limit at ~16:20").
