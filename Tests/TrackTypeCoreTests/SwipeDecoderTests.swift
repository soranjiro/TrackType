import Foundation
import TrackTypeCore

enum TestFailure: Error {
    case failed(String)
}

func check(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String) throws {
    guard condition() else { throw TestFailure.failed(message()) }
}

func addDeterministicNoise(_ points: [TTPoint], amplitude: Double) -> [TTPoint] {
    points.enumerated().map { i, p in
        let dx = sin(Double(i) * 1.7) * amplitude
        let dy = cos(Double(i) * 1.3) * amplitude
        return TTPoint(x: min(1, max(0, p.x + dx)), y: min(1, max(0, p.y + dy)))
    }
}

func noisyPath(_ points: [TTPoint], seed: UInt64, amplitude: Double) -> [TTPoint] {
    var state = seed &+ 0x9E3779B97F4A7C15
    func rand() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    return points.map { p in
        let dx = (rand() * 2 - 1) * amplitude
        let dy = (rand() * 2 - 1) * amplitude
        return TTPoint(x: min(1, max(0, p.x + dx)), y: min(1, max(0, p.y + dy)))
    }
}

func testKnownWordsDecode() throws {
    let lexicon = ["hello", "help", "world", "word", "quick", "trackpad", "keyboard", "mouse", "typing", "good", "god"].enumerated().map {
        LexiconEntry($0.element, 1.0 - Double($0.offset) * 0.01)
    }
    let decoder = SwipeDecoder(lexicon: lexicon)
    let layout = QWERTYLayout()

    for word in ["hello", "world", "quick", "trackpad", "keyboard", "mouse", "typing"] {
        let noisy = addDeterministicNoise(layout.path(for: word), amplitude: 0.010)
        let candidates = decoder.decode(noisy, topK: 3)
        try check(candidates.first?.word == word, "Failed for \(word): \(candidates)")
    }
}

func testNoiseToleranceTopThree() throws {
    let words = ["hello", "world", "quick", "trackpad", "keyboard", "mouse", "typing", "search", "window", "copy", "paste"]
    let decoder = SwipeDecoder(lexicon: words.map { LexiconEntry($0) })
    let layout = QWERTYLayout()
    var top3Hits = 0
    var total = 0
    for (index, word) in words.enumerated() {
        for variant in 0..<8 {
            let path = noisyPath(layout.path(for: word), seed: UInt64(index * 100 + variant), amplitude: 0.020)
            let top = decoder.decode(path, topK: 3).map(\.word)
            if top.contains(word) { top3Hits += 1 }
            total += 1
        }
    }
    try check(Double(top3Hits) / Double(total) >= 0.90, "Top-three hit rate was \(Double(top3Hits) / Double(total))")
}

func testRadialDirections() throws {
    let g = HoldRadialGesture()
    let c = TTPoint(x: 0.5, y: 0.5)
    try check(g.direction(start: c, end: TTPoint(x: 0.5, y: 0.8)) == .up, "Expected up")
    try check(g.direction(start: c, end: TTPoint(x: 0.8, y: 0.5)) == .right, "Expected right")
    try check(g.direction(start: c, end: TTPoint(x: 0.2, y: 0.2)) == .downLeft, "Expected down-left")
    try check(g.direction(start: c, end: TTPoint(x: 0.51, y: 0.51)) == nil, "Expected no direction for a short gesture")
}

do {
    try testKnownWordsDecode()
    try testNoiseToleranceTopThree()
    try testRadialDirections()
    print("All TrackTypeCore decoder tests passed.")
} catch {
    fatalError("TrackTypeCore tests failed: \(error)")
}
