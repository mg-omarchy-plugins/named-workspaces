import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The monitor's own workspaces, by name. Omarchy numbers workspaces in a block
// of ten per monitor, so each monitor has a list of its own.
BarWidget {
  id: root
  moduleName: "mg.named-workspaces"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: strings

  // ---- which monitor, and what it shows

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: monitor ? monitor.name : ""
  readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

  // Connector -> block, from the file Omarchy keeps them in.
  property var blocks: ({})
  readonly property int block: {
    var known = blocks[monitorName]
    if (known !== undefined) return known
    return activeId > 0 ? Math.floor((activeId - 1) / 10) : 0
  }
  readonly property int base: block * 10
  // The place of the shown workspace in the list. It is past the end on a
  // workspace without a name, which then shows as a number until it is left.
  readonly property int activeIndex: activeId > base && activeId <= base + 10 ? activeId - base - 1 : -1
  readonly property bool astray: activeIndex >= names.length

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var next = {}
      text().split("\n").forEach(function(line) {
        var fields = line.split("\t")
        if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
      })
      root.blocks = next
    }
  }

  // Quickshell credits a workspace switch to the focused monitor and does not
  // follow renumbering, so ask Hyprland again after either.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      Qt.callLater(root.noteHomes)
      if (name === "configreloaded") {
        root.fixReplug()
        root.setUpTitles()
      }
      if ((name === "workspacev2" && root.monitor && root.monitor.focused) || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  // Where each window last was, as a minimized one no longer says.
  property var homes: ({})
  function noteHomes() {
    var next = {}, changed = false
    var values = Hyprland.toplevels.values
    for (var i = 0; i < values.length; i++) {
      var key = Model.address(values[i].address)
      var workspace = values[i].workspace
      next[key] = workspace && workspace.id > 0 ? workspace.id : root.homes[key]
      if (next[key] !== root.homes[key]) changed = true
    }
    if (changed) root.homes = next
  }
  Component.onCompleted: {
    noteHomes()
    fixReplug()
    setUpTitles()
  }

  // Temporary: keeps workspaces under their numbers when a monitor comes back,
  // see replug.lua. Hyprland forgets it at every reload, and takes it once
  // however many bars ask.
  function fixReplug() {
    var lua = Model.luaRun(Model.localPath(Qt.resolvedUrl("replug.lua")))
    if (lua) Hyprland.dispatch(lua)
  }

  function windowsAt(index) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === root.base + index + 1) return values[i].toplevels.values.length
    }
    return 0
  }

  // ---- names

  property var store: ({})
  // Set while the file cannot be read as ours, so it is never written over.
  property bool locked: false
  readonly property var names: {
    var own = store[String(block)]
    return own && own.length > 0 ? own : [strings.t("first")]
  }

  FileView {
    id: storeFile
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/named-workspaces.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = Model.parse(text())
      root.locked = parsed === null
      if (parsed) root.store = parsed
      else console.warn("mg.named-workspaces: " + path + " is not valid, so changes are not saved")
    }
  }

  function save(next) {
    var all = Object.assign({}, root.store)
    all[String(root.block)] = next
    root.store = all
    storeFile.setText(JSON.stringify(all, null, 2) + "\n")
  }

  function focusIndex(index) {
    if (index < 0 || index >= 10) return
    Hyprland.dispatch("o.workspaces.focus(" + (index + 1) + ", \"" + root.monitorName + "\")")
  }

  // Each returns whether it did anything.
  function add(name) {
    var clean = Model.cleanName(name)
    if (root.locked || !clean || root.names.length >= Model.MAX) return false
    root.save(root.names.concat([clean]))
    return true
  }

  function rename(index, name) {
    var clean = Model.cleanName(name)
    if (root.locked || !clean || index < 0 || index >= root.names.length) return false
    root.save(root.names.map(function(old, i) { return i === index ? clean : old }))
    return true
  }

  function move(index, to) {
    var last = root.names.length - 1
    if (root.locked || index < 0 || index > last || to < 0 || to > last || Math.abs(index - to) !== 1) return false
    Hyprland.dispatch(Model.luaSwap(root.base, index, to))
    root.homes = Model.homesSwapped(root.homes, root.base, index, to)
    root.save(Model.swapped(root.names, index, to))
    return true
  }

  function remove(index) {
    if (root.locked || root.names.length < 2 || index < 0 || index >= root.names.length) return false
    // Up to the tenth, so that workspaces without a name move up as well.
    Hyprland.dispatch(Model.luaRemove(root.base, index, 10, root.monitorName, index === root.activeIndex))
    root.homes = Model.homesRemoved(root.homes, root.base, index, 10)
    root.save(Model.without(root.names, index))
    if (root.opened) refocus.restart()
    return true
  }

  // The windows handed over take the keyboard with them, so the popup asks for
  // it back.
  Timer {
    id: refocus
    interval: 100
    onTriggered: {
      if (!root.opened) return
      panel.focusPrimed = false
      panel.beginFocusPrime()
      if (panel.loadedContent && !panel.loadedContent.blocked) panel.loadedContent.forceActiveFocus()
    }
  }

  // ---- names of windows, each on the title bar of its window
  //
  // The title bars are Omarchy's own, and Hyprland draws them: see titles.lua.
  // A name is kept on its window, and written over the bar by WindowNames.

  function setUpTitles() {
    var lua = Model.luaRun(Model.localPath(Qt.resolvedUrl("titles.lua")))
    if (lua) Hyprland.dispatch(lua)
  }

  // The address of the window being named, on this monitor.
  property string naming: ""
  // Names on their way to Hyprland, which says them back a moment later.
  property var pendingNames: ({})
  onActiveIdChanged: root.cancelNaming()

  function toplevelAt(key) {
    var values = Hyprland.toplevels.values
    for (var i = 0; key && i < values.length; i++) if (Model.address(values[i].address) === key) return values[i]
    return null
  }

  function windowName(toplevel) {
    if (!toplevel) return ""
    var pending = root.pendingNames[Model.address(toplevel.address)]
    if (pending !== undefined) return pending
    var ipc = toplevel.lastIpcObject
    return ipc ? Model.nameFromTags(ipc.tags) : ""
  }

  // An empty name takes the name, and with it the title bar, away.
  function setWindowName(toplevel, name) {
    var lua = toplevel && windowNames.bars ? Model.luaName(toplevel.address, name) : ""
    if (!lua) return false
    Hyprland.dispatch(lua)
    var pending = Object.assign({}, root.pendingNames)
    pending[Model.address(toplevel.address)] = Model.cleanName(name)
    root.pendingNames = pending
    settle.restart()
    Hyprland.refreshToplevels()
    return true
  }

  Timer {
    id: settle
    interval: 1000
    onTriggered: root.pendingNames = ({})
  }

  // The window's title bar comes out at once, for the name to be typed on.
  function startNaming(toplevel) {
    var mark = toplevel && windowNames.bars ? Model.luaMark(toplevel.address) : ""
    if (!mark || !toplevel.workspace || toplevel.workspace.id !== root.activeId) return false
    Hyprland.dispatch(mark)
    root.naming = Model.address(toplevel.address)
    Hyprland.refreshToplevels()
    return true
  }

  function finishNaming(name) {
    var toplevel = root.toplevelAt(root.naming)
    root.naming = ""
    return toplevel ? root.setWindowName(toplevel, name) : false
  }

  // A window left without a name gives its title bar back.
  function cancelNaming() {
    var toplevel = root.toplevelAt(root.naming)
    root.naming = ""
    if (toplevel && !root.windowName(toplevel)) root.setWindowName(toplevel, "")
  }

  WindowNames {
    id: windowNames
    host: root
    screen: root.QsWindow.window ? root.QsWindow.window.screen : null
  }

  // ---- popup, opened by the shell through open, close and opened

  readonly property bool opened: panel.open
  // The bar marks the name being shown while the popup is open.
  readonly property Item openPanelIndicatorItem: highlight.target
  property bool popoutSwitchClosing: false

  function open() { root.openAt(-1) }
  function openAt(renaming) {
    panel.ensureContent()
    if (panel.loadedContent) panel.loadedContent.reset(renaming)
    panel.open = true
  }
  function close() { panel.open = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  KeyboardPanel {
    id: panel
    anchorItem: root
    bar: root.bar
    owner: root
    focusTarget: loadedContent
    contentWidth: fittedContentWidth((loadedContent ? loadedContent.naturalWidth : Style.space(320)) + verticalContentInset)
    contentHeight: fittedContentHeight(loadedContentHeight)
    content: Component { WorkspaceList { host: root } }
  }

  // For scripts. Slots count from 1, on the focused monitor.
  function onFocused() {
    var all = root.bar && typeof root.bar.moduleWidgets === "function" ? root.bar.moduleWidgets(root.moduleName) : []
    for (var i = 0; i < all.length; i++) if (all[i] && all[i].monitor && all[i].monitor.focused) return all[i]
    return root
  }

  ShellIpc {
    target: "mg.named-workspaces"

    function add(name: string): bool { return root.onFocused().add(name) }
    function rename(slot: int, name: string): bool { return root.onFocused().rename(slot - 1, name) }
    function move(slot: int, to: int): bool { return root.onFocused().move(slot - 1, to - 1) }
    function remove(slot: int): bool { return root.onFocused().remove(slot - 1) }

    // The focused window. nameWindow asks for the name on its title bar, and
    // asked again while that is open, leaves the name as it was.
    function nameWindow(): bool {
      var widget = root.onFocused()
      if (widget.naming !== "") {
        widget.cancelNaming()
        return true
      }
      return widget.startNaming(Hyprland.activeToplevel)
    }
    function setWindowName(name: string): bool { return root.onFocused().setWindowName(Hyprland.activeToplevel, name) }
  }

  // ---- the toolbar along the bottom of this screen

  LazyLoader {
    active: root.setting("toolbar", true) !== false && !!root.QsWindow.window && !!root.QsWindow.window.screen

    Toolbar {
      host: root
      screen: root.QsWindow.window ? root.QsWindow.window.screen : null
    }
  }

  // ---- the bar

  property real wheelRest: 0
  function scroll(delta) {
    var wheel = Util.wheelSteps(root.wheelRest, delta)
    root.wheelRest = wheel.remainder
    if (wheel.steps === 0) return
    var target = Util.clamp(root.activeIndex - wheel.steps, 0, root.names.length - 1)
    if (target !== root.activeIndex) root.focusIndex(target)
  }

  implicitWidth: vertical ? barSize : row.implicitWidth
  implicitHeight: vertical ? row.implicitHeight : barSize

  // One highlight, which slides over to the workspace being shown.
  Rectangle {
    id: highlight
    readonly property Item target: items.count > root.activeIndex && root.activeIndex >= 0 ? items.itemAt(Math.min(root.activeIndex, root.names.length)) : null
    readonly property int inset: Style.space(3)
    property bool settled: false

    visible: !!target
    x: target ? row.x + target.x + (root.vertical ? inset : 0) : 0
    y: target ? row.y + target.y + (root.vertical ? 0 : (target.height - height) / 2) : 0
    width: target ? target.width - (root.vertical ? inset * 2 : 0) : 0
    // On a taller bar it stays as high as the text needs.
    height: !target ? 0 : root.vertical ? target.height : Math.min(target.height - inset * 2, Style.space(20))
    radius: Math.min(Style.cornerRadius, height / 2)
    color: Style.selectedAccentFill

    Behavior on x { enabled: highlight.settled; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: highlight.settled; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Behavior on width { enabled: highlight.settled; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Timer { running: highlight.visible && !highlight.settled; interval: 300; onTriggered: highlight.settled = true }
  }

  Grid {
    id: row
    columns: root.vertical ? 1 : -1
    rows: root.vertical ? -1 : 1
    spacing: Style.space(2)

    Repeater {
      id: items
      // Up to the shown one when that has no name, though only it is drawn.
      model: root.names.length + (root.astray ? 1 : 0)

      WidgetButton {
        required property int index

        readonly property bool named: index < root.names.length
        readonly property bool shown: named ? index === root.activeIndex : true

        bar: root.bar
        text: !named ? String(root.activeIndex + 1) : root.vertical ? String(index + 1) : String(root.names[index])
        opacity: shown ? 1 : root.windowsAt(index) > 0 ? 0.75 : 0.45
        horizontalMargin: 9
        fixedHeight: root.vertical ? -1 : root.barSize
        onPressed: function(button) {
          if (button === Qt.RightButton) root.openAt(named ? index : -1)
          else if (shown) root.opened ? root.close() : root.open()
          else root.focusIndex(index)
        }
        onWheelMoved: function(delta) { root.scroll(delta) }
      }
    }
  }
}
