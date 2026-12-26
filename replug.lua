-- Temporary: for a fault in Omarchy's workspaces per monitor, up to 4.6.3
-- (https://github.com/omacom/omarchy/issues/16328).
--
-- A monitor leaves while it has the keyboard. Its workspaces wait on another
-- monitor, under numbers of that one, and that monitor shows the one with the
-- keyboard. When the first comes back, Hyprland returns them and fills the
-- monitor that lent its screen with an empty workspace under the lowest free
-- number, often 1. Omarchy takes that number for in use, so the workspace that
-- was 1 comes back as 2, and the ones after it move up as well. Some monitors
-- leave and come back at every sleep.
--
-- So before Omarchy gives the numbers back, each such empty workspace gets a
-- number out of the way. Omarchy then shows the monitor a workspace of its own,
-- as it would have, and the empty one goes away.
--
-- The bar widget runs this file in Hyprland when it starts and after each
-- reload. Omarchy has a fix of its own that no release carries yet; this one
-- does no harm beside it, and can go once that is out.
local workspaces = o and o.workspaces
if not workspaces or not workspaces.reconcile or workspaces.mg_named_workspaces_replug then return end

-- No block reaches these, and 9999 is where the widget trades numbers.
local ASIDE = 9998
local reconcile = workspaces.reconcile

local function block(id) return (id - 1) // workspaces.slots end

-- An empty workspace on a monitor that does not own its number is only what
-- Hyprland had to show there.
local function clear()
  local aside = ASIDE
  for _, monitor in ipairs(hl.get_monitors()) do
    local shown = monitor.active_workspace
    if not monitor.is_mirror and shown and not shown.special and shown.id > 0 and (shown.windows or 0) == 0
      and block(shown.id) ~= block(workspaces.workspace_id(monitor, 1)) then
      while hl.get_workspace(aside) do aside = aside - 1 end
      hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(shown.id), id = aside }))
    end
  end
end

workspaces.mg_named_workspaces_replug = true
workspaces.reconcile = function(added, gone)
  -- Whatever goes wrong here, Omarchy's own part still runs.
  if added then pcall(clear) end
  return reconcile(added, gone)
end
