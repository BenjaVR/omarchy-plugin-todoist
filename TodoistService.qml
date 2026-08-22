import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  property var settings: ({})
  property var days: []
  property int taskCount: 0
  property bool loading: false
  property string error: ""
  property string fetchOutput: ""
  property bool savingToken: false
  property string tokenStatus: ""
  property bool tokenStatusIsError: false
  property string pendingToken: ""
  property string tokenSaveOutput: ""
  property bool authenticated: false
  property string userName: ""
  property string userEmail: ""

  signal tokenSaved()

  readonly property string helperPath: String(Qt.resolvedUrl("todoist.py")).replace(/^file:\/\//, "")
  readonly property int refreshIntervalMinutes: {
    var value = parseInt(String(settings.refreshIntervalMinutes || 5), 10)
    return Math.max(1, Math.min(60, isFinite(value) ? value : 5))
  }

  function refresh() {
    if (fetchProcess.running) return
    loading = true
    fetchOutput = ""
    fetchProcess.command = ["python3", helperPath, "tasks"]
    fetchProcess.running = true
  }

  function applyPayload(raw) {
    var payload = Model.parsePayload(raw)
    if (!payload.ok) {
      days = []
      taskCount = 0
      error = payload.error
      if (payload.error === "Enter your Todoist API token below" || payload.error === "Todoist rejected the API token") {
        authenticated = false
        userName = ""
        userEmail = ""
      }
      return
    }
    days = payload.days
    taskCount = payload.taskCount
    userName = payload.user.name
    userEmail = payload.user.email
    authenticated = true
    error = ""
  }

  function openTask(task) {
    if (!task || !task.id) return
    Quickshell.execDetached(["python3", helperPath, "open-task", String(task.id)])
  }

  function openTodoist() {
    Quickshell.execDetached(["python3", helperPath, "open"])
  }

  function saveToken(value) {
    var token = String(value || "").trim()
    if (token === "" || tokenSaveProcess.running) return
    pendingToken = token
    tokenSaveOutput = ""
    tokenStatus = ""
    tokenStatusIsError = false
    savingToken = true
    tokenSaveProcess.command = ["python3", helperPath, "set-token"]
    tokenSaveProcess.running = true
  }

  Timer {
    interval: root.refreshIntervalMinutes * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: fetchProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.fetchOutput = String(text || "")
        root.applyPayload(root.fetchOutput)
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.loading = false
      if (root.fetchOutput.trim() === "") {
        root.days = []
        root.taskCount = 0
        root.error = "Could not run the Todoist helper"
      }
    }
  }

  Process {
    id: tokenSaveProcess
    stdinEnabled: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.tokenSaveOutput = String(text || "")
    }
    stderr: StdioCollector {
      waitForEnd: true
    }
    onStarted: {
      tokenSaveProcess.write(root.pendingToken + "\n")
      root.pendingToken = ""
    }
    onExited: function(exitCode) {
      root.savingToken = false
      var saved = false
      try {
        saved = JSON.parse(root.tokenSaveOutput).ok === true
      } catch (error) {}
      if (exitCode === 0 && saved) {
        root.tokenStatus = "API token saved"
        root.tokenStatusIsError = false
        root.tokenSaved()
        root.refresh()
      } else {
        root.tokenStatus = "Could not save the API token"
        root.tokenStatusIsError = true
      }
    }
  }
}
