#if canImport(AppKit)
import Foundation
import CoreGraphics
import ApplicationServices

@MainActor
final class EventInjector {
    private var preparedPID: pid_t?
    private var preparedElement: AXUIElement?

    func prepareTarget(_ pid: pid_t?) {
        preparedPID = pid
        preparedElement = pid.flatMap { $0 > 0 ? focusedElement(in: $0) : nil }
    }

    func clearPreparedTarget() {
        preparedPID = nil
        preparedElement = nil
    }

    func insert(text: String, into pid: pid_t?) {
        guard !text.isEmpty else { return }
        if let pid, pid > 0, replaceSelectedText(text, in: pid) { return }
        let target = pid ?? 0
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let units = Array(text.utf16)
        units.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
                down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: base)
                post(down, to: target)
            }
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                up.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: base)
                post(up, to: target)
            }
        }
    }

    func shortcut(keyCode: CGKeyCode, flags: CGEventFlags, into pid: pid_t?) {
        let target = pid ?? 0
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) {
            down.flags = flags
            post(down, to: target)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            up.flags = flags
            post(up, to: target)
        }
    }

    func systemShortcut(keyCode: CGKeyCode, flags: CGEventFlags) {
        shortcut(keyCode: keyCode, flags: flags, into: nil)
    }

    func backspace(count: Int, into pid: pid_t?) {
        guard count > 0 else { return }
        if let pid, pid > 0, deleteBackward(count: count, in: pid) { return }
        let target = pid ?? 0
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        for _ in 0..<count {
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0x33, keyDown: true) { post(down, to: target) }
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0x33, keyDown: false) { post(up, to: target) }
        }
    }

    private func post(_ event: CGEvent, to pid: pid_t) {
        if pid > 0 {
            event.postToPid(pid)
        } else {
            event.post(tap: .cghidEventTap)
        }
    }

    /// Inserts through the target application's focused accessibility element.
    /// This is more reliable than `postToPid` for Unicode text on recent macOS
    /// versions, especially while TrackType's overlay is the active window.
    private func replaceSelectedText(_ text: String, in pid: pid_t) -> Bool {
        guard let element = targetElement(in: pid) else { return false }
        let result = AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            text as CFString
        )
        return result == .success
    }

    private func deleteBackward(count: Int, in pid: pid_t) -> Bool {
        guard let element = targetElement(in: pid) else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            &value
        ) == .success,
        let value,
        CFGetTypeID(value) == AXValueGetTypeID()
        else { return false }

        let axValue = unsafeDowncast(value, to: AXValue.self)
        guard AXValueGetType(axValue) == .cfRange else { return false }
        var range = CFRange()
        guard AXValueGetValue(axValue, .cfRange, &range) else { return false }

        let available = max(0, range.location)
        let removeBefore = min(count, available)
        var replacementRange = CFRange(
            location: available - removeBefore,
            length: removeBefore + max(0, range.length)
        )
        guard let replacementValue = AXValueCreate(.cfRange, &replacementRange),
              AXUIElementSetAttributeValue(
                element,
                kAXSelectedTextRangeAttribute as CFString,
                replacementValue
              ) == .success
        else { return false }

        return AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            "" as CFString
        ) == .success
    }

    private func focusedElement(in pid: pid_t) -> AXUIElement? {
        let application = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            application,
            kAXFocusedUIElementAttribute as CFString,
            &value
        ) == .success,
        let value,
        CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private func targetElement(in pid: pid_t) -> AXUIElement? {
        if preparedPID == pid, let preparedElement { return preparedElement }
        return focusedElement(in: pid)
    }
}
#endif
