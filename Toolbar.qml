import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// The toolbar along the bottom of a screen: the open apps of the workspace
// shown there, by full name.
PanelWindow {
  id: window

  property var host: null

  readonly property int workspaceId: host ? host.activeId : -1

  // The windows of the workspace being shown, then the ones minimized from it.
  readonly property var windows: {
    var all = Hyprland.toplevels.values.filter(function(toplevel) { return toplevel.wayland && toplevel.workspace })
    return all.filter(function(toplevel) { return toplevel.workspace.id === window.workspaceId })
      .concat(all.filter(function(toplevel) { return window.isMinimized(toplevel) && window.belongsHere(toplevel) }))
  }

  // One minimized before the plugin was watching could be from anywhere.
  function belongsHere(toplevel) {
    var home = host ? host.homes[Model.address(toplevel.address)] : undefined
    return home === undefined || home === workspaceId
  }

  readonly property string minimizedWorkspace: "special:minimized"

  function isMinimized(toplevel) {
    return !!toplevel && !!toplevel.workspace && toplevel.workspace.name === minimizedWorkspace
  }

  function entryFor(appId) {
    // Read so that names and icons follow apps being installed or removed.
    var installed = DesktopEntries.applications.values.length
    return installed > 0 && appId ? DesktopEntries.heuristicLookup(appId) : null
  }

  // The app's full name, or the last part of its id when no desktop entry
  // claims the window: org.omarchy.agent becomes Agent.
  // The "appNames" setting comes first, by id or by that name.
  function appName(appId) {
    var name = window.ownName(appId)
    var chosen = host ? host.setting("appNames", {}) : {}
    var keys = [String(appId || "").toLowerCase(), name.toLowerCase()]
    for (var key in chosen) if (keys.indexOf(key.toLowerCase()) >= 0 && chosen[key]) return String(chosen[key])
    return name
  }

  function ownName(appId) {
    var entry = window.entryFor(appId)
    if (entry && entry.name) return entry.name
    var id = String(appId || "")
    var last = id.slice(id.lastIndexOf(".") + 1) || id
    return last.charAt(0).toUpperCase() + last.slice(1)
  }

  function iconFor(appId) {
    var entry = window.entryFor(appId)
    var id = String(appId || "")
    var names = entry && entry.icon ? [entry.icon] : [id, id.slice(id.lastIndexOf(".") + 1)]
    if (id.indexOf("org.omarchy.") === 0) names.push("omarchy")
    for (var i = 0; i < names.length; i++) {
      var path = names[i] ? Quickshell.iconPath(names[i], true) : ""
      if (path) return path
    }
    return Quickshell.iconPath("application-x-executable")
  }

  // Focuses a window, first bringing a minimized one back to the workspace the
  // toolbar's screen shows.
  function activate(toplevel, workspaceId) {
    var address = String(toplevel.address || "")
    if (address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) return
    var target = "window = \"address:" + address + "\""
    if (isMinimized(toplevel)) {
      if (!(workspaceId >= 1)) return
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspaceId + "\", " + target + " })")
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("function() local w = hl.get_window(\"address:" + address + "\") if w and w.floating then hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", window = w })) end end")
  }

  function sharesName(toplevel, name) {
    return window.windows.some(function(other) {
      return other !== toplevel && other.wayland && window.appName(other.wayland.appId) === name
    })
  }

  color: "transparent"
  implicitHeight: Style.bar.sizeHorizontal
  exclusiveZone: implicitHeight
  anchors { left: true; right: true; bottom: true }

  WlrLayershell.namespace: "mg-named-workspaces-toolbar"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  // The Omarchy menu, as its button in the bar opens it.
  Rectangle {
    id: menuButton
    x: Style.space(4)
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(30)
    height: parent.height - Style.space(4)
    radius: Math.min(Style.cornerRadius, height / 2)
    color: menuMouse.containsMouse ? Style.hoverFill : "transparent"

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "\u{E900}"
      color: Commons.Color.bar.text
      font.family: "omarchy"
      font.pixelSize: Style.bar.iconFont
    }
    MouseArea {
      id: menuMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(event) {
        if (event.button === Qt.RightButton) Quickshell.execDetached(["xdg-terminal-exec"])
        else Quickshell.execDetached(["omarchy-shell", "shell", "toggle", "omarchy.menu", "{\"menu\":\"root\"}"])
      }
    }
  }

  RowLayout {
    anchors.centerIn: parent
    height: parent.height
    width: Math.min(implicitWidth, parent.width - (menuButton.width + Style.space(8)) * 2)
    spacing: Style.space(4)

    Repeater {
      model: ScriptModel { values: window.windows }

      delegate: Rectangle {
        id: task

        required property var modelData

        readonly property var toplevel: modelData ? modelData.wayland : null
        readonly property string appId: toplevel ? toplevel.appId : ""
        readonly property string name: window.appName(appId)
        readonly property bool active: !!toplevel && toplevel.activated
        readonly property bool minimized: window.isMinimized(modelData)
        readonly property int padding: Style.space(8)
        readonly property int iconSize: Style.space(16)

        // Names show in full, and only shrink once the screen is out of room.
        Layout.fillWidth: true
        Layout.minimumWidth: iconSize + padding * 2
        Layout.preferredWidth: Math.ceil(iconSize + label.anchors.leftMargin + label.implicitWidth + padding * 2)
        Layout.maximumWidth: Layout.preferredWidth
        Layout.preferredHeight: window.height - Style.space(4)
        Layout.alignment: Qt.AlignVCenter

        radius: Math.min(Style.cornerRadius, height / 2)
        color: active ? Style.selectedAccentFill : mouse.containsMouse ? Style.hoverFill : "transparent"
        opacity: minimized && !mouse.containsMouse ? 0.5 : 1

        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Image {
          id: icon
          anchors.left: parent.left
          anchors.leftMargin: task.padding
          anchors.verticalCenter: parent.verticalCenter
          width: task.iconSize
          height: task.iconSize
          sourceSize: Qt.size(width * 2, height * 2)
          source: window.iconFor(task.appId)
          asynchronous: true
        }

        Text {
          id: label
          anchors.left: icon.right
          anchors.leftMargin: Style.space(6)
          anchors.right: parent.right
          anchors.rightMargin: task.padding
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          maximumLineCount: 1
          // Two windows of one app are told apart by the start of their titles.
          text: {
            var title = task.toplevel ? String(task.toplevel.title || "") : ""
            if (!title || !window.sharesName(task.modelData, task.name)) return task.name
            return task.name + " - " + (title.length > 30 ? title.slice(0, 29) + "…" : title)
          }
          color: Commons.Color.bar.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: window.activate(task.modelData, window.workspaceId)
        }
      }
    }
  }
}
