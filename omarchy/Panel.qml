import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Opens under the bar widget and shows both limits in full, with their history.
Panel {
  id: root
  moduleName: "bruno.ai-session-limit-viewer"
  manageIpc: false

  property Item anchorItem: null
  property var hostWidget: null

  function switchPanel(direction) {
    return bar ? bar.switchPanelFrom(hostWidget, direction) : false
  }

  function moveRange(step) {
    const index = Model.RANGES.indexOf(hostWidget.range) + step
    if (index >= 0 && index < Model.RANGES.length)
      hostWidget.setRange(Model.RANGES[index])
  }

  KeyboardPanel {
    id: popup
    anchorItem: root.anchorItem
    owner: root.hostWidget
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: fittedContentWidth(content.implicitWidth + 2 * padding + Border.left(borderSpec) + Border.right(borderSpec))
    contentHeight: fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: direction => root.switchPanel(direction)
      onMoveRequested: (dx, dy) => root.moveRange(dx)

      Loader {
        id: content
        active: popup.visible && root.hostWidget !== null
        sourceComponent: view
      }
    }
  }

  Component {
    id: view

    Item {
      id: content

      readonly property var host: root.hostWidget
      readonly property Theme theme: host.theme

      implicitWidth: cells.x(cells.columns)
      implicitHeight: history.y + history.height

      // Character cells, like in a terminal
      QtObject {
        id: cells

        readonly property int left: 4 // where meters and the graph start
        readonly property int right: left + 50
        readonly property int columns: right + 2
        readonly property Theme theme: content.theme
        readonly property font font: ({
          family: root.bar ? root.bar.fontFamily : Style.font.family,
          pixelSize: Style.font.body
        })
        readonly property real cellWidth: sample.advanceWidth / 10
        readonly property real cellHeight: snap(metrics.height)
        readonly property real dotSpacing: Math.min(cellWidth / 2, cellHeight / 4)

        // Positions in whole monitor pixels
        readonly property real ratio: content.QsWindow.window ? content.QsWindow.window.devicePixelRatio : 1
        readonly property real line: Math.max(1, Math.round(ratio)) / ratio
        function snap(value) { return Math.round(value * ratio) / ratio }
        function x(column) { return snap(column * cellWidth) }
        function y(row) { return snap(row * cellHeight) }
      }
      TextMetrics {
        id: sample
        font: cells.font
        text: "0000000000"
      }
      FontMetrics {
        id: metrics
        font: cells.font
      }

      Box {
        id: limits
        grid: cells
        rows: 4
        title: "Limits"
        rightColumns: status.text.length

        Box.Cell {
          id: status
          grid: cells
          column: limits.rightColumn
          text: content.host.status
          color: content.theme.dim
        }

        Repeater {
          model: ["session", "week"]

          Item {
            id: limit

            required property int index
            required property string modelData
            readonly property var reading: content.host[modelData]
            readonly property string level: reading ? Model.level(reading, content.host.now) : ""
            readonly property string used: reading ? Math.round(reading.used) + "%" : ""
            readonly property string timeLeft: reading ? Model.timeLeft(reading.resets_at - content.host.now) : ""

            y: cells.y(index + 1)

            Box.Cell {
              grid: cells
              column: 2
              text: limit.index === 0 ? "S" : "W"
            }
            Dots {
              id: meter
              x: cells.x(cells.left)
              y: cells.snap((cells.cellHeight - height) / 2)
              spacing: cells.dotSpacing
              picture: Model.meters([{ reading: limit.reading, colors: content.theme[limit.modelData] }],
                Math.floor((cells.right - 12 - cells.left) * cells.cellWidth * ratio / pitch), 3,
                content.host.now, content.theme.muted, content.theme.bright)
            }
            Box.Cell {
              grid: cells
              column: cells.right - 7 - text.length
              text: limit.used
              color: limit.level === "critical" ? content.theme.red
                : limit.level === "warning" ? content.theme.yellow
                : content.theme.text
            }
            Box.Cell {
              grid: cells
              column: cells.right - text.length
              text: limit.timeLeft
            }
          }
        }
      }

      Box {
        id: history

        readonly property int range: Model.days(content.host.range)
        // Leave out labels that would touch the first one or stick out at the end
        readonly property var ticks: Model.TICKS.filter(([age]) => {
          const column = Model.position(age, range) * 50
          return column > 4.5 && column < 48
        })

        y: limits.height
        grid: cells
        rows: 10
        title: "History"
        rightColumns: Model.RANGES.join(" ").length
        labels: [[cells.left, content.host.range]].concat(ticks.map(([age, text]) =>
          [Math.floor(cells.left + Model.position(age, range) * 50) - Math.floor(text.length / 2), text]))

        Repeater {
          model: Model.RANGES

          Box.Cell {
            required property int index
            required property string modelData
            readonly property bool selected: modelData === content.host.range

            grid: cells
            column: history.rightColumn + Model.RANGES.slice(0, index).join(" ").length + (index > 0 ? 1 : 0)
            text: modelData
            color: selected || pointer.containsMouse ? content.theme.bright : content.theme.dim
            font.bold: selected

            MouseArea {
              id: pointer
              anchors.fill: parent
              anchors.margins: -cells.cellWidth / 2
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: content.host.setRange(parent.modelData)
            }
          }
        }

        Box.Cell {
          grid: cells
          column: 2
          row: 3
          text: "S"
        }
        Box.Cell {
          grid: cells
          column: 2
          row: 6
          text: "W"
        }
        Dots {
          x: cells.x(cells.left)
          y: cells.y(1) + cells.snap((8 * cells.cellHeight - height) / 2)
          spacing: cells.dotSpacing
          picture: Model.history(content.host.limits, Math.floor(50 * cells.cellWidth * ratio / pitch),
            Math.floor(4 * cells.cellHeight * ratio / pitch), history.range, content.host.now,
            content.theme.session, content.theme.week, history.ticks.map(([age]) => age), content.theme.muted)
        }
      }
    }
  }
}
