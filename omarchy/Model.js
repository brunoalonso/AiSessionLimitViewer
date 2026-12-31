.pragma library

// Rules for reading readings.jsonl and turning it into text and dots. They match the
// Windows overlay; see docs/readings-format.md and docs/design.md.
//
// A picture is { columns, rows, dots }, with each dot as [column, row, color].

const MINUTE = 60, HOUR = 60 * MINUTE, DAY = 24 * HOUR
const GAP_AFTER = HOUR // how long a reading says something about usage
const TAIL = 2 * 1024 * 1024 // several weeks of heavy use

const LAYOUTS = ["dots", "text", "stacked", "graph", "session", "week", "quiet"]
const RANGES = ["24h", "1w", "2w", "3w", "4w", "5w"]

// Times to mark in the graph. The most useful ones first; the others are shown where there
// is room.
const TICKS = [
  [HOUR, "1h"], [DAY, "1d"], [7 * DAY, "1w"], [5 * HOUR, "5h"], [15 * MINUTE, "15m"],
  [3 * DAY, "3d"], [14 * DAY, "2w"], [30 * MINUTE, "30m"], [5 * MINUTE, "5m"], [21 * DAY, "3w"]
]

function days(range) {
  return range === "24h" ? 1 : parseInt(range) * 7
}

// ---- Readings

// Returns the readings in complete lines of text, by limit.
function parse(text) {
  const limits = { session: [], week: [] }
  for (const line of text.split("\n")) {
    try {
      const reading = JSON.parse(line)
      if (reading.provider === "claude" && reading.window > 0
          && (reading.limit === "session" || reading.limit === "week"))
        limits[reading.limit].push(reading)
    } catch (e) {
      // Empty, cut-off or damaged line
    }
  }
  return limits
}

// The last reading, or null when nothing is known since the reset.
function current(readings, now) {
  const last = readings[readings.length - 1]
  return last && last.resets_at > now ? last : null
}

// Percentage that would be used by now if usage were spread evenly over the window.
function pace(reading, now) {
  return clamp(100 * (1 - (reading.resets_at - now) / reading.window), 0, 100)
}

// "critical", "warning", or "" when usage is fine.
function level(reading, now) {
  return reading.used >= 90 ? "critical"
    : reading.used >= 75 || reading.used > pace(reading, now) + 10 ? "warning"
    : ""
}

// The highest usage in each block of time, or null where nothing is known: before the first
// reading, after a reset, and after an hour without readings.
function peaks(readings, blocks) {
  return blocks.map(([from, to]) => {
    let low = 0, high = readings.length
    while (low < high) {
      const middle = (low + high) >> 1
      if (readings[middle].t < from)
        low = middle + 1
      else
        high = middle
    }
    // The reading before the block still counts at its start
    const last = readings[low - 1]
    let peak = last && Math.min(last.resets_at, last.t + GAP_AFTER) > from ? last.used : null
    for (let i = low; i < readings.length && readings[i].t < to; i++)
      peak = Math.max(peak || 0, readings[i].used)
    return peak
  })
}

// ---- Time axis
//
// Divides a range in days into columns, counted from now. The last hour is linear. Before
// that columns cover more and more time, close to a logarithmic scale. Every column covers a
// block of time that is fixed on the clock, so that the graph does not wobble. An axis is
// { sizes, ages }: the seconds in each column, and where it ends in seconds before now.

function timeAxis(columns, minutesPerColumn, range) {
  // Slower growth covers less time, so look for the slowest one that covers the range
  let low = 0.1, high = 1000
  for (let i = 0; i < 40; i++) {
    const middle = (low + high) / 2, ages = axisWith(columns, minutesPerColumn, middle).ages
    if (ages[ages.length - 1] >= range * DAY)
      low = middle
    else
      high = middle
  }
  return axisWith(columns, minutesPerColumn, low)
}

function axisWith(columns, minutesPerColumn, growth) {
  const linear = 60 / minutesPerColumn, sizes = [], ages = []
  let age = 0
  for (let i = 0; i < columns; i++) {
    const minutes = i < linear ? minutesPerColumn
      : minutesPerColumn * Math.exp(Math.min((i - linear + 0.5) / growth, 50))
    // The nearest of 1, 2, 4... minutes, up to 6 days
    sizes.push(MINUTE * Math.pow(2, clamp(Math.round(Math.log2(minutes)), 0, 13)))
    // Where blocks get larger, the first one overlaps the column before it, by half of the
    // difference on average
    age += i === 0 ? sizes[i] : (sizes[i] + sizes[i - 1]) / 2
    ages.push(age)
  }
  return { sizes, ages }
}

