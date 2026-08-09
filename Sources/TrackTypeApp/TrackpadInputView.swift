#if canImport(AppKit)
import AppKit
import TrackTypeCore

@MainActor
final class TrackpadInputView: NSView {
    var onWord: ((String) -> Void)?
    var onCandidate: ((String) -> Void)?
    var onTapKey: ((Character) -> Void)?
    var onTwoFingerLeft: (() -> Void)?
    var onClose: (() -> Void)?
    var accessibilityTrusted = false

    private let decoder: SwipeDecoder
    private let layout = QWERTYLayout()
    private var path: [TTPoint] = []
    private var candidates: [SwipeCandidate] = []
    private var activeTouches: [String: TTPoint] = [:]
    private var primaryID: String?
    private var multiTouchStartCentroid: TTPoint?
    private var maxTouchCount = 0
    private var candidateRects: [(String, NSRect)] = []
    private var closeRect: NSRect = .zero
    private var mousePathActive = false
    private var mousePathDragged = false
    private var clickTraceActive = false
    private var ignoreNextMouseUp = false
    private var commitMessage = ""

    init(frame frameRect: NSRect, decoder: SwipeDecoder) {
        self.decoder = decoder
        super.init(frame: frameRect)
        wantsRestingTouches = true
        allowedTouchTypes = [.indirect]
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor.black.withAlphaComponent(0.58).setFill()
        bounds.fill()

        let title = clickTraceActive
            ? "なぞり中 — 最後の文字をクリックして確定"
            : "TrackType — 最初の文字をクリック → なぞる → 最後の文字をクリック"
        drawCentered(title, y: bounds.maxY - 54, size: 22, weight: .semibold)
        drawCentered("クリックしたままドラッグして離してもOK • 元の入力欄のフォーカスは維持されます", y: bounds.maxY - 84, size: 13, weight: .regular)
        if !commitMessage.isEmpty {
            drawCentered(commitMessage, y: bounds.maxY - 112, size: 15, weight: .semibold)
        }

        drawCandidates()
        drawTrackpad()
        drawCloseButton()
        if !accessibilityTrusted {
            drawCentered("⚠ Accessibility permission is stale or unavailable — re-enable TrackType, then relaunch once", y: 24, size: 13, weight: .semibold)
        }
    }

