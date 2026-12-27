import Foundation

/// Makes a song out of a loop that lies on several tracks: finds out what each track is, plans the sections, asks, lets Live copy.
struct LoopWish: Equatable {
    var style: String?, scene: Int?, bar: Int?, bars: Int?, at: Int?, length: Int?, parts: [String] = []
}

enum LoopSong {
    enum Role: String, CaseIterable { case kick, drums, bass, chords, pad, melody, other }
    struct Element { let id: String, name: String, role: Role }
    /// from and bars count inside the section.
    struct Span: Equatable { let from: Int, bars: Int }
    struct Part { let section: Section, bar: Int, play: [(element: Element, span: Span)] }

    static let names: [(String, String)] = [("in", "intros?"), ("pre", "pre ?chorus|pre ?refrain"), ("up", "build ?ups?|aufbau|aufbauten|steigerung|risers?|builds?"), ("b", "breakdowns?|breaks?|bridges?|mittelteil"),
        ("c", "drops?|refrains?|chorus|choruses|hooks?|hauptteil|höhepunkt"), ("a", "strophen?|verses?|grooves?"), ("out", "outros?|schluss|ende|endings?")]

    // MARK: the sentence

    /// nil unless the whole sentence is about turning a loop into a song.
    static func read(_ text: String) -> LoopWish? {
        guard !text.contains("?") || text.range(of: #"(?i)^\s*(kannst|könntest|can|could)\b"#, options: .regularExpression) != nil else { return nil }
        var s = " " + Parser.clean(text.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: ",", with: " ")) + " ", w = LoopWish()
        func take(_ p: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: "(?<= )(?:" + p + ")(?= )"), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let at = Range(m.range, in: s) else { return nil }
            let g = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
            s.replaceSubrange(at, with: "§"); return g
        }
        let verbs = "mach|mache|machen|bau|baue|bauen|erstelle?|erstellen|erzeuge?|turn|make|build(?! ?ups?)|create|split|divide|teile?|teilen|unterteile?|unterteilen|zerlege?|zerlegen|verteile?|verteilen|form|forme"
        let verb = take(verbs) != nil; if verb { _ = take(verbs) }  // "teile … und bau daraus …"
        let order = take("arrangiere?|arrangieren|arrange") != nil
        guard verb || order else { return nil }
        var source = false
        if let g = take("(?:den |dem |der )?(?:szene|scene) (\\d+)") { w.scene = Int(g[1]); source = true }
        if let g = take("(?:takt|takten|bars?) (\\d+) (?:bis|to|-) (?:takt |bar )?(\\d+)"), let a = Int(g[1]), let b = Int(g[2]) { guard a > 0, b >= a else { return nil }; w.bar = a; w.bars = b - a + 1; source = true }
        if let g = take("(?:ab|bei|from|at|starting at) (?:takt|bar) (\\d+)") { w.at = Int(g[1]) }
        if take("(?:\\d+ )?(?:takte? |bar )?(?:loops?|schleife)") != nil { source = true }
        if let g = take("(?:mit |with |of |über |auf |to )?(\\d+) (?:takten|takte|takt|bars?)(?: lang| länge| long)?") { w.length = Int(g[1]) }
        guard source, w.at != 0, w.length != 0, w.scene != 0 else { return nil }
        // sections in the order they are said
        while true {
            let hits = names.compactMap { id, p -> (Int, String, String)? in
                s.range(of: "(?<= )(?:" + p + ")(?= )", options: .regularExpression).map { (s.distance(from: s.startIndex, to: $0.lowerBound), id, p) }
            }
            guard let first = hits.min(by: { $0.0 < $1.0 }), take("(?:" + first.2 + ")(?: \\d+)?") != nil else { break }
            w.parts.append(first.1)
        }
        guard w.parts.count < 25 else { return nil }
        let goal = take("(?:fertige[snr]? |ganze[snr]? |komplette[snr]? |vollständige[snr]? |full |whole |complete )?(?:arrangements?|songs?|lied|stück|track|tracks|songstruktur|struktur|structure)") != nil
        let pieces = take("(?:einzelne |verschiedene |different )?(?:song ?teile?n?|teile?n?|abschnitte?n?|sections?|parts?)") != nil
        guard order || goal || pieces || w.parts.count > 1 else { return nil }
        let styles = Styles.all.flatMap { x in x.aliases.flatMap { n in ["", "er", "en", "es"].map { (n + $0, x.id) } } }.sorted { $0.0.count > $1.0.count }
        for (n, id) in styles where s.contains(" " + n + " ") { w.style = id; s = s.replacingOccurrences(of: " " + n + " ", with: " § "); break }
        let filler = Set("§ mir mal bitte doch jetzt daraus aus dem den der die das meinem meinen mein meiner diesem diesen ein eine einen einem 1 zu zum zur in im als mit und ins auf dann stil style richtigen von vom kompletten a an the my this into out of from as with and it to for like up me please new neues neue neuen".split(separator: " ").map(String.init))
        guard s.split(whereSeparator: { " §".contains($0) }).allSatisfy({ filler.contains(String($0)) }) else { return nil }
        return w
    }

    // MARK: what is it?

    static func role(name: String, clip: String, drums: Bool, pitch: Int?, voices: Double?) -> Role {
        for n in [name, clip] {
            let s = " " + n.lowercased().replacingOccurrences(of: #"[^\p{L}]+"#, with: " ", options: .regularExpression) + " "
            func has(_ p: String) -> Bool { s.range(of: "(?:" + p + ")", options: .regularExpression) != nil }
            if has(" kick|bass ?drum| bd | kik") { return .kick }
            if has("snare|clap|hat | hats|hihat|hi hat| hh | oh | ch |perc|shaker|ride |crash|cymbal|becken| tom | toms |rim|conga|bongo|tamb|drum|beat|break|top ?loop| tops ") { return .drums }
            if has("bass|sub | reese|acid|303") { return .bass }
            if has(" pads? |string|streicher|atmo|drone|texture|ambien|fläche|choir|chor ") { return .pad }
            if has("chord|akkord|stab|piano|klavier|keys|rhodes|organ|orgel|e piano|git|guitar|comp") { return .chords }
            if has("lead|melod|arp|pluck|vocal|vox|voc |gesang|stimme|hook|solo|bell|flute|flöte|synth|theme|riff") { return .melody }
            if has(" fx |effe[ck]t|riser|sweep|noise|impact|uplifter|downlifter") { return .other }
        }
        if drums { return .drums }
        if let pitch { return (voices ?? 1) >= 2 ? .chords : pitch < 50 ? .bass : .melody }
        return .other
    }
    static func label(_ r: Role) -> String {
        switch r { case .kick: return "Kick"; case .drums: return L("Drums", "drums"); case .bass: return L("Bass", "bass"); case .chords: return L("Akkorde", "chords"); case .pad: return L("Fläche", "pad"); case .melody: return L("Melodie", "melody"); case .other: return L("weiteres", "other") }
    }

    // MARK: the plan

    /// Sections of the style, or the ones that were asked for, as long as wished. All lengths are whole multiples of `unit`.
    static func sections(_ w: LoopWish, unit: Int) -> [Section] {
        let family = w.style == nil ? Family.club : Form.family(w.style), form = Form.sections(family)
        var list = form
        if !w.parts.isEmpty {
            let fallback = Form.sections(.club) + Form.sections(.pop)
            list = w.parts.map { id in
                let same = { (x: Section) in x.id == id || id == "out" && x.id == "end" }
                return form.first(where: same) ?? fallback.first(where: same)!
            }
            var seen = [String: Int]()
            list = list.map { x in
                let bare = { (n: String) in n.replacingOccurrences(of: #" \d+$"#, with: "", options: .regularExpression) }
                seen[x.id, default: 0] += 1; let n = seen[x.id]!, tail = n > 1 ? " \(n)" : ""
                return Section(de: bare(x.de) + tail, en: bare(x.en) + tail, id: x.id, bars: x.bars, energy: x.energy, players: x.players, chords: 0)
            }
        }
        func sized(_ x: Section, _ n: Int) -> Section { Section(de: x.de, en: x.en, id: x.id, bars: n, energy: x.energy, players: x.players, chords: x.chords) }
        let natural = list.reduce(0) { $0 + $1.bars }, want = w.length.map { max(unit, Int((Double($0) / Double(unit)).rounded()) * unit) }
        // eight bars feel natural where the length allows it
        let unit = unit == 4 && (want ?? 1) % 8 == 0 && list.count * 8 <= want ?? 0 && list.allSatisfy { $0.bars >= 8 } ? 8 : unit
        while let want, list.count * unit > want, list.count > 1 { list.remove(at: max(0, list.count - 2)) }
        let f = want.map { Double($0) / Double(natural) } ?? 1
        list = list.map { sized($0, max(unit, Int((Double($0.bars) * f / Double(unit)).rounded()) * unit)) }
        if let want {  // the strongest sections take what is over, the longest give what is missing
            var rest = want - list.reduce(0) { $0 + $1.bars }, k = 0
            let order = list.indices.sorted { (list[$0].energy, list[$0].bars, -$0) > (list[$1].energy, list[$1].bars, -$1) }
            while rest > 0 { let i = order[k % order.count]; list[i] = sized(list[i], list[i].bars + unit); rest -= unit; k += 1 }
            while rest < 0, let i = list.indices.filter({ list[$0].bars > unit }).max(by: { list[$0].bars < list[$1].bars }) { list[i] = sized(list[i], list[i].bars - unit); rest += unit }
        }
        return list
    }

    static func plan(_ list: [Section], _ e: [Element]) -> [Part] {
        let drums = e.filter { $0.role == .kick } + e.filter { $0.role == .drums }, first = drums.first?.id
        let peaks = list.indices.filter { list[$0].energy == 3 }
        var bar = 0, out = [Part]()
        for (n, s) in list.enumerated() {
            let half = s.bars >= 8 ? s.bars / 8 * 4 : 0, whole = Span(from: 0, bars: s.bars), late = Span(from: half, bars: s.bars - half), early = Span(from: 0, bars: half > 0 ? half : s.bars)
            let last = n == list.count - 1, opens = s.id == "in", closes = last && s.energy < 3, fill = s.bars >= 8 && !last
            var play = [(element: Element, span: Span)]()
            for x in e {
                var span: Span?
                let kit = s.players.contains("d")
                switch x.role {
                case .kick, .drums:
                    if opens, kit { span = x.id == first ? whole : late }
                    else if closes, kit { span = x.id == first ? whole : early }
                    else if s.id == "up" { span = x.role == .drums && x.id != first ? Span(from: late.from, bars: max(1, late.bars - 1)) : nil }  // the last bar before the drop breathes
                    else if kit { span = x.role == .kick && fill ? Span(from: 0, bars: s.bars - 1) : whole }
                case .bass: span = s.players.contains("b") ? (closes ? early : whole) : nil
                case .chords: span = s.players.contains("c") ? whole : nil
                case .pad: span = s.players.contains("p") || s.players.contains("c") && s.energy < 2 ? whole : nil
                case .melody, .other: span = s.players.contains("m") ? (s.energy == 0 ? late : whole) : nil
                }
                // the first climax keeps something back for the next one
                if s.energy == 3 { span = x.role == .kick && fill ? Span(from: 0, bars: s.bars - 1) : [.melody, .other].contains(x.role) && peaks.count > 1 && n == peaks[0] && s.bars >= 16 ? late : whole }
                if let span { play.append((x, span)) }
            }
            if play.isEmpty || !play.contains(where: { $0.span.from == 0 }) {  // the loop lacks what this section lives from
                let calm = e.filter { ![.kick, .bass].contains($0.role) }, pick = s.energy >= 2 ? e : calm.isEmpty ? Array(e.prefix(1)) : calm.count > 2 ? Array(calm.prefix(2)) : calm
                play = play.filter { p in !pick.contains { $0.id == p.element.id } } + pick.map { ($0, whole) }
            }
            out.append(Part(section: s, bar: bar, play: play)); bar += s.bars
        }
        // nothing of the loop is lost
        let used = Set(out.flatMap { $0.play.map(\.element.id) }), top = out.indices.max { (out[$0].section.energy, -$0) < (out[$1].section.energy, -$1) }
        if let top { let lost = e.filter { !used.contains($0.id) }; out[top] = Part(section: out[top].section, bar: out[top].bar, play: out[top].play + lost.map { ($0, Span(from: 0, bars: out[top].section.bars)) }) }
        return out
    }

    // MARK: into Live

    static func answer(_ text: String, _ st: JSON) throws -> Answer? {
        guard let w = read(text) else { return nil }
        let r = try Bridge.send(["cmd": "material"])
        guard let tracks = r["tracks"] as? [JSON] else {
            throw BridgeError(L("Dafür braucht Live die neuen GroovePilot-Dateien. Starte Live nach dem Update einmal neu.", "For this Live needs the new GroovePilot files. Restart Live once after the update."))
        }
        return try propose(w, st, tracks)
    }

    static func propose(_ w: LoopWish, _ st: JSON, _ tracks: [JSON]) throws -> Answer {
        func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
        func clips(_ t: JSON) -> [JSON] { t["clips"] as? [JSON] ?? [] }
        func slots(_ t: JSON) -> [JSON] { t["slots"] as? [JSON] ?? [] }
        var action: JSON = ["op": "arrange_loop"], elements = [Element](), size = 0, from = ""
        func element(_ t: JSON, _ clip: JSON) -> Element {
            let name = t["name"] as? String ?? ""
            return Element(id: t["id"] as? String ?? "", name: name, role: role(name: name, clip: clip["name"] as? String ?? "", drums: t["drums"] as? Bool ?? false, pitch: (t["pitch"] as? NSNumber)?.intValue, voices: (t["voices"] as? NSNumber)?.doubleValue))
        }
        let all = tracks.flatMap(clips), end = Int(all.map { num($0["end_bar"]) }.max()?.rounded(.up) ?? 1)
        // where is the loop? What was said, the loop brace, everything in a short arrangement, then the fullest scene
        var range: (Int, Int)?
        if let b = w.bar, let n = w.bars { range = (b, n) } else if w.scene == nil, !all.isEmpty {
            let start = Int(all.map { num($0["bar"]) }.min()!.rounded(.down)), brace = st["loop"] as? JSON ?? [:], at = num(brace["bar"]), n = num(brace["bars"])
            let within = tracks.filter { t in clips(t).contains { num($0["bar"]) < at + n - 0.01 && num($0["end_bar"]) > at + 0.01 } }.count
            if brace["on"] as? Bool == true, within > 1, n >= 1, at == at.rounded(), n == n.rounded() { range = (Int(at), Int(n)) }
            else if end - start <= 32, tracks.filter({ !clips($0).isEmpty }).count > 1 { range = (start, end - start) }
        }
        if let (b, n) = range {
            guard n <= 32 else { throw BridgeError(L("Das sind \(n) Takte, ein Loop darf höchstens 32 lang sein.", "That is \(n) bars, a loop may have at most 32.")) }
            for t in tracks { if let c = clips(t).first(where: { num($0["bar"]) < Double(b + n) - 0.01 && num($0["end_bar"]) > Double(b) + 0.01 }) { elements.append(element(t, c)) } }
            size = n; action["bar"] = b; action["bars"] = n; from = L("Takt \(b) bis \(b + n - 1)", "bars \(b) to \(b + n - 1)")
        } else {
            var count = [Int: Int](), playing = Set<Int>()
            for t in tracks { for s in slots(t) { let k = Int(num(s["scene"])); count[k, default: 0] += 1; if s["playing"] as? Bool == true { playing.insert(k) } } }
            var scene = w.scene
            if scene == nil {
                let most = count.values.max() ?? 0, best = count.filter { $0.value == most }.map(\.key).sorted()
                if playing.count == 1 { scene = playing.first } else if best.count == 1 { scene = best[0] }
                else if best.count > 1, most > 1 { throw BridgeError(L("Mehrere Szenen kommen infrage: \(best.map(String.init).joined(separator: ", ")). Sag zum Beispiel „Mach aus Szene \(best[0]) ein Arrangement“.", "Several scenes are possible: \(best.map(String.init).joined(separator: ", ")). Say for example “Make an arrangement from scene \(best[0])”.")) }
            }
            guard let scene, count[scene] ?? 0 > 0 else {
                throw BridgeError(!all.isEmpty && w.scene == nil ? L("Ich finde den Loop nicht eindeutig. Leg die Loop-Klammer darum und schalte sie ein, oder sag „Mach aus Takt 1 bis 8 ein Arrangement“.", "I cannot tell where the loop is. Put the loop brace around it and turn it on, or say “Make an arrangement from bars 1 to 8”.")
                                  : L("Dort liegen keine Clips. Ein Loop braucht Clips auf mehreren Spuren, nebeneinander in einer Szene oder im Arrangement.", "There are no clips there. A loop needs clips on several tracks, side by side in a scene or in the arrangement."))
            }
            var longest = 0.0
            for t in tracks { if let c = slots(t).first(where: { Int(num($0["scene"])) == scene }) {
                guard c["warp"] as? Bool != false else { throw BridgeError(L("Schalt bei „\(c["name"] as? String ?? "")“ auf \(t["name"] as? String ?? "") zuerst Warp ein.", "Turn on warp for “\(c["name"] as? String ?? "")” on \(t["name"] as? String ?? "") first.")) }
                elements.append(element(t, c)); longest = max(longest, num(c["bars"]))
            } }
            size = max(1, Int(longest.rounded(.up))); action["scene"] = scene; action["bars"] = size; from = L("Szene \(scene)", "scene \(scene)")
            guard size <= 32 else { throw BridgeError(L("Das sind \(size) Takte, ein Loop darf höchstens 32 lang sein.", "That is \(size) bars, a loop may have at most 32.")) }
        }
        guard elements.count > 1 else { throw BridgeError(L("Im Loop liegt nur eine Spur. Für ein Arrangement braucht es mindestens zwei Elemente auf eigenen Spuren.", "The loop has only one track. An arrangement needs at least two elements on tracks of their own.")) }

        let list = sections(w, unit: [1, 2, 4, 8, 16, 32].contains(size) ? 4 : size), song = plan(list, elements), total = list.reduce(0) { $0 + $1.bars }
        let free = all.isEmpty ? 1 : end, at = w.at ?? free
        for t in tracks where elements.contains(where: { $0.id == t["id"] as? String }) {
            if let c = clips(t).first(where: { num($0["bar"]) < Double(at + total) - 0.01 && num($0["end_bar"]) > Double(at) + 0.01 }) {
                throw BridgeError(L("Ab Takt \(at) liegt auf \(t["name"] as? String ?? "") schon „\(c["name"] as? String ?? "")“. Frei ist es ab Takt \(free).", "From bar \(at) there already is “\(c["name"] as? String ?? "")” on \(t["name"] as? String ?? ""). It is free from bar \(free)."))
            }
        }
        action["at_bar"] = at; action["song_bars"] = total
        action["parts"] = elements.compactMap { x -> JSON? in
            let spans = song.flatMap { p in p.play.filter { $0.element.id == x.id }.map { [p.bar + $0.span.from, $0.span.bars, $0.span.from % size] } }
            return spans.isEmpty ? nil : ["track": x.id, "spans": spans]
        }
        let kinds = Role.allCases.compactMap { r in let l = elements.filter { $0.role == r }.map(\.name); return l.isEmpty ? nil : label(r) + ": " + l.joined(separator: ", ") }
        let rows = song.map { p -> String in
            let who = p.play.map { x -> String in
                let a = at + p.bar + x.span.from, z = a + x.span.bars - 1
                return x.element.name + (x.span.from > 0 ? L(" ab Takt \(a)", " from bar \(a)") : "") + (x.span.from + x.span.bars < p.section.bars ? L(" bis Takt \(z)", " to bar \(z)") : "")
            }
            return "\(p.section.label) (\(L("Takt", "bar")) \(at + p.bar), \(p.section.bars)): " + who.joined(separator: ", ")
        }
        let meter = (st["signature"] as? String ?? "4/4").split(separator: "/").compactMap { Double($0) }, beats = meter.count == 2 ? meter[0] * 4 / meter[1] : 4
        let seconds = Int((Double(total) * beats * 60 / max(20, num(st["tempo"]))).rounded())
        var note = L("Loop: \(from), \(size) Takte, \(elements.count) Elemente", "Loop: \(from), \(size) bars, \(elements.count) elements") + "\n" + kinds.joined(separator: " · ") + "\n\n" + rows.joined(separator: "\n")
        note += "\n\n" + L("Zusammen \(total) Takte, etwa \(seconds / 60):\(String(format: "%02d", seconds % 60)) Minuten. Dein Loop bleibt unverändert.", "\(total) bars in all, about \(seconds / 60):\(String(format: "%02d", seconds % 60)) minutes. Your loop stays as it is.")
        if action["scene"] != nil { note += "\n" + L("Zum Anhören danach „Zurück zum Arrangement“ sagen, falls noch Session-Clips laufen.", "To listen, say “Back to arrangement” afterwards if session clips are still playing.") }
        let old = Set((st["locators"] as? [JSON] ?? []).map { Int(num($0["bar"])) })
        let marks: [JSON] = song.filter { !old.contains(at + $0.bar) }.map { ["op": "set_marker", "name": $0.section.label, "bar": at + $0.bar] }
        return Answer(text: note + "\n" + L("So ab Takt \(at) ins Arrangement schreiben?", "Write this into the arrangement from bar \(at)?"), ok: true,
                      pending: ["cmd": "run", "actions": [action] + marks, "fingerprint": st["fingerprint"] ?? "", "music": true])
    }
}
