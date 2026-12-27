import Foundation

/// Sentences the AI has understood once, so that next time they run at once and without it.
/// "Mach den Bass etwas leiser" is kept as "mach ⟨0⟩ etwas leiser" and then also works for other tracks.
/// Only kept: actions that mean the same in every state of the set. Never kept: anything that deletes, records or is up to taste.
final class Habits {
    struct Habit: Codable { var actions: Data, set: String?, used: Int }
    private var all: [String: Habit] = [:], newest: String?
    private let file: URL?

    static let safe: Set<String> = ["mute", "unmute", "solo", "unsolo", "arm", "disarm", "volume", "pan", "send", "route", "color", "create_track", "select_track", "device_on", "device_off",
                                    "play", "stop", "goto", "loop", "metronome", "tempo", "quantize", "transpose", "clip_gain", "monitor", "channel", "overdub", "capture", "record_quantize",
                                    "insert_device", "view", "group_tracks", "split_pads", "split_outputs", "fire_scene", "stop_clips", "signature", "scale", "next_marker", "prev_marker", "levels", "undo", "redo"]
    /// In these the only number of a sentence can be exchanged; "bars 9 to 12" elsewhere has to be worked out.
    static let numbers: [String: [String]] = ["volume": ["db", "change_db"], "pan": ["number"], "tempo": ["number"], "send": ["db", "change_db"], "clip_gain": ["db", "change_db"]]
    /// Words that point to something said or selected before.
    static let pointing = #"\b(es|ihn|ihm|ihr|sie|das|dies\w*|den|dem|beide\w*|alle anderen|andere\w*|auch|noch|wieder|nochmal|dazu|davon|damit|darauf|drauf|hier|dort|gleiche\w*|selbe\w*|letzte\w*|neue\w*|it|them|this|that|these|those|both|other|others|also|again|too|here|there|same|last|new)$|\b(es|ihn|ihm|beide\w*|dies\w*|auch|wieder|nochmal|dazu|davon|damit|darauf|drauf|hier|dort|gleiche\w*|selbe\w*|it|them|this|that|both|also|again|here|there|same)\b"#

    init(file: URL? = Habits.standard) {
        self.file = file
        if let file, let d = try? Data(contentsOf: file), let l = try? JSONDecoder().decode([String: Habit].self, from: d) { all = l }
    }

    /// Not in tests with a simulated set, unless they name a file of their own.
    static var standard: URL? {
        let env = ProcessInfo.processInfo.environment
        if let own = env["GROOVEPILOT_LEARNED"] { return URL(fileURLWithPath: own) }
        return env["GROOVEPILOT_INFO"] == nil ? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/GroovePilot/learned.json") : nil
    }

    private struct Read { var key: String, literal: String, ids: [String], numbers: [String] }

    /// The sentence with its tracks and numbers taken out.
    private func read(_ text: String, _ st: JSON) -> Read {
        var s = " " + Parser.clean(text) + " "
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let literal = s
        let tracks = (st["tracks"] as? [JSON] ?? []).compactMap { t in (t["id"] as? String).flatMap { i in (t["name"] as? String).map { (i, Parser.clean($0)) } } }
        var found: [(String, Int)] = []
        for (id, name) in tracks.sorted(by: { $0.1.count > $1.1.count }) where name.count > 1 && Int(name) == nil && tracks.filter({ $0.1 == name }).count == 1 {
            guard let r = s.range(of: " \(name) ") else { continue }
            found.append((id, 0)); s.replaceSubrange(r, with: " ⟨\(id)⟩ ")
        }
        // numbered in the order of the sentence
        var ids: [String] = []
        while let r = s.range(of: #"⟨[^#⟩]+⟩"#, options: .regularExpression) {
            ids.append(String(s[r].dropFirst().dropLast())); s.replaceSubrange(r, with: "⟨#\(ids.count - 1)⟩")
        }
        let n = matches(#"(?<= )-?\d+(\.\d+)?(?= )"#, s)
        s = s.replacingOccurrences(of: #" (die|der|das|den|dem|des|the|spur|track|mir|doch|einfach|gerne?) (?=⟨)"#, with: " ", options: .regularExpression)
        return Read(key: s.trimmingCharacters(in: .whitespaces), literal: literal.trimmingCharacters(in: .whitespaces), ids: ids, numbers: n)
    }

    private func matches(_ p: String, _ s: String) -> [String] {
        (try? NSRegularExpression(pattern: p))?.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } } ?? []
    }

