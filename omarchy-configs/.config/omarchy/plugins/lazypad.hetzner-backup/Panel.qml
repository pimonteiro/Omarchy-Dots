import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "lazypad.hetzner-backup"
  ipcTarget: "lazypad.hetzner-backup"
  manageIpc: false

  property bool isRunning: false
  property bool isDryRun: false
  property bool busy: false
  property string statusBadge: "idle"
  property string lastRun: "Never"
  property string lastRunAgo: "Never"
  property string lastStatus: "never"
  property string lastDuration: ""
  property string lastSummary: ""
  property bool isOutdated: false

  property bool timerActive: false
  property bool timerEnabled: false
  property string timerNext: ""
  property string timerLeft: ""

  property string remoteUser: "u648679"
  property string remoteHost: "u648679.your-storagebox.de"
  property int remotePort: 23
  property string remoteDir: "backups/personal/laptop"

  property var backupPaths: []
  property var logLines: []
  property bool showLogs: false

  property string toastMessage: ""
  property string lastError: ""

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color barForeground: bar ? bar.barForeground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property int refreshSec: root.setting("refreshIntervalSec", 10)
  readonly property string helperScript: "/home/lazypad/.config/omarchy/plugins/lazypad.hetzner-backup/backup-helper.py"

  function refresh() {
    if (!statusProc.running) {
      statusProc.running = true
    }
  }

  function fetchLogs() {
    if (!logsProc.running) {
      logsProc.running = true
    }
  }

  function showToast(msg) {
    root.toastMessage = msg
    toastTimer.restart()
  }

  function startBackup() {
    if (root.busy || root.isRunning) return
    root.busy = true
    actionProc.command = [root.helperScript, "backup"]
    actionProc.running = true
  }

  function startDryRun() {
    if (root.busy || root.isRunning) return
    root.busy = true
    actionProc.command = [root.helperScript, "dry-run"]
    actionProc.running = true
  }

  function cancelBackup() {
    if (root.busy) return
    root.busy = true
    actionProc.command = [root.helperScript, "cancel"]
    actionProc.running = true
  }

  function copyToClipboard(text, label) {
    if (!text) return
    Quickshell.execDetached(["bash", "-c", "printf %s " + Util.shellQuote(text) + " | wl-copy"])
    showToast("Copied " + label + " to clipboard")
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
          root.isRunning = data.is_running === true
          root.isDryRun = data.is_dry_run === true
          root.statusBadge = data.status_badge || "idle"
          root.lastRun = data.last_run || "Never"
          root.lastRunAgo = data.last_run_ago || "Never"
          root.lastStatus = data.last_status || "never"
          root.lastDuration = data.last_duration || ""
          root.lastSummary = data.last_summary || ""
          root.isOutdated = data.is_outdated === true

          if (data.timer) {
            root.timerActive = data.timer.active === true
            root.timerEnabled = data.timer.enabled === true
            root.timerNext = data.timer.next || ""
            root.timerLeft = data.timer.left || ""
          }

          if (data.remote) {
            root.remoteUser = data.remote.user || root.remoteUser
            root.remoteHost = data.remote.host || root.remoteHost
            root.remotePort = data.remote.port || root.remotePort
            root.remoteDir = data.remote.dir || root.remoteDir
          }

          root.backupPaths = data.paths || []
        } catch (e) {
          console.warn("Hetzner Backup JSON parse error:", e)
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
          } else if (res.message) {
            showToast(res.message)
            root.lastError = ""
          }
        } catch (e) {}
      }
      refreshTimer.restart()
    }
  }

  Process {
    id: logsProc
    command: [root.helperScript, "logs", "35"]
    stdout: StdioCollector {
      id: logsStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        try {
          var res = JSON.parse(logsStdout.text)
          root.logLines = res.logs || []
        } catch (e) {}
      }
    }
  }

  Timer {
    id: pollTimer
    interval: root.isRunning ? 3000 : Math.max(3000, root.refreshSec * 1000)
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      root.refresh()
      if (root.showLogs) root.fetchLogs()
    }
  }

  Timer {
    id: refreshTimer
    interval: 800
    repeat: false
    onTriggered: {
      root.refresh()
      if (root.showLogs) root.fetchLogs()
    }
  }

  Timer {
    id: toastTimer
    interval: 3500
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
    function backup(): string { root.startBackup(); return "ok" }
    function dryRun(): string { root.startDryRun(); return "ok" }
    function status(): string { return root.statusBadge }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.isRunning ? "󰑐" : "󰆓"
    active: root.isRunning || root.statusBadge === "error" || root.statusBadge === "warning"
    activeColor: root.isRunning 
      ? (Color.accent || "#38bdf8") 
      : (root.statusBadge === "error" ? root.urgent : "#f59e0b")
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.caption
    tooltipText: "Hetzner Backup: " + (root.isRunning 
      ? (root.isDryRun ? "Dry-run in progress..." : "Sync in progress...") 
      : (root.statusBadge === "error" 
          ? "Last run failed!" 
          : (root.statusBadge === "warning" 
              ? "Outdated (Last: " + root.lastRunAgo + ")" 
              : "Healthy (Last: " + root.lastRunAgo + ")"))) + 
      "\nClick to open panel • Right-click to backup now"

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        root.startBackup()
      } else {
        root.toggle()
      }
    }

    NumberAnimation on textRotation {
      running: root.isRunning
      loops: Animation.Infinite
      from: 0
      to: 360
      duration: 1200
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight, Style.space(580))

    onOpenChanged: if (open) {
      root.refresh()
      if (root.showLogs) root.fetchLogs()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onActivateRequested: root.startBackup()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "b" || t === "B") root.startBackup()
        else if (t === "d" || t === "D") root.startDryRun()
        else if (t === "r" || t === "R") { root.refresh(); if (root.showLogs) root.fetchLogs(); }
        else if (t === "l" || t === "L") { root.showLogs = !root.showLogs; if (root.showLogs) root.fetchLogs(); }
        else if (t === "c" || t === "C") { if (root.isRunning) root.cancelBackup(); }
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
              title: "Hetzner Backup"
              meta: root.isRunning 
                ? (root.isDryRun ? "DRY RUN..." : "SYNCING...") 
                : (root.statusBadge === "error" 
                    ? "FAILED" 
                    : (root.statusBadge === "warning" ? "OUTDATED" : "HEALTHY"))
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: root.isRunning || root.statusBadge === "healthy" ? 1.0 : 0.7

              iconComponent: Component {
                Text {
                  text: root.isRunning ? "󰑐" : "󰆓"
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  color: root.isRunning 
                    ? (Color.accent || root.foreground) 
                    : (root.statusBadge === "error" 
                        ? root.urgent 
                        : (root.statusBadge === "warning" ? "#f59e0b" : "#10b981"))
                  anchors.centerIn: parent

                  NumberAnimation on rotation {
                    running: root.isRunning
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 1200
                  }
                }
              }

              trailingControl: Component {
                Row {
                  spacing: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter

                  PanelActionButton {
                    iconText: "󰑐"
                    tooltipText: "Refresh status (r)"
                    size: Style.space(26)
                    fontSize: Style.font.caption
                    foreground: hero.foreground
                    onClicked: {
                      root.refresh()
                      if (root.showLogs) root.fetchLogs()
                    }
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

              // Status row
              Row {
                width: parent.width
                spacing: Style.space(8)

                Rectangle {
                  id: statusDot
                  width: Style.space(8)
                  height: Style.space(8)
                  radius: Style.space(4)
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.isRunning 
                    ? "#38bdf8" 
                    : (root.statusBadge === "error" 
                        ? "#ef4444" 
                        : (root.statusBadge === "warning" ? "#f59e0b" : "#10b981"))
                }

                Text {
                  id: statusText
                  textFormat: Text.PlainText
                  text: root.isRunning 
                    ? (root.isDryRun ? "Dry-run in progress..." : "Backup in progress...") 
                    : (root.statusBadge === "error" 
                        ? "Last backup failed" 
                        : (root.statusBadge === "warning" 
                            ? "Backup outdated (" + root.lastRunAgo + ")" 
                            : "Up to date (" + root.lastRunAgo + ")"))
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }

                Item {
                  width: Math.max(0, parent.width - statusDot.width - statusText.implicitWidth - badgeSurface.implicitWidth - parent.spacing * 2)
                  height: 1
                }

                BorderSurface {
                  id: badgeSurface
                  implicitWidth: badgeText.implicitWidth + Style.space(8)
                  implicitHeight: badgeText.implicitHeight + Style.space(4)
                  anchors.verticalCenter: parent.verticalCenter
                  color: Style.selectedFillFor(root.foreground, Color.accent)
                  radius: Style.cornerRadius
                  borderSpec: Border.none()

                  Text {
                    id: badgeText
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: root.isRunning 
                      ? (root.isDryRun ? "DRY RUN" : "ACTIVE") 
                      : (root.statusBadge === "healthy" ? "CURRENT" : (root.statusBadge === "warning" ? "STALE" : "ALERT"))
                    color: Color.accent || root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                }
              }

              // Last Run & Duration
              Row {
                width: parent.width
                spacing: Style.space(8)

                Text {
                  id: runLabel
                  textFormat: Text.PlainText
                  text: "Last Run:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(70)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.lastRun + (root.lastDuration ? " (" + root.lastDuration + ")" : "")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  elide: Text.ElideRight
                  width: parent.width - runLabel.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // Timer / Next Schedule
              Row {
                width: parent.width
                spacing: Style.space(8)

                Text {
                  id: timerLabel
                  textFormat: Text.PlainText
                  text: "Schedule:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(70)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.timerActive 
                    ? ("Daily at 03:00 (Next: in " + (root.timerLeft || "soon") + ")") 
                    : "Timer Inactive"
                  color: root.timerActive ? root.foreground : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: parent.width - timerLabel.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // Remote Target
              Row {
                width: parent.width
                spacing: Style.space(8)

                Text {
                  id: destLabel
                  textFormat: Text.PlainText
                  text: "Target:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(70)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.remoteUser + "@" + root.remoteHost.split(".")[0] + ":23 (Crypt)"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: parent.width - destLabel.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              // Last Summary (if available)
              Row {
                width: parent.width
                visible: root.lastSummary !== ""
                spacing: Style.space(8)

                Text {
                  id: sumLabel
                  textFormat: Text.PlainText
                  text: "Summary:"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  width: Style.space(70)
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.lastSummary
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: parent.width - sumLabel.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }
          }

          // 3. Action Buttons
          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: primaryActionBtn
              width: Math.max(0, parent.width - dryRunBtn.width - logsBtn.width - parent.spacing * 2)
              text: root.isRunning ? "Stop Backup" : "Backup Now"
              iconText: root.isRunning ? "󰅖" : "󰁝"
              accent: root.isRunning ? root.urgent : root.accent
              selected: root.isRunning
              bordered: true
              fontFamily: root.fontFamily
              onClicked: {
                if (root.isRunning) {
                  root.cancelBackup()
                } else {
                  root.startBackup()
                }
              }
            }

            Button {
              id: dryRunBtn
              width: Style.space(85)
              text: "Dry Run"
              iconText: "󰋼"
              accent: root.accent
              selected: root.isDryRun
              bordered: true
              fontFamily: root.fontFamily
              onClicked: root.startDryRun()
            }

            Button {
              id: logsBtn
              width: Style.space(75)
              text: "Logs"
              iconText: "󰍛"
              accent: root.accent
              selected: root.showLogs
              bordered: true
              fontFamily: root.fontFamily
              onClicked: {
                root.showLogs = !root.showLogs
                if (root.showLogs) root.fetchLogs()
              }
            }
          }

          // 4. Configured Backup Paths
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: !root.showLogs && root.backupPaths.length > 0

            PanelSectionHeader {
              text: "BACKUP TARGETS (" + root.backupPaths.length + ")"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: root.backupPaths

              CursorSurface {
                width: parent.width
                implicitHeight: Style.space(30)
                foreground: root.foreground
                accent: root.accent
                hasCursor: pathMouse.containsMouse

                MouseArea {
                  id: pathMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (root.bar && modelData.exists) {
                      root.bar.run("xdg-open " + Util.shellQuote(modelData.path))
                    }
                  }
                }

                Item {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)

                  Row {
                    anchors.left: parent.left
                    anchors.right: sizeText.left
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(8)

                    Text {
                      textFormat: Text.PlainText
                      text: modelData.name.startsWith(".") ? "󰈔" : "󰉋"
                      color: modelData.exists ? (Color.accent || root.foreground) : root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: modelData.name
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: modelData.path.replace("/home/lazypad", "~")
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      anchors.verticalCenter: parent.verticalCenter
                    }
                  }

                  Text {
                    id: sizeText
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: modelData.exists ? modelData.size : "Missing"
                    color: modelData.exists ? root.dim : root.urgent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                }
              }
            }
          }

          // 5. Expandable Recent Logs View
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.showLogs

            Row {
              width: parent.width
              spacing: Style.space(8)

              PanelSectionHeader {
                text: "RECENT LOGS"
                foreground: root.foreground
                fontFamily: root.fontFamily
                anchors.verticalCenter: parent.verticalCenter
              }

              Item {
                width: Math.max(0, parent.width - copyLogsBtn.width - parent.spacing)
                height: 1
              }

              PanelActionButton {
                id: copyLogsBtn
                iconText: "󰆏"
                tooltipText: "Copy logs to clipboard"
                size: Style.space(22)
                fontSize: Style.font.caption
                foreground: root.foreground
                onClicked: root.copyToClipboard(root.logLines.join("\n"), "Logs")
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            BorderSurface {
              width: parent.width
              implicitHeight: Style.space(200)
              radius: Style.cornerRadius
              color: Qt.rgba(0, 0, 0, 0.45)
              borderSpec: Border.controlSpec("normal", root.foreground, Color.accent)

              Flickable {
                anchors.fill: parent
                anchors.margins: Style.space(8)
                contentWidth: logTextItem.implicitWidth
                contentHeight: logTextItem.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                Text {
                  id: logTextItem
                  textFormat: Text.PlainText
                  text: root.logLines.length > 0 ? root.logLines.join("\n") : "No logs available."
                  color: root.foreground
                  font.family: "monospace"
                  font.pixelSize: Style.font.caption
                  lineHeight: 1.2
                }
              }
            }
          }

          // 6. Toast / Feedback message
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
        }
      }
    }
  }
}
