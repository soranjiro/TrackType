#if canImport(AppKit)
import AppKit
import TrackTypeCore

@MainActor
final class TrackpadOverlayController: NSObject {
    var onInsertText: ((String) -> Void)?
    var onBackspace: ((Int) -> Void)?
    var onClose: (() -> Void)?

    private let decoder: SwipeDecoder
    private var window: NSPanel?
    private var lastCommitted = ""

    init(decoder: SwipeDecoder) {
        self.decoder = decoder
    }

    func show() {
        guard window == nil else {
            window?.makeKeyAndOrderFront(nil)
            return
        }
        guard let screen = NSScreen.main else { return }
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.ignoresMouseEvents = false

        let view = TrackpadInputView(frame: NSRect(origin: .zero, size: screen.frame.size), decoder: decoder)
        view.onWord = { [weak self] word in self?.commit(word: word) }
        view.onCandidate = { [weak self] word in self?.replaceLast(with: word) }
        view.onTapKey = { [weak self] char in
            self?.lastCommitted = ""
            self?.onInsertText?(String(char))
        }
        view.onTwoFingerLeft = { [weak self] in self?.deleteLast() }
        view.onClose = { [weak self] in self?.close() }
        panel.contentView = view

        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
    }

    private func commit(word: String) {
        guard !word.isEmpty else { return }
        lastCommitted = word + " "
        onInsertText?(lastCommitted)
    }

    private func replaceLast(with word: String) {
        guard !word.isEmpty else { return }
        if !lastCommitted.isEmpty { onBackspace?(lastCommitted.utf16.count) }
        lastCommitted = word + " "
        onInsertText?(lastCommitted)
    }

    private func deleteLast() {
        if !lastCommitted.isEmpty {
            onBackspace?(lastCommitted.utf16.count)
            lastCommitted = ""
        } else {
            onBackspace?(1)
        }
    }

    func close() {
        window?.orderOut(nil)
        window = nil
        lastCommitted = ""
        onClose?()
    }
}
#endif
