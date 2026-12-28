import QtQuick
import Quickshell

// A canvas that shows its drawing pixel by pixel at any display scale. An ordinary one has
// a whole number of units, which at most scales is not a whole number of monitor pixels, so
// it gets stretched. This one grows to the next size that is whole in both.
Canvas {
  required property real neededWidth
  required property real neededHeight

  readonly property real ratio: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

  function wholeSize(length) {
    let size = Math.ceil(length)
    // Scales are multiples of 1/120
    for (let i = 0; i < 120 && size * ratio % 1 > 0.001; i++)
      size++
    return size
  }

  // Slightly off, as halfway between two pixels some would be drawn twice and others never
  x: 0.03 / ratio
  y: 0.03 / ratio
  width: wholeSize(neededWidth)
  height: wholeSize(neededHeight)
  smooth: false

  // Requests to paint are lost while hidden
  onVisibleChanged: if (visible) requestPaint()
}
