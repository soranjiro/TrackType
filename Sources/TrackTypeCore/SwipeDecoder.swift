import Foundation

public struct SwipeCandidate: Equatable, Sendable {
    public let word: String
    public let score: Double
}

public final class SwipeDecoder: @unchecked Sendable {
    public let layout: QWERTYLayout
    public var lexicon: [LexiconEntry]
    private let sampleCount: Int

    public init(layout: QWERTYLayout = QWERTYLayout(), lexicon: [LexiconEntry] = DefaultLexicon.words, sampleCount: Int = 48) {
        self.layout = layout
        self.lexicon = lexicon.filter { $0.word.count >= 2 }
        self.sampleCount = sampleCount
    }

    public func decode(_ rawPoints: [TTPoint], topK: Int = 5) -> [SwipeCandidate] {
        guard rawPoints.count >= 2 else { return [] }
        let input = Polyline.resample(rawPoints, count: sampleCount)
        guard let first = input.first, let last = input.last else { return [] }

        let inputSequence = collapsedNearestSequence(rawPoints)
        var scored: [SwipeCandidate] = []
        scored.reserveCapacity(lexicon.count)

        for entry in lexicon {
            let idealRaw = layout.path(for: entry.word)
            guard idealRaw.count >= 2 else { continue }
            let ideal = Polyline.resample(idealRaw, count: sampleCount)

            var shape = 0.0
            for i in 0..<sampleCount {
                let d = input[i].distance(to: ideal[i])
                shape += d * d
            }
            shape /= Double(sampleCount)

            let endpoint = (first.distance(to: ideal[0]) + last.distance(to: ideal[sampleCount - 1])) * 0.45
            let targetSequence = collapse(Array(entry.word))
            let edit = normalizedEditDistance(inputSequence, targetSequence) * 0.055
            let lengthPenalty = abs(Double(entry.word.count - inputSequence.count)) * 0.004
            let frequencyBonus = entry.weight * 0.010
            let score = shape + endpoint + edit + lengthPenalty - frequencyBonus
            scored.append(SwipeCandidate(word: entry.word, score: score))
        }

        return scored.sorted { a, b in
            if abs(a.score - b.score) < 1e-12 { return a.word < b.word }
            return a.score < b.score
        }.prefix(max(1, topK)).map { $0 }
    }

    private func collapsedNearestSequence(_ points: [TTPoint]) -> [Character] {
        collapse(points.compactMap { layout.nearestKey(to: $0) })
    }

    private func collapse(_ chars: [Character]) -> [Character] {
        var result: [Character] = []
        for c in chars where result.last != c { result.append(c) }
        return result
    }

    private func normalizedEditDistance(_ a: [Character], _ b: [Character]) -> Double {
        if a.isEmpty && b.isEmpty { return 0 }
        let n = a.count, m = b.count
        var prev = Array(0...m)
        var curr = Array(repeating: 0, count: m + 1)
        for i in 1...n {
            curr[0] = i
            for j in 1...m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return Double(prev[m]) / Double(max(1, max(n, m)))
    }
}
