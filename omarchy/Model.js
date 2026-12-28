.pragma library

// Rules for reading readings.jsonl and turning it into text and dots. They match the
// Windows overlay; see docs/readings-format.md and docs/design.md.
//
// A picture is { columns, rows, dots }, with each dot as [column, row, color].

const HOUR = 3600, DAY = 24 * HOUR
const GAP_AFTER = HOUR // how long a reading says something about usage
const LOG_STRETCH = 288 // larger values give recent time more room
const TAIL = 2 * 1024 * 1024 // several weeks of heavy use

const LAYOUTS = ["dots", "text", "stacked", "graph", "session", "week", "quiet"]
const RANGES = ["24h", "1w", "2w", "3w", "4w", "5w"]

const TICKS = [
  [21 * DAY, "3w"], [14 * DAY, "2w"], [7 * DAY, "1w"], [3 * DAY, "3d"],
  [DAY, "1d"], [5 * HOUR, "5h"], [HOUR, "1h"], [HOUR / 4, "15m"]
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

// The highest usage in each span between two consecutive times, or null where nothing is
// known: before the first reading, after a reset, and after an hour without readings.
function peaks(readings, times) {
  const result = []
  let next = 0, last = null
  for (let i = 0; i < times.length - 1; i++) {
    let peak = null
    while (next < readings.length && readings[next].t <= times[i])
      last = readings[next++]
    if (last && Math.min(last.resets_at, last.t + GAP_AFTER) > times[i])
      peak = last.used
    while (next < readings.length && readings[next].t <= times[i + 1]) {
      last = readings[next++]
      peak = Math.max(peak || 0, last.used)
    }
    result.push(peak)
  }
  return result
}

// ---- Logarithmic time axis, from 0 (oldest) to 1 (now)

function position(age, range) {
  return 1 - Math.log(1 + age / (range * DAY / LOG_STRETCH)) / Math.log(1 + LOG_STRETCH)
}

function ageAt(position, range) {
  return range * DAY / LOG_STRETCH * (Math.exp((1 - position) * Math.log(1 + LOG_STRETCH)) - 1)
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
function history(limits, columns, levels, range, now, sessionColors, weekColors, tickAges, tickColor) {
  const dots = [], covered = new Set()
  const times = []
  for (let i = 0; i <= columns; i++)
    times.push(now - Math.floor(ageAt(i / columns, range)))

  function graph(readings, colors, row) {
    peaks(readings, times).forEach((used, column) => {
      if (used === null)
        return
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
    const column = clamp(Math.floor(position(age, range) * columns), 0, columns - 1)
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
