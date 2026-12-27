import Foundation

/// What the app knows about Live: its own articles and an explanation of every control
/// of Live's devices. Built into the app; only matching articles go to the language model.
public final class Knowledge {
    public struct Topic { public let title: String, terms: [String], text: String }
    public struct Control { let controls: [String], text: String, sure: Bool }
    public static let shared = Knowledge(topics: list("themen"), controls: devices())

    private let topics: [Topic]
    private let controls: [String: [Control]]
    private var index: [String: [(Int, Double)]] = [:]
    private var lengths: [Double] = []

    init(topics: [Topic], controls: [String: [Control]]) {
        self.controls = controls
        self.topics = topics + controls.sorted { $0.key < $1.key }.flatMap { d, groups in
            groups.map { g in
                let names = g.controls.map(Knowledge.name)
                return Topic(title: "\(d): \(names.prefix(8).joined(separator: ", "))", terms: [d] + names, text: (g.sure ? "" : "Erklärung unsicher. ") + g.text)
            }
        }
        for (i, t) in self.topics.enumerated() {
            var n: [String: Double] = [:]
            for w in Knowledge.words(t.text) { n[w, default: 0] += 1 }
            lengths.append(n.values.reduce(0, +))
            for w in Set(Knowledge.words(t.title)) { n[w, default: 0] += 4 }  // what an article is about
            for w in Set(Knowledge.words(t.terms.joined(separator: " "))) { n[w, default: 0] += 3 }
            for (w, c) in n { index[w, default: []].append((i, c)) }
        }
    }

    private static func read(_ name: String) -> Any? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"), let d = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: d)
    }
    private static func list(_ name: String) -> [Topic] {
        (read(name) as? [JSON] ?? []).compactMap { r in
            guard let t = r["title"] as? String, let x = r["text"] as? String else { return nil }
            return Topic(title: t, terms: r["terms"] as? [String] ?? [], text: x)
        }
    }
    private static func devices() -> [String: [Control]] {
        (read("regler") as? [String: [JSON]] ?? [:]).mapValues { $0.map { g in
            Control(controls: g["controls"] as? [String] ?? [], text: g["text"] as? String ?? "", sure: g["sure"] as? Bool ?? true)
        } }
    }

    /// "Ratio (1 : 1 .. inf : 1, default 4 : 1)" -> "Ratio"
    static func name(_ control: String) -> String {
        for mark in [" [", " ("] where control.hasSuffix(mark == " [" ? "]" : ")") {
            if let r = control.range(of: mark) { return String(control[..<r.lowerBound]) }
        }
        return control
    }

    func exactControl(_ query: String) -> String? {
        let key = Parser.key(query)
        for (device, groups) in controls where key.hasPrefix(Parser.key(device)) {
            for group in groups {
                for control in group.controls where Parser.key(device + Knowledge.name(control)) == key {
                    let note = group.sure ? "" : L("Hinweis: Erklärung unsicher. ", "Unverified explanation. ")
                    return device + " · " + control + "\n" + note + group.text
                }
            }
        }
        return nil
    }

    static func words(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.map { w in
            w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : String(w)
        }.filter { $0.count > 1 && !stop.contains($0) }
    }
    static let stop: Set = ["the", "and", "of", "to", "in", "is", "for", "on", "or", "with", "this", "how", "what", "live", "ableton", "der", "die", "das", "den", "dem", "und", "oder", "ein", "eine", "einen",
                            "ist", "im", "am", "an", "auf", "mit", "von", "zu", "zum", "zur", "wie", "wa", "was", "bei", "beim", "für", "es", "ich", "man", "du", "sich", "nicht", "wird", "macht"]

    /// BM25, the best articles of every phrase in turn.
    public func search(_ phrases: [String], each: Int = 5, limit: Int = 14) -> [Topic] {
        let mean: Double = max(1, lengths.reduce(0, +) / Double(max(1, lengths.count)))
        let lists = phrases.map { phrase -> [Int] in
            var score: [Int: Double] = [:]
            for w in Set(Knowledge.words(phrase)) {
                guard let posts = index[w] else { continue }
                let have = Double(posts.count), rest = Double(topics.count) - have
                let idf: Double = log(1 + (rest + 0.5) / (have + 0.5))
                for (i, c) in posts {
                    let size: Double = 0.5 + 0.5 * lengths[i] / mean
                    let gain: Double = c * 2.2 / (c + 1.2 * size)
                    score[i, default: 0] += idf * gain
                }
            }
            if !phrase.lowercased().contains("push") {  // Push articles repeat much of Live for the hardware
                for i in score.keys where topics[i].title.contains("Push") { score[i]! *= 0.5 }
            }
            let ranked = score.sorted { a, b in a.value == b.value ? a.key < b.key : a.value > b.value }
            return ranked.prefix(each).map { $0.key }
        }
        var out: [Int] = []
        for rank in 0..<each { for l in lists where rank < l.count && !out.contains(l[rank]) && out.count < limit { out.append(l[rank]) } }
        return out.map { topics[$0] }
    }

    public static func render(_ found: [Topic]) -> String { found.map { "## \($0.title)\n\($0.text)" }.joined(separator: "\n\n") }

    /// Exact controls of the devices named in the text; the first `explained` devices with what each control does.
    public func devices(in text: String, explained: Int = 0) -> String {
        let named = controls.keys.compactMap { d -> (Int, String)? in
            let pattern = "\\b" + d.lowercased().split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*") + "\\b"
            guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
            return (text.distance(from: text.startIndex, to: r.lowerBound), d)
        }.sorted { $0 < $1 }.map { $0.1 }
        return named.prefix(5).enumerated().map { n, d in
            "\(d): " + controls[d]!.compactMap { g -> String? in
                // EQ Eight's B side is silent in the normal stereo mode
                let c = g.controls.filter { !Knowledge.name($0).hasSuffix(" B") }
                if c.isEmpty { return nil }
                return c.joined(separator: "; ") + (n < explained ? " = \(g.text)" : "")
            }.joined(separator: n < explained ? "\n" : "; ")
        }.joined(separator: "\n\n")
    }
}
