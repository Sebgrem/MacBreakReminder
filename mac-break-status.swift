import AppKit

final class StatusController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let statePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/timing-state"
  private let globalStatePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/global-state"
  private let absenceStatePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/absence-state"
  private let resetAllPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/reset-all"
  private let monitoringStatePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/monitoring-enabled"
  private let configPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/timing.conf"
  private let reminderLaunchAgentPath = "/Users/seb.grem/Library/LaunchAgents/com.mac.break-reminder.plist"
  private let statusLaunchAgentPath = "/Users/seb.grem/Library/LaunchAgents/com.mac.break-status.plist"
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let activityMenuItem = NSMenuItem(title: "Activity duration: --", action: nil, keyEquivalent: "")
  private let globalDurationMenuItem = NSMenuItem(title: "Global duration: --", action: nil, keyEquivalent: "")
  private let startMenuItem = NSMenuItem(title: "Start monitoring", action: #selector(startMonitoring), keyEquivalent: "")
  private let restartMenuItem = NSMenuItem(title: "Restart (keep stats)", action: #selector(restartMonitoring), keyEquivalent: "")
  private let stopMenuItem = NSMenuItem(title: "Stop monitoring", action: #selector(stopMonitoring), keyEquivalent: "")
  private let resetAllMenuItem = NSMenuItem(title: "Reset all…", action: #selector(resetAll), keyEquivalent: "")
  private let contextMenu = NSMenu()
  private var displayMode = 0

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    activityMenuItem.isEnabled = false
    globalDurationMenuItem.isEnabled = false
    contextMenu.addItem(activityMenuItem)
    contextMenu.addItem(globalDurationMenuItem)
    contextMenu.addItem(.separator())
    contextMenu.addItem(NSMenuItem(title: "Edit timings…", action: #selector(editTimings), keyEquivalent: ""))
    contextMenu.addItem(startMenuItem)
    contextMenu.addItem(restartMenuItem)
    contextMenu.addItem(stopMenuItem)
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
    updateMonitoringMenuState()
    statusItem.popUpMenu(contextMenu)
  }

  func menuWillOpen(_ menu: NSMenu) {
    guard menu == contextMenu else { return }
    updateMonitoringMenuState()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu == contextMenu else { return }
    updateMonitoringMenuState()
  }

  private func updateMonitoringMenuState() {
    let isMonitoring = monitoringIsRunning()
    startMenuItem.isEnabled = !isMonitoring
    restartMenuItem.isEnabled = isMonitoring
    stopMenuItem.isEnabled = isMonitoring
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
    form.distribution = .fill
    form.spacing = 10
    form.addArrangedSubview(row(label: "Reminder after (seconds)", description: "Time worked before a walk reminder can appear.", field: activeField))
    form.addArrangedSubview(row(label: "Natural pause (seconds)", description: "Keyboard or mouse inactivity required before a walk reminder appears after the target is reached.", field: pauseField))
    form.addArrangedSubview(row(label: "Walk duration (seconds)", description: "Active walking time required to complete the break.", field: walkField))
    form.addArrangedSubview(row(label: "Walk resume pause (seconds)", description: "Inactivity required to clear Please walk and resume the countdown.", field: walkResumeField))
    form.addArrangedSubview(row(label: "Alert retry (seconds)", description: "Delay before a manually dismissed reminder returns.", field: retryField))
    form.addArrangedSubview(row(label: "Auto-close retry (seconds)", description: "Delay before an unanswered reminder returns.", field: timeoutRetryField))
    form.addArrangedSubview(row(label: "Desk absence (seconds)", description: "Inactivity treated as time away from the desk; it resets the local timer and excludes that time globally.", field: absenceField))
    form.setFrameSize(NSSize(width: 440, height: 276))

    let alert = NSAlert()
    alert.messageText = "Mac Break timings"
    alert.informativeText = "Changes apply automatically."
    alert.accessoryView = form
    alert.addButton(withTitle: "Save")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    guard let poll = Int(values.poll), let active = Int(activeField.stringValue), let pause = Int(pauseField.stringValue), let walk = Int(walkField.stringValue), let walkResume = Int(walkResumeField.stringValue), let retry = Int(retryField.stringValue), let timeoutRetry = Int(timeoutRetryField.stringValue), let absence = Int(absenceField.stringValue), poll > 0, active > 0, pause > 0, walk > 0, walkResume > 0, retry > 0, timeoutRetry > 0, absence > pause else {
      let error = NSAlert()
      error.messageText = "Invalid timing values"
      error.informativeText = "Use positive numbers. Desk absence must be greater than natural pause."
      error.addButton(withTitle: "OK")
      error.runModal()
      return
    }

    let configuration = "# Monitoring polling interval, in seconds.\nPOLL_SECONDS=\(poll)\n\n# Time before a reminder, in seconds.\nACTIVE_TARGET_SECONDS=\(active)\n\n# Keyboard/mouse inactivity before a reminder, in seconds.\nNATURAL_PAUSE_SECONDS=\(pause)\n\n# Confirmed walk duration, in seconds.\nWALK_DURATION_SECONDS=\(walk)\n\n# Inactivity before Please walk clears and the countdown resumes, in seconds.\nWALK_RESUME_IDLE_SECONDS=\(walkResume)\n\n# Delay before an unconfirmed alert reappears, in seconds.\nALERT_RETRY_SECONDS=\(retry)\n\n# Delay before an automatically closed alert reappears, in seconds.\nALERT_TIMEOUT_RETRY_SECONDS=\(timeoutRetry)\n\n# Inactivity considered as time away from the desk, in seconds.\nDESK_ABSENCE_SECONDS=\(absence)\n"
    try? configuration.write(toFile: configPath, atomically: true, encoding: .utf8)
  }

  @objc private func startMonitoring() {
    let userDomain = "gui/\(getuid())"
    guard launchctl(arguments: ["bootstrap", userDomain, reminderLaunchAgentPath]) else { return }
    try? Data().write(to: URL(fileURLWithPath: monitoringStatePath), options: .atomic)
    updateMonitoringMenuState()
  }

  @objc private func stopMonitoring() {
    let alert = NSAlert()
    alert.messageText = "Stop monitoring?"
    alert.informativeText = "The break reminder will stay stopped until you choose Start monitoring. Global activity is kept."
    alert.addButton(withTitle: "Stop monitoring")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let userDomain = "gui/\(getuid())"
    guard launchctl(arguments: ["bootout", userDomain, reminderLaunchAgentPath]) else { return }
    try? FileManager.default.removeItem(atPath: monitoringStatePath)
    try? FileManager.default.removeItem(atPath: statePath)
    try? FileManager.default.removeItem(atPath: absenceStatePath)
    updateMonitoringMenuState()
  }

  @objc private func restartMonitoring() {
    launchctl(arguments: ["kickstart", "-k", "gui/\(getuid())/com.mac.break-reminder"])
  }

  @objc private func resetAll() {
    let alert = NSAlert()
    alert.messageText = "Reset all counters?"
    alert.informativeText = "This resets the current session and global activity percentage."
    alert.addButton(withTitle: "Reset all")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    if monitoringIsRunning() {
      try? Data().write(to: URL(fileURLWithPath: resetAllPath), options: .atomic)
      return
    }
    try? FileManager.default.removeItem(atPath: globalStatePath)
    try? FileManager.default.removeItem(atPath: statePath)
  }

  private func row(label: String, description: String, field: NSTextField) -> NSStackView {
    field.alignment = .right
    field.toolTip = description
    field.widthAnchor.constraint(equalToConstant: 80).isActive = true
    let labelField = NSTextField(labelWithString: label)
    labelField.toolTip = description
    labelField.widthAnchor.constraint(equalToConstant: 320).isActive = true
    let row = NSStackView(views: [labelField, field])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.toolTip = description
    return row
  }

  private func timingValues() -> (poll: String, active: String, pause: String, walk: String, walkResume: String, retry: String, timeoutRetry: String, absence: String) {
    guard let configuration = try? String(contentsOfFile: configPath, encoding: .utf8) else { return ("", "", "", "", "", "", "", "") }
    func value(named name: String, defaultValue: String) -> String {
      guard let line = configuration.split(separator: "\n").first(where: { $0.hasPrefix("\(name)=") }) else { return defaultValue }
      return line.dropFirst(name.count + 1).split(whereSeparator: { $0 == " " || $0 == "#" }).first.map(String.init) ?? defaultValue
    }
    return (value(named: "POLL_SECONDS", defaultValue: ""), value(named: "ACTIVE_TARGET_SECONDS", defaultValue: ""), value(named: "NATURAL_PAUSE_SECONDS", defaultValue: ""), value(named: "WALK_DURATION_SECONDS", defaultValue: ""), value(named: "WALK_RESUME_IDLE_SECONDS", defaultValue: ""), value(named: "ALERT_RETRY_SECONDS", defaultValue: ""), value(named: "ALERT_TIMEOUT_RETRY_SECONDS", defaultValue: ""), value(named: "DESK_ABSENCE_SECONDS", defaultValue: ""))
  }

  private func monitoringIsRunning() -> Bool {
    FileManager.default.fileExists(atPath: monitoringStatePath)
  }

  @discardableResult private func launchctl(arguments: [String]) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = arguments
    guard (try? process.run()) != nil else { return false }
    process.waitUntilExit()
    return process.terminationStatus == 0
  }

  private func updateLabel() {
    guard let rawValue = try? String(contentsOfFile: statePath, encoding: .utf8) else {
      statusItem.button?.title = "⏳ --:--"
      activityMenuItem.title = "Activity duration: --"
      globalDurationMenuItem.title = "Global duration: --"
      return
    }

    let values = rawValue.split(whereSeparator: { $0.isWhitespace })
    guard values.count == 8, let seatedSeconds = Int(values[0]), let walkActive = Int(values[3]), let walkComplete = Int(values[4]), let walkTotalSeconds = Int(values[5]), let globalSeconds = Int(values[6]), let globalActiveSeconds = Int(values[7]), globalSeconds > 0 else {
      statusItem.button?.title = "⏳ --:--"
      activityMenuItem.title = "Activity duration: --"
      globalDurationMenuItem.title = "Global duration: --"
      return
    }

    let safeGlobalActiveSeconds = min(globalActiveSeconds, globalSeconds)
    let activityPercentage = Double(safeGlobalActiveSeconds) / Double(globalSeconds) * 100
    let percentageText = String(format: "%.0f", activityPercentage)
    if displayMode == 1 {
      statusItem.button?.title = "📊 \(formattedDuration(safeGlobalActiveSeconds)) / \(formattedDuration(globalSeconds)) · \(percentageText)%"
    } else if walkActive == 1 {
      let displayedWalkSeconds = walkTotalSeconds
      let walkIcon = walkComplete == 1 ? "🏁" : "🚶"
      let walkTime = String(format: "%02d:%02d", displayedWalkSeconds / 60, displayedWalkSeconds % 60)
      statusItem.button?.title = "\(walkIcon) \(walkTime) · \(percentageText)%"
    } else {
      let targetSeconds = activeTargetSeconds()
      statusItem.button?.title = String(format: "⏳ %02d:%02d / %02d:%02d · %@%%", seatedSeconds / 60, seatedSeconds % 60, targetSeconds / 60, targetSeconds % 60, percentageText)
    }
    activityMenuItem.title = "Activity duration: \(formattedDuration(safeGlobalActiveSeconds))"
    globalDurationMenuItem.title = "Global duration: \(formattedDuration(globalSeconds))"
  }

  private func formattedDuration(_ seconds: Int) -> String {
    if seconds < 3600 {
      return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
  }

  private func activeTargetSeconds() -> Int {
    guard let configuration = try? String(contentsOfFile: configPath, encoding: .utf8) else { return 0 }
    guard let line = configuration.split(separator: "\n").first(where: { $0.hasPrefix("ACTIVE_TARGET_SECONDS=") }) else { return 0 }
    let rawValue = line.dropFirst("ACTIVE_TARGET_SECONDS=".count).split(whereSeparator: { $0 == " " || $0 == "#" }).first.map(String.init) ?? "0"
    return max(Int(rawValue) ?? 0, 0)
  }
}

let app = NSApplication.shared
let controller = StatusController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
