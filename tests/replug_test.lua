-- lua tests/replug_test.lua, from the plugin's folder
-- replug.lua on top of Omarchy's own monitor-workspaces.lua, with a small
-- stand-in for Hyprland: a monitor that leaves and comes back. The stand-in
-- does what Hyprland 0.57 was seen to do, in the order it does it.
local OMARCHY = (os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/monitor-workspaces.lua"
if not loadfile(OMARCHY) then
  print("skipped: no " .. OMARCHY)
  os.exit(0)
end

local SAMSUNG, LAPTOP, SMALL = "Samsung wide 1", "Laptop panel 1", "Small screen 1"
local files, monitors, spaces, handlers, focused = {}, {}, {}, {}, nil
-- The workspace of the window that has the keyboard, if one has.
local held = nil

io.open = function(path, mode)
  if mode == "r" and not files[path] then return nil end
  if mode == "w" then files[path] = "" end
  return {
    lines = function() return files[path]:gmatch("[^\n]+") end,
    write = function(_, text) files[path] = files[path] .. text end,
    close = function() end,
  }
end
package.preload["default.hypr.paths"] = function() return { state_home = "/test" } end

local function lowest_free()
  local id = 1
  while spaces[id] do id = id + 1 end
  return id
end
local function view(space)
  if not space then return nil end
  local monitor = monitors[space.on]
  return { id = space.id, name = tostring(space.id), windows = space.windows, special = false, monitor = monitor and monitor.object }
end
-- An empty workspace that no monitor shows goes away.
local function tidy(id)
  local space = spaces[id]
  if not space or space.windows > 0 then return end
  for _, monitor in pairs(monitors) do if monitor.shows == id then return end end
  spaces[id] = nil
end
local function show(monitor, id)
  local before = monitor.shows
  monitor.shows = id
  if before and before ~= id then tidy(before) end
end
-- What Hyprland puts on a monitor with nothing to show: a workspace it still
-- has, or a new one under the lowest free number.
local function fill(monitor)
  local ids = {}
  for id, space in pairs(spaces) do if space.on == monitor.name then ids[#ids + 1] = id end end
  table.sort(ids)
  if not ids[1] then
    ids[1] = lowest_free()
    spaces[ids[1]] = { id = ids[1], on = monitor.name, windows = 0 }
  end
  monitor.shows = ids[1]
end
local function plug(name, id, description)
  local monitor = { name = name }
  monitor.object = setmetatable({ name = name, id = id, description = description, is_mirror = false }, { __index = function(_, key)
    if key == "active_workspace" then return view(spaces[monitor.shows]) end
    if key == "focused" then return focused == name end
    if key == "set_workspace" then return function(_, to) show(monitor, tonumber(to.workspace)) end end
  end })
  monitors[name] = monitor
  return monitor
end

hl = {
  get_monitors = function()
    local all = {}
    for _, monitor in pairs(monitors) do all[#all + 1] = monitor.object end
    return all
  end,
  get_monitor = function(name) return monitors[name] and monitors[name].object end,
  get_active_monitor = function() return monitors[focused] and monitors[focused].object end,
  get_active_window = function() return held and { address = "held" } end,
  get_window = function() return held and { address = "held" } end,
  get_workspaces = function()
    local all = {}
    for _, space in pairs(spaces) do all[#all + 1] = view(space) end
    return all
  end,
  get_workspace = function(id) return view(spaces[tonumber(id)]) end,
  on = function(event, handler) handlers[event] = handler end,
  timer = function(run) run() end,
  dispatch = function(action) action() end,
  dsp = {
    workspace = {
      change_id = function(to) return function()
        local old = tonumber(to.workspace)
        local space = spaces[old]
        spaces[old] = nil
        space.id = to.id
        spaces[to.id] = space
        for _, monitor in pairs(monitors) do if monitor.shows == old then monitor.shows = to.id end end
      end end,
      move = function(to) return function()
        local space = spaces[tonumber(to.workspace)]
        local from = monitors[space.on]
        space.on = to.monitor
        if from and from.shows == space.id then fill(from) end
      end end,
    },
    focus = function(to) return function()
      if to.monitor then focused = to.monitor return end
      local id = to.window and held.id or tonumber(to.workspace)
      if not spaces[id] then spaces[id] = { id = id, on = focused, windows = 0 } end
      focused = spaces[id].on
      show(monitors[focused], id)
    end end,
  },
}

-- Hyprland loads its configuration, then the plugin puts its fix in.
local function load()
  dofile(OMARCHY)
  dofile("replug.lua")
end
local function start()
  files, monitors, spaces, handlers, held = {}, {}, {}, {}, nil
  files["/test/omarchy/monitors/workspaces"] = "0\tHDMI-A-1\t" .. SAMSUNG .. "\n1\teDP-1\t" .. LAPTOP .. "\n2\tDP-3\t" .. SMALL .. "\n"
  o = { bind_expressions = {}, shell_quote = function(text) return text end }
  plug("HDMI-A-1", 0, SAMSUNG).shows = 1
  plug("eDP-1", 1, LAPTOP).shows = 11
  plug("DP-3", 2, SMALL).shows = 21
  for _, id in ipairs({ 1, 11, 21 }) do spaces[id] = { id = id, on = monitors[id == 1 and "HDMI-A-1" or id == 11 and "eDP-1" or "DP-3"].name, windows = 0 } end
  focused = "HDMI-A-1"
  load()
  handlers["hyprland.start"]()
end
local function open(id, on)
  spaces[id] = spaces[id] or { id = id, on = on, windows = 0 }
  spaces[id].windows = spaces[id].windows + 1
end
-- Gives the keyboard to a window on that workspace.
local function hold(id)
  held = spaces[id]
  focused = held.on
end
-- The monitor goes: Hyprland parks its workspaces on another one, and
-- remembers where they were.
local function unplug(name)
  monitors[name] = nil
  local ids = {}
  for id, space in pairs(spaces) do if space.on == name then ids[#ids + 1] = id end end
  for _, id in ipairs(ids) do
    spaces[id].on, spaces[id].from = "eDP-1", name
    tidy(id)
  end
  if focused == name then focused = "eDP-1" end
  handlers["monitor.removed"]({ name = name })
end
-- It comes back: Hyprland hands it the workspaces it remembers, fills the
-- monitor that showed one of them, and only then says so.
local function replug(name, id, description)
  local monitor = plug(name, id, description)
  local back = {}
  for wid, space in pairs(spaces) do if space.from == name then back[#back + 1] = wid end end
  table.sort(back)
  for _, wid in ipairs(back) do
    local lender = monitors[spaces[wid].on]
    spaces[wid].on, spaces[wid].from = name, nil
    if lender.shows == wid then fill(lender) end
  end
  if back[1] then monitor.shows = back[1] else fill(monitor) end
  handlers["monitor.added"]({ name = name })
end
-- "HDMI-A-1 shows 1: 1 has 3, 2 has 1", for every workspace there is.
local function drawn()
  local names, lines = {}, {}
  for name in pairs(monitors) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local ids, parts = {}, {}
    for id, space in pairs(spaces) do if space.on == name then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do parts[#parts + 1] = id .. " has " .. spaces[id].windows end
    lines[#lines + 1] = name .. " shows " .. tostring(monitors[name].shows) .. ": " .. table.concat(parts, ", ")
  end
  return table.concat(lines, " | ")
end

local failed, passed = 0, 0
local function is(what, got, want)
  if got == want then passed = passed + 1 else failed = failed + 1 print("FAIL " .. what .. ":\n  got  " .. tostring(got) .. "\n  want " .. tostring(want)) end
end

local REST = " | eDP-1 shows 11: 11 has 0"
local SMALL_REST = "DP-3 shows 21: 21 has 0 | "

start()
for _ = 1, 3 do open(1, "HDMI-A-1") end
hold(1)
unplug("HDMI-A-1")
is("away, the laptop shows it", drawn(), SMALL_REST .. "eDP-1 shows 12: 12 has 3")
replug("HDMI-A-1", 0, SAMSUNG)
is("the first workspace keeps its number", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 3" .. REST)

start()
open(1, "HDMI-A-1")
open(2, "HDMI-A-1")
open(2, "HDMI-A-1")
hold(1)
unplug("HDMI-A-1")
replug("HDMI-A-1", 0, SAMSUNG)
is("so does the one after it", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 1, 2 has 2" .. REST)

start()
open(1, "HDMI-A-1")
open(3, "HDMI-A-1")
hold(3)
unplug("HDMI-A-1")
replug("HDMI-A-1", 0, SAMSUNG)
is("and two with a gap between them", drawn(), SMALL_REST .. "HDMI-A-1 shows 3: 1 has 1, 3 has 1" .. REST)

start()
open(1, "HDMI-A-1")
hold(1)
for _ = 1, 3 do
  unplug("HDMI-A-1")
  replug("HDMI-A-1", 0, SAMSUNG)
end
is("after three trips", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 1" .. REST)

start()
open(1, "HDMI-A-1")
hold(1)
load()
load()
unplug("HDMI-A-1")
replug("HDMI-A-1", 0, SAMSUNG)
is("after Hyprland loads its configuration again", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 1" .. REST)

-- These were right before, and stay so.
start()
open(1, "HDMI-A-1")
open(11, "eDP-1")
hold(11)
unplug("HDMI-A-1")
replug("HDMI-A-1", 0, SAMSUNG)
is("with the keyboard on another monitor", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 1 | eDP-1 shows 11: 11 has 1")

start()
unplug("HDMI-A-1")
replug("HDMI-A-1", 0, SAMSUNG)
is("with no windows it starts on its first", drawn(), SMALL_REST .. "HDMI-A-1 shows 1: 1 has 0" .. REST)

start()
open(1, "HDMI-A-1")
open(21, "DP-3")
hold(21)
unplug("DP-3")
replug("DP-3", 2, SMALL)
is("a monitor of a later block", drawn(), "DP-3 shows 21: 21 has 1 | HDMI-A-1 shows 1: 1 has 1" .. REST)

start()
local once = o.workspaces.reconcile
dofile("replug.lua")
is("put in twice, it is there once", o.workspaces.reconcile, once)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0)
