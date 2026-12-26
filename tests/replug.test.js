const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

test("a file of the plugin is found from its address", () => {
  assert.equal(Model.localPath("file:///home/me/.config/omarchy/plugins/mg.named-workspaces/replug.lua"), "/home/me/.config/omarchy/plugins/mg.named-workspaces/replug.lua")
  assert.equal(Model.localPath("file:///home/me/my%20plugins/replug.lua"), "/home/me/my plugins/replug.lua")
  assert.equal(Model.localPath("/home/me/replug.lua"), "/home/me/replug.lua")
})

test("an address that is no file here gives nothing to run", () => {
  assert.equal(Model.localPath("qs:@/plugins/replug.lua"), "")
  assert.equal(Model.localPath("https://example.com/replug.lua"), "")
  assert.equal(Model.localPath(""), "")
  assert.equal(Model.luaRun(""), "")
})

test("Hyprland is asked to run the file, whatever its name", () => {
  assert.equal(Model.luaRun("/home/me/replug.lua"), 'function() dofile("/home/me/replug.lua") end')
  assert.equal(Model.luaRun('/home/me/odd"name\\x.lua'), 'function() dofile("/home/me/odd\\"name\\\\x.lua") end')
})
