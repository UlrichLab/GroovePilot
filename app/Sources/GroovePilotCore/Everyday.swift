import Foundation

/// Everyday sentences without the AI: vague volume, colours, names and groups of tracks, song parts by their markers.
/// Runs after the other rules and, like them, only when the whole sentence is understood.
extension Parser {
    /// "überschreiben ist okay" at the end of a clip command.
    static let overwriting = #"(?i)\s*,?\s*(?:und |and |aber )?(?:überschreiben ist (?:okay|ok|erlaubt|in ordnung)|overwriting is (?:okay|ok|fine))\s*[.!]?\s*$"#
    static let overwritable: Set<String> = ["duplicate_clip", "move_clip", "create_clip"]

    private static let colors = ["rot": "red", "orange": "orange", "gelb": "yellow", "grün": "green", "türkis": "turquoise", "blau": "blue", "lila": "purple", "violett": "purple", "pink": "pink", "rosa": "pink", "braun": "brown", "grau": "grey", "weiß": "white", "schwarz": "black",
                                 "red": "red", "yellow": "yellow", "green": "green", "turquoise": "turquoise", "blue": "blue", "purple": "purple", "brown": "brown", "grey": "grey", "gray": "grey", "white": "white", "black": "black"]
    /// The same amounts the AI uses: a bit 1.5 dB, a lot 4 dB; without a word 2 dB.
    private static let amounts: [(String, Double)] = [("minimal|1 tick|1 hauch|a touch|a tad", 1), ("etwas|leicht|(?:1 )?(?:kleines )?bisschen|1 wenig|a bit|a little(?: bit)?|slightly", 1.5), ("deutlich|viel|1 ganzes stück|a lot|much", 4)]
    static let name = #"([\p{L}\d][\p{L}\d _+#.&/-]{0,47})"#

    static func plainName(_ n: String) -> Bool { n.range(of: #"(?i)\b(und|and|dann|then|aber|but|nicht|not|oder|or|danach|bitte|please)\b"#, options: .regularExpression) == nil }

    /// A question is only a command when it is a polite one.
    static func orders(_ text: String) -> Bool {
        guard !text.contains(";"), !text.contains("\n") else { return false }
        return !text.contains("?") || text.range(of: #"(?i)^\s*(?:kannst du|könntest du|can you|could you)\b"#, options: .regularExpression) != nil
    }

    private func raw(_ p: String, _ text: String) -> [String]? {
        Self.match("(?i)" + p, text.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".!?"))))
    }

