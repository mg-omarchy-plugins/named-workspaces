const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

test("names are trimmed, single-line and bounded", () => {
  assert.equal(Model.cleanName("  legal\n platform "), "legal platform")
  assert.equal(Model.cleanName("x".repeat(80)).length, 32)
  assert.equal(Model.cleanNames(Array(20).fill("a")).length, 10)
  assert.deepEqual(Model.cleanNames(["a", " ", null, "b"]), ["a", "b"])
})

test("a broken file is told apart from an empty one", () => {
  assert.deepEqual(Model.parse(""), {})
  assert.equal(Model.parse("{oops"), null)
  assert.equal(Model.parse("[]"), null)
  assert.deepEqual(Model.parse('{"1":["a","b"],"note":["c"]}'), { 1: ["a", "b"] })
})

test("list edits leave the original alone", () => {
  const names = ["a", "b", "c"]
  assert.deepEqual(Model.swapped(names, 0, 1), ["b", "a", "c"])
  assert.deepEqual(Model.without(names, 1), ["a", "c"])
  assert.deepEqual(names, ["a", "b", "c"])
})

test("removing hands windows to a neighbor and closes the gap", () => {
  const middle = Model.luaRemove(10, 1, 4, "eDP-1", true)
  assert.match(middle, /workspace = "11"/)
  assert.match(middle, /focus\(1, "eDP-1"\)/)
  assert.match(middle, /renumber\(12, 9999\) renumber\(13, 12\) renumber\(14, 13\) end$/)
  const first = Model.luaRemove(0, 0, 2, "eDP-1", false)
  assert.match(first, /workspace = "2"/)
  assert.doesNotMatch(first, /focus/)
  assert.match(first, /renumber\(1, 9999\) renumber\(2, 1\) end$/)
})

test("swapping goes through the spare number", () => {
  assert.match(Model.luaSwap(10, 0, 1), /renumber\(11, 9999\) renumber\(12, 11\) renumber\(9999, 12\) end$/)
})
