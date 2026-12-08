import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  moduleName: "local.apps"
  ipcTarget: "local.apps"

  readonly property color dimForeground: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.6)
  readonly property color groupColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.06)
  readonly property color separatorColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.12)

  readonly property string forceKill: Quickshell.env("HOME") + "/.local/bin/force-kill"

  property var windows: []

  function updateWindows(raw) {
    var clients = []
    try { clients = JSON.parse(String(raw || "[]")) } catch (e) {}
    var seen = {}
    var next = []
    for (var i = 0; i < clients.length; i++) {
      var c = clients[i]
      if (!c.mapped || c.pid <= 0 || seen[c.pid]) continue
      seen[c.pid] = true
      var appClass = c["class"] || ""
      var entry = DesktopEntries.heuristicLookup(appClass)
      next.push({ pid: c.pid, appClass: appClass, name: entry && entry.name ? entry.name : appClass, title: c.title || "" })
    }
    next.sort(function(a, b) { return a.name.localeCompare(b.name) })
    windows = next
  }

  function iconFor(appClass) {
    var entry = DesktopEntries.heuristicLookup(appClass)
    var path = Quickshell.iconPath(entry && entry.icon ? entry.icon : appClass, true)
    return path.length > 0 ? path : Quickshell.iconPath("application-x-executable", true)
  }

  function refresh() {
    if (!listProc.running) listProc.running = true
  }

  function kill(pid) {
    Quickshell.execDetached([forceKill, String(pid)])
    refreshDelay.restart()
  }

  onOpenedChanged: if (opened) refresh()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Process {
    id: listProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateWindows(text) }
  }

  Timer {
    id: refreshDelay
    interval: 400
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰀻"
    fontSize: 12
    horizontalMargin: 7.5
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        Item {
          width: column.width
          implicitHeight: titleText.implicitHeight

          Text {
            id: titleText
            textFormat: Text.PlainText
            text: "Open apps"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          Text {
            anchors.right: parent.right
            anchors.baseline: titleText.baseline
            visible: root.windows.length > 0
            textFormat: Text.PlainText
            text: root.windows.length === 1 ? "1 window" : root.windows.length + " windows"
            color: root.dimForeground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        Text {
          visible: root.windows.length === 0
          textFormat: Text.PlainText
          text: "No open windows"
          color: root.dimForeground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Rectangle {
          visible: root.windows.length > 0
          width: column.width
          implicitHeight: rows.implicitHeight
          radius: Style.space(10)
          color: root.groupColor

          Column {
            id: rows
            width: parent.width

            Repeater {
              model: root.windows

              Item {
                id: row
                required property var modelData
                required property int index
                width: rows.width
                implicitHeight: Math.max(Style.space(44), labels.implicitHeight + Style.space(12))

                Image {
                  id: appIcon
                  width: Style.space(28)
                  height: Style.space(28)
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: width * Screen.devicePixelRatio
                  sourceSize.height: height * Screen.devicePixelRatio
                  source: root.iconFor(row.modelData.appClass)
                  asynchronous: true
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(12)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                  id: labels
                  anchors.left: appIcon.right
                  anchors.leftMargin: Style.space(10)
                  anchors.right: killButton.left
                  anchors.rightMargin: Style.space(10)
                  anchors.verticalCenter: parent.verticalCenter

                  Text {
                    textFormat: Text.PlainText
                    text: row.modelData.name
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                    width: parent.width
                  }

                  Text {
                    visible: text.length > 0
                    textFormat: Text.PlainText
                    text: row.modelData.title
                    color: root.dimForeground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                    width: parent.width
                  }
                }

                Rectangle {
                  id: killButton
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(10)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(24)
                  height: width
                  radius: width / 2
                  color: killMouse.containsMouse ? root.bar.urgent : root.separatorColor

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "󰅖"
                    color: killMouse.containsMouse ? root.foreground : root.dimForeground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }

                  MouseArea {
                    id: killMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.kill(row.modelData.pid)
                  }
                }

                Rectangle {
                  visible: row.index < root.windows.length - 1
                  anchors.bottom: parent.bottom
                  anchors.left: labels.left
                  anchors.right: parent.right
                  height: 1
                  color: root.separatorColor
                }
              }
            }
          }
        }
      }
    }
  }
}
