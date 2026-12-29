# AiSessionLimitViewer

Shows how much of your AI usage limits you have used, and whether you are on track to hit
them before they reset. It supports Claude for now (5-hour session and weekly limits); other
AI tools will be added later.

<img src="docs/overlay.png" width="522" alt="The overlay on Windows: meters for the session and the week, and their history">

The white mark on each meter shows how much you would have used by now at a steady pace. If
the bar is past the mark, you are on track to hit the limit before it resets.

## Install on Windows

Needs [Python 3](https://www.python.org/downloads/). Run this in PowerShell:

    irm https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install.ps1 | iex

Then send a message in Claude Code in a terminal. The overlay fills in after the reply.

The command installs the latest release in `%LOCALAPPDATA%\AiSessionLimitViewer` and starts
the overlay. It also sets up the collector, a small script that records your usage each time
Claude Code replies. The collector runs as the status line of Claude Code, which is set in
`~/.claude/settings.json`. If you already have a status line, the command asks before
replacing it. It saves the previous settings in the same folder, as
`settings.json.before-ai-session-limit-viewer`.

**Update:** run the same command again. Readings and settings stay.

**Another folder:** download `AiSessionLimitViewer.zip` from
[Releases](https://github.com/brunoalonso/AiSessionLimitViewer/releases), unpack it where it
will stay, and double-click `install.cmd`. Windows may warn that the files are not signed. If
you move the folder later, run `install.cmd` again.

**Remove:** run this in PowerShell:

    irm https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/uninstall.ps1 | iex

It closes the overlay, removes it, and puts your previous status line back if you had one. It
asks before deleting your readings and settings.

## Install on Omarchy

Needs Omarchy 4 or later. Run this in a terminal on the desktop:

    bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install-omarchy.sh)

It sets up the collector and the bar widget. Run it again to update. Details are in
[Omarchy widget](docs/omarchy.md#install).

**Remove:** run this in a terminal on the desktop:

    bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/uninstall-omarchy.sh)

## Using the overlay on Windows

Clicks pass through it, so everything is controlled from its tray icon:

- **Bars and graphs:** any mix of session (S) and week (W)
- **Graph range:** 24 hours to 5 weeks
- **Width:** narrow to extra wide
- **Move:** drag the overlay once, and it locks in place again
- **Snap to edges:** line up with the screen edges and the taskbar while dragging
- **Opacity** and **Background:** how much of the desktop shows through
- **No transparency:** solid black background, which overrides the two settings above
- **Hide during full-screen apps**
- **Start with Windows**
- **Clear history:** delete all saved readings, after a confirmation

`Ctrl+Alt+U` shows or hides the overlay.

Readings and settings are saved in `~/.ai-session-limit-viewer`. A few settings can only
be changed in `windows.json` there: `Font`, `FontSize`, and `GraphColumns` for any width from
30 to 200 characters. Restart the overlay afterwards.

## Using the widget on Omarchy

Click the widget in the bar to open the panel with both limits and their history. Point at
it to see the percentages and the time until each reset.

Change the layout, or show percentages in the bar:

    omarchy bar set brunoalonso.ai-limits-viewer layout stacked
    omarchy bar set brunoalonso.ai-limits-viewer percent true

The layouts are `dots`, `text`, `stacked`, `graph`, `session`, `week` and `quiet`. They
are described in [Omarchy widget](docs/omarchy.md#bar-layouts).

## Development

On both systems, with Python 3 (`python3` on Omarchy):

    python -m unittest discover collector
    python samples/simulate.py

The first command tests the collector. The second writes five weeks of made-up readings to
`samples/sample.jsonl`.

### Windows

Needs the .NET 10 SDK. To build the overlay and see it with the made-up readings:

    dotnet build windows -c Release
    windows/bin/Release/net10.0-windows/AiSessionLimitViewer.exe samples/sample.jsonl

To build everything the Windows version needs into `Runtime`, which Git ignores:

    powershell -ExecutionPolicy Bypass -File windows\publish.ps1

### Omarchy

There is nothing to build. Change the files in `omarchy`, then install your copy:

    bash install-omarchy.sh

Errors in the widget are in the log of the Omarchy shell:

    qs log -p "$OMARCHY_PATH/shell" --tail 100

What each file does, and how to see the widget with the made-up readings, is in
[Omarchy widget](docs/omarchy.md).

## Disclaimer

This is an unofficial, personal project. It is not affiliated with or endorsed by Anthropic,
Omarchy or any other company. All names belong to their owners.

The numbers are only as recent as the last Claude Code reply in a terminal, so they can be
behind your real usage. Do not rely on them for anything important.

## License

Released under the [MIT License](LICENSE). Copyright © 2026
[Bruno Alonso](https://brunoalonso.com).
