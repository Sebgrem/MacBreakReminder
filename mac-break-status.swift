import AppKit

private final class TextSettingsDocument: NSView {
  override var isFlipped: Bool { true }
}

final class StatusController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let statePath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Application Support/MacBreakReminder/timing-state"
  private let resetAllPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Application Support/MacBreakReminder/reset-all"
  private let restartBreakTimerPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Application Support/MacBreakReminder/restart-break-timer"
  private let breakTimerStatePath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Application Support/MacBreakReminder/break-timer-enabled"
  private let configPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Application Support/MacBreakReminder/timing.conf"
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let activityMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let globalDurationMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let sessionStatusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
  private let editTimingsMenuItem = NSMenuItem(title: "", action: #selector(editTimings), keyEquivalent: "")
  private let restartMenuItem = NSMenuItem(title: "", action: #selector(restartBreakTimer), keyEquivalent: "")
  private let suspendResumeMenuItem = NSMenuItem(title: "", action: #selector(toggleSuspendResume), keyEquivalent: "")
  private let taichiMenuItem = NSMenuItem(title: "", action: #selector(toggleTaichiPopup), keyEquivalent: "")
  private let resetAllMenuItem = NSMenuItem(title: "", action: #selector(resetAll), keyEquivalent: "")
  private let quitMenuItem = NSMenuItem(title: "", action: #selector(quitMacBreak), keyEquivalent: "")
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
    contextMenu.addItem(NSMenuItem(title: "Edit texts…", action: #selector(editTexts), keyEquivalent: ""))
    contextMenu.addItem(restartMenuItem)
    contextMenu.addItem(suspendResumeMenuItem)
    contextMenu.addItem(taichiMenuItem)
    contextMenu.addItem(.separator())
    contextMenu.addItem(resetAllMenuItem)
    contextMenu.addItem(quitMenuItem)
    contextMenu.addItem(.separator())
    let versionItem = NSMenuItem(title: "Mac Break v\(WalkVersion.current)", action: nil, keyEquivalent: "")
    versionItem.isEnabled = false
    contextMenu.addItem(versionItem)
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
    let taichiTitle = configuration.text("MENU_TAICHI_TEXT")
    taichiMenuItem.title = taichiTitle.isEmpty ? "Tai Chi video pop-up only" : taichiTitle
    taichiMenuItem.state = configuration.integer("TAICHI_POPUP") == 1 ? .on : .off
    let quitTitle = configuration.text("MENU_QUIT_TEXT")
    quitMenuItem.title = quitTitle.isEmpty ? "Quit Mac Break" : quitTitle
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

  @objc private func editTexts() {
    NSApp.activate(ignoringOtherApps: true)
    let current = configuration
    let defaults = defaultsConfiguration
    let catalogKey = "ALERT_ACTIVITY_CHOICES"
    let mainTexts = [
      (catalogKey, "Exercises"),
      ("ALERT_TAICHI_TEXT", "Tai Chi pop-up"),
      ("ALERT_WINDOW_TITLE", "Window title"),
      ("ALERT_TAKE_WALK_TEXT", "Break invitation"),
      ("ALERT_WALK_STARTED_TEXT", "Break start"),
      ("ALERT_KEEP_WALKING_TEXT", "Countdown"),
      ("ALERT_PLEASE_WALK_TEXT", "Countdown paused"),
      ("ALERT_WALK_DONE_TEXT", "Break complete"),
      ("ALERT_DESK_ABSENCE_TEXT", "Desk absence"),
      ("BUTTON_OK_TEXT", "Start button"),
    ]
    let otherKeys = Set(current.encodedTextValues.keys)
      .union(defaults.encodedTextValues.keys)
      .subtracting(mainTexts.map { $0.0 })
    let fields = mainTexts + otherKeys.sorted().map { key in
      (key, key.replacingOccurrences(of: "_", with: " ").capitalized)
    }

    let visibleHeight = NSScreen.main?.visibleFrame.height ?? 720
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 520, height: min(500, visibleHeight * 0.65)))
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder
    scroll.scrollerStyle = .legacy
    let document = TextSettingsDocument()
    let width = scroll.contentSize.width
    var y: CGFloat = 12
    var editors: [(key: String, initial: String, view: NSTextView)] = []
    for (key, title) in fields {
      let label = NSTextField(labelWithString: title)
      label.font = .systemFont(ofSize: 13, weight: .semibold)
      label.frame = NSRect(x: 12, y: y, width: width - 24, height: 18)
      document.addSubview(label)
      y += 22

      let entryHeight: CGFloat = key == catalogKey ? 154 : 48
      let entry = NSScrollView(frame: NSRect(x: 12, y: y, width: width - 24, height: entryHeight))
      entry.borderType = .bezelBorder
      entry.hasVerticalScroller = true
      let editor = NSTextView(frame: NSRect(origin: .zero, size: entry.contentSize))
      editor.isRichText = false
      editor.isAutomaticQuoteSubstitutionEnabled = false
      editor.isAutomaticDashSubstitutionEnabled = false
      editor.isVerticallyResizable = true
      editor.autoresizingMask = [.width]
      editor.textContainer?.widthTracksTextView = true
      editor.font = .systemFont(ofSize: 14)
      editor.setAccessibilityLabel(title)
      // Settings kept from an older version may lack newer texts.
      let value = current.contains(key) ? current.text(key) : defaults.text(key)
      let initial = key == catalogKey ? value.components(separatedBy: "|").joined(separator: "\n\n") : value
      editor.string = initial
      entry.documentView = editor
      document.addSubview(entry)
      editors.append((key, initial, editor))
      y += entryHeight + 14
    }
    document.frame = NSRect(x: 0, y: 0, width: width, height: y)
    scroll.documentView = document

    let dialog = NSAlert()
    dialog.messageText = "Edit texts"
    dialog.informativeText = "For bilingual exercises, enter English first and French on the next line. Leave a blank line between exercises. {activity} inserts the exercise and {seconds} inserts the duration."
    dialog.accessoryView = scroll
    dialog.addButton(withTitle: "Save")
    dialog.addButton(withTitle: "Cancel")
    dialog.addButton(withTitle: "Reset All Texts…")
    let response = dialog.runModal()
    if response == .alertThirdButtonReturn {
      resetAllTexts()
      return
    }
    guard response == .alertFirstButtonReturn else { return }
    var replacements: [String: String] = [:]
    for (key, initial, editor) in editors where editor.string != initial {
      let value = key == catalogKey
        ? editor.string.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "|")
        : editor.string
      replacements[key] = MacBreakConfig.encodeText(value)
    }
    guard !replacements.isEmpty else { return }
    do {
      try MacBreakConfig.replaceValues(at: configPath, with: replacements)
      refreshConfiguredTexts()
    } catch {
      NSAlert(error: error).runModal()
    }
  }

  private var defaultsConfiguration: MacBreakConfig {
    let url = URL(fileURLWithPath: configPath)
      .deletingLastPathComponent().appendingPathComponent("timing.defaults.conf")
    return MacBreakConfig(path: url.path)
  }

  private func resetAllTexts() {
    NSApp.activate(ignoringOtherApps: true)
    let replacements = defaultsConfiguration.encodedTextValues
    guard replacements["ALERT_ACTIVITY_CHOICES"] != nil, replacements["BUTTON_OK_TEXT"] != nil else {
      let alert = NSAlert()
      alert.messageText = "Default texts are unavailable."
      alert.informativeText = "Reinstall Mac Break to restore its defaults file."
      alert.runModal()
      return
    }

    let alert = NSAlert()
    alert.messageText = "Reset all texts?"
    alert.informativeText = "Restore the original messages and exercise list."
    alert.addButton(withTitle: "Reset Texts")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    do {
      try MacBreakConfig.replaceValues(at: configPath, with: replacements)
      refreshConfiguredTexts()
    } catch {
      NSAlert(error: error).runModal()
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
    alert.addButton(withTitle: "Restore Default Timings")
    let response = alert.runModal()
    if response == .alertThirdButtonReturn {
      restoreDefaultTimings()
      return
    }
    guard response == .alertFirstButtonReturn else { return }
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

  private func restoreDefaultTimings() {
    let defaults = defaultsConfiguration
    let keys = ["POLL_SECONDS", "ACTIVE_TARGET_SECONDS", "NATURAL_PAUSE_SECONDS",
                "WALK_DURATION_SECONDS", "WALK_RESUME_IDLE_SECONDS", "ALERT_RETRY_SECONDS",
                "ALERT_TIMEOUT_RETRY_SECONDS", "DESK_ABSENCE_SECONDS"]
    var replacements: [String: String] = [:]
    for key in keys {
      guard let value = defaults.integer(key), value > 0 else {
        let alert = NSAlert()
        alert.messageText = "Default timings are unavailable."
        alert.informativeText = "Reinstall Mac Break to restore its default timings file."
        alert.runModal()
        return
      }
      replacements[key] = String(value)
    }
    do {
      try MacBreakConfig.replaceValues(at: configPath, with: replacements)
    } catch {
      NSAlert(error: error).runModal()
    }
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

  @objc private func toggleTaichiPopup() {
    let enabled = configuration.integer("TAICHI_POPUP") == 1
    do {
      try MacBreakConfig.replaceValues(at: configPath, with: ["TAICHI_POPUP": enabled ? "0" : "1"])
      refreshConfiguredTexts()
    } catch {
      NSApp.activate(ignoringOtherApps: true)
      NSAlert(error: error).runModal()
    }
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

  @objc private func quitMacBreak() {
    let domain = "gui/\(getuid())"
    // Unload the status agent last, since it owns this process.
    for label in ["com.mac.break-reminder", "com.mac.break-status"] {
      let service = "\(domain)/\(label)"
      if runLaunchctl("print", service: service), !runLaunchctl("bootout", service: service) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Mac Break couldn’t quit."
        alert.informativeText = "macOS couldn’t stop \(label)."
        alert.runModal()
        return
      }
    }
    NSApp.terminate(nil)
  }

  private func runLaunchctl(_ command: String, service: String) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = [command, service]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
      try process.run()
      process.waitUntilExit()
      return process.terminationStatus == 0
    } catch {
      return false
    }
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
