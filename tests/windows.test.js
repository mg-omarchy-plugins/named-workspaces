const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

test("a window's name goes into a tag and comes back", () => {
  const tag = Model.nameTag("Build – logs ✳")
  assert.match(tag, /^mg-name-[0-9a-f]+$/)
  assert.equal(Model.nameFromTags(["terminal*", tag + "*"]), "Build – logs ✳")
  assert.equal(Model.nameFromTags([tag]), "Build – logs ✳")
})

test("the name in a tag is cleaned like any other", () => {
  assert.equal(Model.nameFromTags([Model.nameTag("  two\n lines ")]), "two lines")
  assert.equal(Model.nameFromTags([Model.nameTag("x".repeat(80))]).length, 32)
})

test("no name gives no tag, and no tag gives no name", () => {
  assert.equal(Model.nameTag("   "), "")
  assert.equal(Model.nameFromTags(["terminal*"]), "")
  assert.equal(Model.nameFromTags(undefined), "")
})

test("a tag that is not a name is passed over", () => {
  assert.equal(Model.nameFromTags(["mg-name-zz", "mg-name-f", "mg-name-ff", "mg-name-"]), "")
})

test("a name cut through an emoji still makes a tag", () => {
  const name = Model.nameFromTags([Model.nameTag("x".repeat(31) + "😀")])
  assert.equal(name, "x".repeat(31))
})

test("naming takes the old name off the window first, and marks it as named", () => {
  const lua = Model.luaName("0x55AB", "Work")
  assert.match(lua, /^function\(\) local w = hl\.get_window\("address:0x55ab"\) if not w then return end /)
  assert.match(lua, /tag = "-" \.\. own/)
  assert.ok(lua.endsWith('hl.dispatch(hl.dsp.window.tag({ tag = "+' + Model.nameTag("Work") + '", window = w })) '
    + 'hl.dispatch(hl.dsp.window.tag({ tag = "+mg-named", window = w })) end'))
})

test("an empty name takes the old one off, and the mark with it", () => {
  const lua = Model.luaName("55ab", "")
  assert.match(lua, /tag = "-" \.\. own/)
  assert.ok(lua.endsWith('hl.dispatch(hl.dsp.window.tag({ tag = "-mg-named", window = w })) end'))
  assert.doesNotMatch(lua, /tag = "\+/)
})

test("a window about to be named is marked, for its title bar to come out", () => {
  assert.equal(Model.luaMark("0x55AB"), 'hl.dsp.window.tag({ tag = "+mg-named", window = "address:0x55ab" })')
})

test("an address that is not one names and marks nothing", () => {
  assert.equal(Model.luaName('0x1") os.exit() --', "Work"), "")
  assert.equal(Model.luaName("", "Work"), "")
  assert.equal(Model.luaMark('0x1") os.exit() --'), "")
})

test("the name goes over the title bar, which is the strip above what the window shows", () => {
  // A window whose content starts at 3222,86 on a monitor that starts at 1920,0.
  assert.deepEqual(Model.titleBox([3222, 86], [1246, 1332], 24, { x: 1920, y: 0, width: 5120, height: 1440 }),
    { x: 1302, y: 62, width: 1246, height: 24 })
})

test("it stays on the screen with a window that hangs off it", () => {
  const screen = { x: 0, y: 0, width: 1000, height: 800 }
  assert.deepEqual(Model.titleBox([-100, 5], [300, 200], 24, screen), { x: 0, y: 0, width: 200, height: 24 })
  assert.deepEqual(Model.titleBox([900, 100], [300, 200], 24, screen), { x: 900, y: 76, width: 100, height: 24 })
})

test("a window off the screen, or of no known size, has no place for a name", () => {
  const screen = { x: 0, y: 0, width: 1000, height: 800 }
  assert.equal(Model.titleBox([1200, 100], [300, 200], 24, screen), null)
  assert.equal(Model.titleBox([100, 900], [300, 200], 24, screen), null)
  assert.equal(Model.titleBox(undefined, undefined, 24, screen), null)
  assert.equal(Model.titleBox([0, 0], [0, 0], 24, screen), null)
})

test("how the title bars look is read from what Hyprland prints", () => {
  const printed = '{"option": "plugin:hyprbars:enabled", "bool": true, "set": true }\n\n\n'
    + '{"option": "plugin:hyprbars:bar_height", "int": 24, "set": true }\n\n\n'
    + '{"option": "plugin:hyprbars:bar_text_size", "int": 11, "set": true }\n\n\n'
    + '{"option": "plugin:hyprbars:bar_padding", "int": 10, "set": true }\n\n\n'
    + '{"option": "plugin:hyprbars:bar_text_font", "str": "monospace", "set": true }\n\n\n'
    + '{"option": "plugin:hyprbars:col.text", "int": 4292468730, "set": true }'
  assert.deepEqual(Model.barLook(printed), { enabled: true, height: 24, textSize: 11, padding: 10, font: "monospace", color: "#ffd9dffa" })
})

test("without the title bars there is nothing to write a name on", () => {
  assert.deepEqual(Model.barLook("no such option"), { enabled: false })
  assert.deepEqual(Model.barLook('{"option": "plugin:hyprbars:enabled", "bool": false, "set": true }'), { enabled: false })
})

test("the icon the title bar draws is left room beside the name", () => {
  assert.equal(Model.iconSize(24), 12)
  assert.equal(Model.iconSize(30), 18)
  assert.equal(Model.iconSize(40), 20)
})
