import QtQuick
import Quickshell.Io

Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string sourceDir: manifest && manifest.__sourceDir
    ? String(manifest.__sourceDir) : ""
  readonly property string helperPath: sourceDir ? sourceDir + "/bin/ajazz-keyboard" : ""

  property bool loaded: false
  property bool connected: false
  property bool controllable: false
  property bool busy: false
  property string transport: "none"
  property string statusCode: "starting"
  property string statusMessage: "Looking for keyboard"
  property string deviceName: "AJAZZ AK820"
  property string lastError: ""

  property string effect: "static"
  property string color: "#7c3aed"
  property int brightness: 5
  property int speed: 3
  property string direction: "left"
  property bool rainbow: false
  property bool powerOn: true

  property bool applyQueued: false
  property bool statusPending: false
  property string applyOutput: ""
  property string applyError: ""

  readonly property var effectOptions: [
    { value: "static", label: "Static" },
    { value: "breathing", label: "Breathing" },
    { value: "spectrum", label: "Spectrum" },
    { value: "ripples", label: "Ripples" },
    { value: "flowing", label: "Flowing" },
    { value: "pulsating", label: "Pulsating" },
    { value: "outward", label: "Outward" },
    { value: "scrolling", label: "Scrolling" },
    { value: "rolling", label: "Rolling" },
    { value: "rotating", label: "Rotating" },
    { value: "glittering", label: "Glittering" },
    { value: "falling", label: "Falling" },
    { value: "colourful", label: "Colourful" },
    { value: "explode", label: "Explode" },
    { value: "launch", label: "Launch" },
    { value: "tilt", label: "Tilt" },
    { value: "shuttle", label: "Shuttle" },
    { value: "single-on", label: "Single key on" },
    { value: "single-off", label: "Single key off" }
  ]

  function parseResult(raw) {
    try {
      return JSON.parse(String(raw || ""))
    } catch (error) {
      return null
    }
  }

  function updateFromResult(result, fromStatus) {
    if (!result) return
    var data = result.status && result.devices ? result.status : result
    root.connected = data.connected === true
    root.controllable = data.controllable === true
    root.transport = String(data.transport || "none")
    root.statusCode = String(data.status || "unknown")
    root.statusMessage = String(data.message || "Unknown keyboard status")
    if (data.device && data.device.name) root.deviceName = String(data.device.name)
    // Status and apply replies describe a snapshot from before any queued edit.
    var state = root.applyQueued || (fromStatus && root.busy) ? {} : (data.state || {})
    if (state.effect !== undefined) root.effect = String(state.effect)
    if (state.color !== undefined) root.color = String(state.color)
    if (state.brightness !== undefined) root.brightness = Number(state.brightness)
    if (state.speed !== undefined) root.speed = Number(state.speed)
    if (state.direction !== undefined) root.direction = String(state.direction)
    if (state.rainbow !== undefined) root.rainbow = state.rainbow === true
    if (state.power !== undefined) root.powerOn = state.power === true
    root.loaded = true
  }

  function refresh() {
    if (!root.helperPath || statusProcess.running || applyProcess.running || root.applyQueued) return
    root.statusPending = true
    watchdog.restart()
    statusProcess.command = [root.helperPath, "status"]
    statusProcess.running = true
  }

  function scheduleApply() {
    if (!root.controllable) return
    if (applyProcess.running || statusProcess.running) {
      root.applyQueued = true
      return
    }
    root.runApply()
  }

  function runApply() {
    root.applyQueued = false
    root.applyOutput = ""
    root.applyError = ""
    root.busy = true
    watchdog.restart()
    applyProcess.command = [
      root.helperPath, "apply",
      "--effect", root.effect,
      "--color", root.color,
      "--brightness", String(root.brightness),
      "--speed", String(root.speed),
      "--direction", root.direction,
      "--rainbow", root.rainbow ? "on" : "off",
      "--power", root.powerOn ? "on" : "off"
    ]
    applyProcess.running = true
  }

  function finishStatus(exitCode) {
    root.statusPending = false
    watchdog.stop()
    if (exitCode !== 0) {
      root.loaded = true
      root.controllable = false
      root.statusCode = "backend-error"
      root.statusMessage = "Could not inspect the keyboard"
    }
    if (root.applyQueued) {
      if (root.controllable) root.runApply()
      else root.applyQueued = false
    }
  }

  function finishApply(exitCode) {
    root.busy = false
    watchdog.stop()
    if (exitCode === 0) {
      root.lastError = ""
      root.updateFromResult(root.parseResult(root.applyOutput), false)
    } else {
      var failure = root.parseResult(root.applyError)
      root.lastError = failure && failure.error
        ? String(failure.error) : "Lighting command failed"
    }
    if (root.applyQueued) root.runApply()
    else root.refresh()
  }

  function setEffect(value) {
    root.effect = String(value)
    root.powerOn = root.effect !== "off"
    root.scheduleApply()
  }

  function setColor(value) {
    root.color = String(value).toLowerCase()
    root.scheduleApply()
  }

  function setBrightness(value) {
    root.brightness = Math.max(0, Math.min(5, Math.round(Number(value))))
    root.scheduleApply()
  }

  function setSpeed(value) {
    root.speed = Math.max(0, Math.min(5, Math.round(Number(value))))
    root.scheduleApply()
  }

  function setDirection(value) {
    root.direction = String(value)
    root.scheduleApply()
  }

  function setRainbow(value) {
    root.rainbow = value === true
    root.scheduleApply()
  }

  function setPower(value) {
    root.powerOn = value === true
    if (!root.powerOn) root.effect = "off"
    else if (root.effect === "off") root.effect = "static"
    root.scheduleApply()
  }

  Process {
    id: statusProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateFromResult(root.parseResult(text), true)
    }
    onExited: function(exitCode) { root.finishStatus(exitCode) }
    // A helper that cannot be started stops without ever emitting exited.
    onRunningChanged: if (!running && root.statusPending) root.finishStatus(-1)
  }

  Process {
    id: applyProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyOutput = text
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyError = text
    }
    onExited: function(exitCode) { root.finishApply(exitCode) }
    onRunningChanged: if (!running && root.busy) root.finishApply(-1)
  }

  // Normal calls take well under a second; a hung one must not block later edits.
  Timer {
    id: watchdog
    interval: 15000
    onTriggered: {
      if (applyProcess.running) applyProcess.signal(9)
      if (statusProcess.running) statusProcess.signal(9)
    }
  }

  Timer {
    interval: root.controllable ? 10000 : 3000
    repeat: true
    running: true
    onTriggered: root.refresh()
  }

  Component.onCompleted: root.refresh()

  IpcHandler {
    target: "esh.ajazz-keyboard.service"
    function status(): string {
      return JSON.stringify({
        connected: root.connected,
        controllable: root.controllable,
        transport: root.transport,
        message: root.statusMessage,
        effect: root.effect,
        color: root.color,
        brightness: root.brightness,
        speed: root.speed,
        direction: root.direction,
        rainbow: root.rainbow,
        power: root.powerOn
      })
    }
    function refresh(): void { root.refresh() }
    function effect(value: string): void { root.setEffect(value) }
    function color(value: string): void { root.setColor(value) }
    function brightness(value: int): void { root.setBrightness(value) }
    function power(value: bool): void { root.setPower(value) }
  }
}
