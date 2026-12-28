import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import "Model.js" as Model

// Colors of the current Omarchy theme. The shell offers only some of them, so the others
// come from the theme's file, with a fallback for themes that leave one out.
QtObject {
  id: root

  property var named: ({})

  readonly property color text: Commons.Color.popups.text
  readonly property color dim: named.dark_foreground || Model.blend([Commons.Color.foreground, Commons.Color.background], 0.45)
  readonly property color bright: named.bright_foreground || named.color15 || Commons.Color.foreground
  readonly property color muted: Commons.Color.muted
  readonly property color green: named.green || named.color2 || Commons.Color.accent
  readonly property color yellow: named.yellow || named.color3 || Commons.Color.warning
  readonly property color red: named.red || named.color1 || Commons.Color.urgent
  readonly property color blue: named.blue || named.color4 || Commons.Color.accent

  readonly property var session: [green, yellow, red]
  readonly property var week: [Model.blend([blue, Commons.Color.background], 0.4), blue, red]

  // Omarchy replaces the file before it tells the shell about the new colors
  readonly property string palette: [Commons.Color.foreground, Commons.Color.background, Commons.Color.accent,
    Commons.Color.muted, Commons.Color.urgent].join()
  onPaletteChanged: file.reload()

  readonly property FileView file: FileView {
    path: Commons.Color.currentThemePath + "/colors.toml"
    printErrors: false
    onLoaded: {
      const colors = {}
      for (const line of text().split("\n")) {
        const match = line.match(/^\s*([\w-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})\b/)
        if (match)
          colors[match[1]] = match[2]
      }
      root.named = colors
    }
    onLoadFailed: root.named = {}
  }
}
