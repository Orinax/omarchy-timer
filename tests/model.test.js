// Run with: node --test tests/
const test = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

// Load the QML JavaScript library without its `.pragma library` line.
const source = fs.readFileSync(path.join(__dirname, "..", "TimerModel.js"), "utf8").replace(/^\.pragma library\s*/, "")
const sandbox = { module: { exports: {} } }
vm.runInNewContext(source, sandbox)
const M = sandbox.module.exports

test("clock formats minutes and hours", () => {
  assert.strictEqual(M.clock(0, false), "0:00")
  assert.strictEqual(M.clock(754000, false), "12:34")
  assert.strictEqual(M.clock(3723000, false), "1:02:03")
})

test("countdown rounds up so it never shows 0:00 early", () => {
  assert.strictEqual(M.clock(200, true), "0:01")
  assert.strictEqual(M.clock(59001, true), "1:00")
  assert.strictEqual(M.clock(0, true), "0:00")
})

test("elapsed and remaining", () => {
  assert.strictEqual(M.elapsed(true, 1000, 500, 4000), 3500)
  assert.strictEqual(M.elapsed(false, 1000, 500, 4000), 500)
  assert.strictEqual(M.remaining(1000, 5000), 0)
})

test("stepPart wraps minutes and seconds, clamps hours", () => {
  assert.strictEqual(M.stepPart(0, "m", -1), 59 * 60000)
  assert.strictEqual(M.stepPart(59000, "s", 1), 0)
  assert.strictEqual(M.stepPart(0, "h", -1), 0)
  assert.strictEqual(M.stepPart(0, "h", 1), 3600000)
})

test("normalize rejects bad state", () => {
  const s = M.normalize({ mode: "<img src=x>", running: true, anchorMs: "nope", durationMs: 1e20, laps: [1, "x", -5, 3], finished: "yes" })
  assert.strictEqual(s.mode, "stopwatch")
  assert.strictEqual(s.running, false) // no valid anchor
  assert.strictEqual(s.durationMs, M.MAX_DURATION_MS)
  assert.deepStrictEqual(Array.from(s.laps), [1, 3])
  assert.strictEqual(s.finished, false)
  assert.strictEqual(M.normalize(null).mode, "stopwatch")
  assert.strictEqual(M.normalize([1, 2]).mode, "stopwatch")
})

test("lapRows lists newest first with splits", () => {
  const rows = M.lapRows([1000, 3000, 6000], 2)
  assert.strictEqual(rows.length, 2)
  assert.strictEqual(rows[0].index, 3)
  assert.strictEqual(rows[0].splitMs, 3000)
  assert.strictEqual(rows[1].splitMs, 2000)
})

test("claimAlert lets one caller through per countdown", () => {
  assert.strictEqual(M.claimAlert("a"), true)
  assert.strictEqual(M.claimAlert("a"), false)
  assert.strictEqual(M.claimAlert("b"), true)
})
