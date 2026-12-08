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
  moduleName: "local.hwstats"
  ipcTarget: "local.hwstats"

  readonly property string script: Quickshell.env("HOME") + "/.config/omarchy/bar/scripts/hwstats"
  readonly property int historySize: 20
  readonly property color dimForeground: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.6)
  readonly property color groupColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.06)
  readonly property color separatorColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.12)
  readonly property color accent: Commons.Color.accent

  readonly property string display: setting("display", "icons")
  readonly property var displayModes: [
    { label: "Icons", value: "icons" },
    { label: "Names", value: "names" }
  ]

  readonly property color warningColor: "#e5c07b"
  readonly property var barParts: {
    if (stats.cpu === undefined) return []
    var names = display === "names"
    return [
      { text: names ? "CPU " : "\uf4bc " },
      { text: stats.cpu + "%", value: stats.cpu, warning: 70, critical: 90 },
      { text: " " },
      { text: stats.cpuTemp + "°", value: stats.cpuTemp, warning: 75, critical: 85 },
      { text: names ? " / RAM " : " / \uefc5 " },
      { text: stats.memUsed + "G", value: 100 * stats.memUsed / stats.memTotal, warning: 70, critical: 90 },
      { text: names ? " / GPU " : " / 󰢮 " },
      { text: stats.gpuBusy + "%", value: stats.gpuBusy, warning: 70, critical: 90 },
      { text: " " },
      { text: stats.gpuTemp + "°", value: stats.gpuTemp, warning: 85, critical: 100 }
    ]
  }

  property var stats: ({})
  property var usageHistory: []
  readonly property var gpu: stats.gpu || ({})
  readonly property var igpu: stats.igpu || null

  function update(raw) {
    var next = null
    try { next = JSON.parse(String(raw || "")) } catch (e) {}
    if (!next) return
    stats = next
    usageHistory = usageHistory.concat([next.gpu.busy]).slice(-historySize)
  }

  function partColor(part) {
    if (part.value >= part.critical) return String(bar.urgent)
    if (part.value >= part.warning) return String(warningColor)
    return ""
  }

  function barMarkup() {
    return barParts.map(function(part) {
      var text = part.text.replace(/ /g, "\u00a0")
      var color = partColor(part)
      return color ? '<font color="' + color + '">' + text + "</font>" : text
    }).join("")
  }

  function setDisplay(value) {
    var next = Object.assign({}, settings)
    next.display = value
    if (bar && bar.shell) bar.shell.updateEntryInline(moduleName, next)
  }

  function fanText() {
    return gpu.fanRpm > 0 ? gpu.fanRpm + " RPM" : "Stopped"
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Timer {
    interval: 3000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!statsProc.running) statsProc.running = true
  }

  Process {
    id: statsProc
    command: [root.script]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.update(text) }
  }

  component Group: Rectangle {
    default property alias rows: groupColumn.data
    width: column.width
    implicitHeight: groupColumn.implicitHeight
    radius: Style.space(10)
    color: root.groupColor

    Column {
      id: groupColumn
      width: parent.width
    }
  }

  component SectionLabel: Text {
    textFormat: Text.PlainText
    color: root.dimForeground
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    leftPadding: Style.space(4)
  }

  component StatRow: Item {
    id: statRow
    property string label: ""
    property string value: ""
    property real fraction: -1
    property bool last: false
    width: parent ? parent.width : 0
    implicitHeight: Math.max(Style.space(32), content.implicitHeight + Style.space(16))

    Column {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)

      Item {
        width: parent.width
        implicitHeight: valueText.implicitHeight

        Text {
          textFormat: Text.PlainText
          text: statRow.label
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          id: valueText
          anchors.right: parent.right
          textFormat: Text.PlainText
          text: statRow.value
          color: root.dimForeground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.features: { "tnum": 1 }
        }
      }

      Rectangle {
        visible: statRow.fraction >= 0
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: root.separatorColor

        Rectangle {
          width: parent.width * Math.max(0, Math.min(1, statRow.fraction))
          height: parent.height
          radius: height / 2
          color: root.accent
        }
      }
    }

    Rectangle {
      visible: !statRow.last
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(12)
      height: 1
      color: root.separatorColor
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barParts.map(function(part) { return part.text }).join("")
    labelVisible: false
    tooltipText: root.stats.tooltip || ""
    fontSize: 12
    horizontalMargin: 3
    onPressed: function(b) { root.toggle() }

    Text {
      anchors.centerIn: parent
      anchors.verticalCenterOffset: 3
      textFormat: Text.StyledText
      text: root.barMarkup()
      color: button.foreground
      font.family: button.fontFamily
      font.pixelSize: button.fontSize
      renderType: Text.NativeRendering
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(340))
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
        spacing: Style.space(8)

        Item {
          width: column.width
          implicitHeight: Math.max(hero.implicitHeight, history.height)

          Column {
            id: hero
            anchors.left: parent.left
            anchors.leftMargin: Style.space(2)
            anchors.bottom: parent.bottom

            Text {
              textFormat: Text.PlainText
              text: String(root.setting("gpuName", "GPU"))
              color: root.dimForeground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Text {
              textFormat: Text.PlainText
              text: (root.gpu.busy || 0) + "%"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.space(28)
              font.bold: true
              font.features: { "tnum": 1 }
            }
          }

          Row {
            id: history
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: Style.space(2)
            height: Style.space(32)

            Repeater {
              model: root.historySize

              Item {
                required property int index
                readonly property int offset: root.historySize - root.usageHistory.length
                readonly property real sample: index >= offset ? root.usageHistory[index - offset] : 0
                width: Style.space(5)
                height: parent.height

                Rectangle {
                  anchors.bottom: parent.bottom
                  width: parent.width
                  height: Math.max(Style.space(4), parent.height * parent.sample / 100)
                  radius: width / 2
                  color: root.accent
                  opacity: parent.index >= parent.offset ? 1 : 0.25
                }
              }
            }
          }
        }

        Group {
          StatRow {
            label: "VRAM"
            value: (root.gpu.vramUsed || 0) + " of " + (root.gpu.vramTotal || 0) + " GB"
            fraction: root.gpu.vramTotal > 0 ? root.gpu.vramUsed / root.gpu.vramTotal : 0
          }
          StatRow {
            label: "Power"
            value: (root.gpu.powerW || 0) + " of " + (root.gpu.capW || 0) + " W"
            fraction: root.gpu.capW > 0 ? root.gpu.powerW / root.gpu.capW : 0
          }
          StatRow { label: "Temperature"; value: root.gpu.core + "° core · " + root.gpu.memory + "° memory" }
          StatRow { label: "Clock"; value: root.gpu.sclkMhz + " MHz · memory " + root.gpu.mclkMhz + " MHz" }
          StatRow { label: "Fan"; value: root.fanText(); last: true }
        }

        SectionLabel {
          visible: root.igpu !== null
          text: "Integrated GPU"
        }

        Group {
          visible: root.igpu !== null
          StatRow { label: "Usage"; value: root.igpu ? root.igpu.busy + "% · " + root.igpu.temp + "°" : "" }
          StatRow { label: "VRAM"; value: root.igpu ? root.igpu.vramUsedMb + " of " + root.igpu.vramTotalMb + " MB" : ""; last: true }
        }

        SectionLabel { text: "Bar shows" }

        Rectangle {
          width: column.width
          height: Style.space(28)
          radius: Style.space(8)
          color: root.separatorColor

          Row {
            id: displayRow
            anchors.fill: parent
            anchors.margins: Style.space(2)

            Repeater {
              model: root.displayModes

              Rectangle {
                required property var modelData
                readonly property bool selected: root.display === modelData.value
                width: displayRow.width / root.displayModes.length
                height: displayRow.height
                radius: Style.space(6)
                color: selected ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22) : "transparent"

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
                  onClicked: root.setDisplay(modelData.value)
                }
              }
            }
          }
        }

        Rectangle {
          width: column.width
          height: Style.space(28)
          radius: Style.space(8)
          color: btopMouse.containsMouse ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22) : root.separatorColor

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "Open btop"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: btopMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.close()
              Quickshell.execDetached(["omarchy", "launch", "or", "focus", "tui", "btop"])
            }
          }
        }
      }
    }
  }
}
