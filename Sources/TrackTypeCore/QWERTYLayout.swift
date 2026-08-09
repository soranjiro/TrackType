import Foundation

public struct QWERTYLayout: Sendable {
    public let positions: [Character: TTPoint]

    public init() {
        var p: [Character: TTPoint] = [:]
        let rows: [(String, Double, Double)] = [
            ("qwertyuiop", 0.08, 0.76),
            ("asdfghjkl", 0.13, 0.50),
            ("zxcvbnm", 0.20, 0.24)
        ]
        for (letters, startX, y) in rows {
            let chars = Array(letters)
            let usable = 0.84
            let step = chars.count > 1 ? usable / Double(chars.count - 1) : 0
            for (i, c) in chars.enumerated() {
                p[c] = TTPoint(x: startX + Double(i) * step, y: y)
            }
        }
        positions = p
    }

    public func point(for character: Character) -> TTPoint? {
        positions[Character(String(character).lowercased())]
    }

    public func path(for word: String) -> [TTPoint] {
        let letters = Array(word.lowercased()).compactMap { positions[$0] }
        guard letters.count > 1 else { return letters }
        var path: [TTPoint] = [letters[0]]
        for i in 1..<letters.count {
            let a = letters[i - 1]
            let b = letters[i]
            if a.distance(to: b) < 1e-6 {
                // Repeated letters are geometrically ambiguous. Add only a tiny dwell loop;
                // the decoder also uses lexical frequency and endpoint evidence.
                path.append(TTPoint(x: min(1, a.x + 0.018), y: a.y))
                path.append(a)
                continue
            }
            for j in 1...6 {
                let t = Double(j) / 6.0
                path.append(a + (b - a) * t)
            }
        }
        return path
    }

    public func nearestKey(to point: TTPoint) -> Character? {
        positions.min(by: { $0.value.distance(to: point) < $1.value.distance(to: point) })?.key
    }
}
