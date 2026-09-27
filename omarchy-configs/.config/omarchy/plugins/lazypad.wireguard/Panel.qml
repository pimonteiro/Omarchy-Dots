import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "lazypad.wireguard"
  ipcTarget: "lazypad.wireguard"
  manageIpc: false

  property bool connected: false
  property bool busy: false
  property string activeConfig: "wg0"
  property string selectedConfig: "wg0"
  property string ifaceName: ""
  property string ipAddress: ""
  property string endpoint: ""
  property string dns: ""
  property double rxBytes: 0
  property double txBytes: 0
  property var configs: []
  property string lastError: ""
  property string toastMessage: ""

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color barForeground: bar ? bar.barForeground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property int refreshSec: root.setting("refreshIntervalSec", 5)
  readonly property string helperScript: "/home/lazypad/.config/omarchy/plugins/lazypad.wireguard/wireguard-helper.py"

  function refresh() {
    if (!statusProc.running) {
      statusProc.running = true
    }
  }

  function formatBytes(bytes) {
    if (!bytes || bytes <= 0) return "0 B"
    var k = 1024
    var sizes = ["B", "KB", "MB", "GB", "TB"]
    var i = Math.floor(Math.log(bytes) / Math.log(k))
    return (bytes / Math.pow(k, i)).toFixed(1) + " " + sizes[i]
  }

  function copyToClipboard(text, label) {
    if (!text) return
    Quickshell.execDetached(["bash", "-c", "printf %s " + Util.shellQuote(text) + " | wl-copy"])
    showToast("Copied " + label + " to clipboard")
  }

  function showToast(msg) {
    root.toastMessage = msg
    toastTimer.restart()
  }

  function toggleVpn() {
    if (root.busy) return
    root.busy = true
    var action = root.connected ? "down" : "up"
    var target = root.connected ? (root.ifaceName || root.activeConfig) : root.selectedConfig
    actionProc.command = [root.helperScript, action, target]
    actionProc.running = true
  }

  function connectConfig(name) {
    if (root.busy) return
    root.selectedConfig = name
    root.busy = true
    actionProc.command = [root.helperScript, "up", name]
    actionProc.running = true
  }

  function disconnectVpn() {
    if (root.busy) return
    root.busy = true
    actionProc.command = [root.helperScript, "down", root.ifaceName || root.activeConfig]
    actionProc.running = true
  }

  Process {
    id: statusProc
    command: [root.helperScript, "status"]
    stdout: StdioCollector {
      id: statusStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        try {
          var data = JSON.parse(statusStdout.text)
          root.connected = data.connected === true
          root.ifaceName = data.interface || ""
          root.activeConfig = data.active_config || (data.configs && data.configs.length > 0 ? data.configs[0].name : "wg0")
          if (!root.selectedConfig || root.selectedConfig === "") {
            root.selectedConfig = root.activeConfig
          }
          root.ipAddress = data.ip_address || ""
          root.endpoint = data.endpoint || ""
          root.dns = data.dns || ""
          root.rxBytes = Number(data.rx_bytes || 0)
          root.txBytes = Number(data.tx_bytes || 0)
          root.configs = data.configs || []
        } catch (e) {
          console.warn("WireGuard JSON parse error:", e)
        }
      }
    }
  }

  Process {
    id: actionProc
    command: []
    stdout: StdioCollector {
      id: actionStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.busy = false
      if (exitCode === 0) {
        try {
          var res = JSON.parse(actionStdout.text)
          if (!res.success && res.error) {
            root.lastError = res.error
            showToast(res.error)
          } else {
            root.lastError = ""
          }
        } catch (e) {}
      }
      refreshTimer.restart()
    }
  }

  Timer {
    id: pollTimer
    interval: Math.max(2000, root.refreshSec * 1000)
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: refreshTimer
    interval: 600
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    id: toastTimer
    interval: 3000
    repeat: false
    onTriggered: root.toastMessage = ""
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.refresh(); return "ok" }
    function status(): string { return root.connected ? "connected" : "disconnected" }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰖂"
    active: root.connected
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.caption
    tooltipText: root.connected 
      ? ("WireGuard: Connected (" + (root.activeConfig || "wg0") + (root.ipAddress ? " - " + root.ipAddress : "") + ")")
      : "WireGuard: Disconnected (Click to open popup, Right-click to connect)"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        root.toggleVpn()
      } else {
        root.toggle()
      }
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
    contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight, Style.space(520))

    onOpenChanged: if (open) {
      root.refresh()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onActivateRequested: root.toggleVpn()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "t" || t === "T" || t === " ") root.toggleVpn()
        else if (t === "r" || t === "R") root.refresh()
        else if (t === "c" || t === "C") {
          if (root.ipAddress) root.copyToClipboard(root.ipAddress, "IP Address")
        }
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: mainColumn
          width: panelFlick.width
          spacing: Style.space(12)

          // 1. Hero Header
          Item {
            width: parent.width
            implicitHeight: hero.implicitHeight

            PanelHero {
              id: hero
              width: parent.width
              title: "WireGuard"
              meta: root.connected ? "CONNECTED" : (root.busy ? "CONNECTING..." : "DISCONNECTED")
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: root.connected ? 1.0 : 0.5
              
              iconComponent: Component {
                Text {
                  text: root.connected ? "󰖂" : "󰒄"
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  color: root.connected ? (Color.accent || root.foreground) : root.dim
                  anchors.centerIn: parent
                }
              }

              trailingControl: Component {
                ToggleSwitch {
                  id: vpnSwitch
                  checked: root.connected
                  busy: root.busy
                  foreground: hero.foreground
                  onToggled: root.toggleVpn()

                  PanelToolTip {
                    visible: vpnSwitch.containsMouse
                    text: root.connected ? "Disconnect WireGuard" : "Connect WireGuard"
                    fontFamily: hero.fontFamily
                  }
                }
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          // 2. Main Status Card
          BorderSurface {
            width: parent.width
            implicitHeight: cardCol.implicitHeight + Style.space(16)
            radius: Style.cornerRadius
            color: Style.hoverFillFor(root.foreground, Color.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, Color.accent)

            Column {
              id: cardCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(10)
              spacing: Style.space(8)

              // Status indicator row
              Row {
                width: parent.width
                spacing: Style.space(8)

                Rectangle {
                  id: statusDot
                  width: Style.space(8)
                  height: Style.space(8)
                  radius: Style.space(4)
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.connected ? "#10b981" : (root.busy ? "#f59e0b" : "#ef4444")
                }

                Text {
                  id: statusText
                  textFormat: Text.PlainText
                  text: root.connected 
                    ? ("Connected (" + (root.ifaceName || root.activeConfig) + ")") 
                    : (root.busy ? "Working..." : "Disconnected")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }

                Item {
                  width: Math.max(0, parent.width - statusDot.width - statusText.implicitWidth - (activeBadge.visible ? activeBadge.implicitWidth : 0) - parent.spacing * 2)
                  height: 1
                }

                BorderSurface {
                  id: activeBadge
                  visible: root.connected
                  implicitWidth: activeBadgeText.implicitWidth + Style.space(8)
                  implicitHeight: activeBadgeText.implicitHeight + Style.space(4)
                  anchors.verticalCenter: parent.verticalCenter
                  color: Style.selectedFillFor(root.foreground, Color.accent)
                  radius: Style.cornerRadius
                  borderSpec: Border.none()

                  Text {
                    id: activeBadgeText
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: "ACTIVE"
                    color: Color.accent || root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                }
              }

              // Assigned IP row
              Row {
                width: parent.width
                visible: root.ipAddress !== "" || root.connected
                spacing: Style.space(8)

                Text {
                  id: ipLabelText
                  textFormat: Text.PlainText
                  text: "IP Address:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(80)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  id: ipValText
                  textFormat: Text.PlainText
                  text: root.ipAddress || "Detecting..."
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  elide: Text.ElideRight
                  width: Math.max(0, parent.width - ipLabelText.width - ipCopyBtn.width - parent.spacing * 2)
                  anchors.verticalCenter: parent.verticalCenter
                }

                PanelActionButton {
                  id: ipCopyBtn
                  iconText: "󰆏"
                  tooltipText: "Copy IP address"
                  size: Style.space(20)
                  fontSize: Style.font.caption
                  foreground: root.foreground
                  onClicked: root.copyToClipboard(root.ipAddress, "IP Address")
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // Endpoint server row
              Row {
                width: parent.width
                visible: root.endpoint !== ""
                spacing: Style.space(8)

                Text {
                  id: epLabelText
                  textFormat: Text.PlainText
                  text: "Endpoint:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(80)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  id: epValText
                  textFormat: Text.PlainText
                  text: root.endpoint
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: Math.max(0, parent.width - epLabelText.width - epCopyBtn.width - parent.spacing * 2)
                  anchors.verticalCenter: parent.verticalCenter
                }

                PanelActionButton {
                  id: epCopyBtn
                  iconText: "󰆏"
                  tooltipText: "Copy endpoint"
                  size: Style.space(20)
                  fontSize: Style.font.caption
                  foreground: root.foreground
                  onClicked: root.copyToClipboard(root.endpoint, "Endpoint")
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // DNS row
              Row {
                width: parent.width
                visible: root.dns !== ""
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  text: "DNS:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(80)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.dns
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // Traffic transfer row (when active)
              Row {
                width: parent.width
                visible: root.connected && (root.rxBytes > 0 || root.txBytes > 0)
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  text: "Transfer:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(80)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: "↓ " + root.formatBytes(root.rxBytes) + "   ↑ " + root.formatBytes(root.txBytes)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }
          }

          // 3. Profiles / Config List (if configs available)
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.configs.length > 0

            PanelSectionHeader {
              text: "PROFILES"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: root.configs

              CursorSurface {
                id: profileRow
                width: parent.width
                implicitHeight: Style.space(34)
                foreground: root.foreground
                accent: root.accent
                hasCursor: mouseRow.containsMouse
                current: (root.connected && root.ifaceName === modelData.name) || (!root.connected && root.selectedConfig === modelData.name)

                MouseArea {
                  id: mouseRow
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.selectedConfig = modelData.name
                    if (root.connected && root.ifaceName !== modelData.name) {
                      root.connectConfig(modelData.name)
                    } else if (!root.connected) {
                      root.endpoint = modelData.endpoint || ""
                      root.dns = modelData.dns || ""
                      root.ipAddress = modelData.address || ""
                    }
                  }
                }

                Item {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)

                  Row {
                    anchors.left: parent.left
                    anchors.right: epTextItem.left
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(8)

                    Text {
                      textFormat: Text.PlainText
                      text: ((root.connected && root.ifaceName === modelData.name) || (!root.connected && root.selectedConfig === modelData.name)) ? "●" : "○"
                      color: ((root.connected && root.ifaceName === modelData.name) || (!root.connected && root.selectedConfig === modelData.name)) ? (Color.accent || root.foreground) : root.dim
                      font.pixelSize: Style.font.caption
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: modelData.name
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      font.bold: (root.connected && root.ifaceName === modelData.name) || (!root.connected && root.selectedConfig === modelData.name)
                      anchors.verticalCenter: parent.verticalCenter
                    }
                  }

                  Text {
                    id: epTextItem
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: modelData.endpoint ? modelData.endpoint.split(":")[0] : ""
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }
              }
            }
          }

          // 4. Toast notification / Error message
          Text {
            textFormat: Text.PlainText
            visible: root.toastMessage !== "" || root.lastError !== ""
            width: parent.width
            text: root.toastMessage !== "" ? root.toastMessage : root.lastError
            color: root.lastError !== "" && root.toastMessage === "" ? root.urgent : (Color.accent || root.foreground)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
          }

          PanelSeparator { foreground: root.foreground }

          // 5. Action Buttons Footer
          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: connectBtn
              width: Math.max(0, parent.width - refreshBtn.width - folderBtn.width - parent.spacing * 2)
              text: root.connected 
                ? ("Disconnect (" + (root.ifaceName || root.activeConfig) + ")") 
                : ("Connect to " + (root.selectedConfig || "wg0"))
              iconText: root.connected ? "󰖂" : "󰒄"
              accent: root.connected ? root.urgent : root.accent
              selected: root.connected
              bordered: true
              fontFamily: root.fontFamily
              onClicked: root.toggleVpn()
            }

            PanelActionButton {
              id: refreshBtn
              iconText: "󰑐"
              tooltipText: "Refresh status (r)"
              foreground: root.foreground
              bordered: true
              onClicked: root.refresh()
            }

            PanelActionButton {
              id: folderBtn
              iconText: "󰝰"
              tooltipText: "Open Documents folder"
              foreground: root.foreground
              bordered: true
              onClicked: if (root.bar) root.bar.run("xdg-open /home/lazypad/Documents")
            }
          }
        }
      }
    }
  }
}
