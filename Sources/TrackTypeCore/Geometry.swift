import Foundation

public struct TTPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static func +(lhs: TTPoint, rhs: TTPoint) -> TTPoint {
        TTPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func -(lhs: TTPoint, rhs: TTPoint) -> TTPoint {
        TTPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func *(lhs: TTPoint, rhs: Double) -> TTPoint {
        TTPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public func distance(to other: TTPoint) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

public enum Polyline {
    public static func resample(_ points: [TTPoint], count: Int) -> [TTPoint] {
        guard count > 1, points.count > 1 else { return points }
        let distances = zip(points, points.dropFirst()).map { $0.distance(to: $1) }
        let total = distances.reduce(0, +)
        guard total > 1e-9 else { return Array(repeating: points[0], count: count) }

        var cumulative = [0.0]
        for d in distances { cumulative.append(cumulative.last! + d) }

        var result: [TTPoint] = []
        result.reserveCapacity(count)
        var segment = 0
        for i in 0..<count {
            let target = total * Double(i) / Double(count - 1)
            while segment + 1 < cumulative.count - 1 && cumulative[segment + 1] < target {
                segment += 1
            }
            let a = points[segment]
            let b = points[min(segment + 1, points.count - 1)]
            let start = cumulative[segment]
            let end = cumulative[min(segment + 1, cumulative.count - 1)]
            let t = end > start ? (target - start) / (end - start) : 0
            result.append(a + (b - a) * t)
        }
        return result
    }
}
