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
    private var shortcutMonitor: Any?
    private var lastExternalPID: pid_t?

    func start() {
        configureStatusItem()
        configureOverlayCallbacks()
        configureCommandPadCallbacks()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applicationActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        rememberExternalApp(NSWorkspace.shared.frontmostApplication)
        installShortcutMonitor()
        if CommandLine.arguments.contains("--show-swipe") {
            // UI smoke-test hook used by BuildAndRun.command --show-swipe.
            // Delay one run-loop turn so the external frontmost app is captured.
            DispatchQueue.main.async { [weak self] in self?.startSwipeInput() }
        }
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

        let shortcut = NSMenuItem(title: "Shortcut: ⌃⌥Space", action: nil, keyEquivalent: "")
        shortcut.isEnabled = false
        menu.addItem(shortcut)

        let commands = NSMenuItem(title: "Start Command Pad", action: #selector(startCommandPad), keyEquivalent: "")
        commands.target = self
        menu.addItem(commands)

        let permissionTitle = AXIsProcessTrusted() ? "Accessibility: Enabled" : "Accessibility: Open Settings…"
        let permission = NSMenuItem(title: permissionTitle, action: #selector(requestAccessibility), keyEquivalent: "")
        permission.target = self
        menu.addItem(permission)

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
            self?.injector.clearPreparedTarget()
        }
    }



    private func configureCommandPadCallbacks() {
        commandPad.onDirection = { [weak self] direction in
            self?.perform(direction: direction)
        }
        commandPad.onClose = { [weak self] in
            self?.priorTargetPID = nil
            self?.injector.clearPreparedTarget()
        }
    }

    @objc private func startCommandPad() {
        priorTargetPID = resolvedTargetPID()
        injector.prepareTarget(priorTargetPID)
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
        if let override = targetPIDOverride { return override }
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID = app.processIdentifier
        }
        return lastExternalPID
    }

    private var targetPIDOverride: pid_t? {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--target-pid"),
              arguments.indices.contains(flag + 1),
              let value = Int32(arguments[flag + 1]),
              value > 0
        else { return nil }
        return value
    }

    @objc private func startSwipeInput() {
        if overlay.isVisible {
            overlay.close()
            return
        }
        priorTargetPID = resolvedTargetPID()
        injector.prepareTarget(priorTargetPID)
        overlay.accessibilityTrusted = AXIsProcessTrusted()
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

    private func installShortcutMonitor() {
        guard shortcutMonitor == nil else { return }
        shortcutMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 49,
                  !event.isARepeat,
                  flags.contains(.control),
                  flags.contains(.option),
                  !flags.contains(.command),
                  !flags.contains(.shift)
            else { return }
            Task { @MainActor in
                guard let self else { return }
                if self.overlay.isVisible {
                    self.overlay.close()
                    return
                }
                self.priorTargetPID = self.resolvedTargetPID()
                self.injector.prepareTarget(self.priorTargetPID)
                self.overlay.accessibilityTrusted = AXIsProcessTrusted()
                self.overlay.show()
            }
        }
    }

    private func removeShortcutMonitor() {
        if let shortcutMonitor { NSEvent.removeMonitor(shortcutMonitor) }
        shortcutMonitor = nil
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "TrackType Prototype"
        alert.informativeText = "1. Focus a text field in another app.\n2. Press Control–Option–Space. The original field keeps its input focus.\n3. Move the pointer to the first letter on the displayed QWERTY map and click once.\n4. Move across the letters without holding the click.\n5. Click the final letter. The best candidate is inserted automatically after 0.5 seconds.\n\nClick-and-drag from the first letter to the last also works. Click a candidate to insert it immediately. Press Control–Option–Space again, or click ×, to close.\n\nTip: To enter ‘he’, click H, move to E, then click E."
        alert.runModal()
    }

    @objc private func quit() {
        removeShortcutMonitor()
        NSApp.terminate(nil)
    }
}
#endif
