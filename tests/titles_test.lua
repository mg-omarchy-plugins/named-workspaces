-- lua tests/titles_test.lua, from the plugin's folder
-- titles.lua against a small stand-in for Hyprland, which notes the options it
-- is given and the rules it is asked for.
local passed, failed = 0, 0
local function is(what, got, want)
  if got == want then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAILED " .. what .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
  end
end

local options, rules

-- Hyprland with Omarchy's title bars loaded, on or off, or without them.
local function start(bars, enabled)
  options, rules = { enabled = enabled, workspace_tag = "omarchy-titlebar", bar_app_icon = true }, {}
  o = {}
  hl = {
    plugin = { hyprbars = bars and {} or nil },
    get_config = function(key) return options[key:match("^plugin%.hyprbars%.(.+)$")] end,
    config = function(given) for key, value in pairs(given.plugin.hyprbars) do options[key] = value end end,
    window_rule = function(rule) rules[#rules + 1] = rule end,
  }
  dofile("titles.lua")
end

-- The rules as one line each: what they match, and whether that hides the bar.
local function drawn()
  local lines = {}
  for _, rule in ipairs(rules) do
    local match = {}
    for key, value in pairs(rule.match) do match[#match + 1] = key .. "=" .. tostring(value) end
    table.sort(match)
    lines[#lines + 1] = table.concat(match, ",") .. " -> " .. tostring(rule["hyprbars:no_bar"])
  end
  return table.concat(lines, " | ")
end

-- What Hyprland has a window's bar down as after one thing about it changed. It
-- forgets the old answer when a rule behind it went by that thing, and then asks
-- only the rules that go by it, not the others that had a say. A new title
-- counts as a change of class.
local function after(changed, window)
  local browsers = { match = { class = "google-chrome" }, ["hyprbars:no_bar"] = "csd" }
  local all = { browsers, table.unpack(rules) }
  local function fits(match)
    for key, want in pairs(match) do
      local other = key == "tag" and want:match("^negative:(.+)$")
      if other then
        if window.tag == other then return false end
      elseif window[key] ~= want and want ~= ".*" then
        return false
      end
    end
    return true
  end
  local answer, behind = nil, {}
  local function ask(which)
    for _, rule in ipairs(all) do
      if (not which or rule.match[which] ~= nil) and fits(rule.match) then
        answer = rule["hyprbars:no_bar"]
        for key in pairs(rule.match) do behind[key] = true end
      end
    end
  end
  ask()
  if behind[changed] then
    answer, behind = nil, {}
    ask(changed)
  end
  return answer
end

for _, floating_too in ipairs({ false, true }) do
  start(true, floating_too)
  local on = floating_too and " (title bars on)" or " (title bars off)"
  is("a browser without a name stays without a bar when its title changes" .. on, after("class", { class = "google-chrome", float = false }), true)
  is("and when its tags do" .. on, after("tag", { class = "google-chrome", float = false }), true)
  is("a browser with a name keeps its bar when its title changes" .. on, after("class", { class = "google-chrome", float = false, tag = "mg-named" }), false)
  is("any other window without a name has no bar either" .. on, after("class", { class = "foot", float = false }), true)
end

start(true, false)
is("with title bars turned off, only named windows get one", drawn(), "class=.*,tag=negative:mg-named -> true | class=.*,tag=mg-named -> false")
is("they are turned on for those", options.enabled, true)
is("Omarchy's tag no longer keeps them to floating windows", options.workspace_tag, "")
is("a bar shows the icon and leaves the words to the name", tostring(options.bar_title_enabled) .. " " .. tostring(options.bar_app_icon), "false true")
is("the icon is at the left, clear of the name", options.bar_text_align, "left")

start(true, true)
is("with Omarchy's title bars on, floating windows keep theirs", drawn(), "class=.*,float=false,tag=negative:mg-named -> true | class=.*,tag=mg-named -> false")

start(true, false)
dofile("titles.lua")
is("run twice, the rules are there once", #rules, 2)
is("and the second time does not take the bars for on already", drawn(), "class=.*,tag=negative:mg-named -> true | class=.*,tag=mg-named -> false")

start(false, false)
is("without the title bars it does nothing", #rules, 0)
is("and turns nothing on", options.enabled, false)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0)
