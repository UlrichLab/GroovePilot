import Foundation

/// Instant commands. Matches only when the whole sentence is understood; everything
/// else returns nil and goes to the language model.
public struct Parser {
    let tracks: [(id: String, key: String)]
    let selected: String?
    let state: JSON

    public init(state: JSON) {
        self.state = state
        selected = state["selected_track"] as? String
        tracks = (state["tracks"] as? [JSON] ?? []).compactMap { t in
            guard let id = t["id"] as? String, let n = t["name"] as? String else { return nil }
            return (id, Parser.key(n))
        }
    }

    static func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    static let words = small.merging(large) { a, _ in a }

    /// "elf" to "neunundneunzig", "eleven" to "ninety"
    private static let large: [String: String] = {
        var out = ["elf": "11", "dreizehn": "13", "vierzehn": "14", "fünfzehn": "15", "sechzehn": "16", "siebzehn": "17", "achtzehn": "18", "neunzehn": "19", "hundert": "100",
                   "eleven": "11", "thirteen": "13", "fourteen": "14", "fifteen": "15", "sixteen": "16", "seventeen": "17", "eighteen": "18", "nineteen": "19"]
        let ones = ["ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"]
        for (i, ten) in ["zwanzig", "dreißig", "vierzig", "fünfzig", "sechzig", "siebzig", "achtzig", "neunzig"].enumerated() {
            out[ten] = "\(i + 2)0"
            for (j, one) in ones.enumerated() { out[one + "und" + ten] = "\(i + 2)\(j + 1)" }
        }
        for (i, ten) in ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"].enumerated() { out[ten] = "\(i + 2)0" }
        return out
    }()

    private static let small = ["null": "0", "eins": "1", "einen": "1", "ein": "1", "zwei": "2", "drei": "3", "vier": "4", "fünf": "5",
                        "sechs": "6", "sieben": "7", "acht": "8", "neun": "9", "zehn": "10", "zwölf": "12", "minus": "-",
                        "dezibel": "db", "halbes": "0.5", "halben": "0.5",
                        "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10",
                        "twelve": "12", "decibel": "db", "decibels": "db", "percent": "%"]

    private static let down = ["leiser", "runter", "down", "quieter", "softer", "lower"]

