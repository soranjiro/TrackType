#if canImport(AppKit)
import AppKit
import TrackTypeCore

@MainActor
final class CommandPadController {
    var onDirection: ((CommandDirection) -> Void)?
    var onClose: (() -> Void)?
    private var window: NSPanel?

    func show() {
        guard window == nil, let screen = NSScreen.main else { return }
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false

        let view = CommandPadView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.onDirection = { [weak self] direction in self?.onDirection?(direction) }
        view.onClose = { [weak self] in self?.close() }
        panel.contentView = view
        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
    }

    func close() {
        window?.orderOut(nil)
        window = nil
        onClose?()
    }
}

@MainActor
private final class CommandPadView: NSView {
    var onDirection: ((CommandDirection) -> Void)?
    var onClose: (() -> Void)?
    private var startPoint: TTPoint?
    private var currentPoint: TTPoint?
    private var maxTouchCount = 0
    private let radial = HoldRadialGesture()
    private var closeRect: NSRect = .zero

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsRestingTouches = true
        allowedTouchTypes = [.indirect]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let full = NSBezierPath(rect: bounds)
        NSColor.black.withAlphaComponent(0.64).setFill()
        full.fill()

        drawCentered("TrackType Command Pad", y: bounds.maxY - 64, size: 24, weight: .semibold)
        drawCentered("Touch anywhere, swipe in a direction, then lift", y: bounds.maxY - 94, size: 14, weight: .regular)

        let cx = bounds.midX, cy = bounds.midY - 20
        let items: [(String, CGFloat, CGFloat)] = [
            ("Mission Control\n⌃↑", 0, 190),
            ("App Exposé\n⌃↓", 0, -190),
            ("Previous App\n⇧⌘⇥", -260, 0),
            ("Next App\n⌘⇥", 260, 0),
            ("Redo\n⇧⌘Z", -195, 145),
            ("Copy\n⌘C", 195, 145),
            ("Undo\n⌘Z", -195, -145),
            ("Paste\n⌘V", 195, -145)
        ]
        for (label, dx, dy) in items {
            let rect = NSRect(x: cx + dx - 82, y: cy + dy - 34, width: 164, height: 68)
            let pill = NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18)
            NSColor.windowBackgroundColor.withAlphaComponent(0.92).setFill()
            pill.fill()
            drawMultilineCentered(label, rect: rect)
        }

        if let startPoint, let currentPoint {
            let a = screenPoint(startPoint)
            let b = screenPoint(currentPoint)
            let line = NSBezierPath()
            line.move(to: a)
            line.line(to: b)
            NSColor.controlAccentColor.setStroke()
            line.lineWidth = 8
            line.lineCapStyle = .round
            line.stroke()
        }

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
        if closeRect.contains(point) { onClose?() }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose?() }
    }

    override func touchesBegan(with event: NSEvent) {
        let touches = event.touches(matching: .touching, in: self)
        maxTouchCount = max(maxTouchCount, touches.count)
        if touches.count == 1, let t = touches.first {
            let p = point(t)
            startPoint = p
            currentPoint = p
        }
        needsDisplay = true
    }

    override func touchesMoved(with event: NSEvent) {
        let touches = event.touches(matching: .touching, in: self)
        maxTouchCount = max(maxTouchCount, touches.count)
        if touches.count == 1, let t = touches.first { currentPoint = point(t) }
        needsDisplay = true
    }

    override func touchesEnded(with event: NSEvent) {
        let touching = event.touches(matching: .touching, in: self)
        guard touching.isEmpty else { return }
        if maxTouchCount >= 3 {
            onClose?()
        } else if let a = startPoint, let b = currentPoint, let direction = radial.direction(start: a, end: b) {
            onDirection?(direction)
        }
        startPoint = nil
        currentPoint = nil
        maxTouchCount = 0
        needsDisplay = true
    }

    override func touchesCancelled(with event: NSEvent) {
        startPoint = nil
        currentPoint = nil
        maxTouchCount = 0
        needsDisplay = true
    }

    private func point(_ t: NSTouch) -> TTPoint {
        TTPoint(x: Double(t.normalizedPosition.x), y: Double(t.normalizedPosition.y))
    }

    private func screenPoint(_ p: TTPoint) -> NSPoint {
        NSPoint(x: CGFloat(p.x) * bounds.width, y: CGFloat(p.y) * bounds.height)
    }

    private func drawCentered(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor.white]
        let s = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - s.width / 2, y: y), withAttributes: attrs)
    }

    private func drawMultilineCentered(_ text: String, rect: NSRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let size = s.boundingRect(with: rect.size, options: [.usesLineFragmentOrigin]).size
        s.draw(in: NSRect(x: rect.minX, y: rect.midY - size.height / 2, width: rect.width, height: size.height))
    }
}
#endif