// The column that shows a reading of this age in seconds, counted from now.
function columnAt(axis, age) {
  const column = axis.ages.findIndex(end => end >= age)
  return column < 0 ? axis.ages.length - 1 : column
}

// The time that each column covers as [from, to], newest first, without the end itself.
function blocks(axis, now) {
  let to = Math.floor(now) + 1
  return axis.sizes.map(size => {
    const end = Math.ceil(to / size) * size
    to = end - size
    return [to, end]
  })
}

// The times to mark as { age, column, text }, for a graph that is some characters wide and
// starts with a label of its own.
function ticks(axis, range, width, firstLabel) {
  const labels = [{ column: 0, text: firstLabel }]
  for (const [age, text] of TICKS) {
    const middle = Math.floor(width * (1 - (columnAt(axis, age) + 0.5) / axis.sizes.length))
    const column = middle - Math.floor(text.length / 2), end = column + text.length
    if (age < range * DAY && end < width
        && !labels.some(l => column <= l.column + l.text.length && end >= l.column))
      labels.push({ age, column, text })
  }
  return labels.slice(1)
}

// ---- Text

function timeLeft(seconds) {
  const minutes = Math.floor(seconds / 60), hours = Math.floor(minutes / 60), wholeDays = Math.floor(hours / 24)
  return wholeDays > 0 ? `${wholeDays}d${hours % 24}h`
    : hours > 0 ? `${hours}h${String(minutes % 60).padStart(2, "0")}m`
    : `${minutes}m`
}

function ago(seconds) {
  return seconds < 60 ? "just now"
    : seconds < HOUR ? `${Math.floor(seconds / 60)} min ago`
    : seconds < DAY ? `${Math.floor(seconds / HOUR)}h ago`
    : `${Math.floor(seconds / DAY)}d ago`
}

// ---- Pictures

// Meters that fill up with usage, one above the other with an empty row between. The pace
// has a gap on each side to stand out. Items are { reading, colors }; a null reading
// leaves its meter blank.
function meters(items, columns, height, now, emptyColor, paceColor) {
  const dots = []
  items.forEach(({ reading, colors }, index) => {
    if (!reading)
      return
    const filled = Math.ceil(clamp(reading.used, 0, 100) / 100 * columns)
    const mark = clamp(Math.floor(pace(reading, now) / 100 * columns), 0, columns - 1)
    for (let column = 0; column < columns; column++) {
      if (Math.abs(column - mark) === 1)
        continue
      const color = column === mark ? paceColor
        : column < filled ? blend(colors, column / (columns - 1))
        : emptyColor
      for (let row = 0; row < height; row++)
        dots.push([column, index * (height + 1) + row, color])
    }
  })
  return { columns, rows: items.length * (height + 1) - 1, dots }
}

// The session grows up from the middle and the week grows down. Lines mark the ages in
// tickAges.
function history(limits, axis, levels, now, sessionColors, weekColors, tickAges, tickColor) {
  const dots = [], covered = new Set()
  const columns = axis.sizes.length, times = blocks(axis, now)

  function graph(readings, colors, row) {
    peaks(readings, times).forEach((used, index) => {
      if (used === null)
        return
      const column = columns - 1 - index
      // One dot for zero, to tell it apart from no data
      const count = clamp(Math.round(used / 100 * levels), 1, levels)
      for (let i = 0; i < count; i++) {
        dots.push([column, row(i), blend(colors, i / (levels - 1))])
        covered.add(row(i) * columns + column)
      }
    })
  }
  graph(limits.session, sessionColors, i => levels - 1 - i)
  graph(limits.week, weekColors, i => levels + i)

  for (const age of tickAges) {
    const column = columns - 1 - columnAt(axis, age)
    for (let row = 0; row < 2 * levels; row++)
      if (!covered.has(row * columns + column))
        dots.push([column, row, tickColor])
  }
  return { columns, rows: 2 * levels, dots }
}

function square(color) {
  const dots = []
  for (let i = 0; i < 9; i++)
    dots.push([i % 3, Math.floor(i / 3), color])
  return { columns: 3, rows: 3, dots }
}

// ---- Helpers

// Blends evenly spaced colors, from 0 to 1.
function blend(colors, position) {
  const at = clamp(position, 0, 1) * (colors.length - 1)
  const index = Math.min(Math.floor(at), colors.length - 2)
  const from = colors[index], to = colors[index + 1], amount = at - index
  return Qt.rgba(from.r + (to.r - from.r) * amount, from.g + (to.g - from.g) * amount,
    from.b + (to.b - from.b) * amount, 1)
}

function clamp(value, low, high) {
  return Math.max(low, Math.min(high, value))
}
