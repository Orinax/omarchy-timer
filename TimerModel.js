.pragma library

// Pure helpers for the timer widget: no QML, no clock reads, so they can be
// tested with plain node (see tests/model.test.js).

var MAX_DURATION_MS = (99 * 3600 + 59 * 60 + 59) * 1000
var MAX_LAPS = 99

function clamp(value, low, high) {
  return Math.max(low, Math.min(high, value))
}

function finiteNumber(value, fallback) {
  var n = Number(value)
  return isFinite(n) ? n : fallback
}

// The default, empty state. `anchorMs` is the wall-clock time the current run
// started; `elapsedBeforeMs` is what earlier runs (before a pause) added up to.
function emptyState() {
  return {
    mode: "stopwatch",
    running: false,
    anchorMs: 0,
    elapsedBeforeMs: 0,
    durationMs: 5 * 60 * 1000,
    laps: [],
    finished: false,
    soundEnabled: true
  }
}

// Turns anything (a parsed state file, a peer's snapshot) into a valid state.
// The state file is untrusted: every field is type-checked and bounded.
function normalize(raw) {
  var s = emptyState()
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return s
  s.mode = raw.mode === "timer" ? "timer" : "stopwatch"
  s.running = raw.running === true
  s.anchorMs = clamp(finiteNumber(raw.anchorMs, 0), 0, 8.64e15)
  s.elapsedBeforeMs = clamp(finiteNumber(raw.elapsedBeforeMs, 0), 0, 8.64e15)
  s.durationMs = clamp(Math.round(finiteNumber(raw.durationMs, s.durationMs) / 1000) * 1000, 0, MAX_DURATION_MS)
  s.finished = raw.finished === true && s.mode === "timer"
  s.soundEnabled = raw.soundEnabled !== false
  if (Array.isArray(raw.laps)) {
    var laps = []
    for (var i = 0; i < raw.laps.length && laps.length < MAX_LAPS; i++) {
      var lap = finiteNumber(raw.laps[i], -1)
      if (lap >= 0) laps.push(lap)
    }
    s.laps = laps
  }
  if (s.running && s.anchorMs <= 0) s.running = false
  if (s.finished) s.running = false
  return s
}

function elapsed(running, anchorMs, elapsedBeforeMs, nowMs) {
  return elapsedBeforeMs + (running ? Math.max(0, nowMs - anchorMs) : 0)
}

function remaining(durationMs, elapsedMs) {
  return Math.max(0, durationMs - elapsedMs)
}

// Splits milliseconds into whole hours, minutes, seconds and centiseconds.
function split(ms) {
  var total = Math.max(0, Math.floor(ms))
  var cs = Math.floor((total % 1000) / 10)
  var seconds = Math.floor(total / 1000)
  return {
    h: Math.floor(seconds / 3600),
    m: Math.floor((seconds % 3600) / 60),
    s: seconds % 60,
    cs: cs
  }
}

function pad2(n, fmt) {
  var f = fmt || String
  return n < 10 ? f(0) + f(n) : f(n)
}

// "1:02:03" or "2:03". A countdown rounds up, so it shows 0:01 until the last
// moment rather than 0:00 a second early. `fmt` localizes each figure.
function clock(ms, roundUp, fmt) {
  var f = fmt || String
  var whole = roundUp ? Math.ceil(Math.max(0, ms) / 1000) * 1000 : ms
  var t = split(whole)
  if (t.h > 0) return f(t.h) + ":" + pad2(t.m, f) + ":" + pad2(t.s, f)
  return f(t.m) + ":" + pad2(t.s, f)
}

// Centiseconds as two figures, for the stopwatch's fine display.
function centis(ms, fmt) {
  return pad2(split(ms).cs, fmt)
}

function durationFromParts(h, m, s) {
  var total = (clamp(Math.floor(h), 0, 99) * 3600 + clamp(Math.floor(m), 0, 59) * 60 + clamp(Math.floor(s), 0, 59)) * 1000
  return clamp(total, 0, MAX_DURATION_MS)
}

// Steps one part of a duration up or down, wrapping minutes and seconds
// within their range the way a kitchen timer's dial does.
function stepPart(durationMs, part, delta) {
  var t = split(durationMs)
  if (part === "h") t.h = clamp(t.h + delta, 0, 99)
  else if (part === "m") t.m = (t.m + delta + 60) % 60
  else t.s = (t.s + delta + 60) % 60
  return durationFromParts(t.h, t.m, t.s)
}

// A `.pragma library` script is one instance per shell, shared by every
// monitor's copy of the widget, so this records which countdown has already
// announced itself: the first copy to claim it notifies, the rest stay quiet.
var claimedAlerts = {}

function claimAlert(key) {
  if (claimedAlerts[key]) return false
  claimedAlerts = {}
  claimedAlerts[key] = true
  return true
}

// Splits, newest first: { index, splitMs, totalMs }.
function lapRows(laps, limit) {
  var rows = []
  for (var i = laps.length - 1; i >= 0 && rows.length < limit; i--) {
    rows.push({ index: i + 1, splitMs: laps[i] - (i > 0 ? laps[i - 1] : 0), totalMs: laps[i] })
  }
  return rows
}

if (typeof module !== "undefined") {
  module.exports = { MAX_DURATION_MS: MAX_DURATION_MS, MAX_LAPS: MAX_LAPS, emptyState: emptyState, normalize: normalize,
    elapsed: elapsed, remaining: remaining, split: split, pad2: pad2, clock: clock, centis: centis,
    durationFromParts: durationFromParts, stepPart: stepPart, lapRows: lapRows, claimAlert: claimAlert }
}
