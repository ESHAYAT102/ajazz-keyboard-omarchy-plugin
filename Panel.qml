import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "esh.ajazz-keyboard"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  readonly property var service: bar && bar.shell
    ? bar.shell.serviceFor(root.moduleName) : null
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool ready: service && service.controllable
  readonly property string statusMeta: {
    if (!service || !service.loaded) return "CONNECTING"
    if (service.busy) return "APPLYING"
    if (!service.controllable) return String(service.statusCode || "OFFLINE").toUpperCase()
    if (service.transport === "bluetooth") return "BLUETOOTH · READY"
    if (service.transport === "2.4g") return "2.4G · READY"
    return "WIRED · READY"
  }

  property real previewBrightness: service ? service.brightness : 5
  property real previewSpeed: service ? service.speed : 3

  readonly property string fixCommand: {
    if (!service || service.statusCode !== "needs-permission" || !service.sourceDir)
      return ""
    return "sudo install -Dm644 '" + service.sourceDir
      + "/udev/70-ajazz-ak820.rules' /etc/udev/rules.d/70-ajazz-ak820.rules"
      + " && sudo udevadm control --reload-rules && sudo udevadm trigger"
  }

  function open() {
    root.controller.show()
  }

  function close() {
    root.controller.hide()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.hostWidget || root, direction)
    return false
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(390))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(580))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: effectDropdown.popupOpen || directionDropdown.popupOpen || colorPicker.editing
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: contentColumn
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            foreground: root.foreground
            fontFamily: root.fontFamily
            title: "AJAZZ AK820"
            meta: root.statusMeta
            iconComponent: Component {
              Item {
                implicitWidth: Style.space(58)
                implicitHeight: Style.space(58)
                Text {
                  anchors.centerIn: parent
                  text: "󰌌"
                  color: root.ready ? root.service.color : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          BorderSurface {
            visible: !root.ready
            width: parent.width
            implicitHeight: offlineContent.implicitHeight + Style.space(24)
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, Color.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, Color.accent)

            Column {
              id: offlineContent
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(14)
              anchors.rightMargin: Style.space(14)
              spacing: Style.space(5)

              Text {
                width: parent.width
                text: root.service ? root.service.statusMessage : "Starting keyboard service"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
                wrapMode: Text.WordWrap
              }

              Text {
                visible: root.fixCommand !== ""
                width: parent.width
                text: "No extra packages are needed. The lighting node is just root-owned; paste this once to grant your session access, then give the panel a few seconds to refresh:"
                color: Qt.darker(root.foreground, 1.5)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }

              Rectangle {
                visible: root.fixCommand !== ""
                width: parent.width
                implicitHeight: fixText.implicitHeight + Style.space(16)
                radius: Style.cornerRadius
                color: Style.selectedFillFor(root.foreground, Color.accent)

                TextEdit {
                  id: fixText
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  readOnly: true
                  selectByMouse: true
                  activeFocusOnPress: false
                  wrapMode: TextEdit.WrapAnywhere
                  text: root.fixCommand
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              Text {
                visible: root.fixCommand === ""
                width: parent.width
                text: root.service && root.service.transport !== "wired"
                  ? "Wireless modes use the same vendor lighting channel. If the message above mentions blocked access, install the bundled udev rule, then reconnect the keyboard."
                  : "The controller only writes to the verified FF13 lighting interface. Unknown HID devices are never touched."
                color: Qt.darker(root.foreground, 1.5)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }
          }

          Column {
            visible: root.service && root.service.connected
            width: parent.width
            spacing: Style.space(10)
            enabled: root.ready
            opacity: enabled ? 1 : 0.42

            PanelSectionHeader {
              width: parent.width
              text: "LIGHTING"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Dropdown {
              id: effectDropdown
              width: parent.width
              label: "Effect"
              value: root.service ? root.service.effect : "static"
              options: root.service ? root.service.effectOptions : []
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChanged: function(value) { root.service.setEffect(value) }
            }

            ColorPicker {
              id: colorPicker
              width: parent.width
              foreground: root.foreground
              fontFamily: root.fontFamily
              colorValue: root.service ? root.service.color : "#7c3aed"
              onCommitted: function(color) { root.service.setColor(color) }
            }

            Row {
              width: parent.width
              spacing: Style.space(10)

              Column {
                width: (parent.width - parent.spacing) / 2
                spacing: Style.space(5)
                Text {
                  text: "Brightness  " + Math.round(brightnessSlider.dragging
                    ? brightnessSlider.liveValue : root.previewBrightness) + "/5"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                PanelSlider {
                  id: brightnessSlider
                  width: parent.width
                  bar: root.bar
                  minimum: 0
                  maximum: 5
                  step: 1
                  integer: true
                  tickCount: 6
                  value: root.service ? root.service.brightness : 5
                  onMoved: function(value) { root.previewBrightness = value }
                  onReleased: function(value) { root.service.setBrightness(value) }
                }
              }

              Column {
                width: (parent.width - parent.spacing) / 2
                spacing: Style.space(5)
                Text {
                  text: "Speed  " + Math.round(speedSlider.dragging
                    ? speedSlider.liveValue : root.previewSpeed) + "/5"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                PanelSlider {
                  id: speedSlider
                  width: parent.width
                  bar: root.bar
                  minimum: 0
                  maximum: 5
                  step: 1
                  integer: true
                  tickCount: 6
                  value: root.service ? root.service.speed : 3
                  onMoved: function(value) { root.previewSpeed = value }
                  onReleased: function(value) { root.service.setSpeed(value) }
                }
              }
            }

            Dropdown {
              id: directionDropdown
              width: parent.width
              label: "Direction"
              value: root.service ? root.service.direction : "left"
              options: [
                { value: "left", label: "Left" },
                { value: "right", label: "Right" },
                { value: "up", label: "Up" },
                { value: "down", label: "Down" }
              ]
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChanged: function(value) { root.service.setDirection(value) }
            }

            Toggle {
              width: parent.width
              label: "Rainbow colors"
              description: "Let the selected effect cycle its own colors."
              checked: root.service ? root.service.rainbow : false
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.service.setRainbow(!root.service.rainbow)
            }

            Text {
              visible: root.service && root.service.lastError !== ""
              width: parent.width
              text: root.service ? root.service.lastError : ""
              color: Color.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }
        }
      }
    }
  }
}
