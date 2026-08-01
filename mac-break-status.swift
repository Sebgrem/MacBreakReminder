import AppKit

final class StatusController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let statePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/timing-state"
  private let resetAllPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/reset-all"
  private let restartBreakTimerPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/restart-break-timer"
  private let breakTimerStatePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/break-timer-enabled"
  private let configPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/timing.conf"
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let activityMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let globalDurationMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let sessionStatusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let editTimingsMenuItem = NSMenuItem(title: "", action: #selector(editTimings), keyEquivalent: "")
  private let restartMenuItem = NSMenuItem(title: "", action: #selector(restartBreakTimer), keyEquivalent: "")
  private let suspendResumeMenuItem = NSMenuItem(title: "", action: #selector(toggleSuspendResume), keyEquivalent: "")
  private let resetAllMenuItem = NSMenuItem(title: "", action: #selector(resetAll), keyEquivalent: "")
  private let contextMenu = NSMenu()
  private var displayMode = 0
  private var configuration: MacBreakConfig { MacBreakConfig(path: configPath) }

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    activityMenuItem.isEnabled = true
    globalDurationMenuItem.isEnabled = true
    sessionStatusMenuItem.isEnabled = true
    refreshConfiguredTexts()
    contextMenu.addItem(activityMenuItem)
    contextMenu.addItem(globalDurationMenuItem)
    contextMenu.addItem(sessionStatusMenuItem)
    contextMenu.addItem(.separator())
    contextMenu.addItem(editTimingsMenuItem)
    contextMenu.addItem(restartMenuItem)
    contextMenu.addItem(suspendResumeMenuItem)
    contextMenu.addItem(.separator())
    contextMenu.addItem(resetAllMenuItem)
    contextMenu.autoenablesItems = false
    contextMenu.items.forEach { $0.target = self }
    contextMenu.delegate = self
    statusItem.button?.target = self
    statusItem.button?.action = #selector(handleStatusClick)
    statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    updateLabel()
    let labelTimer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.updateLabel() }
    RunLoop.main.add(labelTimer, forMode: .common)
  }

  @objc private func showContextMenu() {
    updateBreakTimerMenuState()
    guard let button = statusItem.button else { return }
    contextMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height), in: button)
  }

  func menuWillOpen(_ menu: NSMenu) {
    guard menu == contextMenu else { return }
    updateBreakTimerMenuState()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu == contextMenu else { return }
    updateBreakTimerMenuState()
  }

  private func updateBreakTimerMenuState() {
    refreshConfiguredTexts()
    restartMenuItem.isEnabled = true
    suspendResumeMenuItem.isEnabled = true
  }

  private func refreshConfiguredTexts() {
    let configuration = configuration
    editTimingsMenuItem.title = configuration.text("MENU_EDIT_TIMINGS_TEXT")
    restartMenuItem.title = configuration.text("MENU_RESTART_TEXT")
    suspendResumeMenuItem.title = configuration.text(breakTimerIsRunning() ? "MENU_SUSPEND_TEXT" : "MENU_RESUME_TEXT")
    resetAllMenuItem.title = configuration.text("MENU_RESET_ALL_TEXT")
    applyMenuTextColor(configuration)
  }

  private func applyMenuTextColor(_ configuration: MacBreakConfig) {
    let color = configuration.color("MENU_TEXT_COLOR", fallback: .labelColor)
    for item in contextMenu.items where !item.isSeparatorItem {
      item.attributedTitle = NSAttributedString(string: item.title, attributes: [.foregroundColor: color])
    }
  }

  @objc private func handleStatusClick() {
    if NSApp.currentEvent?.type == .rightMouseDown || NSApp.currentEvent?.type == .rightMouseUp {
      showContextMenu()
    } else {
      displayMode = (displayMode + 1) % 2
      updateLabel()
    }
  }

  @objc private func editTimings() {
    NSApp.activate(ignoringOtherApps: true)
    let configuration = configuration
    let values = timingValues()
    let activeField = NSTextField(string: values.active)
    let pauseField = NSTextField(string: values.pause)
    let walkField = NSTextField(string: values.walk)
    let walkResumeField = NSTextField(string: values.walkResume)
    let retryField = NSTextField(string: values.retry)
    let timeoutRetryField = NSTextField(string: values.timeoutRetry)
    let absenceField = NSTextField(string: values.absence)
    let form = NSStackView()
    form.orientation = .vertical
    form.alignment = .leading
    form.distribution = .equalSpacing
    form.spacing = 10
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_ACTIVE_LABEL"), description: configuration.text("TIMINGS_ACTIVE_DESCRIPTION"), field: activeField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_WALK_LABEL"), description: configuration.text("TIMINGS_WALK_DESCRIPTION"), field: walkField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_ABSENCE_LABEL"), description: configuration.text("TIMINGS_ABSENCE_DESCRIPTION"), field: absenceField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_PAUSE_LABEL"), description: configuration.text("TIMINGS_PAUSE_DESCRIPTION"), field: pauseField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_WALK_RESUME_LABEL"), description: configuration.text("TIMINGS_WALK_RESUME_DESCRIPTION"), field: walkResumeField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_RETRY_LABEL"), description: configuration.text("TIMINGS_RETRY_DESCRIPTION"), field: retryField))
    form.addArrangedSubview(row(label: configuration.text("TIMINGS_AUTO_RETRY_LABEL"), description: configuration.text("TIMINGS_AUTO_RETRY_DESCRIPTION"), field: timeoutRetryField))
    form.setFrameSize(NSSize(width: 300, height: 276))

    let alert = NSAlert()
    alert.messageText = configuration.text("TIMINGS_DIALOG_TITLE")
    alert.informativeText = configuration.text("TIMINGS_DIALOG_DESCRIPTION")
    alert.accessoryView = form
    alert.addButton(withTitle: configuration.text("BUTTON_SAVE_TEXT"))
    alert.addButton(withTitle: configuration.text("BUTTON_CANCEL_TEXT"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    guard let poll = Int(values.poll), let active = Int(activeField.stringValue), let pause = Int(pauseField.stringValue), let walk = Int(walkField.stringValue), let walkResume = Int(walkResumeField.stringValue), let retry = Int(retryField.stringValue), let timeoutRetry = Int(timeoutRetryField.stringValue), let absence = Int(absenceField.stringValue), poll > 0, active > 0, pause > 0, walk > 0, walkResume > 0, retry > 0, timeoutRetry > 0, absence > pause else {
      let error = NSAlert()
      error.messageText = configuration.text("TIMINGS_INVALID_TITLE")
      error.informativeText = configuration.text("TIMINGS_INVALID_DESCRIPTION")
      error.addButton(withTitle: configuration.text("BUTTON_OK_TEXT"))
      error.runModal()
      return
    }

    let replacements = ["POLL_SECONDS": String(poll), "ACTIVE_TARGET_SECONDS": String(active), "NATURAL_PAUSE_SECONDS": String(pause), "WALK_DURATION_SECONDS": String(walk), "WALK_RESUME_IDLE_SECONDS": String(walkResume), "ALERT_RETRY_SECONDS": String(retry), "ALERT_TIMEOUT_RETRY_SECONDS": String(timeoutRetry), "DESK_ABSENCE_SECONDS": String(absence)]
    try? MacBreakConfig.replaceValues(at: configPath, with: replacements)
  }

  @objc private func toggleSuspendResume() {
    guard breakTimerIsRunning() else {
      try? Data().write(to: URL(fileURLWithPath: breakTimerStatePath), options: .atomic)
      updateBreakTimerMenuState()
      return
    }
    let configuration = configuration
    let alert = NSAlert()
    alert.messageText = configuration.text("SUSPEND_DIALOG_TITLE")
    alert.informativeText = configuration.text("SUSPEND_DIALOG_DESCRIPTION")
    alert.addButton(withTitle: configuration.text("BUTTON_SUSPEND_TEXT"))
    alert.addButton(withTitle: configuration.text("BUTTON_CANCEL_TEXT"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    try? FileManager.default.removeItem(atPath: breakTimerStatePath)
    updateBreakTimerMenuState()
  }

  @objc private func restartBreakTimer() {
    try? Data().write(to: URL(fileURLWithPath: restartBreakTimerPath), options: .atomic)
    try? Data().write(to: URL(fileURLWithPath: breakTimerStatePath), options: .atomic)
    updateBreakTimerMenuState()
  }

  @objc private func resetAll() {
    let configuration = configuration
    let alert = NSAlert()
    alert.messageText = configuration.text("RESET_DIALOG_TITLE")
    alert.informativeText = configuration.text("RESET_DIALOG_DESCRIPTION")
    alert.addButton(withTitle: configuration.text("BUTTON_RESET_ALL_TEXT"))
    alert.addButton(withTitle: configuration.text("BUTTON_CANCEL_TEXT"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    try? Data().write(to: URL(fileURLWithPath: resetAllPath), options: .atomic)
  }

  private func row(label: String, description: String, field: NSTextField) -> NSStackView {
    field.alignment = .right
    field.toolTip = description
    field.widthAnchor.constraint(equalToConstant: 80).isActive = true
    let labelField = NSTextField(labelWithString: label)
    labelField.toolTip = description
    labelField.widthAnchor.constraint(equalToConstant: 320).isActive = true
    let unitField = NSTextField(labelWithString: configuration.text("TIMINGS_UNIT_TEXT"))
    unitField.toolTip = description
    unitField.widthAnchor.constraint(equalToConstant: 36).isActive = true
    let row = NSStackView(views: [labelField, field, unitField])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = 6
    row.toolTip = description
    return row
  }

  private func timingValues() -> (poll: String, active: String, pause: String, walk: String, walkResume: String, retry: String, timeoutRetry: String, absence: String) {
    let configuration = configuration
    return (configuration.text("POLL_SECONDS"), configuration.text("ACTIVE_TARGET_SECONDS"), configuration.text("NATURAL_PAUSE_SECONDS"), configuration.text("WALK_DURATION_SECONDS"), configuration.text("WALK_RESUME_IDLE_SECONDS"), configuration.text("ALERT_RETRY_SECONDS"), configuration.text("ALERT_TIMEOUT_RETRY_SECONDS"), configuration.text("DESK_ABSENCE_SECONDS"))
  }

  private func breakTimerIsRunning() -> Bool {
    FileManager.default.fileExists(atPath: breakTimerStatePath)
  }

  private func updateLabel() {
    let configuration = configuration
    guard let rawValue = try? String(contentsOfFile: statePath, encoding: .utf8) else {
      statusItem.button?.title = configuration.text("STATUS_UNAVAILABLE_TEXT")
      globalDurationMenuItem.title = configuration.text("MENU_GLOBAL_DURATION_TEXT").replacingTokens(["duration": configuration.text("DURATION_UNAVAILABLE_TEXT")])
      activityMenuItem.title = configuration.text("MENU_ACTIVITY_DURATION_TEXT").replacingTokens(["duration": configuration.text("DURATION_UNAVAILABLE_TEXT"), "percent": configuration.text("PERCENT_UNAVAILABLE_TEXT")])
      sessionStatusMenuItem.title = configuration.text("MENU_SESSION_STATUS_TEXT").replacingTokens(["elapsed": configuration.text("DURATION_UNAVAILABLE_TEXT"), "target": configuration.text("DURATION_UNAVAILABLE_TEXT"), "percent": configuration.text("PERCENT_UNAVAILABLE_TEXT")])
      return
    }

    let values = rawValue.split(whereSeparator: { $0.isWhitespace })
    guard values.count == 8, let seatedSeconds = Int(values[0]), let walkActive = Int(values[3]), let walkComplete = Int(values[4]), let walkTotalSeconds = Int(values[5]), let globalSeconds = Int(values[6]), let globalActiveSeconds = Int(values[7]), globalSeconds > 0 else {
      statusItem.button?.title = configuration.text("STATUS_UNAVAILABLE_TEXT")
      globalDurationMenuItem.title = configuration.text("MENU_GLOBAL_DURATION_TEXT").replacingTokens(["duration": configuration.text("DURATION_UNAVAILABLE_TEXT")])
      activityMenuItem.title = configuration.text("MENU_ACTIVITY_DURATION_TEXT").replacingTokens(["duration": configuration.text("DURATION_UNAVAILABLE_TEXT"), "percent": configuration.text("PERCENT_UNAVAILABLE_TEXT")])
      sessionStatusMenuItem.title = configuration.text("MENU_SESSION_STATUS_TEXT").replacingTokens(["elapsed": configuration.text("DURATION_UNAVAILABLE_TEXT"), "target": configuration.text("DURATION_UNAVAILABLE_TEXT"), "percent": configuration.text("PERCENT_UNAVAILABLE_TEXT")])
      return
    }

    let safeGlobalActiveSeconds = min(globalActiveSeconds, globalSeconds)
    let activityPercentage = Double(safeGlobalActiveSeconds) / Double(globalSeconds) * 100
    let percentageText = String(format: "%.0f", activityPercentage)
    if displayMode == 1 {
      statusItem.button?.title = configuration.text("STATUS_GLOBAL_TEXT").replacingTokens(["active": formattedDuration(safeGlobalActiveSeconds), "global": formattedDuration(globalSeconds), "percent": percentageText])
    } else if walkActive == 1 {
      let displayedWalkSeconds = walkTotalSeconds
      let walkIcon = configuration.text(walkComplete == 1 ? "STATUS_WALK_COMPLETE_ICON" : "STATUS_WALK_ICON")
      let walkTime = String(format: "%02d:%02d", displayedWalkSeconds / 60, displayedWalkSeconds % 60)
      statusItem.button?.title = configuration.text("STATUS_WALK_TEXT").replacingTokens(["icon": walkIcon, "time": walkTime, "percent": percentageText])
    } else {
      let targetSeconds = activeTargetSeconds()
      let remainingSeconds = max(targetSeconds - seatedSeconds, 0)
      statusItem.button?.title = configuration.text("STATUS_REMAINING_TEXT").replacingTokens(["remaining": formattedDuration(remainingSeconds), "percent": percentageText])
    }
    globalDurationMenuItem.title = configuration.text("MENU_GLOBAL_DURATION_TEXT").replacingTokens(["duration": formattedDuration(globalSeconds)])
    activityMenuItem.title = configuration.text("MENU_ACTIVITY_DURATION_TEXT").replacingTokens(["duration": formattedDuration(safeGlobalActiveSeconds), "percent": percentageText])
    let targetSeconds = activeTargetSeconds()
    sessionStatusMenuItem.title = configuration.text("MENU_SESSION_STATUS_TEXT").replacingTokens(["elapsed": formattedDuration(seatedSeconds), "target": formattedDuration(targetSeconds), "percent": percentageText])
    applyMenuTextColor(configuration)
  }

  private func formattedDuration(_ seconds: Int) -> String {
    if seconds < 3600 {
      return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
  }

  private func activeTargetSeconds() -> Int {
    max(configuration.integer("ACTIVE_TARGET_SECONDS") ?? 0, 0)
  }
}

@main
struct MacBreakStatusApp {
  static func main() {
    let app = NSApplication.shared
    let controller = StatusController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)
    app.run()
  }
}