    private var trackpadRect: NSRect {
        let w = min(bounds.width * 0.78, 900)
        let h = min(bounds.height * 0.52, 470)
        return NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2 - 40, width: w, height: h)
    }

    private func drawTrackpad() {
        let rect = trackpadRect
        let bg = NSBezierPath(roundedRect: rect, xRadius: 28, yRadius: 28)
        NSColor.windowBackgroundColor.withAlphaComponent(0.94).setFill()
        bg.fill()
        NSColor.white.withAlphaComponent(0.25).setStroke()
        bg.lineWidth = 2
        bg.stroke()

        let keyW = rect.width * 0.075
        let keyH = rect.height * 0.19
        for (char, p) in layout.positions.sorted(by: { String($0.key) < String($1.key) }) {
            let center = screenPoint(p)
            let keyRect = NSRect(x: center.x - keyW / 2, y: center.y - keyH / 2, width: keyW, height: keyH)
            let key = NSBezierPath(roundedRect: keyRect, xRadius: 10, yRadius: 10)
            NSColor.controlBackgroundColor.withAlphaComponent(0.88).setFill()
            key.fill()
            NSColor.labelColor.withAlphaComponent(0.18).setStroke()
            key.stroke()
            let label = String(char).uppercased()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 20, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), withAttributes: attrs)
        }

        if let first = path.first {
            let start = screenPoint(first)
            let marker = NSBezierPath(ovalIn: NSRect(x: start.x - 8, y: start.y - 8, width: 16, height: 16))
            NSColor.systemBlue.setFill()
            marker.fill()
        }

        if path.count > 1 {
            let bezier = NSBezierPath()
            bezier.move(to: screenPoint(path[0]))
            for p in path.dropFirst() { bezier.line(to: screenPoint(p)) }
            NSColor.systemBlue.withAlphaComponent(0.85).setStroke()
            bezier.lineWidth = 7
            bezier.lineCapStyle = .round
            bezier.lineJoinStyle = .round
            bezier.stroke()
        }
    }

    private func drawCandidates() {
        candidateRects.removeAll()
        guard !candidates.isEmpty else {
            drawCentered("Try: hello · world · quick · mouse · keyboard · trackpad · typing · window · search · copy · paste", y: bounds.maxY - 135, size: 15, weight: .regular)
            return
        }
        let top = candidates.prefix(5)
        let gap: CGFloat = 12
        let itemW: CGFloat = min(150, (bounds.width - 120 - gap * 4) / 5)
        let totalW = itemW * CGFloat(top.count) + gap * CGFloat(max(0, top.count - 1))
        var x = bounds.midX - totalW / 2
        let y = bounds.maxY - 170
        for (i, c) in top.enumerated() {
            let rect = NSRect(x: x, y: y, width: itemW, height: 48)
            let pill = NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16)
            (i == 0 ? NSColor.controlAccentColor.withAlphaComponent(0.82) : NSColor.windowBackgroundColor.withAlphaComponent(0.92)).setFill()
            pill.fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 17, weight: i == 0 ? .semibold : .medium),
                .foregroundColor: i == 0 ? NSColor.white : NSColor.labelColor
            ]
            let size = c.word.size(withAttributes: attrs)
            c.word.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
            candidateRects.append((c.word, rect))
            x += itemW + gap
        }
    }

    private func drawCloseButton() {
        closeRect = NSRect(x: bounds.maxX - 72, y: bounds.maxY - 72, width: 44, height: 44)
        let circle = NSBezierPath(ovalIn: closeRect)
        NSColor.windowBackgroundColor.withAlphaComponent(0.9).setFill()
        circle.fill()
        let text = "×"
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 26), .foregroundColor: NSColor.labelColor]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: closeRect.midX - size.width / 2, y: closeRect.midY - size.height / 2 + 1), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if closeRect.contains(point) {
            cancelMousePath()
            onClose?()
            return
        }
        for (word, rect) in candidateRects where rect.contains(point) {
            cancelMousePath()
            onCandidate?(word)
            return
        }
        guard trackpadRect.contains(point) else { return }

        if clickTraceActive {
            appendToPath(normalizedPoint(from: point))
            finishSingleFingerPath()
            clickTraceActive = false
            ignoreNextMouseUp = true
            path.removeAll()
            needsDisplay = true
            return
        }

        mousePathActive = true
        mousePathDragged = false
        path = [normalizedPoint(from: point)]
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard mousePathActive else { return }
        mousePathDragged = true
        let point = convert(event.locationInWindow, from: nil)
        appendToPath(normalizedPoint(from: point))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if ignoreNextMouseUp {
            ignoreNextMouseUp = false
            return
        }
        guard mousePathActive else { return }
        let point = convert(event.locationInWindow, from: nil)
        appendToPath(normalizedPoint(from: point))
        mousePathActive = false
        if mousePathDragged {
            finishSingleFingerPath()
            path.removeAll()
        } else {
            clickTraceActive = true
        }
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        guard clickTraceActive else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard trackpadRect.contains(point) else { return }
        appendToPath(normalizedPoint(from: point))
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose?() }
    }

    func setCommitMessage(_ message: String) {
        commitMessage = message
        needsDisplay = true
    }

    override func touchesBegan(with event: NSEvent) {
        cancelMousePath()
        refreshActiveTouches(event)
        maxTouchCount = max(maxTouchCount, activeTouches.count)
        if activeTouches.count == 1, let (id, p) = activeTouches.first {
            primaryID = id
            path = [p]
        } else if activeTouches.count >= 2 {
            multiTouchStartCentroid = centroid(activeTouches.values)
            path.removeAll()
            primaryID = nil
        }
        needsDisplay = true
    }

    override func touchesMoved(with event: NSEvent) {
        refreshActiveTouches(event)
        maxTouchCount = max(maxTouchCount, activeTouches.count)
        if activeTouches.count >= 2 {
            if multiTouchStartCentroid == nil { multiTouchStartCentroid = centroid(activeTouches.values) }
            path.removeAll()
            primaryID = nil
        } else if let id = primaryID, let p = activeTouches[id] {
            appendToPath(p)
        }
        needsDisplay = true
    }

    override func touchesEnded(with event: NSEvent) {
        let ended = event.touches(matching: .ended, in: self)
        let endedPoints = Dictionary(uniqueKeysWithValues: ended.map { (touchID($0), TTPoint(x: Double($0.normalizedPosition.x), y: Double($0.normalizedPosition.y))) })
        refreshActiveTouches(event)

        if activeTouches.isEmpty {
            if maxTouchCount >= 3 {
                onClose?()
            } else if maxTouchCount == 2, let start = multiTouchStartCentroid {
                let end = centroid(endedPoints.values)
                if end.x - start.x < -0.12 { onTwoFingerLeft?() }
            } else if !path.isEmpty {
                finishSingleFingerPath()
            }
            primaryID = nil
            multiTouchStartCentroid = nil
            maxTouchCount = 0
            path.removeAll()
        }
        needsDisplay = true
    }

    override func touchesCancelled(with event: NSEvent) {
        activeTouches.removeAll()
        cancelMousePath()
        primaryID = nil
        multiTouchStartCentroid = nil
        maxTouchCount = 0
        path.removeAll()
        needsDisplay = true
    }

    private func cancelMousePath() {
        mousePathActive = false
        mousePathDragged = false
        clickTraceActive = false
        ignoreNextMouseUp = false
        path.removeAll()
        needsDisplay = true
    }

    private func finishSingleFingerPath() {
        let traveled = zip(path, path.dropFirst()).reduce(0.0) { $0 + $1.0.distance(to: $1.1) }
        if traveled < 0.09, let p = path.first, let key = layout.nearestKey(to: p) {
            candidates = []
            onTapKey?(key)
            return
        }
        let decoded = decoder.decode(path, topK: 5)
        candidates = decoded
        commitMessage = ""
        if let best = decoded.first?.word { onWord?(best) }
    }

    private func appendToPath(_ point: TTPoint) {
        let clamped = TTPoint(x: min(max(point.x, 0), 1), y: min(max(point.y, 0), 1))
        if path.last?.distance(to: clamped) ?? 1 > 0.004 { path.append(clamped) }
    }

    private func normalizedPoint(from point: NSPoint) -> TTPoint {
        let rect = trackpadRect
        return TTPoint(
            x: Double((point.x - rect.minX) / rect.width),
            y: Double((point.y - rect.minY) / rect.height)
        )
    }

    private func refreshActiveTouches(_ event: NSEvent) {
        let touching = event.touches(matching: .touching, in: self)
        activeTouches = Dictionary(uniqueKeysWithValues: touching.map {
            (touchID($0), TTPoint(x: Double($0.normalizedPosition.x), y: Double($0.normalizedPosition.y)))
        })
    }

    private func touchID(_ touch: NSTouch) -> String { String(describing: touch.identity) }

    private func centroid<S: Sequence>(_ values: S) -> TTPoint where S.Element == TTPoint {
        let points = Array(values)
        guard !points.isEmpty else { return TTPoint(x: 0, y: 0) }
        return TTPoint(x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count))
    }

    private func screenPoint(_ p: TTPoint) -> NSPoint {
        let r = trackpadRect
        return NSPoint(x: r.minX + CGFloat(p.x) * r.width, y: r.minY + CGFloat(p.y) * r.height)
    }

    private func drawCentered(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor.white]
        let s = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - s.width / 2, y: y), withAttributes: attrs)
    }
}
#endif
