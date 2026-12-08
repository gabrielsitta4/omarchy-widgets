import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color dimForeground: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.6)
  readonly property color groupColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.06)
  readonly property color separatorColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.12)
  moduleName: "local.headset"
  ipcTarget: "local.headset"

  readonly property string audioModule: "omarchy.audio"
  readonly property string scriptDir: Quickshell.env("HOME") + "/.config/omarchy/bar/scripts"
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/headset"
  readonly property var sidetoneLevels: [
    { label: "Off", value: 0 },
    { label: "Low", value: 32 },
    { label: "Medium", value: 64 },
    { label: "High", value: 128 }
  ]

  property var battery: null
  property var audioPopup: null
  property var audioColumn: null
  property var section: null

  readonly property bool online: battery !== null
  readonly property bool charging: online && battery.status === "BATTERY_CHARGING"
  readonly property int level: online ? battery.level : -1
  readonly property int sidetone: parseInt(sidetoneFile.text())
  readonly property bool lightOn: lightFile.text().trim() !== "0"
  readonly property string batteryLabel: charging ? "󰋋 󱐋" : "󰋋 " + level + "%"

  readonly property bool injected: section !== null
  readonly property bool standalone: online && !injected
  readonly property bool headsetIsOutput: {
    var sink = Pipewire.defaultAudioSink
    return !!sink && String(sink.name).indexOf("G733") !== -1
  }
  readonly property bool batteryOnAudioButton: injected && online && headsetIsOutput
  readonly property var audioButton: audioPopup ? audioPopup.anchorItem : null

  function updateBattery(raw) {
    var next = null
    try { next = JSON.parse(String(raw || "").trim()) } catch (e) {}
    attachToAudioPanel()
    battery = next && typeof next.level === "number" ? next : null
  }

  function statusText() {
    if (charging) return "Charging"
    var minutes = online ? battery.time_to_empty_min : undefined
    if (typeof minutes !== "number" || minutes < 0) return ""
    return minutes < 60 ? "About " + minutes + " min left" : "About " + Math.round(minutes / 60) + " h left"
  }

  function setHeadset(key, value) {
    if (setProc.running) return
    setProc.command = [scriptDir + "/headset-set", key, String(value)]
    setProc.running = true
  }

  function findAudioPanel() {
    var item = root.parent
    while (item && !("entry" in item && "region" in item && "moduleName" in item)) item = item.parent
    var slots = item && item.parent ? item.parent.children : []
    for (var i = 0; i < slots.length; i++) {
      if (slots[i].moduleName === audioModule) return slots[i].activeItem || null
    }
    return null
  }

  function findPopup(panel) {
    var objects = panel ? panel.data : []
    for (var i = 0; i < objects.length; i++) {
      var object = objects[i]
      if (object && "anchorItem" in object && "focusTarget" in object && "fittedContentHeight" in object) return object
    }
    return null
  }

  function findColumn(popup) {
    var items = popup && popup.focusTarget ? popup.focusTarget.children : []
    for (var i = 0; i < items.length; i++) {
      var column = "contentChildren" in items[i] ? items[i].contentChildren[0] : null
      if (column && column.children.length > 1) return column
    }
    return null
  }

  function attachToAudioPanel() {
    if (section) return
    var popup = findPopup(findAudioPanel())
    if (popup && "ensureContent" in popup) popup.ensureContent()
    var column = findColumn(popup)
    if (!column) return
    var created = sectionComponent.createObject(column)
    if (!created) return
    audioPopup = popup
    audioColumn = column
    section = created
  }

  onOnlineChanged: if (!online) close()
  Component.onDestruction: if (section) section.destroy()

  visible: standalone
  implicitWidth: standalone ? button.implicitWidth : 0
  implicitHeight: standalone ? button.implicitHeight : 0

  FileView {
    id: sidetoneFile
    path: root.stateDir + "/sidetone"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }

  FileView {
    id: lightFile
    path: root.stateDir + "/light"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }

  Process {
    id: batteryProc
    command: [root.scriptDir + "/headset-battery"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateBattery(text) }
  }

  Process {
    id: setProc
    onExited: {
      sidetoneFile.reload()
      lightFile.reload()
      pollTimer.restart()
    }
  }

  Timer {
    id: pollTimer
    interval: 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!batteryProc.running && !setProc.running) batteryProc.running = true
  }

  Component { id: sectionComponent; HeadsetSection {} }
  Component { id: emptyIcon; Item {} }

  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "text"; value: root.batteryLabel }
  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "labelVisible"; value: true }
  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "iconComponent"; value: emptyIcon }
  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "fixedWidth"; value: -1 }
  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "fontSize"; value: 12 }
  Binding { target: root.audioButton; when: root.batteryOnAudioButton; property: "horizontalMargin"; value: 7.5 }
  Binding {
    target: root.audioPopup
    when: root.injected
    property: "contentHeight"
    value: root.audioPopup && root.audioColumn ? root.audioPopup.fittedContentHeight(root.audioColumn.implicitHeight) : 0
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.batteryLabel
    fontSize: 12
    horizontalMargin: 7.5
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.standalone
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      HeadsetSection {
        id: column
        anchors.top: parent.top
      }
    }
  }

  component HeadsetSection: Column {
    width: parent ? parent.width : 0
    spacing: Style.space(12)
    visible: root.online

    PanelSeparator {
      visible: root.injected
      foreground: root.foreground
    }

    Rectangle {
      width: parent.width
      implicitHeight: rows.implicitHeight
      radius: Style.space(10)
      color: root.groupColor

      Column {
        id: rows
        width: parent.width

        Item {
          width: parent.width
          implicitHeight: Style.space(52)

          Rectangle {
            id: tile
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(28)
            height: width
            radius: Style.space(7)
            color: root.separatorColor

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰋋"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }
          }

          Column {
            anchors.left: tile.right
            anchors.leftMargin: Style.space(10)
            anchors.right: batteryRow.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              textFormat: Text.PlainText
              text: "G733"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }

            Text {
              visible: text.length > 0
              textFormat: Text.PlainText
              text: root.statusText()
              color: root.dimForeground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Row {
            id: batteryRow
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.level >= 0 ? root.level + "%" : ""
              color: root.dimForeground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.features: { "tnum": 1 }
            }

            Item {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(24)
              height: Style.space(12)

              Rectangle {
                id: batteryBody
                width: Style.space(21)
                height: parent.height
                radius: Style.space(3)
                color: "transparent"
                border.width: 1.5
                border.color: root.dimForeground

                Rectangle {
                  x: Style.space(2.5)
                  anchors.verticalCenter: parent.verticalCenter
                  height: parent.height - Style.space(5)
                  width: Math.max(Style.space(2), (parent.width - Style.space(5)) * Math.max(0, root.level) / 100)
                  radius: Style.space(1.5)
                  color: root.level >= 0 && root.level <= 15 && !root.charging ? root.bar.urgent : root.foreground
                }
              }

              Rectangle {
                anchors.left: batteryBody.right
                anchors.leftMargin: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(1.6)
                height: Style.space(4)
                radius: width / 2
                color: root.dimForeground
              }
            }
          }

          Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(12)
            height: 1
            color: root.separatorColor
          }
        }

        Item {
          width: parent.width
          implicitHeight: Math.max(Style.space(36), lightSwitch.implicitHeight)

          Text {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "Lights"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          ToggleSwitch {
            id: lightSwitch
            checked: root.lightOn
            cursorRing: false
            foreground: root.foreground
            accent: Commons.Color.accent
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            onToggled: root.setHeadset("light", root.lightOn ? 0 : 1)
          }

          Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(12)
            height: 1
            color: root.separatorColor
          }
        }

        Column {
          width: parent.width
          topPadding: Style.space(10)
          bottomPadding: Style.space(10)
          leftPadding: Style.space(12)
          rightPadding: Style.space(12)
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: "Sidetone"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Rectangle {
            width: parent.width - Style.space(24)
            height: Style.space(28)
            radius: Style.space(8)
            color: root.separatorColor

            Row {
              id: sidetoneRow
              anchors.fill: parent
              anchors.margins: Style.space(2)

              Repeater {
                model: root.sidetoneLevels

                Rectangle {
                  required property var modelData
                  width: sidetoneRow.width / root.sidetoneLevels.length
                  height: sidetoneRow.height
                  radius: Style.space(6)
                  color: root.sidetone === modelData.value ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22) : "transparent"

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: modelData.label
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setHeadset("sidetone", modelData.value)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
