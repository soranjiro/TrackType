#if canImport(AppKit)
import Foundation
import CoreGraphics

@MainActor
final class EventInjector {
    func insert(text: String, into pid: pid_t?) {
        guard !text.isEmpty else { return }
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
}
#endif
