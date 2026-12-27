import Foundation

/// Gives the AI only what a request needs: the matching parts of the instructions, a short list of plug-ins and a set without defaults.
/// What is missing the AI asks for with `need`, and gets it in a second round.
enum Context {
    struct Topic { let name: String, about: String, lines: [String], words: String }

    /// `lines`: how the lines in `Brain.system` begin that belong to the topic. A line without a topic always goes along.
    static let topics = [
        Topic(name: "devices", about: "setting any parameter of a device or plug-in, EQ, compressor, sidechain", lines: ["param:", "sidechain:"],
              words: #"eq|frequen|hertz|\bhz\b|khz|höhen|tiefen|mitten|bass-?anheb|kompress|compress|sidechain|threshold|ratio|attack|release|gain|filter|cutoff|resonan|drive|reverb|hall|echo|delay|feedback|dry|wet|limiter|ceiling|gate|utility|breite|breiter|mono|stereo|warm|hell|dumpf|matsch|dünn|scharf|schärf|druck|punch|parameter|regler|knob|macro|makro|kling|sound|einstell|mehr|weniger|länger|kürzer|decay|dreh|duck|pump|prozent|%|osc|lfo|low|high|bright|dark|muddy|harsh|cut|boost|filter|verzerr|sättig|satur|knee|makeup|phase|invert|noise|glue"#),
        Topic(name: "clips", about: "clips: moving, copying, cutting, deleting, looping, warping, quantizing, transposing, gain, groove", lines: ["quantize:", "move_clip:", "delete_clip;", "warp:", "split_clip:"],
              words: #"clip|quanti|transpon|halbton|semitone|oktav|octave|warp|groove|swing|schneid|zerschneid|\bcut\b|split|verschieb|schieb|\bzieh|kopier|duplizier|verdopp|copy|duplicate|move|lösch|delete|strophe|refrain|intro|outro|hook|bridge|verse|chorus|\bpart\b|kürz|takt|\bbars?\b|färb|umbenenn|nimm .*raus|entfern|remove|loop|schlag|beat"#),
        Topic(name: "automation", about: "changes over time: fades, sweeps, opening a send for a moment", lines: ["automate:"],
              words: #"automat|fade|blende|einblend|ausblend|\bfahr|sweep|langsam|allmählich|über .*takte|von takt|ab takt|in takt|im refrain|in der strophe|gradual|slowly|\bover\b|öffne|aufgeh|build|throw|steiger|anstieg|abfall|ganz auf|ganz zu|from bar|at bar|in bar"#),
        Topic(name: "notes", about: "writing MIDI notes, chords, drum patterns; changing them: velocity, length, humanize (menschlicher), probability, fit to a scale", lines: ["write_notes:"],
              words: #"note|akkord|chord|melod|basslin|bassläuf|riff|hook|arp|pattern|beat|groove|midi|velocity|anschlag|legato|human|menschlich|lebendig|locker|steif|maschin|roboter|natürlich|gefühlv|tonleiter|skala|scale|tonart|spiel|schreib|komponier|write|four on the floor|kick auf|snare auf|hi-?hat|moll|dur\b|major|minor|länge|staccato|wahrschein|probab"#),
        Topic(name: "listening", about: "measuring levels, listening, judging the sound, spectrum", lines: ["levels:", "hear:", "When <heard>", "show_spectrum:"],
              words: #"hör|kling|laut|leise genug|lufs|pegel|clip+t|übersteuer|peak|mono|matsch|spektrum|analy[sz]|frequenz|vergleich|mix|master|listen|sound|loud|level|spectrum|compare|fehlt|dumpf|dünn|scharf|muddy|thin|harsh|dull"#),
        Topic(name: "sounds", about: "searching and loading presets, kits and samples", lines: ["browse:"],
              words: #"preset|sound|sample|\bkit\b|lad|such|finde|vorhör|vorspiel|probehör|treffer|pad\b|simpler|load|search|find|preview|audition|nächste|vorige|next|previous|\bkick\b.*(tausch|ersetz)|drum ?rack|klang"#),
        Topic(name: "chains", about: "ready chains from PlugShelf", lines: ["find_chain", "When <chains>"], words: #"chain|kette|train\b|plugshelf|vocal-?strip|\bkeil"#),
        Topic(name: "session", about: "scenes, launching and recording session clips, time signature, scale", lines: ["Session view:", "signature:"],
              words: #"szene|scene|session|start|stopp|stop|feuer|launch|taktart|signature|\d/\d|tonart|skala|scale|moll|dur\b|major|minor|arrangement|aufnehm|aufnahme|record"#),
        Topic(name: "racks", about: "chains, pads and macros inside racks of the set", lines: ["Racks:", "add_chain:", "rack:"],
              words: #"rack|pad|chain|kette|macro|makro|choke|variation|layer|schicht|drumkit|drum kit|\bkit\b|hi-?hat|hihat|clap|zufall|random"#),
        Topic(name: "outputs", about: "tracks for the sounds of a Drum Rack or the outputs of a plug-in, grouping tracks", lines: ["split_pads:", "split_outputs:", "If the plug-in is not in the set", "group_tracks:"],
              words: #"grupp|group|ausgäng|ausgang|output|einzeln|eigene|separat|\beach\b|\bevery\b|overbridge|digitakt|digitone|elektron|kontakt|external|multi"#),
        Topic(name: "view", about: "how Live's window shows the set: views, zoom, track width", lines: ["view:", "\"Tracks take up"],
              words: #"ansicht|\bview\b|zoom|bildschirm|screen|schmal|breite?r?\b|platz|space|klapp|fold|zeig|show|blende|browser|mixer|vollbild|hide|versteck|groß|größ|klein|höher|niedriger|fenster|window|narrow|wide|übersicht|overview|darstell|seh"#),
        Topic(name: "markers", about: "locators", lines: ["set_marker:"], words: #"marker|locator|markier|abschnitt|section"#),
        Topic(name: "recording", about: "recording, punch, overdub, take lanes, monitoring, hardware inputs", lines: ["record:", "A new take lane", "overdub:", "For sources like"],
              words: #"aufnahm|aufnehm|\bnimm\b|record|punch|overdub|capture|einfang|gespielt|take|monitor|hörbar|eingang|input|kanal|channel|resampl|scharf|\barm\b|vorzähl|count|einsing|einspiel|ext\. in|\bbus\b|leite"#),
        Topic(name: "advice", about: "answering with knowledge and advice", lines: ["When <knowledge>", "Sound advice", "Speak like", "If your recommendation", "suggest stays"],
              words: #"empf|empfiehl|tipp|vorschl|soll(te)? ich|was tun|wieso|warum|recommend|suggest|advice|should i|klingen? .*\?|klingt"#)]

    /// `said`: the request and what was said just before, in lower case.
    static func matching(_ said: String) -> Set<String> {
        Set(topics.filter { said.range(of: $0.words, options: .regularExpression) != nil }.map(\.name))
    }

    /// The instructions with only these topics, and a line on what else there is. nil: everything.
    static func instructions(_ wanted: Set<String>?, plugins: Bool) -> String {
        guard let wanted else { return Brain.system }
        let out = topics.filter { !wanted.contains($0.name) }
        let lines = Brain.system.components(separatedBy: "\n").filter { l in !out.contains { $0.lines.contains { l.hasPrefix($0) } } }
        let more = out.map { "\($0.name) (\($0.about))" } + (plugins ? [] : ["plugins (the full list of installed plug-ins)"])
        return lines.joined(separator: "\n") + "\n\nThese instructions leave out some topics: \(more.joined(separator: "; ")). If the request needs one of them, return no actions, an empty reply and need = [names of those topics]; you get them at once. Never use an action that is not explained here, and never say that something is impossible before you have asked for the topic it belongs to."
    }

    // MARK: plug-ins

    static func key(_ s: String) -> String {
        let t = s.lowercased().replacingOccurrences(of: #"\biii\b"#, with: "3", options: .regularExpression).replacingOccurrences(of: #"\bii\b"#, with: "2", options: .regularExpression)
        return t.filter { $0.isLetter || $0.isNumber }
    }
    private static func parts(_ s: String) -> Set<String> {
        let c = Array(" " + s + " ")
        return c.count < 3 ? [s] : Set((0...(c.count - 3)).map { String(c[$0..<($0 + 3)]) })
    }

    /// The plug-ins whose names sound like something in the request; speech recognition rarely spells them right.
    static func plugins(_ all: [String], for said: String) -> [String] {
        let w = Parser.clean(said).split(separator: " ").map { key(String($0)) }.filter { !$0.isEmpty }
        let spoken = Set((1...3).flatMap { n in w.count < n ? [] : (0...(w.count - n)).map { w[$0..<($0 + n)].joined() } }.filter { $0.count > 2 })
        let grams = spoken.map { ($0, parts($0)) }
        let rated = all.map { p -> (String, Double) in
            let k = key(p), g = parts(k), first = key(String(p.split(separator: " ").first ?? ""))
            let best = grams.map { s, h -> Double in
                if s == k { return 2 }
                let alike = 2 * Double(g.intersection(h).count) / Double(g.count + h.count)
                return max(alike, s.count > 3 && (k.hasPrefix(s) || s == first) ? 1 : s.count > 4 && k.contains(s) ? 0.7 : 0)
            }.max() ?? 0
            return (p, best)
        }
        return rated.filter { $0.1 >= 0.4 }.sorted { $0.1 > $1.1 }.prefix(20).map(\.0)
    }

    // MARK: the set

    static let note = "In <set> missing values are the defaults: 0.0 dB, pan 0, not muted, not soloed, not armed, monitoring auto, no devices."

    static func compact(_ st: JSON, _ wanted: Set<String>?) -> JSON {
        var st = st
        st["fingerprint"] = nil
        for k in ["ok", "punch_in", "punch_out", "metronome", "playing"] where st[k] as? Bool == (k == "ok") { st[k] = nil }
        for (k, v) in st where v is NSNull || (v as? [Any])?.isEmpty == true { st[k] = nil }
        if let wanted {
            if wanted.isDisjoint(with: ["clips", "notes"]) { st["grooves"] = nil }
            if wanted.isDisjoint(with: ["session", "clips", "notes", "sounds"]) { st["scenes"] = nil }
        }
        st["tracks"] = (st["tracks"] as? [JSON] ?? []).map { t in
            var t = t
            if t["db"] as? String == "0.0 dB" { t["db"] = nil }
            if (t["pan"] as? NSNumber)?.intValue == 0 { t["pan"] = nil }
            for k in ["mute", "solo", "arm"] where t[k] as? Bool == false { t[k] = nil }
            if t["monitor"] as? String == "auto" { t["monitor"] = nil }
            for k in ["devices", "clips", "session_clips", "notes"] where (t[k] as? [Any])?.isEmpty == true { t[k] = nil }
            // the B side of EQ Eight does nothing in normal use and is half of its list
            t["params"] = (t["params"] as? JSON)?.mapValues { v in (v as? [String])?.filter { $0.range(of: #"^\d .* B="#, options: .regularExpression) == nil } ?? v }
            return t
        }
        return st
    }
}
