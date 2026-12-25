const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

const homes = { a: 11, b: 12, c: 13, other: 2 }

test("minimized windows follow a workspace that moves", () => {
  assert.deepEqual(Model.homesSwapped(homes, 10, 0, 1), { a: 12, b: 11, c: 13, other: 2 })
})

test("and go where a removed one's windows go", () => {
  assert.deepEqual(Model.homesRemoved(homes, 10, 1, 10), { a: 11, b: 11, c: 12, other: 2 })
  assert.deepEqual(Model.homesRemoved(homes, 10, 0, 10), { a: 11, b: 11, c: 12, other: 2 })
})

test("addresses compare however they are written", () => {
  assert.equal(Model.address("0x55AB"), Model.address("55ab"))
})
