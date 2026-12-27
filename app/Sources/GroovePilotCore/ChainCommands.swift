import Foundation

enum ChainCommand: Equatable {
    case search(String, Int)
    case measure(String, Int)
    case load(Int, String?)
    case named(String, String?)
    case purpose(String,String,String?)
    case recommended
    case invalid

    static func parse(_ raw: String) -> Self? {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".!?")))
        func m(_ p: String) -> [String]? { Parser.match("(?i)" + p, q) }
        let count = #"(?:([1-9]|eine|zwei|drei|vier|fünf|sechs|sieben|acht|neun|one|two|three|four|five) )?"#
        func amount(_ word: String) -> Int {
            let w = word.lowercased()
            return w.isEmpty ? 3 : Int(Parser.words[w] ?? w) ?? 1
        }
        let chain = #"(?:chains?|ketten?)"#
        if let g = m(#"hör(?:e)? (?:dir )?(.+?) an und (?:schlage?|empfiehl) (?:mir )?"# + count + chain + #"(?: vor)?"#)
            ?? m(#"listen to (.+?) and suggest "# + count + "chains?") {
            return .measure(g[0], amount(g[1]))
        }
        if let g = m(#"(?:analysiere?|analyze|analyse|hör(?:e)?(?: dir)?|listen to) (.+?)(?: an)?(?: und (?:empfiehl|schlage?) mir eine chain(?: vor)?)?"#),
           !raw.contains("?"), g[0].lowercased() != "auf", !Purpose.matches(g[0],"und|and|oder|or|warum|wie") {
            let item = g[0].replacingOccurrences(of:#"(?i)^(?:den |die |das |meinen |meine |the )"#,with:"",options:.regularExpression)
            if ["mix","song","master","main"].contains(item.lowercased()) { return .measure("Master",3) }
            if ["spur","ausgewählte spur","aktuelle spur","selected track","track"].contains(item.lowercased()) { return .measure("",3) }
            return .measure(item,3)
        }
        if m(#"(?:nimm|lade?|übernimm|load|use) (?:die |deine |the )?(?:empfehlung|empfohlene chain|recommendation|recommended chain)"#) != nil {
            return raw.contains("?") ? .invalid : .recommended
        }
        let unclear = "ohne|nicht|kein|without|no|not|danach|dann"
        let target = #"(?: (?:auf|on|onto|to) (.+))?"#
        let number = #"(erste|ersten|zweite|zweiten|dritte|dritten|vierte|vierten|fünfte|fünften|sechste|siebte|achte|neunte|first|second|third|fourth|fifth|eins|zwei|drei|vier|fünf|sechs|sieben|acht|neun|one|two|three|four|five|\d+)[.]?"#
        if let g = m(#"(?:nimm|lade?|packe?|load|take|use) (?:die |the )?(?:(?:chain|kette|nummer|number|nr\.?) )?"# + number + #"(?: chain| kette)?"# + target) {
            let lower = q.lowercased()
            guard lower.range(of: #"\b(chain|kette|nummer|number|nr)\b"#,options:.regularExpression) != nil ||
                    !g[0].first!.isNumber && lower.hasPrefix("nimm die ") ||
                    lower.hasPrefix("take the ") || lower.hasPrefix("use the ") else { return nil }
            let w = g[0].lowercased()
            let ordinals = ["erste","zweite","dritte","vierte","fünfte","sechste","siebte","achte","neunte"]
            let en = ["first","second","third","fourth","fifth"]
            let n = Int(Parser.words[w] ?? w) ?? (ordinals.firstIndex(where:{ w == $0 || w == $0+"n" }) ?? en.firstIndex(of:w) ?? -1) + 1
            guard !raw.contains("?"), n > 0 else { return .invalid }
            return .load(n, g[1].isEmpty ? nil : g[1])
        }
        if let g = m(#"(?:lade?|nimm|packe?|load|use|insert) (?:mir )?(?:eine |die |a |the )?(?:plugshelf[ -]?)?(?:chain|kette) (?:für |mit |for |by purpose |nach purpose |nach zweck |purpose:? ?)(.+?)(?: (?:auf|on|onto) (.+))?"#) {
            guard !raw.contains("?"), !Purpose.matches(g[0],unclear), let id = Purpose.id(g[0]) else { return .invalid }
            return .purpose(id,g[0],g[1].isEmpty ? nil : g[1])
        }
        // "eine Punch-Chain" asks for a purpose, "die Clean Pop Vocal Chain" names one chain
        if let g = m(#"(?:lade?|nimm|packe?|load|use) (?:mir )?(eine |die |a |the )?(.+?)[ -](?:chain|kette)(?: (?:auf|on|onto) (.+))?"#) {
            guard !raw.contains("?"), !Purpose.matches(g[1],unclear), !["die","eine","a","the"].contains(g[1].lowercased()) else { return .invalid }
            guard !g[2].contains(",") else { return nil }  // more was said about the sound
            let track = g[2].isEmpty ? nil : g[2]
            if let id = Purpose.id(g[1]), !["die ","the "].contains(g[0].lowercased()) || Purpose.only(g[1]) { return .purpose(id,g[1],track) }
            return .named(g[1],track)
        }
        if let g = m(#"(?:lade?|packe?|load|insert) (?:die |the )?(?:plugshelf[ -]?)?(?:chain|kette) [„"]?(.+?)[“"]?"# + target) {
            guard !raw.contains("?"), !g[0].first!.isNumber else { return .invalid }
            return .named(g[0], g[1].isEmpty ? nil : g[1])
        }
        if let g = m(#"(?:zeig(?:e)?|such(?:e)?|empfiehl|schlage?|show|suggest|find|recommend) (?:mir |me )?"# + count + #"(?:plugshelf[ -]?)?"# + chain + #" (?:für|for) (.+?)(?: vor)?"#)
            ?? m(#"(?:welche|what) "# + count + chain + #" (?:gibt es für|passen zu|for) (.+)"#) {
            return .search(g[1], amount(g[0]))
        }
        if let g = m(#"(?:zeig(?:e)?|such(?:e)?|empfiehl|schlage?|show|suggest|find|recommend) (?:mir |me )?"# + count + #"(.+?)[ -]"# + chain + #"(?: vor)?"#) {
            return .search(g[1],amount(g[0]))
        }
        if let g = m(#"plugshelf(?:\s*:\s*|\s+)(.+)"#) { return .search(g[0],5) }
        return nil
    }

    static func track(_ phrase: String?, _ st: JSON) throws -> (String,String,JSON) {
        let id: String?
        if let phrase {
            let ids = Parser(state:st).resolve(phrase.lowercased())
            id = ids?.count == 1 ? ids?.first : nil
        } else { id = st["selected_track"] as? String }
        guard let id, let t = (st["tracks"] as? [JSON])?.first(where: { $0["id"] as? String == id }),
              let name = t["name"] as? String else {
            throw BridgeError(L("Spur nicht eindeutig. Nenne genau eine Spur oder wähle sie in Live aus.","Choose one unambiguous track or select it in Live."))
        }
        return (id,name,t)
    }

    static func query(_ q: String) -> String {
        q.lowercased().replacingOccurrences(of: #"\bwarme[nrs]?\b"#,with:"warm",options:.regularExpression)
            .replacingOccurrences(of: #"\b(vocals|gesang|stimme)\b"#,with:"vocal",options:.regularExpression)
            .replacingOccurrences(of: #"\b(eine|einen|den|die|der)\b"#,with:"",options:.regularExpression)
            .trimmingCharacters(in:.whitespaces)
    }

    // Broad spectral tendencies, not a diagnosis. Only reorder existing matches.
    static func rank(_ rows: [Shelf.Chain], _ measurement: JSON) throws -> ([Shelf.Chain],String) {
        guard let curve = measurement["average"] as? [Double], curve.count == 120,
              curve.allSatisfy({ $0.isFinite }), (curve.max() ?? -200) > -110,
              Set(curve).count > 1 else { throw BridgeError(L("Keine verwertbare Frequenzmessung.","No usable spectrum.")) }
        let bands = Ears.balance(curve, { _ in 0 })
        guard bands.count == 8 else { throw BridgeError("Kein Spektrum") }
        let diff = bands[6].1 - bands[3].1
        let keywords: [String], note: String
        if diff < -5 {
            keywords = ["air","presence","bright","clarity","clear","crisp","präsenz","brillanz"]
            note = L("Suche nach mehr Präsenz.","Looking for more presence.")
        } else if diff > 5 {
            keywords = ["warm","smooth","soft","de-ess","deess","tape","sanft"]
            note = L("Suche nach weicheren Höhen.","Looking for smoother highs.")
        } else {
            keywords = []
            note = L("Keine klare Tendenz, Reihenfolge nach Spurtyp.","No clear tilt, ranked by track type.")
        }
        func score(_ c: Shelf.Chain) -> Int {
            let s = (c.name + " " + c.aim).lowercased()
            return keywords.filter { s.contains($0) }.count
        }
        let sorted = rows.enumerated().sorted { a,b in
            let x = score(a.element), y = score(b.element)
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
        let delta = String(format:"%+.1f",diff)
        let info = L("5–10 kHz gegenüber 250–500 Hz, rosa gewichtet: ","5–10 kHz vs 250–500 Hz, pink-weighted: ")
        return (sorted, info + delta + " dB. " + note)
    }
}
