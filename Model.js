// The parts that need neither Quickshell nor Hyprland: the lists of names, and
// the Lua that renumbers workspaces to follow them.
//
// A name belongs to a slot, its place in the list. Slot 1 of a monitor is what
// Super + 1 goes to there, so moving or removing a name renumbers workspaces.

var MAX = 10
var MAX_LENGTH = 32
// Where a workspace waits while two trade numbers. No monitor owns it.
var SPARE = 9999

function cleanName(value) {
  return String(value || "").replace(/[\x00-\x1f\x7f]/g, " ").replace(/\s+/g, " ").trim().slice(0, MAX_LENGTH).trim()
}

function cleanNames(list) {
  return (Array.isArray(list) ? list : []).map(cleanName).filter(function(name) { return name !== "" }).slice(0, MAX)
}

// Monitor block -> names. Null when the file is there but is not ours to
// overwrite, such as one with a typo in it.
function parse(text) {
  if (!String(text || "").trim()) return {}
  var data
  try { data = JSON.parse(text) } catch (error) { return null }
  if (!data || typeof data !== "object" || Array.isArray(data)) return null
  var store = {}
  for (var key in data) if (/^\d+$/.test(key)) store[key] = cleanNames(data[key])
  return store
}

function swapped(names, a, b) {
  var next = names.slice()
  next[a] = names[b]
  next[b] = names[a]
  return next
}

function without(names, index) {
  return names.filter(function(name, i) { return i !== index })
}

// The workspace that takes in the windows of a removed one.
function heir(index) {
  return index > 0 ? index - 1 : 1
}

var RENUMBER = "local function renumber(from, to) if hl.get_workspace(from) then "
  + "hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(from), id = to })) end end "

function luaSwap(base, a, b) {
  var first = base + a + 1, second = base + b + 1
  return "function() " + RENUMBER
    + "renumber(" + first + ", " + SPARE + ") "
    + "renumber(" + second + ", " + first + ") "
    + "renumber(" + SPARE + ", " + second + ") end"
}

// Hands the windows to a neighbor, leaves the workspace if the monitor shows
// it, and closes the gap in the numbers.
function luaRemove(base, index, count, monitor, showing) {
  var id = base + index + 1
  var to = heir(index)
  var lua = "function() " + RENUMBER + "local gone = hl.get_workspace(" + id + ") if gone then "
    + "for _, window in ipairs(hl.get_workspace_windows(gone)) do hl.dispatch(hl.dsp.window.move({ workspace = \"" + (base + to + 1)
    + "\", follow = false, window = \"address:\" .. window.address })) end end "
  if (showing) lua += "hl.dispatch(o.workspaces.focus(" + (to + 1) + ", \"" + monitor + "\")) "
  lua += "renumber(" + id + ", " + SPARE + ") "
  for (var next = index + 1; next < count; next++) lua += "renumber(" + (base + next + 1) + ", " + (base + next) + ") "
  return lua + "end"
}

// ---- replug.lua, which Hyprland has to be told to run

// Where a file of the plugin is, from the address QML has for it. Empty when
// that is not a file on this machine.
function localPath(url) {
  var text = String(url || "")
  if (text.indexOf("file://") === 0) {
    text = text.slice(7)
    try { text = decodeURIComponent(text) } catch (error) {}
  }
  return text.charAt(0) === "/" ? text : ""
}

function luaRun(path) {
  return path ? "function() dofile(" + JSON.stringify(String(path)) + ") end" : ""
}

// ---- which workspace each window was last on, for the minimized ones

function address(value) { return String(value || "").toLowerCase().replace(/^0x/, "") }

// Window address -> workspace id, as those become after the same changes.
function homesSwapped(homes, base, a, b) {
  var next = {}, first = base + a + 1, second = base + b + 1
  for (var key in homes) next[key] = homes[key] === first ? second : homes[key] === second ? first : homes[key]
  return next
}

function homesRemoved(homes, base, index, count) {
  var next = {}
  for (var key in homes) {
    var slot = homes[key] - base - 1
    if (slot === index) slot = heir(index)
    next[key] = slot > index && slot < count ? base + slot : base + slot + 1
  }
  return next
}

if (typeof module !== "undefined") {
  module.exports = { MAX: MAX, cleanName: cleanName, cleanNames: cleanNames, parse: parse, swapped: swapped,
    without: without, heir: heir, luaSwap: luaSwap, luaRemove: luaRemove, localPath: localPath, luaRun: luaRun,
    address: address, homesSwapped: homesSwapped, homesRemoved: homesRemoved }
}
