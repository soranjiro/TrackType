#if canImport(AppKit)
import Foundation
import TrackTypeCore

enum LexiconLoader {
    static func makeLexicon() -> [LexiconEntry] {
        var result = DefaultLexicon.words
        var seen = Set(result.map(\.word))
        for url in candidateURLs() {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in text.split(whereSeparator: \.isNewline) {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard trimmed.count >= 2,
                      trimmed.count <= 24,
                      trimmed.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "'") }),
                      seen.insert(trimmed).inserted else { continue }
                result.append(LexiconEntry(trimmed, 0.55))
            }
        }
        return result
    }

    private static func candidateURLs() -> [URL] {
        var urls: [URL] = []
        if let resource = Bundle.main.resourceURL {
            urls.append(resource.appendingPathComponent("CustomWords.txt"))
        }
        urls.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("CustomWords.txt"))
        return urls
    }
}
#endif
