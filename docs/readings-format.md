# Readings format

`~/.ai-session-limit-viewer/readings.jsonl`, the same path on every OS. One JSON object per
line, oldest first:

    {"t":1798000000,"provider":"claude","limit":"session","used":78,"resets_at":1798006480,"window":18000}
    {"t":1798000000,"provider":"claude","limit":"week","used":41.5,"resets_at":1798300000,"window":604800}

| Field | Meaning |
|---|---|
| `t` | When the reading was recorded |
| `provider` | AI tool, `claude` for now |
| `limit` | `session` (5 hours) or `week` (7 days) |
| `used` | Percentage used, 0 to 100, may have decimals |
| `resets_at` | When the window resets |
| `window` | Window length in seconds |

Times are Unix seconds, UTC.

## Rules for front ends

- Never write readings; only the collector does. A front end may empty the file when the
  user asks to clear the history.
- The current value of a limit is its last line.
- Skip lines that are not valid JSON; a write can be cut off.
- Read from the end and stop at the oldest time you show. The file is never trimmed.
- If `resets_at` has passed, the current usage is unknown: show "waiting for data" and no
  value.
- A reading stays valid until the next one, but no longer than an hour or its reset. Draw
  nothing after that.
- If the file does not exist, show "no data yet".
- Skip providers and limits the front end does not know. The Windows overlay
  shows only `claude`, with `session` and `week`.
