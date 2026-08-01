import AppKit

final class AlertController: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let configuration = MacBreakConfig(path: "/Users/seb.grem/Library/Application Support/MacBreakReminder/timing.conf")
  private let walkStartPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/walk-started"
  private let walkFinishPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/walk-finished"
  private let walkCancelPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/walk-cancelled"
  private let walkTimeoutPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/walk-timeout"
  private let walkStatePath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/walk-state"
  private let absenceDismissPath = "/Users/seb.grem/Library/Application Support/MacBreakReminder/alert-absence-dismiss"
  private let absenceMode = CommandLine.arguments.contains("--absence")
  private let walkDuration = max(Int(CommandLine.arguments.dropFirst().first ?? "") ?? 90, 1)
  private let alertSession = CommandLine.arguments.dropFirst(2).first ?? ""
  private var window: NSPanel?
  private var message: NSTextField?
  private var countdown: NSTextField?
  private var button: NSButton?
  private var walkStateTimer: Timer?
  private var absenceDismissTimer: Timer?
  private var dismissalTask: DispatchWorkItem?
  private var absenceLocalActivityMonitor: Any?
  private var absenceGlobalActivityMonitor: Any?
  private var completionInputMonitor: Any?
  private var escapeInputMonitor: Any?
  private var screenLockObserver: NSObjectProtocol?
  private var screenUnlockObserver: NSObjectProtocol?
  private var messageCenterYConstraint: NSLayoutConstraint?
  private var countdownTopConstraint: NSLayoutConstraint?
  private var countdownCenterYConstraint: NSLayoutConstraint?
  private var messageBottomConstraint: NSLayoutConstraint?
  private var remainingSeconds = 0
  private var walkStarted = false
  private var dismissedForAbsence = false
  private var timedOut = false
  private var screenWasLocked = false

  func applicationDidFinishLaunching(_ notification: Notification) {
    guard let screenFrame = NSScreen.main?.visibleFrame else {
      NSApp.terminate(nil)
      return
    }

    let windowScale: CGFloat = absenceMode ? 0.8 : 0.6
    let size = NSSize(width: screenFrame.width * windowScale, height: screenFrame.height * windowScale)
    let origin = NSPoint(x: screenFrame.midX - size.width / 2, y: screenFrame.midY - size.height / 2)
    let panel = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    panel.title = configuration.text("ALERT_WINDOW_TITLE")
    panel.level = absenceMode ? .screenSaver : .floating
    panel.collectionBehavior = absenceMode ? [.canJoinAllSpaces, .stationary] : [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.isReleasedWhenClosed = false
    panel.hidesOnDeactivate = false
    panel.delegate = self

    let content = NSView(frame: NSRect(origin: .zero, size: size))
    content.wantsLayer = true
    content.layer?.backgroundColor = configuration.color("ALERT_BACKGROUND_COLOR", fallback: .windowBackgroundColor).cgColor

    let initialMessageKey = absenceMode ? "ALERT_DESK_ABSENCE_TEXT" : "ALERT_TAKE_WALK_TEXT"
    let initialMessage = configuration.text(initialMessageKey).replacingTokens(["seconds": String(walkDuration)])
    let message = NSTextField(wrappingLabelWithString: initialMessage)
    message.font = .systemFont(ofSize: absenceMode ? 54 : 30, weight: .semibold)
    message.textColor = configuration.color("ALERT_TEXT_COLOR", fallback: .labelColor)
    message.alignment = .center
    message.translatesAutoresizingMaskIntoConstraints = false

    let countdown = NSTextField(labelWithString: "")
    countdown.font = .monospacedDigitSystemFont(ofSize: 190, weight: .bold)
    countdown.textColor = configuration.color("ALERT_COUNTDOWN_COLOR", fallback: .systemBlue)
    countdown.alignment = .center
    countdown.isHidden = true
    countdown.translatesAutoresizingMaskIntoConstraints = false

    let button = NSButton(title: configuration.text("BUTTON_OK_TEXT"), target: self, action: #selector(handleButton))
    button.keyEquivalent = "\r"
    button.font = .systemFont(ofSize: 28, weight: .semibold)
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.backgroundColor = configuration.color("ALERT_BUTTON_BACKGROUND_COLOR", fallback: .systemGreen).cgColor
    button.layer?.cornerRadius = 36
    button.contentTintColor = configuration.color("ALERT_BUTTON_TEXT_COLOR", fallback: .white)
    button.translatesAutoresizingMaskIntoConstraints = false

    content.addSubview(message)
    content.addSubview(countdown)
    content.addSubview(button)
    let messageCenterYConstraint = message.centerYAnchor.constraint(equalTo: content.centerYAnchor, constant: -55)
    let countdownTopConstraint = countdown.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 44)
    let countdownCenterYConstraint = countdown.centerYAnchor.constraint(equalTo: content.centerYAnchor)
    let messageBottomConstraint = message.bottomAnchor.constraint(equalTo: countdown.topAnchor, constant: -56)
    NSLayoutConstraint.activate([
      message.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      messageCenterYConstraint,
      message.leadingAnchor.constraint(greaterThanOrEqualTo: content.leadingAnchor, constant: 40),
      message.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -40),
      countdown.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      countdownTopConstraint,
      button.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      button.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 28),
      button.widthAnchor.constraint(equalToConstant: 280),
      button.heightAnchor.constraint(equalToConstant: 72),
    ])
    panel.contentView = content
    window = panel
    self.message = message
    self.countdown = countdown
    self.button = button
    self.messageCenterYConstraint = messageCenterYConstraint
    self.countdownTopConstraint = countdownTopConstraint
    self.countdownCenterYConstraint = countdownCenterYConstraint
    self.messageBottomConstraint = messageBottomConstraint
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    panel.orderFrontRegardless()
    if !absenceMode {
      let dismissalTask = DispatchWorkItem { [weak self] in
        guard let self, !self.walkStarted else { return }
        self.timedOut = true
        self.writeSignal(to: self.walkTimeoutPath)
        self.close()
      }
      self.dismissalTask = dismissalTask
      DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: dismissalTask)
    }
    if absenceMode {
      let activityMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]
      absenceLocalActivityMonitor = NSEvent.addLocalMonitorForEvents(matching: activityMask) { [weak self] event in
        self?.dismissForActivity()
        return event
      }
      absenceGlobalActivityMonitor = NSEvent.addGlobalMonitorForEvents(matching: activityMask) { [weak self] _ in
        self?.dismissForActivity()
      }
    }
    absenceDismissTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
      guard let self, FileManager.default.fileExists(atPath: self.absenceDismissPath) else { return }
      self.dismissedForAbsence = true
      self.close()
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    absenceMode || !walkStarted
  }

  func windowWillClose(_ notification: Notification) {
    guard !walkStarted && !dismissedForAbsence && !timedOut else { return }
    writeSignal(to: walkCancelPath)
    NSApp.terminate(nil)
  }

  @objc private func close() {
    walkStateTimer?.invalidate()
    absenceDismissTimer?.invalidate()
    if let completionInputMonitor {
      NSEvent.removeMonitor(completionInputMonitor)
    }
    if let escapeInputMonitor {
      NSEvent.removeMonitor(escapeInputMonitor)
    }
    if let absenceLocalActivityMonitor {
      NSEvent.removeMonitor(absenceLocalActivityMonitor)
    }
    if let absenceGlobalActivityMonitor {
      NSEvent.removeMonitor(absenceGlobalActivityMonitor)
    }
    if let screenLockObserver {
      DistributedNotificationCenter.default().removeObserver(screenLockObserver)
    }
    if let screenUnlockObserver {
      DistributedNotificationCenter.default().removeObserver(screenUnlockObserver)
    }
    window?.close()
    NSApp.terminate(nil)
  }

  private func dismissForActivity() {
    guard absenceMode, !dismissedForAbsence else { return }
    dismissedForAbsence = true
    close()
  }

  @objc private func handleButton() {
    if absenceMode {
      close()
    } else {
      walkStarted ? finishWalk() : startWalk()
    }
  }

  private func startWalk() {
    writeSignal(to: walkStartPath)
    dismissalTask?.cancel()
    walkStarted = true
    button?.isHidden = true
    message?.stringValue = configuration.text("ALERT_WALK_STARTED_TEXT")
    countdown?.isHidden = false
    messageCenterYConstraint?.isActive = false
    countdownTopConstraint?.isActive = false
    countdownCenterYConstraint?.isActive = true
    messageBottomConstraint?.isActive = true
    window?.standardWindowButton(.closeButton)?.isHidden = true
    window?.isMovable = false
    window?.level = .screenSaver
    if let currentScreen = window?.screen ?? NSScreen.main {
      window?.setFrame(currentScreen.frame, display: true, animate: true)
    }
    NSApp.activate(ignoringOtherApps: true)
    escapeInputMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      event.keyCode == 53 ? nil : event
    }
    let notificationCenter = DistributedNotificationCenter.default()
    screenLockObserver = notificationCenter.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
      self?.screenWasLocked = true
    }
    screenUnlockObserver = notificationCenter.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
      guard let self, self.screenWasLocked else { return }
      self.finishWalk()
    }
    remainingSeconds = walkDuration
    updateCountdown()
    walkStateTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refreshWalkState() }
  }

  private func finishWalk() {
    writeSignal(to: walkFinishPath)
    close()
  }

  private func writeSignal(to path: String) {
    guard !alertSession.isEmpty else { return }
    try? Data(alertSession.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
  }

  private func refreshWalkState() {
    guard let rawState = try? String(contentsOfFile: walkStatePath, encoding: .utf8) else { return }
    let values = rawState.split(whereSeparator: { $0.isWhitespace })
    guard values.count == 3, let seconds = Int(values[1]), let totalSeconds = Int(values[2]) else { return }
    if values[0] == "countdown" || values[0] == "paused" {
      remainingSeconds = seconds
      message?.stringValue = configuration.text(values[0] == "paused" ? "ALERT_PLEASE_WALK_TEXT" : "ALERT_KEEP_WALKING_TEXT")
      message?.font = .systemFont(ofSize: values[0] == "paused" ? 96 : 30, weight: .bold)
      message?.textColor = values[0] == "paused" ? configuration.color("ALERT_PAUSED_COLOR", fallback: .systemRed) : configuration.color("ALERT_TEXT_COLOR", fallback: .labelColor)
      countdown?.textColor = values[0] == "paused" ? configuration.color("ALERT_PAUSED_COLOR", fallback: .systemRed) : configuration.color("ALERT_COUNTDOWN_COLOR", fallback: .systemBlue)
      updateCountdown()
      return
    }
    guard values[0] == "complete" else { return }
    message?.stringValue = configuration.text("ALERT_WALK_DONE_TEXT")
    message?.font = .systemFont(ofSize: 72, weight: .bold)
    message?.textColor = configuration.color("ALERT_TEXT_COLOR", fallback: .labelColor)
    countdown?.textColor = configuration.color("ALERT_COMPLETE_COLOR", fallback: .systemGreen)
    if let escapeInputMonitor {
      NSEvent.removeMonitor(escapeInputMonitor)
      self.escapeInputMonitor = nil
    }
    countdown?.stringValue = String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    guard completionInputMonitor == nil else { return }
    completionInputMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]) { [weak self] event in
      self?.finishWalk()
      return nil
    }
  }

  private func updateCountdown() {
    let formattedTime = String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    countdown?.stringValue = "\(configuration.text("ALERT_COUNTDOWN_PREFIX"))\(formattedTime)"
  }
}

@main
struct MacBreakAlertApp {
  static func main() {
    let app = NSApplication.shared
    let controller = AlertController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)
    app.run()
  }
}
