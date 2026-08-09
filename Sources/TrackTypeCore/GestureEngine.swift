import Foundation

public enum CommandDirection: String, Equatable, Sendable {
    case up, down, left, right, upLeft, upRight, downLeft, downRight
}

public struct HoldRadialGesture: Sendable {
    public var holdThreshold: TimeInterval = 0.28
    public var deadZone: Double = 0.08

    public init() {}

    public func direction(start: TTPoint, end: TTPoint) -> CommandDirection? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let r = hypot(dx, dy)
        guard r >= deadZone else { return nil }
        let angle = atan2(dy, dx) * 180 / .pi
        switch angle {
        case -22.5..<22.5: return .right
        case 22.5..<67.5: return .upRight
        case 67.5..<112.5: return .up
        case 112.5..<157.5: return .upLeft
        case 157.5...180, -180 ..< -157.5: return .left
        case -157.5 ..< -112.5: return .downLeft
        case -112.5 ..< -67.5: return .down
        default: return .downRight
        }
    }
}