    func everyday(_ text: String, _ s: String) -> [JSON]? {
        guard Parser.orders(text) else { return nil }
        func m(_ p: String) -> [String]? { Parser.match(p, s) }
        func on(_ op: String, _ phrase: String, _ extra: JSON = [:]) -> [JSON]? { resolve(phrase.lowercased()).map { [extra.merging(["op": op, "tracks": $0]) { $1 }] } }
        let make = "(?:mach|mache|stell|stelle|dreh|drehe|zieh|ziehe|turn|make|bring) "

        // volume
        let amount = Parser.amounts.map(\.0).joined(separator: "|")
        func change(_ word: String, down: Bool) -> JSON {
            let v = word.isEmpty ? 2 : Parser.amounts.first { Parser.match($0.0, word) != nil }?.1 ?? 2
            return ["change_db": down ? -v : v]
        }
        if let g = m("(?:\(make))?(.+?)(?: noch)?(?: (\(amount)))? (leiser|lauter|quieter|softer|louder)(?: machen)?"), let a = on("volume", g[0], change(g[1], down: !["lauter", "louder"].contains(g[2]))) { return a }
        if let g = m("(?:turn|bring) (.+?) (up|down)(?: (\(amount)))?"), let a = on("volume", g[0], change(g[2], down: g[1] == "down")) { return a }
        if let g = m("(?:turn|bring) (up|down) (.+?)(?: (\(amount)))?"), let a = on("volume", g[1], change(g[2], down: g[0] == "down")) { return a }
        if let g = m(#"(.+?) (?:um )?(\d+(?:\.\d+)?) db (leiser|lauter) machen"#), let v = Double(g[1]) { return on("volume", g[0], ["change_db": g[2] == "leiser" ? -v : v]) }

        // tracks
        let color = Parser.colors.keys.sorted().joined(separator: "|")
        if let g = m("(?:\(make)|färbe? |colou?r |paint )?(.+?)(?: in)? (\(color))(?: färben)?"), let c = Parser.colors[g[1]] {
            if Parser.match("(?:den |the )?clip", g[0]) != nil, resolve(g[0]) == nil { return [["op": "clip_color", "color": c]] }
            return on("color", g[0], ["color": c])
        }
        for p in [#"(?:be)?nenne? (?:die |den |das )?(.+?) in "# + Parser.name + " um", #"(?:die |den |das )?(.+?) umbenennen in "# + Parser.name, #"rename (?:the )?(.+?) to "# + Parser.name] {
            guard let g = raw(p, text), Parser.plainName(g[1]) else { continue }
            if let marker = Parser.match(#"(?i)marker (.+)"#, g[0]) {
                guard case .one(let part) = songPart(marker[0]) else { return nil }
                return [["op": "rename_marker", "name": part.name, "to_name": g[1]]]
            }
            guard let ids = resolve(g[0].lowercased()), ids.count == 1, ids != ["M"] else { return nil }
            return [["op": "rename", "tracks": ids, "name": g[1]]]
        }
        for p in [#"gruppiere? (.+?)(?: (?:als|namens|zu|unter) "# + Parser.name + ")?", #"mache? aus (.+?) eine gruppe(?: (?:namens|mit dem namen) "# + Parser.name + ")?", #"group (.+?)(?: (?:as|called|named) "# + Parser.name + ")?"] {
            guard let g = raw(p, text), let ids = resolve(g[0].lowercased()), Set(ids).count > 1, !ids.contains("M"), g[1].isEmpty || Parser.plainName(g[1]) else { continue }
            return [g[1].isEmpty ? ["op": "group_tracks", "tracks": ids] : ["op": "group_tracks", "tracks": ids, "name": g[1]]]
        }
        if let g = m("(?:wähle? |zur |gehe? zur |select |go to )?(?:die |the )?(nächsten?|vorigen?|vorherigen?|next|previous) (?:spur|track)(?: aus)?") {
            let step = g[0].hasPrefix("n") ? 1 : -1
            guard let i = tracks.firstIndex(where: { $0.id == selected }), tracks.indices.contains(i + step) else { return nil }
            return [["op": "select_track", "tracks": [tracks[i + step].id]]]
        }
        if let d = deletion(s) { return d.ids.map { [["op": "delete_track", "tracks": $0]] } }
        if let (op, ids) = everyTrack(s), !ids.isEmpty { return [["op": op, "tracks": ids]] }

        // markers and song parts
        if let g = m(#"(?:setze? |set )?(?:1 |a )?marker (?:bei|auf|at) (?:takt|bar) ([1-9]\d{0,4})"#), let b = Int(g[0]) { return [["op": "set_marker", "bar": b]] }
        if let g = raw(#"(?:setze? (?:einen )?|set (?:a )?)marker (?:namens |called |named )?"# + Parser.name, text), Parser.plainName(g[0]),
           Parser.match(#"(?i)(?:.* )?(?:bei|auf|an|am|im|in|vor|nach|hier|dort|at|on|to|here|there|before|after|takt|bar)(?: .*)?"#, g[0]) == nil { return [["op": "set_marker", "name": g[0]]] }
        if let g = m("(?:lösche?|entferne?|delete|remove) (?:den |the )?marker (.+)"), case .one(let part) = songPart(g[0]) { return [["op": "delete_marker", "name": part.name]] }
        if m("(?:(?:gehe?|springe?) )?(?:an den|zum) (?:anfang|start)(?: vom song| des songs)?|(?:go|jump) to the (?:start|beginning)(?: of the song)?") != nil { return [["op": "goto", "bar": 1]] }
        if m("(?:(?:gehe?|springe?) )?(?:ans|zum) ende(?: vom song| des songs)?|(?:go|jump) to the end(?: of the song)?") != nil, let end = state["song_end_bar"] as? NSNumber { return [["op": "goto", "bar": end]] }
        if let loop = state["loop"] as? JSON, let bar = loop["bar"] as? NSNumber, let bars = (loop["bars"] as? NSNumber)?.doubleValue {
            if m("(?:\(make))?(?:den )?loop (?:doppelt so lang|verdoppeln)|(?:double the loop|make the loop twice as long)") != nil { return [["op": "loop", "bar": bar, "bars": bars * 2]] }
            if m("(?:\(make))?(?:den )?loop (?:halb so lang|halbieren)|(?:halve the loop|make the loop half as long)") != nil { return [["op": "loop", "bar": bar, "bars": bars / 2]] }
        }
        if let (verb, phrase) = partCommand(s), case .one(let part) = songPart(phrase) {
            switch verb {
            case "loop": return [["op": "loop", "bar": part.bar, "bars": part.bars]]
            case "play": return [["op": "play", "bar": part.bar]]
            default: return [["op": "goto", "bar": part.bar]]
            }
        }
        return nil
    }

    // MARK: song parts

    struct Part: Equatable { var name: String, bar: Double, bars: Double }
    enum Found: Equatable { case none, one(Part), many([Part]) }

    func partCommand(_ s: String) -> (String, String)? {
        let skip = "(?: (?:den|dem|die|das|der|the))?(?: (?:marker|songteil|teil|part|section))?"
        if let g = Parser.match("(?:gehe?|springe?|go|jump)(?: (?:zu|zum|zur|to))\(skip) (.+)", s) { return ("goto", g[0]) }
        if let g = Parser.match("(?:spiele?|starte?|play|start) (?:ab|von|from)\(skip) (.+)", s) { return ("play", g[0]) }
        if let g = Parser.match("loope?\(skip) (.+)", s) ?? Parser.match("(?:den |die |das |the )?(.+) loopen", s) { return ("loop", g[0]) }
        return nil
    }

    private static let families = [["refrain", "chorus", "hook"], ["strophe", "verse", "vers"], ["bridge", "brücke"], ["break", "breakdown"], ["buildup", "aufbau"]]
    private static func family(_ k: String) -> String { families.first { $0.contains(k) }?[0] ?? k }

    /// A marker by name: "Refrain", "zweiten Refrain", "Refrain 2". A part ends at the next marker or at the end of the song.
    func songPart(_ phrase: String) -> Found {
        let list = (state["locators"] as? [JSON] ?? []).compactMap { l in (l["name"] as? String).flatMap { n in (l["bar"] as? NSNumber).map { (name: n, bar: $0.doubleValue) } } }
        let end = (state["song_end_bar"] as? NSNumber)?.doubleValue ?? 0
        let parts = list.map { p -> Part in
            let next = list.map(\.bar).filter { $0 > p.bar }.min() ?? end
            return Part(name: p.name, bar: p.bar, bars: next > p.bar ? next - p.bar : 8)
        }
        let k = Parser.key(phrase)
        guard !k.isEmpty else { return .none }
        let same = parts.filter { Parser.key(Parser.clean($0.name)) == Parser.key(Parser.clean(phrase)) }
        if same.count == 1 { return .one(same[0]) }
        var wanted = k, which: Int?
        let order = ["ersten?|first", "zweiten?|second", "dritten?|third", "vierten?|fourth", "fünften?|fifth"]
        if let g = Parser.match(#"(\d|letzten?|last|"# + order.joined(separator: "|") + ") (.+)", phrase.lowercased()) {
            wanted = Parser.key(g[1])
            which = Int(g[0]) ?? order.firstIndex { Parser.match($0, g[0]) != nil }.map { $0 + 1 } ?? -1
        }
        let kin = parts.filter { Parser.family(Parser.key($0.name).replacingOccurrences(of: #"\d+$"#, with: "", options: .regularExpression)) == Parser.family(wanted) }
        if let which { let i = which < 0 ? kin.count - 1 : which - 1; return kin.indices.contains(i) ? .one(kin[i]) : .none }
        return kin.isEmpty ? .none : kin.count == 1 ? .one(kin[0]) : .many(kin)
    }

    // MARK: what can be answered without doing anything

    /// "Alle Spuren unscharf": only the tracks that are armed now.
    private func everyTrack(_ s: String) -> (String, [String])? {
        let all = state["tracks"] as? [JSON] ?? []
        func which(_ field: String) -> [String] { all.filter { $0[field] as? Bool == true }.compactMap { $0["id"] as? String } }
        if Parser.match("(?:mach |mache |schalte? )?alle(?: spuren)? (?:unscharf|nicht mehr scharf|entschärfen)|disarm (?:all|everything)(?: tracks)?", s) != nil { return ("disarm", which("arm")) }
        if Parser.match("(?:mach |mache |schalte? )?alle(?: spuren)? (?:nicht mehr stumm|entstummen|unmuten)|alle (?:mutes|stummschaltungen) aus|unmute (?:all|everything)(?: tracks)?", s) != nil { return ("unmute", which("mute")) }
        return nil
    }

    /// Understood, but it cannot be done as said. `strict`: no AI follows, so also name what is missing.
    /// "Lösch die Spur Bass": the word track or group has to be there, "Lösch den Bass" could mean clips or notes. Live asks back before anything goes.
    /// `ids` is nil when the sentence asks for a deletion that is not clear or not possible, `why` then says so.
    func deletion(_ s: String) -> (ids: [String]?, why: String?)? {
        let verb = "(?:lösche?|entferne?|delete|remove)", noun = "(?:spuren|spur|gruppen|gruppe|tracks|track|groups|group)", end = "(?:löschen|entfernen)"
        let chosen = "(?:ausgewählten?|aktuellen?|markierten?|diese|selected|current|this)"
        var ids: [String]?, phrase = ""
        if Parser.match("\(verb) (?:die |the )?\(chosen) \(noun)|(?:die )?\(chosen) \(noun) \(end)", s) != nil {
            guard let selected else { return (nil, L("Es ist keine Spur ausgewählt.", "No track is selected.")) }
            ids = [selected]
        } else if let g = Parser.match("\(verb) (?:die |the )?\(noun) (.+)", s) ?? Parser.match("(?:die )?\(noun) (.+) \(end)", s)
                    ?? Parser.match("\(verb) (?:die |the )?(.+?)[ -]\(noun)", s) ?? Parser.match("(?:die )?(.+?)[ -]\(noun) \(end)", s) {
            phrase = g[0]; ids = resolve(phrase)
        } else { return nil }
        guard var ids else {
            // only a short name is worth an answer, longer sentences may mean something else
            guard phrase.split(separator: " ").count < 4, Parser.match("(?:.* )?(?:und|and|clips?|alle|all|every|jede|nicht|not|auf|on|von|of|vom|in|im)(?: .*)?", phrase) == nil else { return (nil, nil) }
            let k = Parser.key(phrase), n = tracks.filter { $0.key == k }.count
            return (nil, n > 1 ? L("„\(phrase)“ heißen \(n) Spuren. Klick die richtige in Live an und sag „Lösch die ausgewählte Spur“.", "\(n) tracks are called “\(phrase)”. Click the right one in Live and say “Delete the selected track”.")
                               : L("Ich finde keine Spur „\(phrase)“.", "I find no track “\(phrase)”."))
        }
        var seen = Set<String>(); ids = ids.filter { seen.insert($0).inserted }
        let all = state["tracks"] as? [JSON] ?? [], normal = all.filter { $0["kind"] != nil }.compactMap { $0["id"] as? String }
        guard ids.allSatisfy(normal.contains) else { return (nil, L("Return-Spuren und den Main lösche ich nicht, nur normale Spuren.", "I do not delete return tracks or the main track, only normal tracks.")) }
        guard Set(normal).subtracting(ids).subtracting(inside(ids).compactMap { $0["id"] as? String }).isEmpty == false else { return (nil, L("Live braucht mindestens eine Spur, alle zusammen kann ich nicht löschen.", "Live needs at least one track, I cannot delete all of them.")) }
        return (ids, nil)
    }

    /// The tracks that go along when these groups are deleted, also from groups inside groups.
    func inside(_ ids: [String]) -> [JSON] {
        let all = state["tracks"] as? [JSON] ?? []
        var gone = Set(ids), out = [JSON](), found = true
        while found {
            found = false
            for t in all { if let id = t["id"] as? String, let g = t["group"] as? String, gone.contains(g), gone.insert(id).inserted { out.append(t); found = true } }
        }
        return out
    }

    func note(_ text: String, strict: Bool) -> String? {
        let s = Parser.clean(text)
        guard Parser.orders(text) else { return nil }
        if strict, let d = deletion(s), d.ids == nil, let why = d.why { return why }
        if let (op, ids) = everyTrack(s), ids.isEmpty { return op == "disarm" ? L("Es ist keine Spur scharf.", "No track is armed.") : L("Es ist keine Spur stumm.", "No track is muted.") }
        guard let (_, phrase) = partCommand(s) else { return nil }
        func bars(_ l: [Part]) -> String { l.map { "\($0.name) (\(L("Takt", "bar")) \(Parser.short($0.bar)))" }.joined(separator: ", ") }
        switch songPart(phrase) {
        case .one: return nil
        case .many(let l): return L("Das gibt es mehrfach: ", "There are several: ") + bars(l) + L(". Sag zum Beispiel „den zweiten \(phrase)“.", ". Say for example “the second \(phrase)”.")
        case .none:
            guard strict, phrase.split(separator: " ").count < 3, phrase.range(of: #"\d|clip"#, options: .regularExpression) == nil else { return nil }
            let l = (state["locators"] as? [JSON] ?? []).compactMap { $0["name"] as? String }
            return L("Ich finde keinen Marker „\(phrase)“. ", "I find no marker “\(phrase)”. ") + (l.isEmpty ? L("Im Set gibt es noch keine Marker.", "The set has no markers yet.") : L("Im Set gibt es: ", "The set has: ") + l.joined(separator: ", ") + ".")
        }
    }

    static func short(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%g", v) }

    /// Questions about the set whose answer is already in what Live reports.
    func answer(_ text: String) -> String? {
        let q = Parser.clean(text), all = state["tracks"] as? [JSON] ?? []
        func m(_ p: String) -> [String]? { Parser.match(p, q) }
        func name(_ t: JSON) -> String { t["name"] as? String ?? "" }
        func track(_ phrase: String) -> JSON? { resolve(phrase).flatMap { ids in ids.count == 1 ? all.first { $0["id"] as? String == ids[0] } : nil } }
        func list(_ l: [String], _ none: String) -> String { l.isEmpty ? none : l.joined(separator: " · ") }

        if m("spurliste|welche spuren gibt es|liste alle spuren|(?:which|what) tracks are there|track list|list (?:all )?tracks") != nil { return all.map(name).joined(separator: " · ") }
        if m("wie viele spuren (?:gibt es|habe ich|hat das set|sind es)|how many tracks(?: are there| do i have)?") != nil {
            let n = all.filter { $0["kind"] != nil && $0["kind"] as? String != "group" }.count, g = all.filter { $0["kind"] as? String == "group" }.count
            return L("\(n) Spuren", "\(n) tracks") + (g > 0 ? L(" in \(g) \(g == 1 ? "Gruppe" : "Gruppen")", " in \(g) \(g == 1 ? "group" : "groups")") : "")
        }
        if m("tempo|welches tempo(?: hat das set)?|wie schnell ist (?:das set|der song)|(?:what|which) tempo|what is the tempo|what's the tempo|how fast is the (?:set|song)") != nil, let t = state["tempo"] as? NSNumber { return Parser.short((t.doubleValue * 100).rounded() / 100) + " BPM" }
        if m("welche taktart(?: hat das set)?|what (?:is the )?time signature") != nil, let v = state["signature"] as? String { return v }
        if m("welche tonart(?: hat (?:das set|der song))?|in welcher tonart (?:bin ich|ist (?:das set|der song))|what key(?: is (?:the set|the song|this) in)?|what is the key") != nil {
            return state["scale"] as? String ?? L("Im Set ist keine Tonart eingestellt.", "No key is set.")
        }
        if m("welche spur ist ausgewählt|aktuelle spur|geräteliste|welche geräte sind auf der spur|which track is selected|selected track|current track|device list") != nil,
           let t = all.first(where: { $0["id"] as? String == selected }) { return ([name(t)] + (t["devices"] as? [String] ?? [])).joined(separator: " → ") }
        if m("welcher clip ist ausgewählt|aktueller clip|which clip is selected|selected clip") != nil {
            guard let c = state["selected_clip"] as? JSON else { return L("Es ist kein Clip ausgewählt.", "No clip is selected.") }
            let bar = (c["bar"] as? NSNumber).map { L(", ab Takt ", ", from bar ") + Parser.short($0.doubleValue) } ?? ""
            return "\(c["name"] as? String ?? "") · \(c["track"] as? String ?? "")\(bar)"
        }
        for (field, p, none) in [("mute", "stumm(?:geschaltet)?|gemutet|muted", L("Es ist keine Spur stumm.", "No track is muted.")), ("solo", "(?:auf |in )solo|soloed|(?<!was ist |what is )solo", L("Es ist keine Spur auf Solo.", "No track is soloed.")), ("arm", "scharf(?:geschaltet)?|armed", L("Es ist keine Spur scharf.", "No track is armed."))]
        where m("(?:welche spuren sind|welche spur ist|was ist|ist (?:etwas|was|irgendwas|eine spur)|sind (?:spuren|welche)|(?:which|what) tracks? (?:are|is)|what is|is anything|are any tracks) (?:alles |gerade |noch )?(?:\(p))") != nil {
            return list(all.filter { $0[field] as? Bool == true }.map(name), none)
        }
        if let g = m("(?:welche (?:effekte|geräte|plug-?ins|devices) (?:liegen|sind|hängen)|was (?:liegt|ist|hängt)|what is|what's|(?:which|what) (?:effects|devices|plug-?ins) are) (?:alles )?(?:auf|on) (.+)"), let t = track(g[0]) {
            return name(t) + ": " + list(t["devices"] as? [String] ?? [], L("keine Geräte", "no devices"))
        }
        // the fader; the sound itself is measured ("Wie laut ist der Bass?")
        if let g = m("(?:wie laut ist|wo steht|wie steht) (?:der (?:regler|fader) (?:von|vom) )?(.+?)(?: eingestellt| im mixer)?|(?:what is the (?:volume|level|fader) of) (.+)|where is the fader of (.+)"),
           g[1] + g[2] != "" || q.range(of: #"eingestellt$|im mixer$|regler|fader|^w(o|ie) steht"#, options: .regularExpression) != nil, let t = track(g[0] + g[1] + g[2]), let db = t["db"] as? String {
            let pan = (t["pan"] as? NSNumber)?.intValue ?? 0
            return "\(name(t)): \(db), " + (pan == 0 ? L("Mitte", "center") : "\(abs(pan)) " + (pan < 0 ? L("links", "left") : L("rechts", "right"))) + (t["mute"] as? Bool == true ? L(", stumm", ", muted") : "")
        }
        if let g = m("(?:was|welche spuren) (?:ist|sind|liegt|liegen) in (?:der )?gruppe (.+)|what is in (?:the )?group (.+)"), let t = track(g[0] + g[1]), t["kind"] as? String == "group" {
            return name(t) + ": " + list(all.filter { $0["group"] as? String == t["id"] as? String }.map(name), L("leer", "empty"))
        }
        if m("markerliste|welche (?:marker|songteile|teile) gibt es|(?:which|what) (?:markers|parts|sections) are there|marker list|list (?:all )?markers") != nil {
            return list((state["locators"] as? [JSON] ?? []).map { "\($0["name"] as? String ?? "") (\(L("Takt", "bar")) \(Parser.short(($0["bar"] as? NSNumber)?.doubleValue ?? 1)))" }, L("Im Set gibt es noch keine Marker.", "The set has no markers yet."))
        }
        if m("szenenliste|welche szenen gibt es|(?:which|what) scenes are there|scene list|list (?:all )?scenes") != nil {
            return list((state["scenes"] as? [JSON] ?? []).map { "\($0["n"] ?? "") \($0["name"] as? String ?? "")".trimmingCharacters(in: .whitespaces) }, L("Keine Szenen.", "No scenes."))
        }
        if m("(?:in welchem|bei welchem) takt (?:bin ich|sind wir|stehe ich)|wo bin ich(?: gerade)?|which bar(?: am i (?:at|in))?|where am i") != nil, let b = (state["bar"] as? NSNumber)?.doubleValue {
            let part = (state["locators"] as? [JSON] ?? []).last { (($0["bar"] as? NSNumber)?.doubleValue ?? .infinity) <= b }?["name"] as? String
            return L("Takt ", "Bar ") + Parser.short(b) + (part.map { " · " + $0 } ?? "")
        }
        if m("wie lang ist (?:der song|das set|das arrangement)|how long is the (?:song|set|arrangement)") != nil, let end = (state["song_end_bar"] as? NSNumber)?.doubleValue, let bpm = (state["tempo"] as? NSNumber)?.doubleValue, bpm > 0 {
            guard end > 1 else { return L("Das Arrangement ist noch leer.", "The arrangement is still empty.") }
            let sig = (state["signature"] as? String ?? "4/4").split(separator: "/").compactMap { Double($0) }
            let sec = Int(((end - 1) * (sig.count == 2 ? sig[0] * 4 / sig[1] : 4) * 60 / bpm).rounded())
            return L("\(Parser.short(end - 1)) Takte, ", "\(Parser.short(end - 1)) bars, ") + String(format: "%d:%02d min", sec / 60, sec % 60) + L(" beim jetzigen Tempo", " at the current tempo")
        }
        return nil
    }
}

/// What the recognizer has heard so far. After a pause it may start over; then what was said before is kept.
public struct Transcript {
    private var before = "", segment = ""
    public init() {}
    public var text: String { before + segment }
    public mutating func hear(_ new: String) {
        guard !new.isEmpty else { return }
        if new.count < segment.count / 2, new.prefix(3).lowercased() != segment.prefix(3).lowercased() { before += segment + " " }
        segment = new
    }
}