    private func names(_ st: JSON) -> String { (st["tracks"] as? [JSON] ?? []).map { "\($0["id"] ?? "")=\($0["name"] ?? "")" }.joined(separator: "\n") }

    func actions(for text: String, _ st: JSON) -> [JSON]? {
        let r = read(text, st)
        for key in [r.key.replacingOccurrences(of: r.numbers.count == 1 ? " \(r.numbers[0]) " : "\u{0}", with: " ⟨n⟩ "), r.key, "=" + r.literal] {
            guard var h = all[key], let list = (try? JSONSerialization.jsonObject(with: h.actions)) as? [JSON] else { continue }
            if let set = h.set, set != names(st) { continue }
            h.used += 1; all[key] = h
            newest = key
            return list.map { a in
                var a = a
                a["tracks"] = (a["tracks"] as? [String])?.map { t in t.hasPrefix("#") ? r.ids[Int(t.dropFirst())!] : t }
                for (k, v) in a { if v as? String == "⟨n⟩" { a[k] = Double(r.numbers[0]) } else if v as? String == "⟨-n⟩" { a[k] = -(Double(r.numbers[0]) ?? 0) } }
                return a
            }
        }
        return nil
    }

    /// Called after the actions have worked.
    func learn(_ text: String, _ actions: [JSON], _ st: JSON) {
        newest = nil
        let r = read(text, st)
        guard !actions.isEmpty, actions.count <= 6, text.count < 160, !Assistant.isQuestion(text), r.literal.range(of: Habits.pointing, options: .regularExpression) == nil,
              actions.allSatisfy({ Habits.safe.contains($0["op"] as? String ?? "") }) else { return }
        var key = r.key, general = true, list: [JSON] = []
        for a in actions {
            var a = a
            if let t = a["tracks"] as? [Any] {
                a["tracks"] = t.map { x -> String in
                    let x = "\(x)"
                    if x.hasPrefix("N") || x == "M" { return x }
                    if let i = r.ids.firstIndex(of: x) { return "#\(i)" }
                    general = false  // the track was meant by another word ("the vocals"): only right for exactly these tracks
                    return x
                }
            }
            // a track named as the target of a route is part of the text
            if let n = a["name"] as? String, a["op"] as? String == "route" || a["op"] as? String == "sidechain", r.ids.contains(where: { id in (st["tracks"] as? [JSON] ?? []).contains { $0["id"] as? String == id && $0["name"] as? String == n } }) { general = false }
            list.append(a)
        }
        // every track of the sentence must have found its place, or it means more than the actions show
        let used = Set(list.flatMap { $0["tracks"] as? [String] ?? [] })
        if !(0..<r.ids.count).allSatisfy({ used.contains("#\($0)") }) { general = false }
        if general, r.numbers.count == 1, list.count == 1, let v = Double(r.numbers[0]), v != 0, let fields = Habits.numbers[list[0]["op"] as? String ?? ""] {
            for f in fields {
                guard let x = (list[0][f] as? NSNumber)?.doubleValue, abs(x) == abs(v) else { continue }
                list[0][f] = x == v ? "⟨n⟩" : "⟨-n⟩"
                key = key.replacingOccurrences(of: " \(r.numbers[0]) ", with: " ⟨n⟩ ")
            }
        }
        if !general { key = "=" + r.literal; list = actions }
        guard let d = try? JSONSerialization.data(withJSONObject: list, options: .sortedKeys) else { return }
        all[key] = Habit(actions: d, set: general ? nil : names(st), used: 0)
        if all.count > 2000, let old = all.min(by: { $0.value.used < $1.value.used }) { all[old.key] = nil }
        newest = key
        save()
    }

    /// Undo right after a sentence means that it was not understood as intended.
    func forgetNewest() { if let newest { all[newest] = nil; save() }; newest = nil }
    func moveOn() { newest = nil }

    private func save() {
        guard let file, let d = try? JSONEncoder().encode(all) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: file, options: .atomic)
    }
}
