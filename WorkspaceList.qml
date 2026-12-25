import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The popup: the workspaces side by side, in the order the bar has them, and a
// tile to add another. All of it is reachable from the keyboard.
PanelKeyCatcher {
  id: list

  property var host: null
  readonly property var names: host ? host.names : []
  readonly property bool full: names.length >= Model.MAX

  property int cursor: 0
  // The tile being typed in: a workspace, or the one after the last for a new
  // one. -1 when none is.
  property int editing: -1
  // The workspace that has windows and was asked to go once.
  property int confirming: -1

  // Wide enough for every tile in one row; the screen may allow less, and the
  // tiles then wrap.
  readonly property real naturalWidth: {
    var total = 0
    for (var i = 0; i < tiles.count; i++) {
      var tile = tiles.itemAt(i)
      if (tile) total += tile.width + (i > 0 ? flow.spacing : 0)
    }
    return Math.ceil(Math.max(total, hint.implicitWidth + actions.width + Style.space(24)))
  }

  blocked: editing >= 0
  reorderableSideways: true
  implicitHeight: column.implicitHeight

  function reset(renaming) {
    confirming = -1
    editing = renaming
    cursor = renaming >= 0 ? renaming : Math.max(0, Math.min(names.length - 1, host.activeIndex))
  }

  function edit(index) {
    if (index === names.length && full) return
    confirming = -1
    cursor = index
    editing = index
  }

  function finish(text) {
    var index = editing
    if (index === names.length) host.add(text)
    else host.rename(index, text)
    stopEditing()
  }

  function stopEditing() {
    editing = -1
    cursor = Math.min(cursor, names.length)
    list.forceActiveFocus()
  }

  function go(index) {
    if (index === names.length) return edit(index)
    if (index > names.length) return
    host.close()
    host.focusIndex(index)
  }

  function remove(index) {
    if (index >= names.length || names.length < 2) return
    if (confirming !== index && host.windowsAt(index) > 0) {
      confirming = index
      return
    }
    confirming = -1
    host.remove(index)
    cursor = Math.min(cursor, names.length - 1)
  }

  onMoveRequested: function(dx, dy) {
    var count = names.length + (full ? 0 : 1)
    confirming = -1
    cursor = (cursor + dx + dy + count) % count
  }
  onReorderSidewaysRequested: function(dx) {
    confirming = -1
    if (host.move(cursor, cursor + dx)) cursor += dx
  }
  onActivateRequested: go(cursor)
  onDeleteRequested: remove(cursor)
  onCloseRequested: confirming >= 0 ? confirming = -1 : host.close()
  onTextKey: function(text) {
    if (text === "r" && cursor < names.length) edit(cursor)
    else if (text === "n") edit(names.length)
    else if (/^[0-9]$/.test(text)) {
      var index = text === "0" ? 9 : Number(text) - 1
      if (index < names.length) go(index)
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(10)

    Flow {
      id: flow
      width: parent.width
      spacing: Style.space(6)

      Repeater {
        id: tiles
        model: list.names.length + (list.full ? 0 : 1)

        CursorSurface {
          id: tile

          required property int index
          readonly property bool adding: index === list.names.length
          readonly property bool editing: list.editing === index
          readonly property bool shown: !adding && !!list.host && index === list.host.activeIndex
          readonly property int windows: adding || !list.host ? 0 : list.host.windowsAt(index)
          readonly property string name: adding ? "" : String(list.names[index])
          readonly property int inset: Style.space(12)

          width: editing ? Style.space(170) : adding ? height : Math.max(Style.space(88), Math.ceil(label.implicitWidth) + inset * 2)
          height: Style.space(52)
          // Filled where you are, outlined where the cursor is.
          readonly property bool selected: list.cursor === index && !editing
          color: editing ? "transparent" : shown ? Style.selectedAccentFill : adding && !selected ? "transparent" : Style.normalFill

          Rectangle {
            visible: tile.selected
            anchors.fill: parent
            color: "transparent"
            radius: tile.radius
            border.width: Math.max(1, Style.normalBorderWidth)
            border.color: Commons.Color.accent
          }

          onEditingChanged: if (editing) tile.startEditing()
          Component.onCompleted: if (editing) tile.startEditing()
          function startEditing() {
            field.text = tile.name
            Qt.callLater(function() {
              field.forceActiveFocus()
              field.selectAll()
            })
          }

          MouseArea {
            anchors.fill: parent
            enabled: !tile.editing
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Only a pointer that moves takes the cursor, not one that rests
            // where the popup happens to open.
            onPositionChanged: if (list.editing < 0 && list.cursor !== tile.index) {
              list.confirming = -1
              list.cursor = tile.index
            }
            onClicked: list.go(tile.index)
          }

          // The number the workspace answers to, and how many windows it has.
          Text {
            id: number
            visible: !tile.adding && !tile.editing
            anchors.left: parent.left
            anchors.leftMargin: tile.inset
            anchors.top: parent.top
            anchors.topMargin: Style.space(8)
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber((tile.index + 1) % 10)
            color: tile.shown ? Commons.Color.accent : Commons.Color.popups.text
            opacity: tile.shown ? 1 : 0.45
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Row {
            visible: !tile.editing
            anchors.right: parent.right
            anchors.rightMargin: tile.inset
            anchors.verticalCenter: number.verticalCenter
            spacing: Style.space(3)

            Repeater {
              model: Math.min(tile.windows, 4)

              Rectangle {
                width: Style.space(4)
                height: width
                radius: width / 2
                color: Commons.Color.popups.text
                opacity: 0.45
              }
            }
          }

          Text {
            id: label
            visible: !tile.editing
            anchors.left: tile.adding ? undefined : parent.left
            anchors.leftMargin: tile.inset
            anchors.bottom: tile.adding ? undefined : parent.bottom
            anchors.bottomMargin: Style.space(8)
            anchors.centerIn: tile.adding ? parent : undefined
            textFormat: Text.PlainText
            text: tile.adding ? "+" : tile.name
            color: Commons.Color.popups.text
            opacity: tile.adding ? 0.6 : 1
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          TextField {
            id: field
            visible: tile.editing
            anchors.fill: parent
            horizontalPadding: tile.inset
            maximumLength: 32
            placeholderText: list.host ? list.host.strings.t(tile.adding ? "new" : "name") : ""
            foreground: Commons.Color.popups.text
            onAccepted: list.finish(text)
            Keys.onEscapePressed: list.stopEditing()
          }
        }
      }
    }

    // The keys, or the question before a delete, and what the pointer can do
    // with the tile under the cursor.
    Item {
      width: parent.width
      height: actions.height

      Text {
        id: hint
        anchors.left: parent.left
        anchors.leftMargin: Style.space(2)
        anchors.right: actions.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: {
          if (!list.host) return ""
          if (list.confirming < 0) return list.host.strings.t("hint")
          return list.host.strings.tn("confirm", list.host.windowsAt(list.confirming)).arg(String(list.names[Model.heir(list.confirming)]))
        }
        color: list.confirming >= 0 ? Commons.Color.urgent : Commons.Color.popups.text
        opacity: list.confirming >= 0 ? 1 : 0.4
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        id: actions
        readonly property bool usable: list.editing < 0 && list.cursor < list.names.length
        anchors.right: parent.right
        opacity: usable ? 1 : 0.3

        PanelActionButton {
          enabled: actions.usable
          iconText: "\u{F03EB}"
          foreground: Commons.Color.popups.text
          onClicked: list.edit(list.cursor)
        }
        PanelActionButton {
          enabled: actions.usable && list.names.length > 1
          iconText: "\u{F01B4}"
          foreground: list.confirming >= 0 ? Commons.Color.urgent : Commons.Color.popups.text
          hoverColor: Commons.Color.urgent
          onClicked: list.remove(list.cursor)
        }
      }
    }
  }
}
