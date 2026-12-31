import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Shows how much of each limit is used, in one of several layouts, and opens the panel
// when clicked. The layouts and settings are described in docs/omarchy.md.
BarWidget {
  id: root
  moduleName: "brunoalonso.ai-limits-viewer"

  // ---- Settings. "omarchy bar set" stores plain text, also for true and false.
  readonly property string layout: Model.LAYOUTS.includes(setting("layout", "")) ? setting("layout", "") : "dots"
  readonly property bool percent: String(setting("percent", false)) === "true"
  readonly property string range: Model.RANGES.includes(setting("range", "")) ? setting("range", "") : "2w"

  function setRange(value) {
    if (value === range)
      return
    // Show it at once; the same value comes back from shell.json
    settings = Object.assign({}, settings, { range: value })
    if (bar)
      bar.run("omarchy bar set " + Util.shellQuote(moduleName) + " range " + value)
  }

  // ---- Readings
  property var limits: ({ session: [], week: [] })
  property int parsed: 0 // characters of the file that are already in limits
  property string lastParsed: "" // the end of those characters
  property bool missing: true
  property real now: Date.now() / 1000

  // The current reading of each limit, or null when nothing is known since the reset
  readonly property var session: Model.current(limits.session, now)
  readonly property var week: Model.current(limits.week, now)

  readonly property string status: {
    const lastSession = limits.session[limits.session.length - 1]
    const lastWeek = limits.week[limits.week.length - 1]
    if (!lastSession && !lastWeek)
      return "no data yet"
    if (lastSession && !session)
      return "waiting for data"
    return "updated " + Model.ago(now - Math.max(lastSession ? lastSession.t : 0, lastWeek ? lastWeek.t : 0))
  }

  function read(text) {
    if (text.slice(parsed - lastParsed.length, parsed) !== lastParsed) { // cleared or replaced
      limits = { session: [], week: [] }
      parsed = 0
    }
    const end = text.lastIndexOf("\n") + 1
    const added = Model.parse(text.slice(Math.max(parsed, end - Model.TAIL), end))
    limits = { session: limits.session.concat(added.session), week: limits.week.concat(added.week) }
    parsed = end
    lastParsed = text.slice(Math.max(0, end - 200), end)
    now = Date.now() / 1000
  }

  FileView {
    id: file
    path: Quickshell.env("HOME") + "/.ai-session-limit-viewer/readings.jsonl"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.missing = false
      root.read(text())
    }
    onLoadFailed: {
      root.missing = true
      root.read("")
    }
  }

  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: {
      root.now = Date.now() / 1000
      if (root.missing)
        file.reload()
    }
  }

  readonly property Theme theme: Theme {}

  // ---- Bar. Its text color can depend on the wallpaper, so the grays are shades of it.
  readonly property color foreground: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color dim: Util.alpha(foreground, 0.55)
  readonly property color emptyDots: Util.alpha(foreground, 0.28)

  readonly property var graphAxis: Model.timeAxis(34, 4, 1)

  readonly property var sessionPicture: {
    const s = { reading: session, colors: theme.session }, w = { reading: week, colors: theme.week }
    switch (layout) {
    case "dots": return meters([s], 22, 3)
    case "session": return meters([s], 30, 3)
    case "stacked": return meters([s, w], 30, 2)
    case "graph": return shown(Model.history(limits, graphAxis, 4, now, theme.session, theme.week, [], emptyDots))
    case "quiet": return lamp(session)
    }
    return null
  }
  readonly property var weekPicture: {
    const w = { reading: week, colors: theme.week }
    switch (layout) {
    case "dots": return meters([w], 22, 3)
    case "week": return meters([w], 30, 3)
    case "quiet": return lamp(week)
    }
    return null
  }

  function shown(picture) {
    return picture.dots.length > 0 ? picture : null
  }

  function meters(items, columns, height) {
    return shown(Model.meters(items, columns, height, now, emptyDots, foreground))
  }

  function lamp(reading) {
    return reading ? Model.square(levelColor(reading, theme.green)) : null
  }

  function levelColor(reading, normal) {
    const level = Model.level(reading, now)
    return level === "critical" ? theme.red : level === "warning" ? theme.yellow : normal
  }

  // A limit without a current reading shows only its letter, so there is always something
  // to click
  function letter(name, reading) {
    switch (layout) {
    case "dots":
    case "text": return name
    case "session": return name === "S" ? name : ""
    case "week": return name === "W" ? name : ""
    case "quiet": return reading ? "" : name
    }
    return sessionPicture ? "" : name
  }

  function value(name, reading) {
    if (!reading || layout === (name === "S" ? "week" : "session"))
      return ""
    const used = Math.round(reading.used)
    return percent ? used + "%" : layout === "text" ? String(used) : ""
  }

  function timeLeft(reading) {
    return reading ? Model.timeLeft(reading.resets_at - now) : ""
  }

  function summary(name, reading) {
    return !reading ? name + " unknown"
      : `${name} ${Math.round(reading.used)}%, resets in ${timeLeft(reading)}`
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button

    readonly property real length: content.implicitWidth + 2 * scaledHorizontalMargin

    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : length
    fixedHeight: root.vertical ? length : -1
    tooltipText: root.summary("S", root.session) + "\n" + root.summary("W", root.week)
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton)
        root.toggle()
    }

    // On a vertical bar the whole row is turned
    Row {
      id: content
      anchors.centerIn: parent
      spacing: Style.space(6)
      rotation: !root.vertical ? 0 : root.bar.position === "left" ? -90 : 90

      component Label: Text {
        anchors.verticalCenter: parent.verticalCenter
        // Center the figures instead of the line, like the labels of other widgets
        anchors.verticalCenterOffset: (metrics.descent - metrics.ascent + metrics.tightBoundingRect("0").height) / 2
        visible: text !== ""
        textFormat: Text.PlainText
        renderType: parent.rotation === 0 ? Text.NativeRendering : Text.QtRendering

        FontMetrics {
          id: metrics
          font: parent.font
        }
      }

      component Picture: Dots {
        anchors.verticalCenter: parent.verticalCenter
      }

      readonly property font font: ({ family: button.fontFamily, pixelSize: button.fontSize })
      // Eight dots, the height of the graph, must fit in the bar
      readonly property real dotSpacing: Math.min(sample.advanceWidth("0") / 2, root.barSize / 8)

      FontMetrics {
        id: sample
        font: content.font
      }

      Label {
        text: root.letter("S", root.session)
        font: content.font
        color: root.session && root.layout !== "text" ? root.foreground : root.dim
      }
      Picture {
        picture: root.sessionPicture
        spacing: content.dotSpacing
      }
      Label {
        text: root.value("S", root.session)
        font: content.font
        color: root.session ? root.levelColor(root.session, root.foreground) : root.dim
      }
      Label {
        text: root.layout === "session" ? root.timeLeft(root.session) : ""
        font: content.font
        color: root.foreground
      }
      Item { // more room between the two limits
        width: 1
        height: 1
        visible: root.layout === "dots" || root.layout === "text" || root.layout === "quiet" && root.percent
      }
      Label {
        text: root.letter("W", root.week)
        font: content.font
        color: root.week && root.layout !== "text" ? root.foreground : root.dim
      }
      Picture {
        picture: root.weekPicture
        spacing: content.dotSpacing
      }
      Label {
        text: root.value("W", root.week)
        font: content.font
        color: root.week ? root.levelColor(root.week, root.foreground) : root.dim
      }
      Label {
        text: root.layout === "week" ? root.timeLeft(root.week) : ""
        font: content.font
        color: root.foreground
      }
    }
  }

  // ---- Panel. The shell opens and closes it through these too.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing : false

  function open() { panelLoader.item.open() }
  function close() { panelLoader.item.close() }
  function toggle() { panelLoader.item.toggle() }
  function closeForPopoutSwitch() { panelLoader.item.closeForPopoutSwitch() }

  Loader {
    id: panelLoader
    visible: false
    source: Qt.resolvedUrl("Panel.qml")
    onLoaded: {
      item.bar = Qt.binding(() => root.bar)
      item.anchorItem = button
      item.hostWidget = root
    }
  }
}