    static func clean(_ s: String) -> String {
        var t = s.lowercased().replacingOccurrences(of: "−", with: "-")
        t = t.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[!?;:"„“]|[.,](?!\d)"#, with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #" ein$"#, with: " an", options: .regularExpression)  // "schalt … ein", not the number
        t = t.split(separator: " ").map { words[String($0)] ?? String($0) }.joined(separator: " ")
        t = t.replacingOccurrences(of: #"- (?=\d)"#, with: "-", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(\d)db\b"#, with: "$1 db", options: .regularExpression)
        t = t.replacingOccurrences(of: #"^(bitte|okay|ok|hey|und|dann|jetzt|kannst du|please|and|then|now|can you|could you) "#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #" (bitte|mal|please)\b"#, with: "", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// A sentence runs through a good hundred patterns, so each is only built once.
    private static func compiled(_ p: String) -> NSRegularExpression? {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[p] { return r }
        guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")$") else { return nil }
        if cache.count > 1000 { cache.removeAll() }
        cache[p] = r
        return r
    }
    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func match(_ p: String, _ s: String) -> [String]? {
        guard let r = compiled(p),
              let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }

    /// "die kick und den bass" → ids, or nil if any part is not one clear track name.
    func resolve(_ phrase: String) -> [String]? {
        let p = phrase.replacingOccurrences(of: ",", with: " und ")
        if let whole = one(p) { return [whole] }
        var out: [String] = []
        for part in p.components(separatedBy: " und ").flatMap({ $0.components(separatedBy: " and ") }) {
            guard let id = one(part) else { return nil }
            out.append(id)
        }
        return out.isEmpty ? nil : out
    }

    private func one(_ phrase: String) -> String? {
        let p = phrase.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"^(die|der|das|den|dem|the|spur|track) "#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^(spur|track|gruppe) "#, with: "", options: .regularExpression)
        let k = Parser.key(p)
        guard !k.isEmpty else { return nil }
        if ["master", "main", "masterspur"].contains(k) { return "M" }
        for test in [{ $0 == k }, { $0 == k + "s" || $0 + "s" == k }] as [(String) -> Bool] {
            let hits = tracks.filter { test($0.key) }
            if hits.count == 1 { return hits[0].id }
            if hits.count > 1 { return nil }
        }
        return nil
    }

    public func parse(_ text: String) -> [JSON]? {
        if let r = text.range(of: Parser.overwriting, options: .regularExpression), r.lowerBound > text.startIndex {
            guard let l = parse(String(text[..<r.lowerBound])), l.allSatisfy({ Parser.overwritable.contains($0["op"] as? String ?? "") }) else { return nil }
            return l.map { $0.merging(["overwrite": true]) { $1 } }
        }
        let s = Parser.clean(text)
        return rules(text, s) ?? everyday(text, s)
    }

    private func rules(_ text: String, _ s: String) -> [JSON]? {
        if !text.contains("?"), !text.contains(";"), let actions = Quick.tracks(s) { return actions }
        if let result = studio(text, s) { return result }
        // Works on the original text, so the new name keeps its capitals.
        if let r = try? NSRegularExpression(pattern: #"^\s*(?:benenne?|nenne?)\s+den\s+clip\s+(?:in\s+)?(.+?)(?:\s+um)?[.!]?\s*$"#, options: .caseInsensitive),
           let g = r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let n = Range(g.range(at: 1), in: text),
           text[n].range(of: #"\b(auf|von|vom|im|bei)\b"#, options: .regularExpression) == nil {
            return [["op": "clip_rename", "name": String(text[n])]]
        }
        func m(_ p: String) -> [String]? { Parser.match(p, s) }
        let make = "(?:mach|mache|stell|stelle|setz|setze|dreh|drehe|zieh|ziehe|schalte|schalt|nimm|set|turn|make|put|bring|switch) "
        let num = #"(-?\d+(?:\.\d+)?)"#

        if m("stopp?|anhalten|halt|pause|höre? auf|aufhören|stop playing") != nil { return [["op": "stop"]] }
        if m("play|start|starte|abspielen|spiel ab|weiter|los") != nil { return [["op": "play"]] }
        if m("aufnahme|aufnehmen|aufnahme starten|starte aufnahme|starte die aufnahme|record") != nil { return [["op": "record"]] }
        if m("rückgängig|mach das rückgängig|mach es rückgängig|rückgängig machen|undo|undo that|zurücknehmen") != nil { return [["op": "undo"]] }
        if m("wiederherstellen|wiederholen|redo") != nil { return [["op": "redo"]] }
        if let g = m("(?:\(make)?(?:das |the )?)?(?:metronom|klick|click|metronome) (an|ein|aus|on|off)") {
            return [["op": "metronome", "on": !["aus", "off"].contains(g[0])]]
        }
        if let g = m("(?:\(make)?(?:das |the )?)?tempo (?:auf |to )?\(num)(?: bpm)?"), let v = Double(g[0]) { return [["op": "tempo", "number": v]] }
        if let g = m(#"(?:geh|gehe|spring|springe|go)(?: zu| zum| to)?(?: takt| bar) (\d+)"#), let v = Int(g[0]) { return [["op": "goto", "bar": v]] }
        if let g = m(#"(?:loop|loope)(?: von| from)?(?: takt| bars?)? (\d+) (?:bis|to)(?: takt)? (\d+)"#), let a = Int(g[0]), let b = Int(g[1]), b >= a {
            return [["op": "loop", "bar": a, "bars": b - a + 1]]
        }
        if let g = m(#"punch(?:-?in)?(?: von| from)?(?: takt| bars?)? (\d+) (?:bis|to)(?: takt)? (\d+)(?: ein| an)?"#), let a = Int(g[0]), let b = Int(g[1]), b >= a {
            return [["op": "punch", "side": "both", "bar": a, "bars": b - a + 1]]
        }
        if let g = m("(?:\(make))?(?:den |the )?loop (an|ein|aus|on|off)") { return [["op": "loop", "on": !["aus", "off"].contains(g[0])]] }
        if m("(?:alle )?solos? (?:aus|off)|(?:turn )?all solos off|unsolo all|clear (?:all )?solos?") != nil { return [["op": "unsolo"]] }

        let clip = "(?:den |diesen |the )?clip"
        if m("(?:dupliziere?|kopiere?|duplicate) \(clip)|\(clip) (?:duplizieren|kopieren)") != nil { return [["op": "duplicate_clip"]] }
        if let g = m("(?:kopiere?|dupliziere?|copy) \(clip) (?:auf|nach|zu|to) (?:takt|bar) (\\d+)"), let v = Int(g[0]) { return [["op": "duplicate_clip", "to_bar": v]] }
        if let g = m("(?:verschiebe?|schiebe?|move) \(clip) (?:auf|nach|zu|to) (?:takt|bar) (\\d+)"), let v = Int(g[0]) { return [["op": "move_clip", "to_bar": v]] }
        if m("(?:lösche?|entferne?|delete) \(clip)|\(clip) löschen") != nil { return [["op": "delete_clip"]] }
        if m("(?:spring |springe |geh |gehe )?(?:zum )?nächste[rn]? marker|(?:go to |jump to )?(?:the )?next marker") != nil { return [["op": "next_marker"]] }
        if m("(?:spring |springe |geh |gehe )?(?:zum )?(?:vorige[rn]?|vorherige[rn]?|letzte[rn]?) marker|(?:go to |jump to )?(?:the )?previous marker") != nil { return [["op": "prev_marker"]] }
        if m("(?:setze? |set )?(?:1 |a )?marker(?: hier| here| setzen)?") != nil { return [["op": "set_marker"]] }

        if let g = m(#"(?:starte?|spiele?|launch|play) (?:die )?(?:szene|scene) (\d+)(?: ab)?|(?:szene|scene) (\d+)(?: starten| abspielen)?"#) { return [["op": "fire_scene", "scene": g[0].isEmpty ? g[1] : g[0]]] }
        if m("(?:stoppe?|stop) alle (?:session-?)?clips|alle (?:session-?)?clips stoppen|stop all clips") != nil { return [["op": "stop_clips"]] }
        if m("(?:übersteuert|clippt) (?:etwas|was|irgendwas|irgendetwas|es)|(?:prüfe?|miss|check) (?:die |den |the )?(?:pegel|levels)|is anything clipping") != nil { return [["op": "levels"]] }
        if let g = m(#"(?:\#(make))?(?:den |die |the )?(?:takt|taktart|time signature) (?:auf |to )?(\d+/\d+)"#) { return [["op": "signature", "value": g[0]]] }
        if let g = m("wie laut ist (.+?)(?: gerade)?|how loud is (.+?)(?: right now)?"), let ids = resolve(g[0] + g[1]) { return [["op": "levels", "tracks": ids]] }
        if m("nächste[rs]? (?:preset|sound|sample|kit|treffer)|next (?:preset|sound|sample)") != nil, let t = selected { return [["op": "load_sound", "tracks": [t], "mode": "next"]] }

        func view(_ name: String, _ extra: JSON = [:]) -> [JSON] { [extra.merging(["op": "view", "name": name]) { $1 }] }
        let go = "(?:zeig|zeige|öffne|wechsel|wechsle|wechsele|geh|gehe|show|open|switch|go)(?: mir| me)?(?: in| zu| zur| zum| to)?(?: die| das| den| the)? "
        if m("(?:\(go))?session(?:-| )?(?:view|ansicht)?") != nil { return view("session") }
        if m("(?:\(go))?(?:arrangement|arrange)(?:-| )?(?:view|ansicht)?") != nil { return view("arrangement") }
        if let g = m("(?:blende |schalte? |mach |turn )?(?:den |die |das |the )?(browser|mixer|sends|returns|return-spuren|clip-ansicht|clip view|geräte-ansicht|device view|detailansicht|übersicht|overview) (1|an|aus|auf|zu|on|off|einblenden|ausblenden)") {
            let n = ["return-spuren": "returns", "clip-ansicht": "clip", "clip view": "clip", "geräte-ansicht": "devices", "device view": "devices", "detailansicht": "detail", "übersicht": "overview"]
            return view(n[g[0]] ?? g[0], ["on": !["aus", "zu", "off", "ausblenden"].contains(g[1])])
        }
        if m("vollbild|vollbildmodus|(?:toggle )?full ?screen") != nil { return view("fullscreen") }
        if m("(?:\(make)|zeig |zeige )?(?:die |alle |the |all )?(?:spuren|tracks) (?:schmaler|schmal|narrow|narrower)(?: machen)?") != nil { return view("track_width", ["value": "narrow"]) }
        if m("(?:\(make)|zeig |zeige )?(?:die |alle |the |all )?(?:spuren|tracks) (?:in )?(?:normaler breite|normal breit|normal width)(?: machen)?") != nil { return view("track_width", ["value": "normal"]) }
        if let g = m("(?:im arrangement )?(?:etwas |ein bisschen )?(raus|heraus|rein|hinein|hin|out|in)(?:zoomen)|zoome? (?:etwas |ein bisschen )?(raus|heraus|rein|hinein|out|in)") { return view("zoom", ["value": (g[0] + g[1]).hasSuffix("raus") || g[0] + g[1] == "out" ? "out" : "in"]) }
        if let g = m("(?:alle |all )?(?:gruppen|groups) (einklappen|zuklappen|ausklappen|aufklappen)|(fold|unfold) all groups") { return view("groups", ["on": ["einklappen", "zuklappen", "fold"].contains(g[0] + g[1])]) }

        func on(_ op: String, _ phrase: String, _ extra: JSON = [:]) -> [JSON]? {
            guard let ids = resolve(phrase) else { return nil }
            return [extra.merging(["op": op, "tracks": ids]) { $1 }]
        }
        if let g = m("(?:entstumme|unmute) (.+)") ?? m("(?:\(make))?(.+?) (?:nicht mehr stumm|wieder an|entstummen|unmuten)") { return on("unmute", g[0]) }
        if let g = m("(?:mute|stumm) (.+)") ?? m("(?:\(make))?(.+?) (?:auf )?(?:stumm|mute|muten|stummschalten)") { return on("mute", g[0]) }
        if let g = m("(?:solo aus|unsolo) (.+)") ?? m("(.+?) solo aus") { return on("unsolo", g[0]) }
        if let g = m("(?:\(make))?(.+?) (?:scharf|scharf machen|scharfschalten|scharfstellen)") ?? m("arm (.+)") { return on("arm", g[0]) }
        if let g = m("(?:\(make))?(.+?) (?:nicht mehr scharf|unscharf|entschärfen)") ?? m("disarm (.+)") { return on("disarm", g[0]) }
        if let g = m("solo (.+)") ?? m("(?:\(make))?(.+?) (?:auf )?solo") { return on("solo", g[0]) }
        if let g = m("(?:\(make))?(.+?) (?:um |by )?\(num) db (lauter|leiser|hoch|rauf|runter|up|down|louder|quieter|softer|lower|higher)"), let v = Double(g[1]), v >= 0 {
            return on("volume", g[0], ["change_db": Parser.down.contains(g[2]) ? -v : v])
        }
        // "turn the bass down by 2 db", "turn down the bass 2 db"
        if let g = m("(?:turn|bring|pull|push) (.+?) (up|down)(?: by)? \(num) db"), let v = Double(g[2]), v >= 0 { return on("volume", g[0], ["change_db": g[1] == "down" ? -v : v]) }
        if let g = m("(?:turn|bring|pull|push) (up|down) (.+?)(?: by)? \(num) db"), let v = Double(g[2]), v >= 0 { return on("volume", g[1], ["change_db": g[0] == "down" ? -v : v]) }
        if let g = m("(?:\(make))?(.+?) (?:auf|to) \(num) db"), let v = Double(g[1]) { return on("volume", g[0], ["db": v]) }
        if let g = m("(?:\(make)|pan |panne )?(.+?) \(num)(?: prozent| %|%)? (?:nach |to the )?(links|rechts|left|right)"), let v = Double(g[1]), (0...50).contains(v) {
            return on("pan", g[0], ["number": ["links", "left"].contains(g[2]) ? -v : v])
        }
        if let g = m("(?:\(make)|pan )?(.+?) (?:in die mitte|mittig|(?:to |in )?(?:the )?center)") { return on("pan", g[0], ["number": 0]) }
        return nil
    }
}
