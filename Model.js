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

// ---- names of windows
//
// A window's name is kept on the window, as a Hyprland tag: it goes when the
// window does, and is still there after the shell restarts. A tag takes no
// spaces, so the name is written as the hex of its UTF-8.

var NAME_TAG = "mg-name-"
var HALF_PAIR = /[\ud800-\udbff](?![\udc00-\udfff])|(^|[^\ud800-\udbff])[\udc00-\udfff]/g

function nameTag(name) {
  // Cutting a name to length can leave half of an emoji, which has no UTF-8.
  var clean = cleanName(name).replace(HALF_PAIR, "$1")
  if (!clean) return ""
  return NAME_TAG + encodeURIComponent(clean).replace(/%([0-9A-F]{2})|([\s\S])/g, function(all, byte, char) {
    return byte ? byte.toLowerCase() : ("0" + char.charCodeAt(0).toString(16)).slice(-2)
  })
}

// Hyprland marks a tag set while it runs with a star.
function nameFromTags(tags) {
  var count = tags && typeof tags.length === "number" ? tags.length : 0
  for (var i = 0; i < count; i++) {
    var tag = String(tags[i]).replace(/\*$/, "")
    if (tag.indexOf(NAME_TAG) !== 0) continue
    var hex = tag.slice(NAME_TAG.length)
    if (!/^([0-9a-f]{2})+$/.test(hex)) continue
    var name = ""
    try { name = cleanName(decodeURIComponent(hex.replace(/../g, "%$&"))) } catch (error) {}
    if (name) return name
  }
  return ""
}

// A window with a name carries this mark as well, which is what the rules in
// titles.lua bring its title bar out for.
var NAMED = "mg-named"

function windowSelector(window) {
  var hex = address(window)
  return /^[0-9a-f]+$/.test(hex) ? "address:0x" + hex : ""
}

// Names a window, or with no name takes its name and its title bar away.
// Hyprland looks for the old name itself, as what the shell last heard of the
// window may be behind.
function luaName(window, name) {
  var selector = windowSelector(window)
  if (!selector) return ""
  var tag = nameTag(name)
  var set = function(change) { return "hl.dispatch(hl.dsp.window.tag({ tag = \"" + change + "\", window = w })) " }
  return "function() local w = hl.get_window(\"" + selector + "\") if not w then return end "
    + "for _, tag in ipairs(w.tags or {}) do local own = tag:match(\"^(" + NAME_TAG.replace(/-/g, "%-") + "%x*)%*?$\") "
    + "if own then hl.dispatch(hl.dsp.window.tag({ tag = \"-\" .. own, window = w })) end end "
    + (tag ? set("+" + tag) + set("+" + NAMED) : set("-" + NAMED)) + "end"
}

// Brings out the title bar of a window that is about to be named.
function luaMark(window) {
  var selector = windowSelector(window)
  return selector ? "hl.dsp.window.tag({ tag = \"+" + NAMED + "\", window = \"" + selector + "\" })" : ""
}

// ---- the title bars, which are Omarchy's: see titles.lua

// A bar is part of its window, the strip above what the window shows, and as
// wide. This is that strip on the window's screen, or null when none of it
// would be there.
function titleBox(at, size, height, screen) {
  if (!at || !size || !(size[0] > 0) || !(size[1] > 0)) return null
  var x = at[0] - screen.x
  var y = at[1] - screen.y - height
  var left = Math.max(0, x), right = Math.min(screen.width, x + size[0])
  if (right - left < 1 || y >= screen.height) return null
  return { x: left, y: Math.max(0, y), width: right - left, height: height }
}

// How the bars look, from the answer to hyprctl --batch -j for their options,
// so that a name is written as the bar would write it. Colors come as numbers.
function barLook(text) {
  var look = { enabled: false }
  String(text || "").split(/\n\s*\n/).forEach(function(part) {
    var option
    try { option = JSON.parse(part) } catch (error) { return }
    var key = option ? String(option.option || "").replace("plugin:hyprbars:", "") : ""
    if (key === "enabled") look.enabled = option.bool === true
    else if (key === "bar_height" && option.int > 0) look.height = option.int
    else if (key === "bar_text_size" && option.int > 0) look.textSize = option.int
    else if (key === "bar_padding" && option.int >= 0) look.padding = option.int
    else if (key === "bar_text_font" && option.str) look.font = String(option.str)
    else if (key === "col.text" && option.int >= 0) look.color = "#" + ("0000000" + Number(option.int).toString(16)).slice(-8)
  })
  return look.enabled ? look : { enabled: false }
}

// The size a bar draws its app icon at, as omarchy-hyprland-titlebars has it.
function iconSize(height) {
  return Math.max(12, Math.min(20, height - 12))
}

if (typeof module !== "undefined") {
  module.exports = { MAX: MAX, cleanName: cleanName, cleanNames: cleanNames, parse: parse, swapped: swapped,
    without: without, heir: heir, luaSwap: luaSwap, luaRemove: luaRemove, localPath: localPath, luaRun: luaRun,
    address: address, homesSwapped: homesSwapped, homesRemoved: homesRemoved, nameTag: nameTag,
    nameFromTags: nameFromTags, luaName: luaName, luaMark: luaMark, titleBox: titleBox, barLook: barLook,
    iconSize: iconSize }
}
