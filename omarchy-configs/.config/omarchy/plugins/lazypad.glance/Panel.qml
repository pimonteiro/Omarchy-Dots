import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "lazypad.glance"
  ipcTarget: "lazypad.glance"
  manageIpc: false

  property bool refreshing: false
  property int totalOnline: 0
  property int totalEnabled: 0
  property bool allOnline: false
  property var categories: []
  property var flatSites: []
  property string selectedCategory: "All"
  property string searchQuery: ""
  property bool manageMode: false
  property string toastMessage: ""

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color barForeground: bar ? bar.barForeground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property int refreshSec: root.setting("refreshIntervalSec", 60)
  readonly property string helperScript: "/home/lazypad/.config/omarchy/plugins/lazypad.glance/glance-helper.py"

  function refresh() {
    if (!statusProc.running) {
      root.refreshing = true
      statusProc.running = true
    }
  }

  function showToast(msg) {
    root.toastMessage = msg
    toastTimer.restart()
  }

  function openUrl(url) {
    if (!url) return
    if (root.bar) {
      root.bar.run("xdg-open " + Util.shellQuote(url))
    } else {
      Quickshell.execDetached(["xdg-open", url])
    }
    root.close()
  }

  function toggleSite(siteId) {
    toggleProc.command = [root.helperScript, "toggle", siteId]
    toggleProc.running = true
  }

  function updateFlatSites() {
    var list = []
    for (var i = 0; i < root.categories.length; i++) {
      var cat = root.categories[i]
      var catName = cat.category || "General"
      if (root.selectedCategory !== "All" && root.selectedCategory !== catName) {
        continue
      }
      var sites = cat.sites || []
      for (var j = 0; j < sites.length; j++) {
        var s = sites[j]
        if (!root.manageMode && !s.enabled) {
          continue
        }
        var q = root.searchQuery.trim().toLowerCase()
        if (q !== "") {
          var matchTitle = (s.title || "").toLowerCase().indexOf(q) !== -1
          var matchUrl = (s.url || "").toLowerCase().indexOf(q) !== -1
          var matchCat = catName.toLowerCase().indexOf(q) !== -1
          if (!matchTitle && !matchUrl && !matchCat) {
            continue
          }
        }
        var item = {
          id: s.id,
          title: s.title,
          url: s.url,
          icon: s.icon || "󰖟",
          enabled: s.enabled === true,
          online: s.online === true,
          code: s.code || 0,
          latency: s.latency || 0,
          category: catName
        }
        list.push(item)
      }
    }
    root.flatSites = list
  }

  onCategoriesChanged: updateFlatSites()
  onSelectedCategoryChanged: updateFlatSites()
  onSearchQueryChanged: updateFlatSites()
  onManageModeChanged: updateFlatSites()

  Process {
    id: statusProc
    command: [root.helperScript, "status"]
    stdout: StdioCollector {
      id: statusStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.refreshing = false
      if (exitCode === 0) {
        try {
          var data = JSON.parse(statusStdout.text)
          root.totalOnline = data.total_online || 0
          root.totalEnabled = data.total_enabled || 0
          root.allOnline = data.all_online === true
          root.categories = data.categories || []
        } catch (e) {
          console.warn("Glance JSON parse error:", e)
        }
      }
    }
  }

  Process {
    id: toggleProc
    command: []
    stdout: StdioCollector {
      id: toggleStdout
      waitForEnd: true
    }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        try {
          var res = JSON.parse(toggleStdout.text)
          // Update local state
          var updatedCats = JSON.parse(JSON.stringify(root.categories))
          for (var i = 0; i < updatedCats.length; i++) {
            for (var j = 0; j < updatedCats[i].sites.length; j++) {
              if (updatedCats[i].sites[j].id === res.id) {
                updatedCats[i].sites[j].enabled = res.enabled
                break
              }
            }
          }
          root.categories = updatedCats
          showToast((res.enabled ? "Enabled " : "Disabled ") + res.id)
        } catch (e) {}
      }
    }
  }

  Timer {
    id: pollTimer
    interval: Math.max(15000, root.refreshSec * 1000)
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: toastTimer
    interval: 2500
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
    function status(): string { return root.totalOnline + "/" + root.totalEnabled + " online" }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰖟"
    active: root.totalOnline > 0
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.caption
    tooltipText: "Glance: " + root.totalOnline + "/" + root.totalEnabled + " Services Online (Click to open, Right-click to refresh)"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        root.refresh()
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
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight, Style.space(560))

    onOpenChanged: if (open) {
      root.refresh()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh()
        else if (t === "m" || t === "M") root.manageMode = !root.manageMode
        else if (t === "g" || t === "G") root.openUrl("https://glance.pimonlab.xyz")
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
          spacing: Style.space(10)

          // 1. Hero Header
          Item {
            width: parent.width
            implicitHeight: hero.implicitHeight

            PanelHero {
              id: hero
              width: parent.width
              title: "Homelab Glance"
              meta: root.refreshing ? "CHECKING STATUS..." : (root.totalOnline + "/" + root.totalEnabled + " SERVICES ONLINE")
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: 1.0

              iconComponent: Component {
                Text {
                  text: "󰖟"
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  color: root.allOnline ? (Color.accent || root.foreground) : "#10b981"
                  anchors.centerIn: parent
                }
              }

              trailingControl: Component {
                Row {
                  spacing: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter

                  PanelActionButton {
                    id: modeBtn
                    iconText: root.manageMode ? "󰄴" : "󰈈"
                    tooltipText: root.manageMode ? "Finish customizing (m)" : "Customize shown services (m)"
                    size: Style.space(26)
                    fontSize: Style.font.body
                    foreground: root.manageMode ? (Color.accent || root.foreground) : root.foreground
                    bordered: true
                    onClicked: root.manageMode = !root.manageMode
                  }

                  PanelActionButton {
                    id: webBtn
                    iconText: "󰌹"
                    tooltipText: "Open Glance Web Dashboard (g)"
                    size: Style.space(26)
                    fontSize: Style.font.body
                    foreground: root.foreground
                    bordered: true
                    onClicked: root.openUrl("https://glance.pimonlab.xyz")
                  }
                }
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          // 2. Search & Filter Bar
          Row {
            width: parent.width
            spacing: Style.space(8)

            BorderSurface {
              width: parent.width
              implicitHeight: Style.space(32)
              radius: Style.cornerRadius
              color: Style.hoverFillFor(root.foreground, Color.accent)
              borderSpec: searchInput.activeFocus 
                ? Border.controlSpec("focus", root.foreground, Color.accent) 
                : Border.controlSpec("normal", root.foreground, Color.accent)

              Row {
                anchors.fill: parent
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(6)

                Text {
                  text: "󰍉"
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  color: root.dim
                  anchors.verticalCenter: parent.verticalCenter
                }

                TextInput {
                  id: searchInput
                  width: parent.width - Style.space(30)
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  clip: true
                  text: root.searchQuery
                  onTextChanged: root.searchQuery = text

                  Text {
                    text: root.manageMode ? "Search all services to toggle..." : "Filter websites..."
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    visible: !searchInput.text && !searchInput.activeFocus
                    anchors.verticalCenter: parent.verticalCenter
                  }
                }
              }
            }
          }

          // 3. Category Filter Tabs
          Flickable {
            width: parent.width
            implicitHeight: Style.space(26)
            contentWidth: catRow.implicitWidth
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Row {
              id: catRow
              spacing: Style.space(6)

              Repeater {
                model: ["All", "Personal Services", "Starr", "Infrastructure", "Monitoring", "Kubernetes", "Other Services"]

                BorderSurface {
                  implicitWidth: tabLabel.implicitWidth + Style.space(12)
                  implicitHeight: Style.space(24)
                  radius: Style.cornerRadius
                  color: root.selectedCategory === modelData
                    ? Style.selectedFillFor(root.foreground, Color.accent)
                    : (tabMouse.containsMouse ? Style.hoverFillFor(root.foreground, Color.accent) : "transparent")
                  borderSpec: root.selectedCategory === modelData
                    ? Border.controlSpec("selected", root.foreground, Color.accent)
                    : Border.controlSpec("normal", root.foreground, Color.accent)

                  Text {
                    id: tabLabel
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: modelData === "Personal Services" ? "Personal" : (modelData === "Other Services" ? "Other" : modelData)
                    color: root.selectedCategory === modelData ? (Color.accent || root.foreground) : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: root.selectedCategory === modelData
                  }

                  MouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectedCategory = modelData
                  }
                }
              }
            }
          }

          // Manage mode banner
          BorderSurface {
            visible: root.manageMode
            width: parent.width
            implicitHeight: bannerCol.implicitHeight + Style.space(12)
            radius: Style.cornerRadius
            color: Style.selectedFillFor(root.foreground, Color.accent)
            borderSpec: Border.controlSpec("hover-cursor", root.foreground, Color.accent)

            Column {
              id: bannerCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(8)
              spacing: Style.space(2)

              Text {
                text: "Manage Shown Services Mode"
                color: Color.accent || root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }

              Text {
                text: "Click any item below to check/uncheck its visibility on your Glance panel."
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
                width: parent.width
              }
            }
          }

          // 4. Services List
          Column {
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.flatSites

              CursorSurface {
                id: siteRow
                width: parent.width
                implicitHeight: Style.space(38)
                foreground: root.foreground
                accent: root.accent
                hasCursor: siteMouse.containsMouse
                bordered: true

                MouseArea {
                  id: siteMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (root.manageMode) {
                      root.toggleSite(modelData.id)
                    } else {
                      root.openUrl(modelData.url)
                    }
                  }
                }

                Item {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)

                  // Left part: Status dot, Icon, Title, Category
                  Row {
                    anchors.left: parent.left
                    anchors.right: rightItems.left
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(8)

                    // Online/Offline Status Dot
                    Rectangle {
                      width: Style.space(8)
                      height: Style.space(8)
                      radius: Style.space(4)
                      anchors.verticalCenter: parent.verticalCenter
                      color: modelData.online ? "#10b981" : "#ef4444"
                    }

                    // Service Icon
                    Text {
                      text: modelData.icon || "󰖟"
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      color: modelData.online ? (Color.accent || root.foreground) : root.dim
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    // Title + Domain
                    Column {
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: 0

                      Text {
                        textFormat: Text.PlainText
                        text: modelData.title
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.bold: true
                        elide: Text.ElideRight
                      }

                      Text {
                        textFormat: Text.PlainText
                        text: modelData.url ? modelData.url.replace("https://", "").replace("http://", "").replace(/\/$/, "") : ""
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.letterSpacing: 0.2
                        elide: Text.ElideRight
                      }
                    }
                  }

                  // Right part: Manage checkbox OR Latency badge
                  Row {
                    id: rightItems
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(6)

                    // Manage Mode Checkbox
                    Text {
                      visible: root.manageMode
                      text: modelData.enabled ? "󰄴" : "󰄱"
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      color: modelData.enabled ? (Color.accent || root.foreground) : root.dim
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    // Normal Mode Latency / Code badge
                    BorderSurface {
                      visible: !root.manageMode && modelData.online && modelData.latency > 0
                      implicitWidth: latText.implicitWidth + Style.space(8)
                      implicitHeight: latText.implicitHeight + Style.space(4)
                      anchors.verticalCenter: parent.verticalCenter
                      color: Style.hoverFillFor(root.foreground, Color.accent)
                      radius: Style.cornerRadius
                      borderSpec: Border.none()

                      Text {
                        id: latText
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: modelData.latency + "ms"
                        color: modelData.latency < 100 ? "#10b981" : (modelData.latency < 300 ? "#f59e0b" : root.dim)
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }
                    }

                    // Launch arrow icon
                    Text {
                      visible: !root.manageMode
                      text: "󰌹"
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      color: siteMouse.containsMouse ? (Color.accent || root.foreground) : root.dim
                      anchors.verticalCenter: parent.verticalCenter
                    }
                  }
                }
              }
            }

            // Empty state
            Item {
              visible: root.flatSites.length === 0
              width: parent.width
              height: Style.space(80)

              Column {
                anchors.centerIn: parent
                spacing: Style.space(4)

                Text {
                  text: "No services found"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  anchors.horizontalCenter: parent.horizontalCenter
                }

                Text {
                  text: root.searchQuery ? "Try a different search keyword." : "Enable services in Manage Mode (m)."
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  anchors.horizontalCenter: parent.horizontalCenter
                }
              }
            }
          }

          // Toast notification
          Text {
            textFormat: Text.PlainText
            visible: root.toastMessage !== ""
            width: parent.width
            text: root.toastMessage
            color: Color.accent || root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
          }

          PanelSeparator { foreground: root.foreground }

          // 5. Footer Buttons
          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: glanceWebBtn
              width: parent.width - refreshBtn.width - manageToggleBtn.width - Style.space(16)
              text: "Open Glance Web"
              iconText: "󰖟"
              accent: Color.accent
              bordered: true
              fontFamily: root.fontFamily
              onClicked: root.openUrl("https://glance.pimonlab.xyz")
            }

            PanelActionButton {
              id: manageToggleBtn
              iconText: root.manageMode ? "󰄴" : "󰈈"
              tooltipText: root.manageMode ? "Finish customizing" : "Manage shown services"
              foreground: root.manageMode ? (Color.accent || root.foreground) : root.foreground
              bordered: true
              onClicked: root.manageMode = !root.manageMode
            }

            PanelActionButton {
              id: refreshBtn
              iconText: "󰑐"
              tooltipText: "Refresh all health checks (r)"
              foreground: root.foreground
              bordered: true
              onClicked: root.refresh()
            }
          }
        }
      }
    }
  }
}
