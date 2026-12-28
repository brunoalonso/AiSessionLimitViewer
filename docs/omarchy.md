# Omarchy widget

Built 2026-12-27 for Omarchy 4.6.1, in [`omarchy/`](../omarchy). So far it has only run in a
test window on Windows, together with the shell's own source files for widgets, colors and
sizes. It has **not been tried on a real Omarchy machine**; see [Still to check](#still-to-check).

![Mockup of the bar layouts and the open panel](omarchy-mockup.png)

This mockup was made before the widget, which follows it closely. Since then the `week`
layout was added and `time` was removed.

## What it does

One plugin with two parts:

1. **Bar widget:** always visible, shows how much of each limit is used.
2. **Panel:** opens under the bar when the widget is clicked. It has the same Limits and
   History boxes as the Windows overlay, plus a range picker in the History title:
   `24h 1w 2w 3w 4w 5w`. Click a range, or use the left and right arrow keys. `Esc` closes
   the panel.

Pointing at the widget shows both percentages and the time until each reset.

### Bar layouts

| `layout` | Shows |
|---|---|
| `dots` (default) | A meter each for S and W, with the pace |
| `text` | The numbers for S and W. Without `%` only the sign is left out |
| `stacked` | S above W in two thin meters |
| `graph` | Small history graph of the last 24 hours |
| `session` | A meter for S and the time until its reset |
| `week` | A meter for W and the time until its reset |
| `quiet` | One small square each for S and W: green, yellow or red |

`percent` adds the percentages to any layout and is off by default.

When nothing is known about a limit since its reset, only its letter is shown, dimmed. In
`stacked` and `graph` its part stays blank, and the letters appear only if nothing at all is
drawn. That way there is always something to click.

On a bar at the left or right side of the screen, the whole widget is turned sideways.

### Settings

They are stored with the widget in Omarchy's `~/.config/omarchy/shell.json` and changed
with a command:

    omarchy bar set brunoalonso.ai-limits-viewer layout stacked
    omarchy bar set brunoalonso.ai-limits-viewer percent true

| Setting | Values | Default |
|---|---|---|
| `layout` | See above | `dots` |
| `percent` | `true`, `false` | `false` |
| `range` | `24h`, `1w`, `2w`, `3w`, `4w`, `5w`; changed by the picker in the panel | `2w` |

The command stores plain text, so `percent` can be the text `"true"`. The widget accepts
both, and uses the default for a value it does not know. The manifest lists the settings too,
but we found nothing in Omarchy 4.6.1 that uses them.

### Colors

They come from the current theme and change with it.

| Part | Theme colors |
|---|---|
| S | `green`, `yellow`, `red` |
| W | `blue` mixed with 40% `background`, `blue`, `red` |
| Text, dim text in the panel | `foreground`, `dark_foreground` |
| Titles and pace in the panel | `bright_foreground` |
| Boxes and empty dots in the panel | `muted` |
| Panel border | `accent` |
| Text, pace and empty dots in the bar | Shades of the bar's text color |

A transparent bar picks its text color to stand out from the wallpaper, so the widget uses
only that color for everything gray.

`Commons.Color` offers only some of these, such as `foreground`, `background`, `accent`,
`muted`, `warning` (yellow) and `urgent` (red). The others are in
`~/.local/state/omarchy/current/theme/colors.toml`, which the widget reads again when the
theme changes. A theme that leaves one out gets the closest color it does have.

Possible later: a click-through screen widget like the Windows overlay, notifications at
75% and 90%, or a terminal version that works on every OS.

## Install

Needs Omarchy 4 or later. Run this in a terminal on the Omarchy desktop, as your own user:

    bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install-omarchy.sh)

It downloads this repository to a temporary folder and does the following:

1. Copies the collector to `~/.ai-session-limit-viewer`.
2. Makes it the status line of Claude Code, in `~/.claude/settings.json`. If there already
   is a status line, it asks before replacing it. It saves the previous settings next to
   the file, as `settings.json.before-ai-session-limit-viewer`.
3. Copies the widget to `~/.config/omarchy/plugins/brunoalonso.ai-limits-viewer` and turns it on.

Then send a message in Claude Code in a terminal. The widget fills in after the reply.

To update, run it again. Readings and settings stay. In a copy of the repository,
`bash install-omarchy.sh` installs that copy instead of downloading.

If the widget does not appear, look for errors with
`qs log -p "$OMARCHY_PATH/shell" --tail 100`.

To remove it, run this:

    bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/uninstall-omarchy.sh)

It turns the widget off and deletes it, puts the previous status line of Claude Code back if
there was one, and asks before deleting the readings.

To see the widget with five weeks of made-up readings, run `python3 samples/simulate.py` in
a full copy of the repository. The widget reads only `~/.ai-session-limit-viewer/readings.jsonl`,
so copy `samples/sample.jsonl` there, before there are real readings to lose.

## Still to check

On the real machine:

- the panel opens under the widget, closes with `Esc`, and closes when clicking elsewhere
- dots are sharp at the display's scale
- colors follow `omarchy theme set`
- the widget fills in after the first reading ever, without restarting the shell
- the range chosen in the panel is still there after restarting the shell

## Files

| File | Holds |
|---|---|
| `manifest.json` | Name, id and settings, for Omarchy |
| `BarWidget.qml` | Settings, reading the file, the bar layouts |
| `Panel.qml` | The panel, loaded by the bar widget |
| `Model.js` | The rules: readings, gaps, highest usage per column, time axis, which dots to draw |
| `Theme.qml` | Theme colors and gradients |
| `Box.qml` | Border with titles, in the style of btop |
| `Dots.qml` | Draws the dots of a meter or graph |
| `PixelCanvas.qml` | Keeps drawings sharp at any display scale |

The rules match `windows/Readings.cs` and `windows/TerminalView.cs`. Change both when a rule
changes.

Dots are spaced like braille: half a character apart sideways and a quarter of a line
apart vertically, in whole pixels, each half as wide as that spacing. In the bar they are
closer together when needed, so that the eight rows of `graph` fit.

Omarchy updates leave the plugin alone, but we found no promise that the plugin interface
stays the same between versions.

## Sources

- [Plugin manual](https://github.com/omacom/omarchy/blob/quattro/manual/46-shell-plugins.md)
- [Shell reference](https://github.com/omacom/omarchy/blob/v4.6.1/docs/omarchy-shell.md)
- [Top bar manual, with `omarchy bar set`](https://github.com/omacom/omarchy/blob/quattro/manual/09-the-top-bar.md)
- [Tutorial for a bar widget with a panel](https://plugins.omarchy.org/develop.html)
