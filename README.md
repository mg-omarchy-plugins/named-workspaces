# Named workspaces

[![Version](https://img.shields.io/github/v/release/mg-omarchy-plugins/named-workspaces?label=version)](https://github.com/mg-omarchy-plugins/named-workspaces/releases)

An [Omarchy](https://omarchy.org) shell plugin that shows your workspaces by name in the bar, with a small popup to manage them and a toolbar with the open apps of the one you are on. It takes the place of the built-in workspace numbers. It can also give a window a name of its own, on a title bar.

- Only the workspaces you create are listed. The current one is highlighted, and ones without windows are dimmed.
- Every monitor has a list of its own, up to ten names, as Omarchy gives every monitor its own workspaces.
- The order is the number: `Super + 1` goes to the first name, `Super + 2` to the second, and `Super + Shift + 1` moves a window there.
- If you go to a workspace without a name, its number shows until you leave it.

## Install

```bash
omarchy plugin add https://github.com/mg-omarchy-plugins/named-workspaces
omarchy plugin enable mg.named-workspaces --after omarchy.workspaces
omarchy plugin disable omarchy.workspaces
```

For the shortcuts, add these to `~/.config/hypr/bindings.lua`, with any keys you like:

```lua
o.bind("SUPER + D", "Workspaces", { panel = "mg.named-workspaces" })
o.bind("SUPER + N", "Name window", "omarchy-shell mg.named-workspaces nameWindow")
```

To go back to the numbers:

```bash
omarchy plugin enable omarchy.workspaces --after mg.named-workspaces
omarchy plugin disable mg.named-workspaces
```

## Use

In the bar, click a name to go there, scroll to step through them, click the current one to open the popup, or right-click one to rename it. In the popup:

| Key | Does |
|---|---|
| `Left` `Right`, `Enter` | Choose a workspace and go to it |
| `1` to `0` | Go straight to one |
| `n` | New workspace |
| `r` | Rename |
| `Ctrl + Left` `Ctrl + Right` | Move it, windows and all |
| `x` | Delete. With windows on it, press twice; they move to the workspace before it |
| `Esc` | Close |

Scripts can do the same on the focused monitor, counting from 1:

```bash
omarchy-shell mg.named-workspaces add "Music"
omarchy-shell mg.named-workspaces rename 2 "Work"
omarchy-shell mg.named-workspaces move 2 1
omarchy-shell mg.named-workspaces remove 3
```

Names are kept in `~/.config/omarchy/named-workspaces.json`, by Omarchy's number for the monitor.

## Toolbar

The toolbar along the bottom lists the open apps of the current workspace by full name. Click one to focus it. Minimized windows are dimmed, stay with the workspace they came from, and come back with a click. The button at the left opens the Omarchy menu, so you can take that one out of the bar.

To call an app something else there, name it by its app id or the name it shows:

```bash
omarchy bar set mg.named-workspaces appNames '{"foot": "Terminal"}' --json
```

It does much the same as Omarchy's dock, which `omarchy dock visibility off` hides. To have only the names and no toolbar:

```bash
omarchy bar set mg.named-workspaces toolbar false --json
```

## Window names

A window can have a name of its own, on a title bar. Press the shortcut on the focused window: its title bar comes out, with the app's icon, and you type the name on it.

| Key | Does |
|---|---|
| `Enter` | Keep the name |
| `Esc` | Leave it as it was |
| The shortcut again, on a named window | Rename it |
| `Enter` on an empty name | Take the name and the title bar away |

The title bar is Omarchy's own, the one its floating windows have, so it is part of the window and takes its room out of it. A window without a name has none. The name stays with the window until it closes, through a restart of the shell too.

Scripts can name the focused window, or with an empty name take its name away:

```bash
omarchy-shell mg.named-workspaces setWindowName "Build logs"
omarchy-shell mg.named-workspaces setWindowName ""
```

How it is done: a title bar can say what app its window belongs to, but no words of your own. So the plugin has it show the icon alone, and writes the name over the middle of the bar. When a window moves, its name can be a moment behind, and it shows over a floating window that covers the bar. The plugin sets the title bars up in Hyprland from `titles.lua`, at startup and after each reload, and leaves the ones on floating windows as they are. Their height, font and colors are yours to set, as for any Omarchy title bar:

```lua
hl.config({ plugin = { hyprbars = { bar_height = 24, bar_text_size = 11 } } })
```

At a reload of the Hyprland config, a named window's bar goes and comes back, which shows as a blink. Running the file from the end of `~/.config/hypr/hyprland.lua` as well spares it that:

```lua
dofile(os.getenv("HOME") .. "/.config/omarchy/plugins/mg.named-workspaces/titles.lua")
```

This needs Omarchy's title bars, the `omarchy-hyprland-titlebars` package that comes with it. Without them the shortcut does nothing.

## A monitor that comes back

Up to 4.6.3, Omarchy can bring the workspaces of a monitor back one number up after the monitor has been away ([omarchy#16328](https://github.com/omacom/omarchy/issues/16328)), and some monitors are away at every sleep. The first name is then left empty, and its windows sit on a number after the last name. Omarchy has fixed this, but in no release yet. Until then the plugin puts a small fix into Hyprland from `replug.lua`, at startup and after each reload. There is nothing to set up, it only acts at the moment a monitor arrives, and it does no harm beside Omarchy's own fix.

## Develop

```bash
node --test tests/
lua tests/replug_test.lua
lua tests/titles_test.lua
omarchy plugin validate .
```

`replug_test.lua` runs the fix on top of Omarchy's own `monitor-workspaces.lua`, so it needs Omarchy installed.

## Versions

The [releases page](https://github.com/mg-omarchy-plugins/named-workspaces/releases) says what changed in each version. The middle number goes up for new features, the last one for fixes. `omarchy plugin update mg.named-workspaces` brings the newest.

## License

[MIT](LICENSE)
