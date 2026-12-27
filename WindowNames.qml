import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "Model.js" as Model

// The names of windows, written on their title bars.
//
// A title bar is Hyprland's to draw, with Omarchy's title bars, and is part of
// its window. It can show the app's icon but no words of ours, so the name is a
// surface of its own laid over the middle of the bar, and the field it is typed
// in. The mouse goes through it to the bar, which still moves its window.
//
// Hyprland does not say when a window moves, so it is asked where the named
// ones are for as long as any is showing.
Scope {
  id: names

  property var host: null
  property var screen: null

  // How Hyprland draws its title bars, to write a name as a bar would.
  property var look: ({ enabled: false })
  readonly property bool bars: look.enabled === true
  readonly property int barHeight: look.height || 30
  // The icon at the start of a bar, and as much kept free at its end.
  readonly property int room: (look.padding !== undefined ? look.padding : 10) * 2 + Model.iconSize(barHeight)
  readonly property var area: screen ? ({ x: screen.x, y: screen.y, width: screen.width, height: screen.height }) : null

  // A special workspace, such as the scratchpad, shows over the windows here.
  readonly property bool covered: {
    var ipc = host && host.monitor ? host.monitor.lastIpcObject : null
    return !!ipc && !!ipc.specialWorkspace && !!ipc.specialWorkspace.name
  }

  // The windows that show a name, by address: on the workspace shown here, in
  // view, and named or being named.
  readonly property var shown: {
    if (!host || !screen || !bars || covered) return []
    var keys = []
    var values = Hyprland.toplevels.values
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      // One Wayland no longer knows is a window that has closed.
      if (!toplevel.wayland || !toplevel.workspace || toplevel.workspace.id !== host.activeId) continue
      var key = Model.address(toplevel.address)
      if (key !== host.naming && !host.windowName(toplevel)) continue
      var ipc = toplevel.lastIpcObject
      // In full screen a window has no title bar.
      if (!ipc || !ipc.at || ipc.hidden || ipc.fullscreen > 1) continue
      keys.push(key)
    }
    return keys
  }

  // ---- keeping up with the windows

  readonly property bool watching: shown.length > 0 || (!!host && host.naming !== "")
  // Where they all are. While that keeps changing, a window is on the move.
  readonly property string places: shown.map(function(key) {
    var toplevel = names.host.toplevelAt(key)
    var ipc = toplevel ? toplevel.lastIpcObject : null
    return ipc ? key + "@" + ipc.at + "+" + ipc.size : key
  }).join(" ")
  property int hurry: 0

  function stir() {
    names.hurry = 12
    Hyprland.refreshToplevels()
  }

  onPlacesChanged: names.hurry = 12
  // `shown` is a new list each time the windows are asked after, even with the
  // same ones in it. Stirring on that would ask again at once, without end.
  readonly property string shownKeys: shown.join(" ")
  onShownKeysChanged: {
    // A window that closed while it was being named.
    if (host && host.naming !== "" && !host.toplevelAt(host.naming)) host.cancelNaming()
    if (watching) names.stir()
  }
  Component.onCompleted: {
    Hyprland.refreshToplevels()
    lookSoon.start()
  }

  Timer {
    running: names.watching
    repeat: true
    interval: names.hurry > 0 ? 33 : 250
    onTriggered: {
      if (names.hurry > 0) names.hurry--
      Hyprland.refreshToplevels()
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") lookSoon.restart()
      if (name.indexOf("activespecial") === 0) Hyprland.refreshMonitors()
      // Titles change all the time, and move nothing.
      if (names.watching && name.indexOf("windowtitle") !== 0) names.stir()
    }
  }

  // After titles.lua has had its say, which the widget asks for at the same
  // moments.
  Timer {
    id: lookSoon
    interval: 400
    onTriggered: lookQuery.running = true
  }

  Process {
    id: lookQuery
    command: ["hyprctl", "--batch", "-j", ["enabled", "bar_height", "bar_text_size", "bar_padding", "bar_text_font", "col.text"]
      .map(function(option) { return "getoption plugin:hyprbars:" + option }).join(" ; ")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: names.look = Model.barLook(text)
    }
  }

  // ---- the names

  Variants {
    model: names.shown

    delegate: PanelWindow {
      id: label

      required property string modelData

      readonly property var toplevel: names.host.toplevelAt(modelData)
      readonly property var ipc: toplevel ? toplevel.lastIpcObject : null
      readonly property var box: ipc && names.area ? Model.titleBox(ipc.at, ipc.size, names.barHeight, names.area) : null
      readonly property bool naming: names.host.naming === modelData
      readonly property color ink: names.look.color || "white"

      function prime() {
        if (!label.naming) return
        input.text = names.host.windowName(label.toplevel)
        input.selectAll()
        input.forceActiveFocus()
      }
      onNamingChanged: label.prime()
      Component.onCompleted: label.prime()

      screen: names.screen
      visible: !!box
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      anchors { top: true; left: true }
      margins { left: label.box ? label.box.x : 0; top: label.box ? label.box.y : 0 }
      implicitWidth: label.box ? label.box.width : 1
      implicitHeight: names.barHeight
      mask: label.naming ? null : nowhere

      WlrLayershell.namespace: "mg-named-workspaces-name"
      // Over the windows, as the bar is part of one. Typing needs the keyboard.
      WlrLayershell.layer: label.naming ? WlrLayer.Overlay : WlrLayer.Top
      WlrLayershell.keyboardFocus: label.naming ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      Region { id: nowhere }

      Text {
        visible: !label.naming
        anchors.centerIn: parent
        width: Math.max(0, Math.min(implicitWidth, parent.width - names.room * 2))
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        text: names.host.windowName(label.toplevel)
        color: label.ink
        font.family: names.look.font || "monospace"
        font.pointSize: names.look.textSize || 12
      }

      TextInput {
        id: input
        visible: label.naming
        anchors.centerIn: parent
        width: Math.max(0, parent.width - names.room * 2)
        horizontalAlignment: TextInput.AlignHCenter
        clip: true
        maximumLength: Model.MAX_LENGTH
        color: label.ink
        selectionColor: Qt.rgba(label.ink.r, label.ink.g, label.ink.b, 0.25)
        selectedTextColor: label.ink
        font.family: names.look.font || "monospace"
        font.pointSize: names.look.textSize || 12
        onAccepted: names.host.finishNaming(text)
        Keys.onEscapePressed: names.host.cancelNaming()

        Text {
          visible: input.text === ""
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: names.host.strings.t("name")
          color: label.ink
          opacity: 0.45
          font: input.font
        }
      }
    }
  }
}
