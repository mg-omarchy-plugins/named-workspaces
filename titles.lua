-- Title bars for the windows that have been given a name.
--
-- The bars are Omarchy's own, from omarchy-hyprland-titlebars, so one is part of
-- its window and takes its room out of it. Out of the box they are for floating
-- windows. Here a window with a name gets one as well, wherever it is: the
-- widget tags it, and the rules below bring the bar out for that tag.
--
-- A bar says what app its window belongs to, and cannot be given other words.
-- So it shows the app's icon alone, at the left, and the widget writes the name
-- over the middle of it.
--
-- The bar widget runs this file in Hyprland when it starts and after each
-- reload, as the options of the title bars are set anew by every load of the
-- config. It can also be run from the end of ~/.config/hypr/hyprland.lua, which
-- spares named windows a blink at each reload.
local bars = hl.plugin and hl.plugin.hyprbars
if not o or not bars or o.mg_named_workspaces_titles then return end
o.mg_named_workspaces_titles = true

local NAMED = "mg-named"
-- Whether floating windows have title bars, as Omarchy sets them up, or the
-- config has turned them off.
local floating_too = hl.get_config("plugin.hyprbars.enabled") == true

hl.config({ plugin = { hyprbars = {
  enabled = true,
  -- Omarchy's tag keeps bars to floating windows. The rules below do that now.
  workspace_tag = "",
  bar_title_enabled = false,
  bar_app_icon = hl.get_config("plugin.hyprbars.bar_app_icon") ~= nil or nil,
  bar_text_align = "left",
} } })

-- Said both ways round, as a rule that stops applying leaves its bar as it was.
if floating_too then
  hl.window_rule({ name = "mg-named-workspaces-tiled", match = { float = false, tag = "negative:" .. NAMED }, ["hyprbars:no_bar"] = true })
else
  hl.window_rule({ name = "mg-named-workspaces-unnamed", match = { tag = "negative:" .. NAMED }, ["hyprbars:no_bar"] = true })
end
hl.window_rule({ name = "mg-named-workspaces-named", match = { tag = NAMED }, ["hyprbars:no_bar"] = false })
