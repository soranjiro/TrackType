#if canImport(AppKit)
import AppKit
import ApplicationServices
import TrackTypeCore

@MainActor
final class AppController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let decoder = SwipeDecoder(lexicon: LexiconLoader.makeLexicon())
    private let injector = EventInjector()
    private lazy var overlay = TrackpadOverlayController(decoder: decoder)
    private lazy var commandPad = CommandPadController()
    private var priorTargetPID: pid_t?
    private var rightMouseMonitor: Any?
    private var rightMouseUpMonitor: Any?
    private var holdTimer: Timer?
    private var rightDownAt: Date?
    private var experimentalHoldEnabled = false
    private var lastExternalPID: pid_t?

    func start() {
        configureStatusItem()
        configureOverlayCallbacks()
        configureCommandPadCallbacks()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applicationActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        rememberExternalApp(NSWorkspace.shared.frontmostApplication)
    }

    private func configureStatusItem() {
        if let button = statusItem.button {
            button.title = "⌁T"
            button.toolTip = "TrackType Prototype"
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let start = NSMenuItem(title: "Start Swipe Input", action: #selector(startSwipeInput), keyEquivalent: "")
        start.target = self
        menu.addItem(start)

        let commands = NSMenuItem(title: "Start Command Pad", action: #selector(startCommandPad), keyEquivalent: "")
        commands.target = self
        menu.addItem(commands)

        let permission = NSMenuItem(title: "Request Accessibility Permission", action: #selector(requestAccessibility), keyEquivalent: "")
        permission.target = self
        menu.addItem(permission)

        let hold = NSMenuItem(title: "Experimental: Right-click Hold Trigger", action: #selector(toggleHoldTrigger), keyEquivalent: "")
        hold.target = self
        hold.state = experimentalHoldEnabled ? .on : .off
        menu.addItem(hold)

        menu.addItem(.separator())
        let about = NSMenuItem(title: "How to Use", action: #selector(showHelp), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let quit = NSMenuItem(title: "Quit TrackType", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func configureOverlayCallbacks() {
        overlay.onInsertText = { [weak self] text in
            guard let self else { return }
            self.injector.insert(text: text, into: self.priorTargetPID)
        }
        overlay.onBackspace = { [weak self] count in
            guard let self else { return }
            self.injector.backspace(count: count, into: self.priorTargetPID)
        }
        overlay.onClose = { [weak self] in
            self?.priorTargetPID = nil
        }
    }



    private func configureCommandPadCallbacks() {
        commandPad.onDirection = { [weak self] direction in
            self?.perform(direction: direction)
        }
        commandPad.onClose = { [weak self] in
            self?.priorTargetPID = nil
        }
    }

    @objc private func startCommandPad() {
        priorTargetPID = resolvedTargetPID()
        _ = requestAccessibilityIfNeeded(prompt: true)
        commandPad.show()
    }

    private func perform(direction: CommandDirection) {
        switch direction {
        case .up:
            injector.systemShortcut(keyCode: 0x7E, flags: [.maskControl])
        case .down:
            injector.systemShortcut(keyCode: 0x7D, flags: [.maskControl])
        case .right:
            injector.systemShortcut(keyCode: 0x30, flags: [.maskCommand])
        case .left:
            injector.systemShortcut(keyCode: 0x30, flags: [.maskCommand, .maskShift])
        case .upRight:
            injector.shortcut(keyCode: 0x08, flags: [.maskCommand], into: priorTargetPID) // C
        case .downRight:
            injector.shortcut(keyCode: 0x09, flags: [.maskCommand], into: priorTargetPID) // V
        case .downLeft:
            injector.shortcut(keyCode: 0x06, flags: [.maskCommand], into: priorTargetPID) // Z
        case .upLeft:
            injector.shortcut(keyCode: 0x06, flags: [.maskCommand, .maskShift], into: priorTargetPID)
        }
    }

    @objc private func applicationActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        rememberExternalApp(app)
    }

    private func rememberExternalApp(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        lastExternalPID = app.processIdentifier
    }

    private func resolvedTargetPID() -> pid_t? {
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID = app.processIdentifier
        }
        return lastExternalPID
    }

    @objc private func startSwipeInput() {
        priorTargetPID = resolvedTargetPID()
        _ = requestAccessibilityIfNeeded(prompt: true)
        overlay.show()
    }

    @objc private func requestAccessibility() {
        let trusted = requestAccessibilityIfNeeded(prompt: true)
        let alert = NSAlert()
        alert.messageText = trusted ? "Accessibility is enabled" : "Permission requested"
        alert.informativeText = trusted
            ? "TrackType can post generated text back to the app you were using."
            : "Open System Settings → Privacy & Security → Accessibility and enable TrackType (or the Terminal app if you launched with swift run)."
        alert.runModal()
    }

    private func requestAccessibilityIfNeeded(prompt: Bool) -> Bool {
        // Avoid the SDK's imported mutable global, which is not concurrency-safe
        // under Swift 6. This is the value of kAXTrustedCheckOptionPrompt.
        let key = "AXTrustedCheckOptionPrompt"
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    @objc private func toggleHoldTrigger() {
        experimentalHoldEnabled.toggle()
        if experimentalHoldEnabled { installHoldMonitors() } else { removeHoldMonitors() }
        rebuildMenu()
    }

    // This fallback uses NSEvent global monitors, so it cannot suppress the original contextual click.
    // It is intentionally marked experimental. The menu-bar launcher is the reliable path.
    private func installHoldMonitors() {
        guard rightMouseMonitor == nil else { return }
        rightMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.experimentalHoldEnabled else { return }
                self.rightDownAt = Date()
                self.holdTimer?.invalidate()
                self.holdTimer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.experimentalHoldEnabled, self.rightDownAt != nil else { return }
                        self.priorTargetPID = self.resolvedTargetPID()
                        _ = self.requestAccessibilityIfNeeded(prompt: true)
                        self.overlay.show()
                    }
                }
            }
        }
        rightMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.rightMouseUp]) { [weak self] _ in
            Task { @MainActor in
                self?.rightDownAt = nil
                self?.holdTimer?.invalidate()
                self?.holdTimer = nil
            }
        }
    }

    private func removeHoldMonitors() {
        if let m = rightMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = rightMouseUpMonitor { NSEvent.removeMonitor(m) }
        rightMouseMonitor = nil
        rightMouseUpMonitor = nil
        holdTimer?.invalidate()
        holdTimer = nil
        rightDownAt = nil
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "TrackType Prototype"
        alert.informativeText = "1. Focus a text field in another app.\n2. Click ⌁T in the menu bar → Start Swipe Input (or Start Command Pad).\n3. Glide one finger over the trackpad as if QWERTY were printed on it.\n4. Lift your finger to insert the best word + a space.\n5. Click another candidate at the top to replace the last word.\n6. Two-finger swipe left deletes the last inserted word.\n7. Click × to close the overlay.\n\nTip: Start with words like hello, world, quick, mouse, keyboard, trackpad, typing, window, search, copy, paste."
        alert.runModal()
    }

    @objc private func quit() {
        removeHoldMonitors()
        NSApp.terminate(nil)
    }
}
#endif
