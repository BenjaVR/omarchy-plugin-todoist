import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "bvr.todoist"
  ipcTarget: "bvr.todoist"
  manageIpc: false

  property bool cursorActive: false
  property int cursorIndex: 0
  property var rowItems: ({})
  property bool accountView: false
  property bool accountViewManual: false

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property int targetCount: accountView ? 0 : todoist.taskCount + 1
  readonly property string developerSettingsUrl: "https://app.todoist.com/app/settings/integrations/developer"
  readonly property bool tokenErrorActionable: todoist.error === "Enter your Todoist API token below"
    || todoist.error === "Todoist rejected the API token"

  function moveCursor(delta) {
    if (targetCount === 0) return
    cursorActive = true
    cursorIndex = Math.max(0, Math.min(targetCount - 1, cursorIndex + delta))
  }

  function activateCursor() {
    if (accountView) return
    if (cursorIndex === todoist.taskCount) {
      openTodoist()
      return
    }
    for (var dayIndex = 0; dayIndex < todoist.days.length; dayIndex++) {
      var tasks = todoist.days[dayIndex].tasks || []
      for (var taskIndex = 0; taskIndex < tasks.length; taskIndex++) {
        if (tasks[taskIndex].index === cursorIndex) {
          openTask(tasks[taskIndex])
          return
        }
      }
    }
  }

  function openTask(task) {
    close()
    Qt.callLater(function() { todoist.openTask(task) })
  }

  function openTodoist() {
    close()
    Qt.callLater(function() { todoist.openTodoist() })
  }

  function openDeveloperSettings() {
    close()
    Qt.callLater(function() { Qt.openUrlExternally(developerSettingsUrl) })
  }

  function showAccount() {
    accountViewManual = true
    accountView = true
    cursorActive = false
    if (panelFlick) panelFlick.contentY = 0
  }

  function showTasks() {
    if (!todoist.authenticated) return
    accountViewManual = false
    accountView = false
    cursorActive = false
    cursorIndex = 0
    if (panelFlick) panelFlick.contentY = 0
  }

  function setCursor(index) {
    cursorActive = true
    cursorIndex = index
  }

  function registerRow(index, item) {
    rowItems[String(index)] = item
  }

  function unregisterRow(index, item) {
    if (rowItems[String(index)] === item) delete rowItems[String(index)]
  }

  function scrollCursorIntoView() {
    var item = rowItems[String(cursorIndex)]
    if (!item || !panelFlick) return
    Qt.callLater(function() {
      var point = item.mapToItem(panelFlick.contentItem, 0, 0)
      var margin = Style.space(6)
      var top = point.y
      var bottom = top + item.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < panelFlick.contentY + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > panelFlick.contentY + panelFlick.height - margin)
        panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onCursorIndexChanged: scrollCursorIntoView()
  onTargetCountChanged: if (targetCount > 0) cursorIndex = Math.max(0, Math.min(targetCount - 1, cursorIndex))
  onOpenedChanged: if (opened) {
    accountViewManual = false
    accountView = !todoist.authenticated
    cursorActive = false
    cursorIndex = 0
    if (panelFlick) panelFlick.contentY = 0
    todoist.refresh()
  }

  TodoistService {
    id: todoist
    settings: root.settings
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { todoist.refresh(); return "ok" }
    function launch(): void { root.openTodoist() }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: todoist.error !== "" ? todoist.error : "Todoist"
    iconComponent: Component {
      TodoistIcon {
        anchors.centerIn: parent
        width: Style.space(10)
        height: Style.space(10)
        color: button.foreground
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton || buttonCode === Qt.MiddleButton) root.openTodoist()
      else root.toggle()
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
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: tokenField.activeFocus
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) {
          root.cursorActive = true
          return
        }
        if (dy !== 0) root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: {
        if (root.accountView && todoist.authenticated) root.showTasks()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(value) {
        if (value === "r" || value === "R") todoist.refresh()
        else if (value === "o" || value === "O") root.openTodoist()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          Item {
            id: header
            width: parent.width
            implicitHeight: hero.implicitHeight
            readonly property bool keyButtonVisible: todoist.authenticated && !root.accountView

            function showAccount() { root.showAccount() }

            PanelHero {
              id: hero
              width: parent.width
              title: "Todoist"
              meta: root.accountView
                ? "API key settings"
                : (todoist.loading && todoist.days.length === 0
                  ? "Loading tasks"
                  : (todoist.taskCount === 1 ? "1 task in the next 7 days" : todoist.taskCount + " tasks in the next 7 days"))
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: todoist.error === "" ? 1.0 : 0.5
              iconComponent: Component {
                TodoistIcon {
                  width: Style.font.display
                  height: Style.font.display
                  color: root.foreground
                }
              }
              trailingControl: Component {
                PanelActionButton {
                  visible: header.keyButtonVisible
                  iconText: ""
                  tooltipText: "Change API key"
                  foreground: hero.foreground
                  fontFamily: hero.fontFamily
                  onClicked: header.showAccount()
                }
              }
            }
          }

          Column {
            visible: todoist.error !== ""
            width: parent.width
            spacing: Style.space(2)

            Text {
              width: parent.width
              text: todoist.error
              color: root.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }

            Text {
              visible: root.tokenErrorActionable
              width: parent.width
              text: "Open developer settings"
              color: root.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.underline: errorLink.containsMouse
              horizontalAlignment: Text.AlignHCenter

              MouseArea {
                id: errorLink
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openDeveloperSettings()
              }
            }
          }

          Column {
            visible: root.accountView
            width: parent.width
            spacing: Style.space(12)

            Column {
              visible: todoist.authenticated
              width: parent.width
              spacing: Style.space(3)

              PanelSectionHeader {
                text: "ACCOUNT"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Text {
                width: parent.width
                leftPadding: Style.space(10)
                text: todoist.userName || todoist.userEmail
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }

              Text {
                visible: todoist.userName !== "" && todoist.userEmail !== ""
                width: parent.width
                leftPadding: Style.space(10)
                text: todoist.userEmail
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            Column {
              width: parent.width
              spacing: Style.space(6)

              PanelSectionHeader {
                text: "API TOKEN"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                TextField {
                  id: tokenField
                  Layout.fillWidth: true
                  password: true
                  placeholderText: "Paste API token"
                  foreground: root.foreground
                  font.family: root.fontFamily
                  enabled: !todoist.savingToken
                  onAccepted: root.saveToken()
                  Keys.onEscapePressed: {
                    tokenField.focus = false
                    keyCatcher.forceActiveFocus()
                  }
                }

                Button {
                  id: saveTokenButton
                  text: todoist.savingToken ? "Saving" : "Save"
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  enabled: tokenField.text.trim() !== "" && !todoist.savingToken
                  onClicked: root.saveToken()
                }
              }

              Text {
                visible: todoist.tokenStatus !== ""
                width: parent.width
                text: todoist.tokenStatus
                color: todoist.tokenStatusIsError ? root.urgent : root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                horizontalAlignment: Text.AlignRight
              }
            }

            Button {
              visible: todoist.authenticated
              width: parent.width
              text: "Back to tasks"
              iconText: ""
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.showTasks()
            }
          }

          Column {
            visible: !root.accountView
            width: parent.width
            spacing: Style.space(12)

            Column {
              visible: todoist.days.length > 0
              width: parent.width
              spacing: Style.space(12)

              Repeater {
                model: todoist.days

                Column {
                  required property var modelData
                  width: parent.width
                  spacing: Style.space(5)

                  PanelSectionHeader {
                    text: modelData.label.toUpperCase()
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                  }

                  Text {
                    visible: modelData.tasks.length === 0
                    width: parent.width
                    leftPadding: Style.space(10)
                    text: "No tasks"
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }

                  Repeater {
                    model: modelData.tasks

                    TaskRow {
                      required property var modelData
                      width: parent.width
                      task: modelData
                    }
                  }
                }
              }
            }

            PanelSeparator {
              foreground: root.foreground
            }

            OpenTodoistRow {
              width: parent.width
              rowIndex: todoist.taskCount
            }
          }
        }
      }
    }
  }

  function saveToken() {
    var value = tokenField.text.trim()
    if (value === "" || todoist.savingToken) return
    todoist.saveToken(value)
  }

  Connections {
    target: todoist
    function onTokenSaved() {
      root.accountViewManual = true
      tokenField.text = ""
      tokenField.focus = false
      keyCatcher.forceActiveFocus()
    }
    function onAuthenticatedChanged() {
      if (!todoist.authenticated && root.tokenErrorActionable) {
        root.accountViewManual = false
        root.accountView = true
      } else if (todoist.authenticated && !root.accountViewManual) {
        root.accountView = false
      }
    }
  }

  component TaskRow: CursorSurface {
    id: taskRow
    property var task: null
    readonly property int rowIndex: task ? Number(task.index) : -1

    hasCursor: root.cursorActive && root.cursorIndex === rowIndex
    foreground: root.foreground
    implicitHeight: taskContent.implicitHeight + Style.spacing.rowPaddingX

    Component.onCompleted: root.registerRow(rowIndex, taskRow)
    Component.onDestruction: root.unregisterRow(rowIndex, taskRow)

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.setCursor(taskRow.rowIndex)
      onClicked: root.openTask(taskRow.task)
    }

    RowLayout {
      id: taskContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(9)

      Rectangle {
        Layout.alignment: Qt.AlignTop
        Layout.topMargin: Style.space(3)
        width: Style.space(10)
        height: width
        radius: width / 2
        color: "transparent"
        border.width: Math.max(1, Style.space(1))
        border.color: Model.priorityColor(taskRow.task.priority, root.foreground, root.dim, root.urgent)
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          Layout.fillWidth: true
          text: taskRow.task.content
          textFormat: Text.PlainText
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          visible: text !== ""
          Layout.fillWidth: true
          text: taskRow.task.description || ""
          textFormat: Text.PlainText
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      Text {
        visible: text !== ""
        text: taskRow.task.time || ""
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignTop
      }
    }
  }

  component OpenTodoistRow: CursorSurface {
    id: openRow
    property int rowIndex: 0
    property int registeredIndex: -1

    hasCursor: root.cursorActive && root.cursorIndex === rowIndex
    foreground: root.foreground
    implicitHeight: openContent.implicitHeight + Style.spacing.rowPaddingX

    function updateRegistration() {
      if (registeredIndex >= 0) root.unregisterRow(registeredIndex, openRow)
      root.registerRow(rowIndex, openRow)
      registeredIndex = rowIndex
    }

    Component.onCompleted: updateRegistration()
    Component.onDestruction: root.unregisterRow(registeredIndex, openRow)
    onRowIndexChanged: updateRegistration()

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.setCursor(openRow.rowIndex)
      onClicked: root.openTodoist()
    }

    RowLayout {
      id: openContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      Text {
        text: "Open Todoist"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.fillWidth: true
      }

      Text {
        text: "󰁔"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
      }
    }
  }
}
