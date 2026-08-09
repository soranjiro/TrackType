#if canImport(AppKit)
import AppKit
import TrackTypeCore

@MainActor
final class TrackpadOverlayController: NSObject {
    var onInsertText: ((String) -> Void)?
    var onBackspace: ((Int) -> Void)?
    var onClose: (() -> Void)?
    var accessibilityTrusted = false

    private let decoder: SwipeDecoder
    private var window: NSPanel?
    private weak var inputView: TrackpadInputView?
    private var lastCommitted = ""
    private var pendingCommitTimer: Timer?
    private var pendingWord: String?
    private let autoCommitDelay: TimeInterval = 0.5

    init(decoder: SwipeDecoder) {
        self.decoder = decoder
    }

    var isVisible: Bool { window != nil }

    func show() {
        guard window == nil else {
            window?.orderFrontRegardless()
            return
        }
        guard let screen = NSScreen.main else { return }
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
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
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true

        let view = TrackpadInputView(frame: NSRect(origin: .zero, size: screen.frame.size), decoder: decoder)
        inputView = view
        view.accessibilityTrusted = accessibilityTrusted
        view.onWord = { [weak self] word in self?.scheduleCommit(word: word) }
        view.onCandidate = { [weak self] word in self?.replaceLast(with: word) }
        view.onTapKey = { [weak self] char in
            guard let self else { return }
            self.cancelPendingCommit()
            self.lastCommitted = ""
            self.onInsertText?(String(char))
            self.inputView?.setCommitMessage("「\(char)」を入力しました")
        }
        view.onTwoFingerLeft = { [weak self] in self?.deleteLast() }
        view.onClose = { [weak self] in self?.close() }
        panel.contentView = view

        window = panel
        // Keep the destination app key so its text field retains the caret.
        // The nonactivating panel still receives mouse click-and-drag gestures.
        panel.orderFrontRegardless()
    }

    private func scheduleCommit(word: String) {
        guard !word.isEmpty else { return }
        cancelPendingCommit()
        pendingWord = word
        inputView?.setCommitMessage("最有力候補「\(word)」を0.5秒後に自動入力します…")
        pendingCommitTimer = Timer.scheduledTimer(withTimeInterval: autoCommitDelay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.pendingWord == word else { return }
                self.pendingCommitTimer = nil
                self.pendingWord = nil
                self.commitImmediately(word: word)
                self.inputView?.setCommitMessage("「\(word)」を入力しました")
            }
        }
    }

    private func commitImmediately(word: String) {
        lastCommitted = word + " "
        onInsertText?(lastCommitted)
    }

    private func replaceLast(with word: String) {
        guard !word.isEmpty else { return }
        if pendingWord != nil {
            cancelPendingCommit()
            commitImmediately(word: word)
            inputView?.setCommitMessage("「\(word)」を入力しました")
            return
        }
        if !lastCommitted.isEmpty { onBackspace?(lastCommitted.utf16.count) }
        lastCommitted = word + " "
        onInsertText?(lastCommitted)
        inputView?.setCommitMessage("「\(word)」に置き換えました")
    }

    private func deleteLast() {
        cancelPendingCommit()
        if !lastCommitted.isEmpty {
            onBackspace?(lastCommitted.utf16.count)
            lastCommitted = ""
        } else {
            onBackspace?(1)
        }
    }

    private func cancelPendingCommit() {
        pendingCommitTimer?.invalidate()
        pendingCommitTimer = nil
        pendingWord = nil
    }

    func close() {
        cancelPendingCommit()
        window?.orderOut(nil)
        window = nil
        inputView = nil
        lastCommitted = ""
        onClose?()
    }
}
#endif
