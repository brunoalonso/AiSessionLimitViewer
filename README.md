# AiSessionLimitViewer

Shows how much of your AI usage limits you have consumed, and whether you are on
track to hit them before they reset. Starts with Claude (5-hour session and weekly
limits); other AI tools will be added later.

<img src="docs/overlay.png" width="522" alt="The overlay on Windows: meters for the session and the week, and their history">


## Install on Windows

Needs [Python 3](https://www.python.org/downloads/). Run this in PowerShell:

    irm https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install.ps1 | iex

Then send a message in Claude Code in a terminal. The overlay fills in after the reply.

The command installs the latest release in `%LOCALAPPDATA%\AiSessionLimitViewer`, makes the
collector the status line of Claude Code in `~/.claude/settings.json`, and starts the
overlay. If there already is a status line, it asks before replacing it. It saves the
previous settings next to the file, as `settings.json.before-ai-session-limit-viewer`.

**Update:** run the same command again. Readings and settings stay.

**Another folder:** download `AiSessionLimitViewer.zip` from
[Releases](https://github.com/brunoalonso/AiSessionLimitViewer/releases), unpack it where it
will stay, and double-click `install.cmd`. Windows may warn that the files are not signed. Run it
again after moving the folder.

**Remove:** turn off **Start with Windows** in the tray menu, exit the overlay, delete
`statusLine` from `~/.claude/settings.json`, and then delete the folder. Deleting
`~/.ai-session-limit-viewer` also deletes the readings.

## Install on Omarchy

Needs Omarchy 4 or later. Run this in a terminal on the desktop:

    bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install-omarchy.sh)

It sets up the collector and the bar widget. Run it again to update. Details are in
[Omarchy widget](docs/omarchy.md#install).

## Using the overlay on Windows

Clicks pass through it, so everything is controlled from its tray icon:

- choose any mix of session (S) and week (W) bars and graphs
- **Graph range:** 24 hours to 5 weeks
- **Width:** narrow to extra wide
- **Move:** drag the overlay once, and it locks in place again
- **Snap to edges:** while dragging, line up with the screen edges and the taskbar
- **No transparency:** solid black background; opacity and background no longer apply
- opacity, background, hide during full-screen apps, start with Windows
- **Clear history:** delete all saved readings, after a confirmation
- `Ctrl+Alt+U` shows or hides it

Readings and settings are saved in `~/.ai-session-limit-viewer`. The font and its size can
only be changed in `windows.json` there, and `GraphColumns` accepts any width from 30 to 200
characters. Restart the overlay afterwards.

## Using the widget on Omarchy

Click the widget in the bar to open the panel with both limits and their history. Point at
it to see the percentages and the time until each reset.

Change the layout, or show percentages in the bar:

    omarchy bar set brunoalonso.ai-limits-viewer layout stacked
    omarchy bar set brunoalonso.ai-limits-viewer percent true

The layouts are `dots`, `text`, `stacked`, `graph`, `session`, `week` and `quiet`. More in
[Omarchy widget](docs/omarchy.md).

## Development

Needs the .NET 10 SDK and Python 3.

    python -m unittest discover collector
    dotnet build windows -c Release

To see the overlay with five weeks of made-up data:

    python samples/simulate.py
    windows/bin/Release/net10.0-windows/AiSessionLimitViewer.exe samples/sample.jsonl

To build everything the Windows version needs into `Runtime`, which Git ignores:

    powershell -ExecutionPolicy Bypass -File windows\publish.ps1
