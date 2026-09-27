import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "lazypad.webcam"

  property bool activeState: false

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function toggle() {
    if (root.bar) {
      root.bar.run("/home/lazypad/.local/bin/omarchy-webcam-toggle")
    }
    refreshTimer.restart()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Process {
    id: statusProc
    command: ["sh", "-c", "[ -f /tmp/webcam-stream.lock ] && pgrep -f 'gst-launch-1.0.*icamerasrc' >/dev/null"]
    onExited: function(exitCode) {
      root.activeState = (exitCode === 0)
    }
  }

  Timer {
    id: pollTimer
    interval: 2500
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: refreshTimer
    interval: 800
    repeat: false
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    active: root.activeState
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.caption
    tooltipText: root.activeState ? "Webcam: Active (Click to stop)" : "Webcam: Inactive (Click to start)"
    onPressed: root.toggle()
  }
}
