import QtQuick

// A rounded border in the style of btop, with a title set into its top and labels into its
// bottom. Everything is placed on the character grid of its parent.
Item {
  id: root

  required property QtObject grid
  required property int rows
  property string title: ""
  property int rightColumns: 0 // length of the text that the parent puts at rightColumn
  property var labels: [] // [column, text], from left to right

  readonly property int rightColumn: grid.columns - 3 - rightColumns

  width: grid.x(grid.columns)
  height: grid.y(rows)

  // Text that starts at a column of the grid
  component Cell: Text {
    required property QtObject grid
    property int column: 0
    property int row: 0

    x: grid.x(column)
    y: grid.y(row)
    height: grid.cellHeight
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    font.family: grid.font.family
    font.pixelSize: grid.font.pixelSize
    color: grid.theme.text
  }

  PixelCanvas {
    neededWidth: root.width
    neededHeight: root.height

    readonly property color color: root.grid.theme.muted
    readonly property string gaps: [root.title.length, root.rightColumns, root.labels.join()].join()
    onColorChanged: requestPaint()
    onGapsChanged: requestPaint()

    onPaint: {
      const context = getContext("2d"), grid = root.grid, line = grid.line
      const left = grid.x(0.5), right = grid.x(grid.columns - 0.5)
      const top = grid.y(0.5), bottom = grid.y(root.rows - 0.5)
      const radius = grid.snap(grid.cellWidth / 2)
      context.reset()
      context.fillStyle = context.strokeStyle = color
      context.lineWidth = line

      const horizontal = (from, to, y) => { if (to > from) context.fillRect(from, y, to - from, line) }
      const vertical = (x, from, to) => context.fillRect(x, from, line, to - from)

      vertical(left, top + radius, bottom - radius + line)
      vertical(right, top + radius, bottom - radius + line)
      const corner = (x, y, start) => {
        context.beginPath()
        context.arc(x + line / 2, y + line / 2, radius, start * Math.PI / 2, (start + 1) * Math.PI / 2)
        context.stroke()
      }
      corner(right - radius, bottom - radius, 0)
      corner(left + radius, bottom - radius, 1)
      corner(left + radius, top + radius, 2)
      corner(right - radius, top + radius, 3)

      // The top border bends down around each title
      let x = left + radius
      const opening = (column, length) => {
        const start = grid.x(column - 0.5), end = grid.x(column + length + 0.5)
        horizontal(x, start + line, top)
        vertical(start, top, grid.y(1))
        vertical(end, top, grid.y(1))
        x = end
      }
      opening(3, root.title.length)
      if (root.rightColumns > 0)
        opening(root.rightColumn, root.rightColumns)
      horizontal(x, right - radius + line, top)

      x = left + radius
      for (const [column, text] of root.labels) {
        horizontal(x, grid.x(column - 0.4), bottom)
        x = grid.x(column + text.length + 0.4)
      }
      horizontal(x, right - radius + line, bottom)
    }
  }

  Cell {
    grid: root.grid
    column: 3
    text: root.title
    color: root.grid.theme.bright
    font.bold: true
  }

  Repeater {
    model: root.labels

    Cell {
      required property var modelData
      grid: root.grid
      column: modelData[0]
      row: root.rows - 1
      text: modelData[1]
      color: root.grid.theme.dim
    }
  }
}
