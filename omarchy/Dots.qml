import QtQuick

// Draws a picture from Model.js as small square dots, in whole monitor pixels.
Item {
  id: root

  property var picture: null
  property real spacing: 4 // wanted distance between dots, before rounding

  readonly property real ratio: canvas.ratio
  readonly property int pitch: Math.max(3, Math.round(spacing * ratio))
  readonly property int size: Math.floor((pitch + 1) / 2)

  visible: picture !== null
  implicitWidth: picture ? (picture.columns * pitch - pitch + size) / ratio : 0
  implicitHeight: picture ? (picture.rows * pitch - pitch + size) / ratio : 0

  onPictureChanged: canvas.requestPaint()
  onPitchChanged: canvas.requestPaint()

  PixelCanvas {
    id: canvas
    neededWidth: root.implicitWidth
    neededHeight: root.implicitHeight
    antialiasing: false

    onPaint: {
      const context = getContext("2d")
      context.reset()
      if (!root.picture)
        return
      const step = root.pitch / ratio, side = root.size / ratio
      for (const [column, row, color] of root.picture.dots) {
        context.fillStyle = color
        context.fillRect(column * step, row * step, side, side)
      }
    }
  }
}
