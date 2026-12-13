import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TimerModel.js" as Model

// A stopwatch and countdown timer. The bar shows the time while something is
// counting; idle, the icon hides like Omarchy's inactive indicators until the
// pointer comes near. A left click opens a card to set it up.
//
// Every monitor's bar builds its own copy of this widget. They share one
// state: whichever copy changes it pushes the change to the others and writes
// it to a state file, so a running timer survives a shell reload. All times are
// wall-clock based, so every copy computes the same display.
BarWidget {
  id: root
  moduleName: "orinax.timer"

  // ---- Shared state (kept equal on every copy; see snapshot/apply) ----
  property string mode: "stopwatch"
  property bool running: false
  property real anchorMs: 0
  property real elapsedBeforeMs: 0
  property real durationMs: 5 * 60 * 1000
  property var laps: []
  property bool finished: false
  property bool soundEnabled: true

  // ---- Local state ----
  property real nowMs: Date.now()
  property bool popupOpen: false
  property bool ownHoverHeld: false
  property var hoveredItems: []
  property var indicatorsPeer: null

  readonly property bool isTimer: mode === "timer"
  readonly property real elapsedMs: Model.elapsed(running, anchorMs, elapsedBeforeMs, nowMs)
  readonly property real remainingMs: Model.remaining(durationMs, elapsedMs)
  readonly property bool started: running || elapsedBeforeMs > 0 || finished
  readonly property bool paused: started && !running && !finished
  readonly property real shownMs: isTimer ? remainingMs : elapsedMs
  readonly property string clockText: Model.clock(shownMs, isTimer, root.fmt)

  readonly property bool alwaysShow: setting("alwaysShow", false) === true
  readonly property bool revealed: started || alwaysShow || popupOpen || ownHoverHeld || !indicatorsPeer
    || indicatorsPeer.revealInactiveIndicators === true

  readonly property string statePath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/orinax.timer.json"
  readonly property string alarmSound: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"

  // Nerd Font Material Design glyphs.
  readonly property string glyphIdle: "\u{F051B}"         // md-timer_outline
  readonly property string glyphStopwatch: "\u{F13AB}"    // md-timer
  readonly property string glyphStopwatchPaused: "\u{F1ADE}" // md-timer_pause
  readonly property string glyphCountdown: "\u{F051F}"    // md-timer_sand
  readonly property string glyphCountdownPaused: "\u{F19A0}" // md-timer_sand_paused
  readonly property string glyphFinished: "\u{F1ACC}"     // md-timer_alert
  readonly property string glyphUp: "\u{F0143}"           // md-chevron_up
  readonly property string glyphDown: "\u{F0140}"         // md-chevron_down

  readonly property string barGlyph: finished ? glyphFinished
    : !started ? glyphIdle
    : isTimer ? (running ? glyphCountdown : glyphCountdownPaused)
    : (running ? glyphStopwatch : glyphStopwatchPaused)

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function fmt(n) { return Commons.I18n.formatNumber(n, 0) }
  function close() { popupOpen = false }

  implicitWidth: revealed ? button.implicitWidth : 0
  implicitHeight: button.implicitHeight

  // ---- Sharing state between monitors and across reloads ----

  function snapshot() {
    return {
      mode: mode, running: running, anchorMs: anchorMs, elapsedBeforeMs: elapsedBeforeMs,
      durationMs: durationMs, laps: laps.slice(), finished: finished, soundEnabled: soundEnabled
    }
  }

  function apply(raw) {
    var s = Model.normalize(raw)
    mode = s.mode
    durationMs = s.durationMs
    elapsedBeforeMs = s.elapsedBeforeMs
    anchorMs = s.anchorMs
    laps = s.laps
    finished = s.finished
    soundEnabled = s.soundEnabled
    running = s.running
    nowMs = Date.now()
  }

  function peers() {
    return bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
  }

  function commit() {
    var s = snapshot()
    var items = peers()
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i] !== root && typeof items[i].apply === "function") items[i].apply(s)
    }
    stateFile.setText(JSON.stringify(s) + "\n")
  }

  // ---- Actions ----

  function setMode(newMode) {
    if (started || newMode === mode) return
    mode = newMode === "timer" ? "timer" : "stopwatch"
    commit()
  }

  function start() {
    if (isTimer && durationMs <= 0) return
    if (finished) resetCounting()
    nowMs = Date.now()
    anchorMs = nowMs
    running = true
    commit()
  }

  function pause() {
    if (!running) return
    nowMs = Date.now()
    elapsedBeforeMs = Model.elapsed(true, anchorMs, elapsedBeforeMs, nowMs)
    running = false
    commit()
  }

  function toggleRun() {
    if (finished) { dismiss(); return }
    if (running) pause()
    else start()
  }

  function resetCounting() {
    running = false
    anchorMs = 0
    elapsedBeforeMs = 0
    laps = []
    finished = false
  }

  function reset() {
    resetCounting()
    commit()
  }

  function dismiss() { reset() }

  function restart() {
    resetCounting()
    start()
  }

  function lap() {
    if (!running || isTimer || laps.length >= Model.MAX_LAPS) return
    var next = laps.slice()
    next.push(Model.elapsed(true, anchorMs, elapsedBeforeMs, Date.now()))
    laps = next
    commit()
  }

  function addMinute() {
    if (!isTimer || finished) return
    durationMs = Math.min(Model.MAX_DURATION_MS, durationMs + 60000)
    commit()
  }

  function setDuration(ms) {
    if (started) return
    durationMs = Math.max(0, Math.min(Model.MAX_DURATION_MS, ms))
    commit()
  }

  function stepDuration(part, delta) {
    setDuration(Model.stepPart(durationMs, part, delta))
  }

  function setSound(on) {
    soundEnabled = on
    commit()
  }

  function tick() {
    nowMs = Date.now()
    if (isTimer && running && remainingMs <= 0) finish()
  }

  function finish() {
    running = false
    elapsedBeforeMs = durationMs
    finished = true
    commit()
    if (!Model.claimAlert(anchorMs + ":" + durationMs)) return
    Util.execArgv(["omarchy-notification-send", "-g", glyphFinished, "-u", "normal",
      strings.t("notify.title"), strings.t("notify.body").arg(Model.clock(durationMs, false, root.fmt))])
    if (soundEnabled)
      Util.execArgv(["sh", "-c", "pw-play \"$1\" 2>/dev/null || paplay \"$1\" 2>/dev/null", "sh", alarmSound])
  }

  // ---- Hover reveal, shared with Omarchy's indicators beside it ----

  // Omarchy's indicators widget on this same bar, so hovering either reveals
  // both. Plugins can only look up their own widgets through the bar, so it is
  // found by walking this bar window's item tree. If it can't be found (a
  // future layout change, or no indicators on the bar), the icon stays
  // visible rather than becoming unreachable.
  function topItem(item) {
    var top = item
    while (top && top.parent) top = top.parent
    return top
  }

  function findIn(item, depth) {
    if (!item || depth > 40) return null
    if (item !== root && item.moduleName === "omarchy.indicators" && item.revealInactiveIndicators !== undefined) return item
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) {
      var found = findIn(kids[i], depth + 1)
      if (found) return found
    }
    return null
  }

  function findIndicatorsPeer() {
    var top = topItem(root)
    var found = top && top !== root ? findIn(top, 0) : null
    if (found === indicatorsPeer) return
    if (indicatorsPeer && typeof indicatorsPeer.setIndicatorItemHovered === "function")
      indicatorsPeer.setIndicatorItemHovered(false, root)
    indicatorsPeer = found
  }

  // WidgetButton calls this (it is the button's revealHost) while hovered.
  function setIndicatorItemHovered(hovered, item) {
    var items = hoveredItems.filter(function(other) { return other !== item })
    if (hovered) items.push(item)
    hoveredItems = items
    syncHover()
    if (indicatorsPeer && typeof indicatorsPeer.setIndicatorItemHovered === "function")
      indicatorsPeer.setIndicatorItemHovered(hovered, root)
  }

  function syncHover() {
    if (hoveredItems.length > 0) {
      hideTimer.stop()
      ownHoverHeld = true
    } else {
      hideTimer.restart()
    }
  }

  onBarChanged: findIndicatorsPeer()
  onParentChanged: findIndicatorsPeer()
  Component.onCompleted: findIndicatorsPeer()
  Component.onDestruction: {
    if (indicatorsPeer && typeof indicatorsPeer.setIndicatorItemHovered === "function")
      indicatorsPeer.setIndicatorItemHovered(false, root)
  }

  Connections {
    target: root.bar
    ignoreUnknownSignals: true
    function onWidgetHostsChanged() { root.findIndicatorsPeer() }
    function onModuleSlotsChanged() { root.findIndicatorsPeer() }
  }

  // The bar builds widgets one at a time; look again shortly after start.
  Timer {
    interval: 750
    repeat: true
    running: !root.indicatorsPeer && triggeredCount < 20
    property int triggeredCount: 0
    onTriggered: { triggeredCount++; root.findIndicatorsPeer() }
  }

  Timer {
    id: hideTimer
    interval: 120
    onTriggered: if (root.hoveredItems.length === 0) root.ownHoverHeld = false
  }

  // Runs only while counting: fast while the stopwatch's hundredths are on show.
  Timer {
    interval: root.popupOpen && root.running && !root.isTimer ? 47 : 250
    repeat: true
    running: root.running
    triggeredOnStart: true
    onTriggered: root.tick()
  }

  FileView {
    id: stateFile
    path: root.statePath
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { parsed = null }
      if (parsed) root.apply(parsed)
      root.tick()
    }
  }

  ShellIpc {
    target: "orinax.timer"
    function toggle(): void { root.toggleRun() }
    function reset(): void { root.reset() }
    function lap(): void { root.lap() }
    function stopwatch(): void { root.reset(); root.setMode("stopwatch"); root.start() }
    function timer(minutes: int): void {
      root.reset()
      root.setMode("timer")
      root.setDuration(minutes * 60000)
      root.start()
    }
  }

  // ---- The bar icon ----

  Item {
    anchors.fill: parent
    clip: true

    BarIconButton {
      id: button
      x: root.fixedEdge === "start" ? 0 : parent.width - width
      width: implicitWidth
      height: parent.height
      bar: root.bar
      text: root.barGlyph
      labelText: root.started && !root.vertical ? root.clockText : ""
      active: root.finished
      dimmed: !root.started || root.paused
      concealed: !root.revealed
      interactive: root.revealed
      maintainIndicatorReveal: true
      revealHost: root
      tooltipText: root.finished ? strings.t("tooltip.finished")
        : !root.started ? strings.t("tooltip.idle") + "\n" + strings.t("tooltip.hint")
        : (root.paused ? strings.t("tooltip.paused").arg(root.clockText)
          : (root.isTimer ? strings.t("tooltip.timer").arg(root.clockText) : strings.t("tooltip.stopwatch").arg(root.clockText)))
      onPressed: function(mouseButton) {
        if (mouseButton === Qt.RightButton) root.toggleRun()
        else if (mouseButton === Qt.MiddleButton) root.reset()
        else root.popupOpen = !root.popupOpen
      }
    }
  }

  // ---- The card ----

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  // One part of the countdown (hours, minutes or seconds): arrows and scroll.
  component DurationPart: Column {
    id: part
    property string partKey: "m"
    property int value: 0
    property string unit: ""
    spacing: Style.space(2)

    Button {
      anchors.horizontalCenter: parent.horizontalCenter
      iconText: root.glyphUp
      onClicked: root.stepDuration(part.partKey, 1)
    }

    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Model.pad2(part.value, root.fmt)
      font.pixelSize: Style.font.displayLarge
      font.bold: true

      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(6)
        onWheel: function(wheel) {
          if (wheel.angleDelta.y !== 0) root.stepDuration(part.partKey, wheel.angleDelta.y > 0 ? 1 : -1)
        }
      }
    }

    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: part.unit
      opacity: 0.6
      font.pixelSize: Style.font.caption
    }

    Button {
      anchors.horizontalCenter: parent.horizontalCenter
      iconText: root.glyphDown
      onClicked: root.stepDuration(part.partKey, -1)
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(300))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(10)

      // Header: title and the mode switch. The mode is fixed while counting.
      Item {
        width: parent.width
        height: Math.max(titleLabel.implicitHeight, modeSwitch.implicitHeight)

        Label {
          id: titleLabel
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("title")
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        ButtonGroup {
          id: modeSwitch
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          focusable: false
          opacity: root.started ? 0.5 : 1
          options: [
            { value: "stopwatch", label: strings.t("mode.stopwatch") },
            { value: "timer", label: strings.t("mode.timer") }
          ]
          value: root.mode
          onChanged: function(value) { root.setMode(value) }
        }
      }

      // Countdown setup, before it starts.
      Row {
        visible: root.isTimer && !root.started
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(10)

        DurationPart { partKey: "h"; value: Model.split(root.durationMs).h; unit: strings.t("unit.hours") }
        Label { text: ":"; font.pixelSize: Style.font.displayLarge; anchors.verticalCenter: parent.verticalCenter; opacity: 0.6 }
        DurationPart { partKey: "m"; value: Model.split(root.durationMs).m; unit: strings.t("unit.minutes") }
        Label { text: ":"; font.pixelSize: Style.font.displayLarge; anchors.verticalCenter: parent.verticalCenter; opacity: 0.6 }
        DurationPart { partKey: "s"; value: Model.split(root.durationMs).s; unit: strings.t("unit.seconds") }
      }

      Flow {
        visible: root.isTimer && !root.started
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: [1, 5, 10, 15, 25, 30, 45, 60]

          Button {
            required property int modelData
            text: modelData >= 60 ? strings.t("preset.hours").arg(root.fmt(modelData / 60))
              : strings.t("preset.minutes").arg(root.fmt(modelData))
            bordered: true
            selected: root.durationMs === modelData * 60000
            onClicked: root.setDuration(modelData * 60000)
          }
        }
      }

      // The running (or paused, or finished) time.
      Column {
        visible: root.started || !root.isTimer
        width: parent.width
        spacing: Style.space(4)

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(2)

          Label {
            id: bigClock
            text: root.finished ? strings.t("status.finished") : root.clockText
            color: root.finished ? Commons.Color.urgent : Commons.Color.popups.text
            font.pixelSize: Style.font.displayLarge * 1.4
            font.bold: true
          }
          Label {
            visible: !root.isTimer
            anchors.baseline: bigClock.baseline
            text: "." + Model.centis(root.elapsedMs, root.fmt)
            font.pixelSize: Style.font.display
            opacity: 0.6
          }
        }

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          visible: root.paused || (root.isTimer && root.started && !root.finished)
          text: root.paused && !root.isTimer ? strings.t("status.paused")
            : strings.t("status.of").arg(Model.clock(root.durationMs, false, root.fmt))
              + (root.paused ? " · " + strings.t("status.paused") : "")
          opacity: 0.6
          font.pixelSize: Style.font.bodySmall
        }

        // How much of the countdown is left.
        Rectangle {
          visible: root.isTimer
          width: parent.width
          height: Style.space(4)
          radius: height / 2
          color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.15)

          Rectangle {
            height: parent.height
            radius: parent.radius
            width: root.durationMs > 0 ? parent.width * root.remainingMs / root.durationMs : 0
            color: root.finished ? Commons.Color.urgent : Commons.Color.accent
          }
        }
      }

      // Controls.
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(6)

        Button {
          visible: !root.running && !root.finished
          text: root.paused ? strings.t("action.resume") : strings.t("action.start")
          bordered: true
          selected: true
          opacity: root.isTimer && root.durationMs <= 0 ? 0.4 : 1
          onClicked: root.start()
        }
        Button {
          visible: root.running
          text: strings.t("action.pause")
          bordered: true
          selected: true
          onClicked: root.pause()
        }
        Button {
          visible: root.running && !root.isTimer
          text: strings.t("action.lap")
          bordered: true
          onClicked: root.lap()
        }
        Button {
          visible: root.isTimer && root.started && !root.finished
          text: strings.t("action.addMinute")
          bordered: true
          onClicked: root.addMinute()
        }
        Button {
          visible: root.finished
          text: strings.t("action.restart")
          bordered: true
          selected: true
          onClicked: root.restart()
        }
        Button {
          visible: root.finished
          text: strings.t("action.dismiss")
          bordered: true
          onClicked: root.dismiss()
        }
        Button {
          visible: root.started && !root.finished
          text: strings.t("action.reset")
          bordered: true
          onClicked: root.reset()
        }
      }

      // Laps, newest first.
      Column {
        visible: !root.isTimer && root.laps.length > 0
        width: parent.width
        spacing: Style.space(3)

        Label {
          text: strings.t("laps.title")
          font.bold: true
          font.pixelSize: Style.font.bodySmall
          opacity: 0.8
        }

        Repeater {
          model: Model.lapRows(root.laps, 6)

          Item {
            required property var modelData
            width: parent.width
            height: lapName.implicitHeight

            Label { id: lapName; anchors.left: parent.left; text: strings.t("laps.row").arg(root.fmt(modelData.index)) }
            Label {
              anchors.horizontalCenter: parent.horizontalCenter
              text: Model.clock(modelData.splitMs, false, root.fmt) + "." + Model.centis(modelData.splitMs, root.fmt)
            }
            Label {
              anchors.right: parent.right
              opacity: 0.6
              text: Model.clock(modelData.totalMs, false, root.fmt) + "." + Model.centis(modelData.totalMs, root.fmt)
            }
          }
        }

        Label {
          visible: root.laps.length > 6
          text: strings.tn("laps.more", root.laps.length - 6).arg(root.fmt(root.laps.length - 6))
          opacity: 0.6
          font.pixelSize: Style.font.caption
        }
      }

      // Sound for countdowns.
      Toggle {
        visible: root.isTimer
        width: parent.width
        label: strings.t("sound.label")
        description: strings.t("sound.description")
        checked: root.soundEnabled
        onClicked: root.setSound(!root.soundEnabled)
      }
    }
  }
}
