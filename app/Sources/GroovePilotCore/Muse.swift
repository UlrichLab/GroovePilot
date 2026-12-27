import Foundation

/// What a sentence about new music asks for.
struct MusicWish: Equatable {
    var kind = ""  // chords melody bass drums arp scale band ensemble part tracks
    var instruments = [String](), ensemble: Int?
    var key: Int?, flats = false, scale: String?, style: String?, progression: String?, chords = [String]()
    var bars: Int?, at: Int?, scene: Int?, target: String?
    var playing: String?, together = false, kontakt = false, file = false, whole = false, rich = false
    var voicing: String?, order: String?, euclid = [Int]()
}

/// Understands requests for music without the AI and turns them into clips, tracks or a MIDI file.
/// Every word of the sentence has to be known; otherwise it is left to the next rule or the AI.
final class Muse {
    struct Part { let name: String, instrument: Instrument, notes: [Note], sounds: [String]; var target: String?; var drums: [(sound: String, note: Note)]?
        var clips: [(name: String, bar: Int, bars: Int, notes: [Note])] = [] }
    private(set) var last: (wish: MusicWish, turn: Int, tracks: [String])?
    var ask: (JSON) throws -> JSON = { try Bridge.send($0, timeout: $0["cmd"] as? String == "run" ? 300 : 20) }

    // MARK: reading the sentence

    private static let german = "cis|dis|eis|fis|gis|ais|his|ces|des|es|fes|ges|as|hes", noteWord = "(?:\(german)|[a-h](?: ?sharp| ?flat|[#b♯♭])?)"
    private static let types: [(String, String)] = [
        ("chords", "akkordfolgen?|akkord progression|akkorde?|chord progressions?|chords?|progressions?|harmonien?|harmonies|harmony"), ("melody", "melodien?|melody|melodies|melodie|hook ?lines?|hooks?|thema|theme|solo"),
        ("bass", "bass ?lines?|basslinien?|bassläufe?|basslauf|walking bass|bass"), ("drums", "drum ?beats?|drum ?patterns?|drum ?grooves?|drums?|beats?|schlagzeug ?(?:pattern|beat|groove)?|rhythmus|rhythmen|grooves?"),
        ("stab", "chord ?stabs?|stabs?"), ("lead", "leads?|lead ?lines?|riffs?|synth ?lines?|topline"), ("acid", "acid ?lines?|303 ?lines?"), ("roll", "build ?ups?|snare ?rolls?|drum ?rolls?|risers?"), ("hats", "hi ?hats?|hats?"), ("perc", "percussion ?loops?|percussions?|perkussion"), ("counter", "gegenmelodien?|counter ?melod(?:y|ies)|gegenstimmen?"), ("arp", "arpeggios?|arpeggien|arps?"), ("scale", "tonleitern?|skalen?|scales?"),
        ("band", "songs?|drops?|songidee|song ideen?|track ideen?|arrangements?|bandarrangement|band|loop ideen?|ideen?|ideas?|instrumental|komposition|composition|stück|musik ?stück|music|musik|piece")]
    private static let moods: [(String, String)] = [("major", "fröhliche[nrs]?|glückliche[nrs]?|happy|heitere[nrs]?|cheerful"), ("minor", "traurige[nrs]?|sad|melancholische[nrs]?|melancholic|emotionale[nrs]?|emotional"), ("phrygian", "düstere[nrs]?|dunkle[nrs]?|dark|bedrohliche[nrs]?|böse[nrs]?|evil"),
        ("lydian", "verträumte[nrs]?|traumhafte[nrs]?|dreamy|schwebende[nrs]?|magische[nrs]?|magical"), ("doubleharmonic", "mystische[nrs]?|mystical|geheimnisvolle[nrs]?")]
    private static let fillers = #"und|and|mit|with|für|for|in|im|ins|der|die|das|den|dem|des|ein|eine|einen|einer|eines|einem|a|an|the|mir|me|uns|bitte|mal|neue[nrs]?|new|schöne[nrs]?|coole[nrs]?|nice|cool|als|as|von|of|aus|from|zu|to|stil|style|art|typische[nrs]?|passende[nrs]?|midi|clips?|spuren|spur|tracks?|instrumente?n?|instruments?|jedes?|jeweils|each|every|alle|all|eigene[nrs]?|own|verschiedene[nrs]?|mehrere[nrs]?|several|separate[nrs]?|lang|long|dazu|1|mehrspurige[nrs]?|multitrack|gleichzeitig|at once|noten|notes|tonart|key|mach|sounds?|klang|klänge[n]?|gespielt|von|teile?|parts?|stimmen?|voices?|it|es|on|auf|etwas|something|richtige[nrs]?|echte[nrs]?|komplexe[nrs]?|anspruchsvolle[nrs]?|complex|komplette[nrs]?|ganze[nrs]?|full|complete|draus|daraus"#
    private static let verb = #"^(?:kannst du |könntest du |can you |could you )?(?:mach|mache|machst|schreib|schreibe|schreibst|erstell|erstelle|erstellst|erstellen|erzeug|erzeuge|erzeugen|komponier|komponiere|komponieren|generier|generiere|generieren|bau|baue|leg|lege|gib|spiel|spiele|ich will|ich möchte|ich wollte?|ich brauche|ich hätte gerne?|create|make|write|compose|generate|build|give|add|play|i want|i need) "#

    static func read(_ text: String, _ parser: Parser) -> MusicWish? {
        guard Parser.orders(text), text.count < 260 else { return nil }
        var w = MusicWish(), original = text.replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-")
        // chord names and numerals need their capitals
        let one = #"(?:[A-H][#b♯♭]?(?:maj|min|mmaj|m|M|dim|aug|sus|add|alt|no|[#b♯♭+°øΔ()]|\d|6/9)*(?:/[A-H][#b]?)?)"#
        let roman = #"(?:[#b♭]?(?:VII|VI|IV|V|III|II|I|vii|vi|iv|v|iii|ii|i)(?:maj|sus|add|alt|[#b♯♭+°ø]|\d)*(?:/[iIvV]+)?)"#
        for p in [one, roman] {
            if let r = original.range(of: #"(?<![\p{L}#])\#(p)(?:\s*[-,|\s]\s*\#(p))+(?![\p{L}#\d])"#, options: .regularExpression) {
                let found = original[r].split { " -,|".contains($0) }.map(String.init)
                if found.count >= 2, found.count <= 32, !(found.count == 2 && found.allSatisfy { $0.count == 1 } && p == one) {
                    w.chords = found.map { $0.replacingOccurrences(of: "♭", with: "b") }; original.replaceSubrange(r, with: " "); break
                }
            }
        }
        original = original.replacingOccurrences(of: #"(?i)\bquart(akkorde|voicing)"#, with: "Quart $1", options: .regularExpression)
        // "2-5-1" is read like "2 5 1"
        if let r = original.range(of: #"(?<![\w-])[1-7](?:-[1-7]){2,}(?![\w-])"#, options: .regularExpression) { original.replaceSubrange(r, with: original[r].replacingOccurrences(of: "-", with: " ")) }
        original = original.replacingOccurrences(of: #"(?i)(drop)-(\d)"#, with: "$1 $2", options: .regularExpression)
        var s = " " + Parser.clean(original.replacingOccurrences(of: #"(?<=\p{L}|\d)-(?=\p{L})"#, with: " ", options: .regularExpression)) + " "
        s = s.replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: "’", with: "'")
        func take(_ p: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: "(?<![\\p{L}\\d#])(?:" + p + ")(?![\\p{L}\\d#])"), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let whole = Range(m.range, in: s) else { return nil }
            let g = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
            s.replaceSubrange(whole, with: " ")
            s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            return g
        }
        func longest(_ names: [(String, String)]) -> String? {
            for (name, id) in names.sorted(by: { $0.0.count > $1.0.count }) where s.contains(name) { if take(NSRegularExpression.escapedPattern(for: name)) != nil { return id } }
            return nil
        }
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        var ordered = false
        if let r = (trimmed + " ").range(of: verb, options: .regularExpression) { ordered = true; s = " " + String((trimmed + " ")[r.upperBound...]); if take("an$|an(?= $)") != nil {} }
        if take("(?:mit |with )?(?:reharmonisier\\p{L}*|reharmoni[sz]\\p{L}*|durchgangsakkorden?|passing chords?|zwischendominanten|secondary dominants)") != nil { w.rich = true }
        if take("(?:als |as )?(?:eine[n]? |a )?midi ?(?:datei(?:en)?|files?)") != nil { w.file = true }
        if take("(?:mit |with |aus |from )?(?:meinen |meiner |my )?kontakt(?: librar(?:y|ies|ys)| klängen| sounds?| instrumenten| instruments)?") != nil { w.kontakt = true }
        if take("dazu passend\\p{L}*|passend dazu|passend|dazu|to match|matching") != nil { w.together = true }
        // voicings: adjectives like "offen" only count next to "Voicing", "Lage" or "Akkorde"
        let generic = Set(["fourths", "spread", "open", "close", "slash"])
        for v in Voicing.styles {
            let tail = "(?: (?:voicings?|lage|position|akkorde[n]?|chords?|triads?))"
            if take("(?:mit |in |als |with |as )?(?:" + v.words + ")" + tail + (generic.contains(v.id) ? "" : "?")) != nil { w.voicing = v.id; break }
        }
        if w.voicing == nil, take("(?:mit |with )?(?:schönen |guten |besseren |nice |good )?voicings?") != nil { w.voicing = "auto" }
        if let g = take("(?:euklidische[nrsm]?|euclidean)(?: (?:rhythmus|rhythmen|beat|pattern|rhythm|groove))? (?:mit )?(\\d+) ?(?:in|auf|von|over|of|aus|/|zu)? ?(\\d+)"), let k = Int(g[1]), let n = Int(g[2]) { guard k > 0, k <= n, n <= 32 else { return nil }; w.euclid = [k, n] }
        for (id, p) in [("updown", "auf und ab|rauf und runter|up and down|up down"), ("downup", "ab und auf|runter und rauf|down and up|down up"), ("converge", "von außen nach innen|outside in|converge"), ("diverge", "von innen nach außen|inside out|diverge"), ("thumb", "daumen ?arpeggio|thumb"), ("pinky", "pinky"), ("up", "aufwärts|upwards"), ("down", "abwärts|downwards")] where w.order == nil && trimmed.contains("arp") { if take(p) != nil { w.order = id } }
        if let g = take("(?:ab |bei |from |at )(?:takt |bar )(\\d+)") { w.at = Int(g[1]) }
        if let g = take("(?:in |auf )?(?:szene|scene) (\\d+)") { w.scene = Int(g[1]) }
        if let id = longest(Styles.progressions.flatMap { p in p.aliases.map { ($0, p.id) } }) { w.progression = id }
        if let g = take("(?:über |over |for |für )?(\\d+) ?(?:takte?n?|bars?|taktige[nrs]?)") { guard let n = Int(g[1]), (1...128).contains(n) else { return nil }; w.bars = n }

        var kinds = [String]()
        // key: a root with a scale, a root after "in", or a scale alone
        let scales = Theory.scales.flatMap { s in s.aliases.map { ($0, s.id) } }.sorted { $0.0.count > $1.0.count }
        for (name, id) in scales where s.contains(name) {
            let n = NSRegularExpression.escapedPattern(for: name)
            if let g = take("(?:in |von |of )?(?:der |the )?(?:tonart |key of )?(\(noteWord)) ?\(n)(?:e[nrs]?)?(?: skala| tonleiter| scale)?") {
                let de = ["dur", "moll"].contains { name.contains($0) }
                guard let r = Theory.root(g[1], german: de) else { continue }
                (w.key, w.flats, w.scale) = (r.0, r.1, id); break
            }
        }
        if take("acid ?lines?|303 ?lines?") != nil { kinds.append("acid") }
        // before a style is read: "phrygisch" is a scale, "drum and bass" is a style
        let styles = Styles.all.flatMap { s in s.aliases.map { ($0, s.id) } }
        if s.contains(" drum and bass ") || s.contains(" drum und bass ") || s.contains(" r and b ") { w.style = longest(styles.filter { $0.0.contains(" and ") || $0.0.contains(" und ") }) }
        if w.key == nil, let g = take("in (?:der tonart |the key of |key of )?(\(noteWord))"), !(g[1] == "a" && s.range(of: "\\p{L}", options: .regularExpression) != nil && !text.contains("in A")), let r = Theory.root(g[1], german: false) { (w.key, w.flats) = (r.0, r.1) }
        // the longest match wins, whichever table it is from: "string quartet" before "strings"
        if let g = take("(?:auf|on|in) (?:der |die |den |dem |the )?(?:ausgewählte[nr]? |selected |aktuelle[nr]? )(?:spur|track)") { _ = g; w.target = parser.selected; if w.target == nil { return nil } }
        for lead in ["auf der spur ", "auf die spur ", "auf spur ", "in die spur ", "on track ", "auf ", "on "] where w.target == nil {
            guard let r = s.range(of: " " + lead) else { continue }
            let words = s[r.upperBound...].split(separator: " ").map(String.init)
            for n in stride(from: min(6, words.count), to: 0, by: -1) {
                let phrase = words.prefix(n).joined(separator: " ")
                if let ids = parser.resolve(phrase), ids.count == 1 { w.target = ids[0]; s = String(s[..<r.lowerBound]) + " " + words.dropFirst(n).joined(separator: " ") + " "; break }
            }
        }
        if w.style == nil {
            let clash = Set(["akustisch", "acoustic", "score", "son", "film", "episch", "electro"])
            var plain = [(String, String)](), late = [(String, String)]()
            for (name, id) in styles { for end in ["", "er", "e", "en", "es"] { if clash.contains(name) { late.append((name + end, id)) } else { plain.append((name + end, id)) } } }
            w.style = longest(plain) ?? longest(late)
        }
        if w.style != nil, kinds.isEmpty, take("loops?") != nil { kinds.append("band") }
        if w.scale == nil, let id = longest(scales) { w.scale = id }
        for (id, p) in moods where take(p) != nil { if w.scale == nil { w.scale = id } }
        for (id, p) in [("pizzicato", "pizzicato|gezupfte?"), ("tremolo", "tremolo"), ("spiccato", "spiccato|staccato|kurze[nrs]? noten"), ("", "legato|sustain|lange[nrs]? noten")] where take(p) != nil { w.playing = id.isEmpty ? nil : id }

        if take("(?:allen?|jedes?|jeden|every|all)(?: the)? (?:orchester ?instrumente?n?|orchestral instruments?|instrumente? (?:im|des|eines|vom) (?:orchesters?)|instruments? (?:in|of) (?:the|an) orchestra)|orchester ?instrumente?n?") != nil {
            w.kind = "tracks"; w.instruments = Orchestra.everyone
        }
        let groups = Orchestra.ensembles.enumerated().flatMap { i, e in e.aliases.map { ($0, i) } }.sorted { $0.0.count > $1.0.count }
        if w.instruments.isEmpty { for (name, i) in groups where s.contains(name) { if take(NSRegularExpression.escapedPattern(for: name)) != nil { w.ensemble = i; break } } }
        let players = Orchestra.all.filter { $0.id != "drums" }.flatMap { i in i.aliases.flatMap { [($0, i.id)] } }
        // "bass" and "lead" are music words; the instruments called so have longer names
        for _ in 0..<24 { if let id = longest(players) { if !w.instruments.contains(id) { w.instruments.append(id) } } else { break } }
        // "a quartet of violin and cello" is a string quartet; other quartets need their four players named
        let bows: Set<String> = ["violin1", "violin2", "violin", "viola", "cello", "strings"]
        if w.ensemble == nil, Set(w.instruments) == Set(Composer.quartetSeats) { w.ensemble = 3; w.instruments = [] }
        if w.ensemble == 3, !w.instruments.isEmpty { if bows.isSuperset(of: w.instruments) { w.instruments = [] } else if w.instruments.count == 4 { w.ensemble = nil } }
        if w.ensemble == 3 { _ = take("(?:4|vier|four) (?:einzelnen? |eigenen? |midi )?(?:spuren|stimmen|tracks|voices|parts)") }
        for (id, p) in types where take(p) != nil { kinds.append(id) }
        for id in ["drums"] where take("schlagzeug|drumset|drum kit") != nil && !kinds.contains(id) { kinds.append(id) }
        func says(_ p: String) -> Bool { text.range(of: #"(?i)\b(?:"# + p + #")\b"#, options: .regularExpression) != nil }
        if w.voicing != nil || !w.euclid.isEmpty { while take("mit|in|als|with|as") != nil {} }
        let bare = w.key == nil && w.scale == nil && w.style == nil && w.bars == nil && w.chords.isEmpty && w.progression == nil
        let onlyTracks = bare && kinds.isEmpty && w.ensemble == nil && says("spur|spuren|tracks?|midi-?spur(?:en)?") && !says("clips?")
        let shaped = take("(?:mit |with )?(?:intro|strophen?|refrain|verse|chorus|songaufbau|aufbau|structure|form)(?: und (?:intro|strophen?|refrain|aufbau))*") != nil
        w.whole = says("\\p{L}*(?:songs?|stücke?|stueck|komposition(?:en)?|arrangements?|sinfonie|symphonie|sonate)|pieces?|compositions?|symphony|sonata") || shaped
        if take("sinfonie|symphonie|symphony") != nil, w.ensemble == nil { w.ensemble = 0 }
        while take(fillers) != nil {}
        guard s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }

        if !w.euclid.isEmpty { guard kinds.allSatisfy({ ["drums", "perc"].contains($0) }) else { return nil }; kinds = ["euclid"] }
        if w.voicing != nil, kinds.isEmpty, w.ensemble == nil, w.instruments.count < 2, w.style == nil || !w.whole { kinds = ["chords"] }
        // what is it all together?
        if kinds.count > 1 {
            if kinds.contains("band") { kinds = kinds.count == 2 && !["chords", "melody", "bass", "drums", "arp", "stab", "lead", "acid", "counter"].contains(where: kinds.contains) ? kinds : ["band"] }
            else if kinds.contains("scale") { return nil } else { w.instruments += kinds.map { "#" + $0 }; kinds = ["band"] }
        }
        if w.kind == "tracks" { w.kind = kinds.isEmpty && w.key == nil && w.style == nil && w.bars == nil ? "tracks" : "ensemble" }
        else if w.ensemble != nil { w.kind = "ensemble"; if !w.instruments.isEmpty { return nil } }
        else if let k = kinds.first { w.kind = w.instruments.count > 1 && !w.instruments.contains { $0.hasPrefix("#") } ? "ensemble" : k }
        else if !w.instruments.isEmpty { w.kind = onlyTracks ? "tracks" : w.instruments.count > 1 ? "ensemble" : "part" }
        else if !w.chords.isEmpty || w.progression != nil { w.kind = "chords" }
        else if w.style != nil, ordered { w.kind = "band" }
        else { return nil }
        let detail = w.key != nil || w.scale != nil || w.style != nil || !w.chords.isEmpty || w.progression != nil
        guard ordered || detail && ["chords", "melody", "bass", "drums", "arp", "scale", "ensemble", "part", "stab", "lead", "acid", "roll", "hats", "perc", "counter", "euclid"].contains(w.kind) && !(w.kind == "part" && !detail) else { return nil }
        if w.target != nil, ["band", "ensemble", "tracks"].contains(w.kind) { return nil }
        // "the song", "the bass": something that is already there
        if !detail, w.instruments.isEmpty, w.ensemble == nil, text.range(of: #"(?i)\b(?:den|das|die|the)\b"#, options: .regularExpression) != nil, !w.together { return nil }
        // "Erstelle Bass" alone could be anything
        if ["bass", "band", "part"].contains(w.kind), !detail, w.bars == nil, !w.together, !w.file, w.target == nil, text.split(separator: " ").count < 3 { return nil }
        return w
    }

    // MARK: composing

    func compose(_ w: MusicWish, _ st: JSON, turn: Int) throws -> (parts: [Part], note: String, bars: Int) {
        let r = try composeOnce(w, st, turn: turn)
        return (r.parts, r.note, r.bars)
    }

    /// A whole piece: every section has its own harmony, players, height and force; sections that return bring their tune back.
    func arrange(_ w: MusicWish, _ st: JSON, turn: Int) throws -> (parts: [Part], note: String, bars: Int, marks: [(String, Int)]) {
        let family = w.kind == "ensemble" && w.style.map({ [.pop, .rock, .club].contains(Form.family($0)) }) ?? true ? Family.art : Form.family(w.style)
        let sections = Form.fitted(Form.sections(family), w.bars)
        var out = [Part](), first = "", at = 1, marks = [(String, Int)](), lines = [String]()
        for (n, s) in sections.enumerated() {
            var one = w; one.bars = s.bars; one.whole = false
            let r = try composeOnce(one, st, turn: turn, section: s, final: n == sections.count - 1)
            if n == 0 { first = r.note }
            marks.append((s.label, at)); lines.append("\(s.label) (\(s.bars)): \(r.chords)")
            for p in r.parts where !p.notes.isEmpty {
                if let k = out.firstIndex(where: { $0.name == p.name }) { out[k].clips.append((s.label, at, s.bars, p.notes)); out[k].drums = (out[k].drums ?? []) + (p.drums ?? []) }
                else { var q = p; q.clips = [(s.label, at, s.bars, p.notes)]; out.append(q) }
            }
            at += s.bars
        }
        let head = first.components(separatedBy: "\n").filter { !$0.contains(" – ") || $0.contains("BPM") }.joined(separator: "\n")
        return (out, head + "\n" + lines.joined(separator: "\n"), at - 1, marks)
    }

    func composeOnce(_ w: MusicWish, _ st: JSON, turn: Int, section: Section? = nil, final: Bool = false) throws -> (parts: [Part], note: String, bars: Int, chords: String) {
        let style = (w.style ?? (w.kind == "acid" ? "acid" : nil)).map(Styles.get)
        let meter = st["signature"] as? String ?? "4/4", m = meter.split(separator: "/").compactMap { Double($0) }
        let bar = m.count == 2 ? m[0] * 4 / m[1] : 4
        if let s = style, s.meter != meter, s.meter != "4/4" || Styles.beats[s.drums] != nil && ["band", "drums"].contains(w.kind) {
            throw BridgeError(L("\(s.label) steht im \(s.meter)-Takt, dein Set im \(meter). Sag zuerst „Taktart auf \(s.meter)“.", "\(s.label) is in \(s.meter), your set in \(meter). First say “Time signature \(s.meter)”."))
        }
        // key: as said, else the one of the set, else what the style likes on A or C
        var id = w.scale ?? style?.mode ?? "", root = w.key, flats = w.flats
        let set = (st["scale"] as? String)?.split(separator: " ", maxSplits: 1).map(String.init)
        if root == nil, let s = set, let r = Theory.root(s[0], german: false) {
            root = r.0; flats = r.1
            if w.scale == nil, s.count > 1, let known = Theory.scales.first(where: { $0.en.lowercased() == s[1].lowercased() }) { id = known.id }
        }
        // chords were given but no key: the key that holds most of their notes; the last and first chord decide a tie
        if w.key == nil, w.scale == nil, !w.chords.isEmpty {
            let list = w.chords.compactMap(Theory.chord)
            if list.count == w.chords.count, let a = list.first, let z = list.last {
                var best = (-1.0, 0, "major")
                for k in 0..<12 { for s in ["major", "minor"] {
                    let pcs = Set(Theory.scale(s).steps.map { ($0 + k) % 12 }), third = s == "major" ? 4 : 3
                    var p = list.reduce(0.0) { $0 + Double($1.pcs.filter(pcs.contains).count) / Double($1.pcs.count) }
                    for (c, x) in [(a, 0.3), (z, 0.35)] where c.root == k && c.tones.contains(third) { p += x }
                    for (c, n) in zip(list, list.dropFirst()) where n.root == k && c.root == (k + 7) % 12 && c.tones.contains(4) && n.tones.contains(third) { p += 0.4 }
                    if p > best.0 { best = (p, k, s) }
                } }
                root = best.1; id = best.2; flats = Theory.flats(best.1, Theory.scale(best.2))
            }
        }
        if id.isEmpty { id = w.progression.map { Styles.progression($0).minor ? "minor" : "major" } ?? "minor" }
        if let p = w.progression, w.scale == nil { id = Styles.progression(p).minor ? "minor" : "major" }
        let scale = Theory.scale(id), minor = scale.steps.contains(3) && !scale.steps.contains(4)
        let r = root ?? (minor ? 9 : 0)
        let sharp = w.key != nil && !flats && ![0, 2, 4, 5, 7, 9, 11].contains(r)  // said as "F#" or "Fis"
        var key = Key(root: r, scale: scale, flats: flats || (!sharp && Theory.flats(r, scale)))
        // sections with the same letter share their tune, whatever their length or force
        var seed = w; if section != nil { seed.bars = nil }
        var dice = Dice("\(seed)\(id)\(r)\(section?.id ?? "")", turn)

        // harmony
        var plan = [[Chord]](), title = ""
        if !w.chords.isEmpty {
            for c in w.chords { guard let x = Theory.chord(c) ?? Theory.numeral(c, in: key) else { throw BridgeError(L("Den Akkord „\(c)“ kenne ich nicht.", "I do not know the chord “\(c)”.")) }; plan.append([x]) }
        } else {
            var choice = w.progression.map { [$0] } ?? style?.progressions ?? (minor ? ["epic", "minorpop", "minor4", "cinematic", "lament"] : ["axis", "axisvi", "axisIV", "doowop", "classic"])
            if w.progression == nil { let fits = choice.filter { Styles.progression($0).minor == minor }; choice = !fits.isEmpty ? fits : style.map { Form.other($0, minor: minor) } ?? (minor ? ["epic", "minorpop", "minor4"] : ["axis", "three", "doowop"]) }
            let plain = ["major", "minor", "harmonicminor", "majorblues", "minorblues"].contains(id)
            if plain || w.progression != nil || (style != nil && style!.mode == id && !["drone", "phryg"].contains(choice[0]) && ["dorian", "mixolydian", "lydian"].contains(id)) {
                let number = turn + (section?.chords ?? 0)
                let p = Styles.progression(number < choice.count ? choice[number] : dice.pick(choice))
                let major = Key(root: r, scale: Theory.scale(p.minor ? "minor" : "major"), flats: key.flats)
                plan = try p.bars.map { try $0.map { guard let c = Theory.numeral($0, in: major) else { throw BridgeError("\(p.id): \($0)") }; return c } }
                title = p.label
            } else {  // any other scale: chords stacked from its own notes
                let n = scale.steps.count, ways = n == 7 ? [[0, 3, 0, 4], [0, 1, 0, 6], [0, 5, 3, 4], [0, 6, 5, 6]] : [[0, n / 2, 0, n - 1], [0, 1, 0, n / 2]]
                let calm = style.map { ["drone"].contains($0.progressions[0]) } ?? false
                plan = (calm ? [0, 0, 1, 0] : ways[turn % ways.count]).map { [Theory.stacked(key, $0)] }
                title = L("Akkorde aus der Skala", "chords from the scale")
            }
        }
        // a string quartet gets harmony in phrases, with inversions and two chords in a bar
        let quartet = w.kind == "ensemble" && w.ensemble == 3 && w.playing == nil
        let phrased = quartet && w.chords.isEmpty && w.progression == nil && (style == nil || ["classical", "romantic", "baroque"].contains(style!.id)) && ["minor", "harmonicminor", "major"].contains(id) && !["b", "up"].contains(section?.id ?? "")
        if phrased {
            let major = Key(root: r, scale: Theory.scale(minor ? "minor" : "major"), flats: key.flats)
            plan = try Composer.quartetPlan(minor: minor, bars: w.bars ?? 16, bar: bar, closing: section == nil || final, turn: turn + (section?.chords ?? 0)).map { try $0.map { guard let c = Theory.numeral($0, in: major) else { throw BridgeError($0) }; return c } }
            title = ""
        }
        // the middle of a classical piece goes to the relative key and comes home over the dominant
        let home = key
        if let s = section, s.id == "b", Form.family(style?.id) == .art || style == nil, w.chords.isEmpty, ["minor", "harmonicminor", "major"].contains(id) {
            let other = Key(root: (r + (minor ? 3 : 9)) % 12, scale: Theory.scale(minor ? "major" : "minor"), flats: key.flats), p = Styles.progression(minor ? "classic" : "classicm")
            plan = p.bars.prefix(6).map { $0.compactMap { Theory.numeral($0, in: other) } } + [[Theory.numeral(minor ? "iiø" : "ii7", in: home)!], [Theory.numeral("V7", in: home)!]]
            key = other; title = other.label
        }
        let club = Form.family(style?.id) == .club  // loops are not turned into cadences there
        if let s = section, s.id == "up", !club, let d = Theory.numeral("V7", in: Key(root: r, scale: Theory.scale(minor ? "minor" : "major"), flats: key.flats)), ["minor", "harmonicminor", "major"].contains(id), w.chords.isEmpty { plan = Array((0..<s.bars).map { plan[$0 % plan.count] }.dropLast(2)) + [[d], [d]] }
        if w.rich {  // a dominant or diminished chord leads into every new root
            plan = plan.enumerated().map { n, c in
                let next = plan[(n + 1) % plan.count][0]
                guard c.count == 1, next.root != c[0].root else { return c }
                let lead = dice.pick([(7, "7"), (7, "7b9"), (1, "7"), (11, "dim7")])
                return [c[0], Chord(root: (next.root + lead.0) % 12, tones: Theory.tones(lead.1)!, kind: lead.1, bass: nil)]
            }
        }
        // a piece ends on its tonic, reached over the dominant
        let ends = section != nil ? final : w.kind == "ensemble" && w.chords.isEmpty && w.progression == nil
        if ends, !phrased, ["minor", "harmonicminor", "major"].contains(id) || section != nil {
            let n = w.bars ?? max(plan.count, quartet ? 16 : 8); plan = (0..<n).map { plan[$0 % plan.count] }
            let functional = !club && ["minor", "harmonicminor", "major"].contains(id)
            plan[n - 1] = [functional ? Theory.numeral(minor ? "i" : "I", in: home)! : Theory.stacked(home, 0)]
            if functional, n > 2 { plan[n - 2] = [Theory.numeral("V7", in: home)!] }
        }
        let bars = w.bars ?? max(quartet ? 16 : 0, plan.count, plan.count % 4 == 0 ? 8 : plan.count * 2)
        // these voicings live from the seventh: our own progressions get it from the key, chords from the sentence stay as they are
        if let v = w.voicing, Voicing.wantsSeventh(v), w.chords.isEmpty { plan = plan.map { $0.map { Voicing.enriched($0, Theory.local(key, $0)) } } }
        var music = Composer(key: key, style: style, bars: bars, bar: bar, plan: plan, dice: dice, turn: turn)
        let voicing = w.voicing == "auto" ? Voicing.usual(style) ?? (plan.joined().contains { $0.seventh != nil } ? "rootless" : "spread") : w.voicing
        music.voicing = voicing; music.order = w.order

        // the players
        var parts = [Part]()
        let energy = section?.energy ?? 2, lift = section.map { [-3, 0, 0, 5][$0.energy] } ?? 0, number = turn + (section?.chords ?? 0)
        func one(_ list: [String: [String]], _ id: String) -> String { let l = list[id] ?? [id]; return l[number % l.count] }
        func plays(_ c: Character) -> Bool { section?.players.contains(c) ?? true }
        let seats = style?.seats ?? ["piano", "ebass", "lead", "pad"]
        func add(_ i: Instrument, _ notes: [Note], _ name: String? = nil, _ sounds: [String]? = nil) { parts.append(Part(name: name ?? i.label, instrument: i, notes: notes, sounds: sounds ?? i.sounds)) }
        func drums() throws {
            let i = Orchestra.get("drums"), pattern = style.map { one(Form.beatChoice, $0.drums) } ?? (bar == 4 ? "pop" : bar == 5 ? "five" : bar == 3.5 ? "seven" : meter == "6/8" ? "six" : "waltz")
            guard pattern != "none" else { if w.kind == "drums" { throw BridgeError(L("\(style!.label) kommt üblicherweise ohne Schlagzeug aus. Nenn mir einen anderen Stil für den Beat.", "\(style!.label) usually has no drums. Name another style for the beat.")) }; return }
            guard var hits = music.drums(pattern) else { throw BridgeError(L("Für einen \(meter)-Takt habe ich diesen Beat nicht.", "I do not have this beat in \(meter).")) }
            if energy <= 1, section != nil { hits.removeAll { ["snare", "clap", "crash", "tomlow", "tommid", "tomhigh"].contains($0.sound) } }
            if energy == 3 { hits.append(("crash", Note(p: 0, at: 0, len: 1, vel: 112))) }
            let notes = hits.map { h in var n = h.note; n.p = Styles.kitNotes.first { $0.0 == h.sound }!.1; return n }
            parts.append(Part(name: L("Drums", "Drums"), instrument: i, notes: notes, sounds: [style?.kit ?? "707 Core Kit"], drums: hits))
        }
        let own = w.instruments.filter { !$0.hasPrefix("#") }.map(Orchestra.get)
        let bassy: Set<String> = ["doublebass", "tuba", "contrabassoon", "upright", "ebass", "slapbass", "subbass", "bass808", "acidbass", "reese", "bassoon", "cello", "bassvoice", "basstrombone", "barisax"]
        let chordal: Set<String> = ["piano", "epiano", "harpsichord", "organ", "accordion", "guitar", "nylon", "eguitar", "strings", "pad", "brass", "pizzicato", "banjo", "harp", "koto"]
        func seat(_ i: Instrument, _ role: String, _ set: [[Int]], _ mel: [Note]) {
            func shifted(_ n: Int) -> [Note] { music.fit(mel.map { var x = $0; x.p += n; return x }, i) }
            switch role {
            case "mel": add(i, music.articulate(centered(mel, i), w.playing))
            case "mel8": add(i, shifted(12).filter { $0.at >= Double(bars > 7 ? bars / 2 : 0) * bar })  // joins for the second half
            case "sop": add(i, music.line(0, set, i, playing: w.playing).filter { $0.at >= Double(w.ensemble == 0 && bars > 7 ? bars / 2 : 0) * bar })
            case "alt": add(i, music.line(1, set, i, playing: w.playing))
            case "ten": add(i, music.line(2, set, i, playing: w.playing))
            case "bas": add(i, music.line(3, set, i, playing: w.playing))
            case "bas8": add(i, music.line(3, set, i, down: true, playing: w.playing))
            case "arp": add(i, music.chords(i, pattern: "updown", bassBelow: true))
            case "hit": add(i, music.hits(i))
            default: break
            }
        }
        func centered(_ n: [Note], _ i: Instrument) -> [Note] {
            let mean = Double(n.reduce(0) { $0 + $1.p }) / Double(max(1, n.count)), middle = Double(i.from + i.to) / 2
            let s = Int(((middle - mean) / 12).rounded()) * 12
            return music.fit(n.map { var x = $0; x.p += s; return x }, i)
        }
        let target = w.target.flatMap { id in (st["tracks"] as? [JSON])?.first { $0["id"] as? String == id } }
        switch w.kind {
        case "tracks": own.forEach { add($0, []) }
        case "chords", "arp":
            let i = own.first ?? Orchestra.get(seats[0]), sings = !chordal.contains(i.id) && !["epiano", "pluck", "lead", "vibraphone", "marimba", "kalimba", "sitar"].contains(i.id)
            if sings, w.kind == "chords", !["bells", "glockenspiel", "celesta"].contains(i.id) { seat(i, "ten", music.voices(), []) } else { add(i, music.chords(i, pattern: w.kind == "arp" ? (style?.comp).flatMap { Styles.comps[$0]?.hasPrefix("arp") == true ? $0 : nil } ?? "updown" : one(Form.compChoice, style?.comp ?? "hold"), bassBelow: false)) }
        case "melody": let i = own.first ?? Orchestra.get(seats[2]); add(i, music.articulate(music.melody(i, density: style?.density ?? "m"), w.playing), own.isEmpty ? L("Melodie", "Melody") : nil)
        case "bass": let i = own.first ?? Orchestra.get(seats[1]); add(i, music.bass(i, pattern: one(Form.bassChoice, style?.bass ?? "eighth")), own.isEmpty ? "Bass" : nil)
        case "drums": try drums()
        case "stab": let i = own.first ?? Orchestra.get(chordal.contains(seats[0]) || seats[0] == "pluck" ? seats[0] : "pluck"); add(i, music.chords(i, pattern: ["stab", "stab2", "offbeat"][turn % 3], bassBelow: true), "Stabs")
        case "lead": let i = own.first ?? Orchestra.get("lead"); add(i, music.melody(i, density: style?.density ?? "s", lift: 3), "Lead")
        case "acid": let i = own.first ?? Orchestra.get("acidbass"); add(i, music.acid(i), "Acid")
        case "counter": let i = own.first ?? Orchestra.get(seats[2] == "lead" ? "pluck" : seats[2]), set = music.voices(), main = music.melody(Orchestra.get("violin"), density: style?.density ?? "m"); add(i, music.living(1 + turn % 2, set, i, against: main), L("Gegenmelodie", "Counter-melody"))
        case "euclid":
            let k = w.euclid[0], n = w.euclid[1], steps = (0..<n).filter { (($0 + turn) * k) % n < k }, sound = turn % 2 == 0 ? "rim" : "tommid"
            var hits = [(sound: String, note: Note)]()
            for s in 0..<Int((Double(bars) * bar * 4).rounded()) where steps.contains(s % n) { hits.append((sound, Note(p: Styles.kitNotes.first { $0.0 == sound }!.1, at: Double(s) / 4, len: 0.2, vel: s % n == steps[0] ? 108 : 86))) }
            parts.append(Part(name: "Euclid \(k)-\(n)", instrument: Orchestra.get("drums"), notes: hits.map(\.note), sounds: [style?.kit ?? "808 Core Kit"], drums: hits))
        case "roll": guard bar == 4 else { throw BridgeError(L("Snare-Rolls schreibe ich nur im 4/4-Takt.", "I only write snare rolls in 4/4.")) }; let x = music.riser(); parts.append(Part(name: "Build-up", instrument: Orchestra.get("drums"), notes: x.map(\.note), sounds: [style?.kit ?? "909 Core Kit"], drums: x))
        case "hats", "perc":
            try drums(); guard var d = parts.first else { break }
            let keep: Set<String> = w.kind == "hats" ? ["closed", "open", "ride"] : ["rim", "tomlow", "tommid", "tomhigh"], x = (d.drums ?? []).filter { keep.contains($0.sound) }
            guard !x.isEmpty else { throw BridgeError(L("Dieser Beat hat solche Stimmen nicht. Versuch einen anderen Stil.", "This beat has no such parts. Try another style.")) }
            d = Part(name: w.kind == "hats" ? "Hi-Hats" : "Percussion", instrument: d.instrument, notes: x.map { h in var n = h.note; n.p = Styles.kitNotes.first { $0.0 == h.sound }!.1; return n }, sounds: d.sounds, drums: x); parts = [d]
        case "scale": let i = own.first ?? Orchestra.get("piano"); add(i, music.scaleRun(i))
        case "part":
            let i = own[0]
            if i.isDrums { throw BridgeError(L("Für Orchesterschlagwerk lege ich dir die Spur mit Kit an, Noten dafür schreibe ich noch nicht.", "For orchestral percussion I can create the track with a kit, but I do not write its notes yet.")) }
            if i.id == "timpani" { add(i, music.hits(i)) } else if bassy.contains(i.id) && i.id != "cello" { add(i, music.bass(i, pattern: style?.bass ?? "two")) }
            else if chordal.contains(i.id) { add(i, music.chords(i, pattern: one(Form.compChoice, style?.comp ?? "hold"), bassBelow: false)) }
            else { add(i, music.articulate(music.melody(i, density: style?.density ?? "m"), w.playing)) }
        case "ensemble" where quartet:
            let who = Composer.quartetSeats.map(Orchestra.get), lines = music.quartet(who, density: ["x", "h"].contains(style?.density ?? "") ? "h" : "m", lift: lift, section: section, final: ends)
            let gain: Double = [0.7, 0.85, 1, 1.15][energy], length = Double(bars) * bar
            for (i, l) in zip(who, lines) {
                add(i, l.map { n in
                    var n = n; let x = n.at / length, phrase = (n.at / bar).truncatingRemainder(dividingBy: 4) / 4
                    n.vel = max(18, min(124, n.vel * gain * (0.93 + 0.12 * sin(phrase * .pi)) * (section?.id == "up" ? 0.8 + 0.35 * x : 1))); return n
                })
            }
        case "ensemble":
            let set = music.voices()
            var chairs: [(Instrument, String)]
            if let e = w.ensemble { chairs = Orchestra.ensembles[e].seats.map { (Orchestra.get($0.0), $0.1) } } else {  // any mix: highest instrument sings, lowest carries, the rest fills
                let high = own.filter { !$0.isDrums && $0.id != "timpani" }.sorted { $0.from + $0.to > $1.from + $1.to }
                let singer = high.first { !chordal.contains($0.id) } ?? high.first, floor = high.last { $0 != singer && !["piano", "harp", "organ"].contains($0.id) }
                var inner = 0
                chairs = own.filter { !$0.isDrums }.map { i in
                    if i.id == "timpani" { return (i, "hit") }
                    if i == singer { return (i, "mel") }; if i == floor { return (i, i.from < 34 ? "bas8" : "bas") }
                    if chordal.contains(i.id) || i.family == "keys" { return (i, "arp") }
                    inner += 1; return (i, i.from >= 72 ? "mel8" : inner % 2 == 1 ? "alt" : "ten")
                }
            }
            // the bass is written first, so that the tune can avoid hollow parallels with it
            let floorSeat = chairs.first { $0.1 == "bas" }?.0 ?? Orchestra.get("cello")
            let low = w.playing == nil && ["strings", "wood"].contains(floorSeat.family) ? music.living(3, set, floorSeat, against: []) : music.line(3, set, floorSeat, playing: "")
            // who sings changes with the section
            let everyone = chairs.map(\.0.id)
            func has(_ x: String) -> Bool { everyone.contains(x) }
            let orchestral = has("horn") && has("violin1")
            let leader: [String] = switch (section?.id ?? "", energy) {
                case ("a", 1): ["oboe", "clarinet"]
                case ("b", _): ["cello", "horn"]
                case ("end", _): ["flute", "horn"]
                default: ["violin1"]
            }
            if section != nil, chairs.count > 2 { if let k = chairs.firstIndex(where: { leader.contains($0.0.id) && !$0.1.hasPrefix("bas") }) ?? (section!.id == "b" ? chairs.firstIndex(where: { $0.1 == "ten" }) : nil), let old = chairs.firstIndex(where: { $0.1 == "mel" }), k != old, orchestral || section!.id == "b" { let role = chairs[k].1; chairs[k].1 = "mel"; chairs[old].1 = role == "mel" ? "alt" : role } }
            let singer = chairs.first { $0.1 == "mel" && (section == nil || leader.contains($0.0.id)) }?.0 ?? chairs.first { $0.1 == "mel" }?.0 ?? chairs[0].0
            let density = style?.density == "x" ? "h" : style?.density ?? (energy == 3 ? "l" : "m")
            let mel = music.melody(singer, density: density, lift: lift, against: low)
            var used = [Note]()
            for (i, role) in chairs {
                let strings = i.family == "strings", brass = i.family == "brass", wood = i.family == "wood"
                if orchestral, section != nil {
                    if energy == 0, brass && i.id != "horn" || i.id == "timpani" { continue }
                    if energy == 1, brass && i.id != "horn" || i.id == "timpani" || wood && role == "mel8" { continue }
                    if energy == 2, ["trumpet", "tuba"].contains(i.id), section!.id != "up" { continue }
                }
                switch role {
                case "mel" where i.id != singer.id && section != nil && energy <= 1: add(i, music.living(1, set, i, against: mel, playing: w.playing))  // one voice sings, the rest accompany
                case "mel": add(i, music.articulate(i.id == singer.id ? mel : music.fit(centered(mel, i), i), w.playing))
                case "mel8":
                    let octave = music.fit(mel.map { var x = $0; x.p += 12; return x }, i)
                    add(i, section == nil ? octave.filter { $0.at >= Double(bars / 2) * bar } : octave)
                case "sop" where brass && energy >= 2: add(i, orchestral && energy == 3 ? centered(mel, i) : music.calls(0, set, i))
                case "alt", "ten", "sop":
                    let v = role == "alt" ? 1 : role == "ten" ? 2 : 0
                    if energy >= 2, section != nil, strings { add(i, w.playing != nil ? music.line(v, set, i, playing: w.playing) : energy == 3 && role == "ten" ? music.articulate(music.line(v, set, i, playing: ""), "tremolo") : music.ostinato(i, set, voice: v)) }
                    else if brass { let k = i.id == "trombone" ? 2 : i.id == "horn" && orchestral ? 1 : v; add(i, energy >= 3 ? music.calls(k, set, i) : music.line(k, set, i, playing: w.playing)) }
                    else if used.isEmpty || !orchestral || strings { let x = music.living(v, set, i, against: mel + used, playing: w.playing); if used.isEmpty { used = x }; add(i, x) }
                    else { add(i, music.line(v, set, i, playing: w.playing)) }
                case "bas" where strings && energy >= 2 && section != nil && w.playing == nil: add(i, music.ostinato(i, set, voice: 3))
                case "bas" where w.playing == nil && (strings || wood): add(i, music.fit(low, i))
                default: seat(i, role, set, mel)
                }
            }
            // force: quiet sections are really quiet, the climax is loud; held notes follow the melody down
            let gain: Double = [0.62, 0.78, 0.95, 1.18][energy], length = Double(bars) * bar
            parts = parts.map { p in
                Part(name: p.name, instrument: p.instrument, notes: p.notes.map { n in
                    var n = n; let x = n.at / length
                    let swell = section?.id == "up" ? 0.75 + 0.45 * x : final ? 1 - 0.35 * x : 0.94 + 0.1 * sin(x * .pi)
                    n.vel = max(18, min(124, n.vel * gain * swell * (p.instrument == singer ? 1.1 : 1))); return n
                }, sounds: p.sounds)
            }
        default:
            let only = w.instruments.filter { $0.hasPrefix("#") }.map { String($0.dropFirst()) }, all = only.isEmpty
            let players = own.isEmpty ? nil : own
            if (all || only.contains("drums")) && plays("d") { try drums() }
            var low = [Note]()
            if (all || only.contains("bass")) && plays("b") { let i = players?.first { bassy.contains($0.id) } ?? Orchestra.get(seats[1]); low = music.bass(i, pattern: one(Form.bassChoice, style?.bass ?? "eighth")); add(i, low, "Bass") }
            if (all || only.contains("chords") || only.contains("arp") || only.contains("stab")) && plays("c") { let i = players?.first { chordal.contains($0.id) } ?? Orchestra.get(seats[0]); add(i, music.chords(i, pattern: only.contains("arp") ? "updown" : only.contains("stab") ? "stab" : style?.comp ?? "hold", bassBelow: true), L("Akkorde", "Chords")) }
            if only.contains("acid") { let i = Orchestra.get("acidbass"); add(i, music.acid(i), "Acid") }
            if only.contains("counter") { let i = Orchestra.get("pluck"); add(i, music.living(1, music.voices(), i, against: []), L("Gegenmelodie", "Counter-melody")) }
            if (all || only.contains("melody") || only.contains("lead")) && plays("m") { let i = players?.first { !bassy.contains($0.id) && !chordal.contains($0.id) } ?? Orchestra.get(seats[2]); add(i, music.melody(i, density: section?.id.hasPrefix("solo") == true ? "x" : section?.id == "b" ? "l" : style?.density ?? "m", lift: lift, against: low), L("Melodie", "Melody")) }
            if all, plays("p"), seats[3] != seats[0] || style == nil { let i = Orchestra.get(seats[3]); add(i, music.chords(i, pattern: "hold", bassBelow: true), L("Fläche", "Pad")) }
            if club, all, energy == 3 || section?.id == "b" { let i = Orchestra.get("pluck"); add(i, music.chords(i, pattern: "pluck", bassBelow: true), "Arp") }
            if club, all, energy >= 2, section != nil, bar == 4 { let i = Orchestra.get("epiano"); add(i, music.chords(i, pattern: ["stab", "stab2", "offbeat"][number % 3], bassBelow: true), "Stabs") }
            if section?.players.contains("r") == true, style?.drums != "none", bar == 4 { let roll = music.riser(); parts.append(Part(name: "Drums", instrument: Orchestra.get("drums"), notes: roll.map(\.note), sounds: [style?.kit ?? "707 Core Kit"], drums: roll)) }
            if energy <= 1, section != nil { parts = parts.map { p in Part(name: p.name, instrument: p.instrument, notes: p.notes.map { n in var n = n; n.vel *= 0.85; return n }, sounds: p.sounds, drums: p.drums) } }
        }
        if style?.swing == "T", bar == bar.rounded(), !["ensemble", "scale", "tracks"].contains(w.kind) {
            parts = parts.map { p in p.drums != nil ? p : Part(name: p.name, instrument: p.instrument, notes: Composer.swung(p.notes), sounds: p.sounds, target: p.target, drums: nil) }
        }
        if let t = target, !parts.isEmpty {
            guard t["kind"] as? String == "midi" else { throw BridgeError(L("\(t["name"] as? String ?? "") ist keine MIDI-Spur, dort gehen keine Noten.", "\(t["name"] as? String ?? "") is not a MIDI track, notes cannot go there.")) }
            parts[0].target = w.target
        }
        // what it is, in one or two lines
        let names = plan.prefix(section == nil ? plan.count : max(1, bars)).map { $0.map { c in c.label(key.flats || [0, 2, 4, 5, 7, 9, 11].contains(r) && [1, 3, 8, 10].contains((c.root - r + 12) % 12) && c.kind != "dim7") }.joined(separator: " ") }
        var note = w.kind == "tracks" ? "" : key.label + (style.map { " · " + $0.label } ?? "")
        if w.kind == "euclid" { note = L("Euklidischer Rhythmus \(w.euclid[0]) in \(w.euclid[1]), in Sechzehnteln", "Euclidean rhythm \(w.euclid[0]) in \(w.euclid[1]), in sixteenths") }
        if !["drums", "scale", "tracks", "roll", "hats", "perc", "euclid"].contains(w.kind) { note += "\n" + names.joined(separator: " – ") + (title.isEmpty ? "" : " (\(title))") }
        if ["chords", "band", "arp", "stab", "part"].contains(w.kind), let v = voicing ?? music.usual {
            let left = music.unfit(v), all = Set(plan.joined().map { $0.label(key.flats) }).count
            if voicing != nil || left.count < all { note += "\nVoicing: " + Voicing.style(v).label }
            if voicing != nil, !left.isEmpty { note += "\n" + (v == "upper" ? L("Upper Structures gibt es nur über Dominanten, der Rest liegt weit und ohne Grundton.", "Upper structures only exist over dominants, the rest is spread and rootless.") : L("Dafür passt das Voicing nicht, dort bleibt die enge Lage: ", "The voicing does not fit these, they stay close: ") + left.joined(separator: ", ")) }
        }
        if w.kind == "scale" { let n = Theory.spelled(key); note = key.label + ": " + n.joined(separator: " ") }
        if ["drums", "roll", "hats", "perc"].contains(w.kind) { note = style?.label ?? L("Einfacher Beat", "Simple beat") }
        if let s = style, let tempo = (st["tempo"] as? NSNumber)?.doubleValue, w.kind != "scale", !(Double(s.bpm.lowerBound) - 2...Double(s.bpm.upperBound) + 2).contains(tempo) {
            note += "\n" + L("Üblich sind \(s.bpm.lowerBound) bis \(s.bpm.upperBound) BPM, dein Set steht auf \(Int(tempo.rounded())).", "Usual are \(s.bpm.lowerBound) to \(s.bpm.upperBound) BPM, your set is at \(Int(tempo.rounded())).")
        }
        let span = w.kind == "scale" ? Int((parts[0].notes.map { $0.at + $0.len }.max()! / bar).rounded(.up)) : bars
        return (parts, note, span, names.joined(separator: " – "))
    }

    // MARK: into Live

    /// nil when the sentence is not about new music.
    func answer(_ text: String, _ st: JSON, _ parser: Parser) throws -> Answer? {
        if let known = Muse.knowledge(text, st) { return Answer(text: known, ok: true) }
        let again = text.range(of: #"(?i)^\s*(?:mach |gib mir |spiel |bitte |make |give me )?(?:noch )?(?:eine |ne |an)?(?:andere |neue |weitere |other |new )?(?:version|variante|variation|idee)(?: davon| of it)?\s*[.!]?$|^\s*(?:nochmal|noch mal|noch einmal) anders\s*[.!]?$"#, options: .regularExpression) != nil
        if again, let l = last { return try propose(l.wish, st, turn: l.turn + 1, over: l.tracks) }
        guard var w = Muse.read(text, parser) else { return nil }
        if w.together, let l = last?.wish {  // same harmony, key, style and place
            if w.key == nil { w.key = l.key; w.flats = l.flats }
            w.scale = w.scale ?? l.scale; w.style = w.style ?? l.style; w.progression = w.progression ?? l.progression; w.bars = w.bars ?? l.bars; w.at = w.at ?? l.at; w.scene = w.scene ?? l.scene
            if w.chords.isEmpty { w.chords = l.chords }
        }
        return try propose(w, st, turn: 0, over: [])
    }

    private func propose(_ wish: MusicWish, _ st: JSON, turn: Int, over: [String]) throws -> Answer {
        var w = wish
        if w.at == nil, w.scene == nil { w.at = max(1, (st["bar"] as? NSNumber)?.intValue ?? 1) }
        let whole = w.whole && ["band", "ensemble"].contains(w.kind) && w.scene == nil && (w.bars ?? 99) >= 24 && w.instruments.allSatisfy { !$0.hasPrefix("#") }
        var marks = [(String, Int)](), parts = [Part](), note = "", bars = 8
        if whole { (parts, note, bars, marks) = try arrange(w, st, turn: turn) } else { (parts, note, bars) = try compose(w, st, turn: turn) }
        guard !parts.isEmpty else { throw BridgeError(L("Dafür habe ich keine Stimme gefunden.", "I found no part for this.")) }
        // later requests that should match need the very same harmony
        if w.chords.isEmpty, w.kind != "tracks", w.kind != "drums", w.kind != "scale", w.kind != "euclid" { w = try pinned(w, st, turn) }
        if w.file {
            let m = (st["signature"] as? String ?? "4/4").split(separator: "/").compactMap { Double($0) }, bar = m.count == 2 ? m[0] * 4 / m[1] : 4
            parts = parts.map { p in p.clips.isEmpty ? p : Part(name: p.name, instrument: p.instrument, notes: p.clips.flatMap { c in c.notes.map { n in var n = n; n.at += Double(c.bar - 1) * bar; return n } }, sounds: p.sounds) }
            if let s = w.style.map(Styles.get), let v = Double(s.swing), v > 0 {  // in Live the bridge adds this
                parts = parts.map { p in Part(name: p.name, instrument: p.instrument, notes: p.notes.map { n in var n = n; if abs((n.at / 0.25).truncatingRemainder(dividingBy: 2) - 1) < 0.01 { n.at += v / 1200 }; return n }, sounds: p.sounds) }
            }
            return try write(parts, note, st)
        }

        let tracks = st["tracks"] as? [JSON] ?? []
        var taken = Set(tracks.map { Parser.key($0["name"] as? String ?? "") }), actions = [JSON](), lines = [String](), names = [String](), fresh = 0, missing = [String]()
        let scenes = (st["scenes"] as? [Any])?.count ?? 0
        if let s = w.scene, s < 1 || s > scenes { throw BridgeError(L("Szene \(s) gibt es nicht, es sind \(scenes).", "There is no scene \(s), there are \(scenes).")) }
        var question = "", confirmed: String?
        if w.kind == "ensemble", w.ensemble == 3, over.isEmpty {  // the four tracks are there already: write on them
            let hits = parts.map { p in tracks.filter { t in t["kind"] as? String == "midi" && p.instrument.aliases.contains(Parser.clean(t["name"] as? String ?? "")) } }
            if hits.allSatisfy({ $0.count == 1 }) {
                for (n, h) in hits.enumerated() { parts[n].target = h[0]["id"] as? String }
                let from = Double(w.at ?? 1), to = from + Double(bars), ids = hits.compactMap { $0[0]["id"] as? String }, all = hits.map { $0[0]["name"] as? String ?? "" }.joined(separator: ", ")
                if w.scene == nil {
                    let detail = try ask(["cmd": "state", "params_for": ids])["tracks"] as? [JSON] ?? []
                    let full = detail.filter { ids.contains($0["id"] as? String ?? "") }.filter { t in (t["clips"] as? [JSON] ?? []).contains { c in (c["bar"] as? NSNumber)?.doubleValue ?? 0 < to && (c["end_bar"] as? NSNumber)?.doubleValue ?? 0 > from } }
                    if !full.isEmpty {
                        let clear: JSON = ["op": "clear_range", "tracks": full.compactMap { $0["id"] as? String }, "bar": from, "bars": bars]
                        actions.append(clear)
                        // the bridge only names what it would remove; the yes to our question covers exactly that
                        let look = try ask(["cmd": "run", "actions": [clear], "fingerprint": st["fingerprint"] ?? ""])
                        guard look["needs_confirmation"] as? Bool == true, let what = look["error"] as? String else { throw BridgeError(look["error"] as? String ?? L("Diese Takte kann ich dort nicht ersetzen.", "I cannot replace these bars there.")) }
                        confirmed = what
                    }
                    question = full.isEmpty ? L("Auf deine Spuren \(all) schreiben?", "Write on your tracks \(all)?") : L("Auf \(all) die Takte \(Int(from)) bis \(Int(to) - 1) durch dieses Quartett ersetzen?", "Replace bars \(Int(from)) to \(Int(to) - 1) on \(all) with this quartet?")
                }
            }
        }
        for n in parts.indices {
            let i = parts[n].instrument
            var id = parts[n].target, name = parts[n].name
            if id == nil, n < over.count { let hit = tracks.filter { $0["name"] as? String == over[n] }; if hit.count == 1 { id = hit[0]["id"] as? String } }
            var overwrite = false
            if let id, let t = tracks.first(where: { $0["id"] as? String == id }) {
                name = t["name"] as? String ?? ""
                let full = try ask(["cmd": "state", "params_for": [id]])["tracks"] as? [JSON] ?? []
                let detail = full.first { $0["id"] as? String == id } ?? t
                if let hits = parts[n].drums, let pads = (detail["racks"] as? [JSON])?.compactMap({ $0["pads"] as? [String: String] }).first, !pads.isEmpty {
                    let (notes, lost) = Muse.onPads(hits, pads)
                    guard !notes.isEmpty else { throw BridgeError(L("Auf \(name) finde ich keine passenden Drum-Pads.", "I find no matching drum pads on \(name).")) }
                    parts[n] = Part(name: name, instrument: i, notes: notes, sounds: [], target: id, drums: hits)
                    if !lost.isEmpty { note += "\n" + L("Ohne Pad und deshalb weggelassen: ", "Left out, no pad: ") + lost.joined(separator: ", ") }
                }
                if (detail["devices"] as? [Any])?.isEmpty == true { note += "\n" + L("Auf \(name) liegt noch kein Instrument, du hörst also noch nichts.", "There is no instrument on \(name) yet, so you will hear nothing.") }
                overwrite = busy(detail, w)
                if overwrite, over.isEmpty, question.isEmpty { question = L("Auf \(name) liegt dort schon ein Clip. Dessen Noten in diesem Bereich ersetzen?", "There already is a clip on \(name). Replace its notes in this range?") }
            } else {
                var k = 2; let base = name
                while taken.contains(Parser.key(name)) { name = "\(base) \(k)"; k += 1 }
                taken.insert(Parser.key(name))
                id = "N\(fresh)"; fresh += 1
                actions.append(["op": "create_track", "kind": "midi", "name": name])
                if let (sound, kind, real) = try sound(i, parts[n].sounds, kontakt: w.kontakt) {
                    actions.append(["op": "load_sound", "tracks": [id!], "name": sound, "kind_of_sound": kind])
                    lines.append("\(name): \(sound)" + (real ? "" : L(" (Ersatzklang)", " (stand-in sound)")))
                } else { missing.append(name); lines.append("\(name): " + L("ohne Klang", "no sound")) }
            }
            names.append(name)
            for c in parts[n].clips {
                var a: JSON = ["op": "write_notes", "tracks": [id!], "bars": c.bars, "name": c.name, "at_bar": (w.at ?? 1) + c.bar - 1, "notes": Muse.json(c.notes)]
                if let s = w.style.map(Styles.get), let v = Double(s.swing), v > 0 { a["swing"] = v }
                actions.append(a)
            }
            guard !parts[n].notes.isEmpty, parts[n].clips.isEmpty else { continue }
            var a: JSON = ["op": "write_notes", "tracks": [id!], "bars": bars, "name": clipName(w, parts[n]),
                           "notes": Muse.json(parts[n].notes)]
            if let s = w.scene { a["scene"] = s } else { a["at_bar"] = w.at }
            if let s = w.style.map(Styles.get), let v = Double(s.swing), v > 0 { a["swing"] = v }
            if overwrite { a["overwrite"] = true }
            actions.append(a)
        }
        // section marks, only where the set has none yet
        let old = Set((st["locators"] as? [JSON] ?? []).compactMap { ($0["bar"] as? NSNumber)?.intValue })
        for (name, bar) in marks where !old.contains((w.at ?? 1) + bar - 1) { actions.append(["op": "set_marker", "name": name, "bar": (w.at ?? 1) + bar - 1]) }
        last = (w, turn, whole ? [] : names)
        if !missing.isEmpty { note += "\n" + L("Ohne Klang: Lade dort selbst einen, oder sag „Lade … auf \(missing[0])“.", "No sound: load one yourself, or say “Load … on \(missing[0])”.") }
        if w.kontakt, !missing.isEmpty { note += "\n" + L("In Lives Browser fand ich dafür kein Kontakt-Preset.", "I found no Kontakt preset for this in Live’s browser.") }
        if !w.kontakt, lines.contains(where: { $0.contains(L("Ersatzklang", "stand-in")) }) { note += "\n" + L("Mit dem Zusatz „mit Kontakt“ suche ich in deinen Kontakt-Klängen.", "Add “with Kontakt” and I look through your Kontakt sounds.") }
        let head = note.trimmingCharacters(in: .newlines) + (lines.isEmpty ? "" : "\n" + lines.joined(separator: "\n"))
        var pending: JSON = ["cmd": "run", "actions": actions, "fingerprint": st["fingerprint"] ?? "", "music": true]
        if let confirmed { pending["confirmed"] = confirmed }
        if fresh > 1 || !question.isEmpty {
            let what = question.isEmpty ? L("\(fresh) Spuren so anlegen?", "Create these \(fresh) tracks?") : question
            return Answer(text: head + "\n" + what, ok: true, pending: pending)
        }
        let r = try ask(["cmd": "run", "actions": actions, "fingerprint": st["fingerprint"] ?? ""])
        let done = (r["done"] as? [String] ?? []).joined(separator: "\n")
        guard r["ok"] as? Bool == true else { return Answer(text: [done, r["error"] as? String ?? L("Unbekannter Fehler", "Unknown error")].filter { !$0.isEmpty }.joined(separator: "\n"), ok: false) }
        return Answer(text: note.trimmingCharacters(in: .newlines) + "\n" + done, ok: true)
    }

    /// The harmony that was really used, so that "a bass to match" fits.
    private func pinned(_ w: MusicWish, _ st: JSON, _ turn: Int) throws -> MusicWish {
        var out = w
        let set = (st["scale"] as? String)?.split(separator: " ", maxSplits: 1).map(String.init)
        if out.key == nil, let s = set, let r = Theory.root(s[0], german: false) { (out.key, out.flats) = r }
        return out
    }

    static func json(_ notes: [Note]) -> [JSON] { notes.map { ["pitch": Theory.midi($0.p), "at": round($0.at * 1e4) / 1e4, "beats": max(0.02, round($0.len * 1e4) / 1e4), "velocity": round($0.vel)] } }

    private func clipName(_ w: MusicWish, _ p: Part) -> String { ([w.style.map { Styles.get($0).label }, p.name].compactMap { $0 }).joined(separator: " ") }

    private func busy(_ t: JSON, _ w: MusicWish) -> Bool {
        if let s = w.scene { return (t["session_clips"] as? [JSON] ?? []).contains { ($0["scene"] as? NSNumber ?? $0["n"] as? NSNumber)?.intValue == s } }
        // only a clip that is open at this place; anything else in the way is reported by the bridge
        let at = Double(w.at ?? 1)
        guard let c = (t["clips"] as? [JSON] ?? []).first(where: { c in
            guard let x = (c["bar"] as? NSNumber)?.doubleValue, let y = (c["end_bar"] as? NSNumber)?.doubleValue else { return false }
            return x <= at && y > at
        }) else { return false }
        let inside = (t["notes"] as? [JSON] ?? []).first { ($0["bar"] as? NSNumber) == (c["bar"] as? NSNumber) }
        return (inside?["notes"] as? String)?.isEmpty != true
    }

    /// The pads of an existing rack by their names; sounds without a pad are dropped and named.
    static func onPads(_ hits: [(sound: String, note: Note)], _ pads: [String: String]) -> ([Note], [String]) {
        var found = [String: Int](), lost = [String]()
        for (sound, _, words) in Styles.kitNotes where hits.contains(where: { $0.sound == sound }) {
            let match = pads.filter { $0.value.lowercased().range(of: words, options: .regularExpression) != nil && !(sound == "kick" && $0.value.lowercased().contains("tom")) }
            let numbers = match.keys.compactMap(number).sorted()
            if let n = numbers.first(where: { !found.values.contains($0) }) ?? numbers.first { found[sound] = n } else { lost.append(sound) }
        }
        return (hits.compactMap { h in found[h.sound].map { var n = h.note; n.p = $0; return n } }, lost)
    }
    static func number(_ name: String) -> Int? {
        guard let g = Parser.match("([A-G]#?)(-?\\d)", name), let r = Theory.root(g[0], german: false), let o = Int(g[1]) else { return nil }
        return r.0 + (o + 2) * 12
    }

    /// (name in Live's browser, kind, true when it is the real instrument)
    func sound(_ i: Instrument, _ wanted: [String], kontakt: Bool) throws -> (String, String, Bool)? {
        func finds(_ q: String, _ kind: String) -> [[String]] { ((try? ask(["cmd": "finds", "name": q, "kind": kind]))?["finds"] as? [[Any]] ?? []).map { $0.map { "\($0)" } } }
        if kontakt {
            var titles = [String]()
            for q in Kontakt.queries(i) { titles += finds(q, "preset").filter { $0.count > 2 && $0[2].lowercased().contains("kontakt") }.map { Muse.title($0[0]) } }
            if let best = Kontakt.best(titles, i), finds(best, "preset").first.map({ Muse.title($0[0]) }) == best { return (best, "preset", true) }
        }
        for s in wanted {
            let stand = s.hasPrefix("~"), name = stand ? String(s.dropFirst()) : s, kind = i.isDrums ? "kit" : "preset"
            if finds(name, kind).first.map({ Muse.title($0[0]).lowercased() }) == name.lowercased() { return (name, kind, !stand) }
        }
        return nil
    }
    static func title(_ n: String) -> String { n.replacingOccurrences(of: #"\.(adg|adv|amxd|vstpreset|aupreset)$"#, with: "", options: [.regularExpression, .caseInsensitive]) }

    /// ~/Music/GroovePilot/….mid, never over an existing file.
    var folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/GroovePilot")
    private func write(_ parts: [Part], _ note: String, _ st: JSON) throws -> Answer {
        let title = note.components(separatedBy: "\n")[0].replacingOccurrences(of: #"[/:]"#, with: "-", options: .regularExpression)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var url = folder.appendingPathComponent(title + ".mid"), k = 2
        while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(title) \(k).mid"); k += 1 }
        try MidiFile.data(tempo: (st["tempo"] as? NSNumber)?.doubleValue ?? 120, meter: st["signature"] as? String ?? "4/4", tracks: parts.map { ($0.name, $0.notes, $0.instrument.isDrums) }).write(to: url)
        return Answer(text: note + "\n" + L("MIDI-Datei mit \(parts.count) Spur(en): ", "MIDI file with \(parts.count) track(s): ") + "Music/GroovePilot/\(url.lastPathComponent)\n" + parts.map(\.name).joined(separator: " · "), ok: true)
    }

    // MARK: questions

    static func knowledge(_ text: String, _ st: JSON) -> String? {
        if let a = Harmony.answer(text) { return a }
        var q = Parser.clean(text.replacingOccurrences(of: #"(?<=\p{L})-(?=\p{L})"#, with: " ", options: .regularExpression))
        guard q.range(of: #"^(?:welchen?|was|what|which|zeig mir|zeig|nenn mir|nenne|show me|tonumfang|umfang|range|list|wie (?:hoch|tief))\b"#, options: .regularExpression) != nil else { return nil }
        func m(_ p: String) -> [String]? { Parser.match(p, q) }
        let which = "(?:welche|was für|zeig(?: mir)?|nenn(?:e|)(?: mir)?|show me|which|what|list)(?: alle| all| die| the)?", know = "(?: kennst du| gibt es| hast du| kannst du| do you know| are there| do you have| can you do)?"
        if m("\(which) (?:musik ?)?(?:stile|stilrichtungen|genres|styles)\(know)") != nil { return L("\(Styles.all.count) Stile: ", "\(Styles.all.count) styles: ") + Styles.all.map(\.label).joined(separator: " · ") }
        if m("\(which) (?:skalen|tonleitern|scales)\(know)") != nil { return L("\(Theory.scales.count) Skalen, jede in allen 12 Tonarten: ", "\(Theory.scales.count) scales, each in all 12 keys: ") + Theory.scales.map(\.label).joined(separator: " · ") }
        if m("\(which) (?:orchester ?)?(?:instrumente|instruments)(?:\(know)| gibt es im orchester| are in (?:an|the) orchestra| spielen im orchester)") != nil { return L("\(Orchestra.all.count) Instrumente: ", "\(Orchestra.all.count) instruments: ") + Orchestra.all.map(\.label).joined(separator: " · ") + "\n" + L("Ensembles: ", "Ensembles: ") + Orchestra.ensembles.map(\.label).joined(separator: " · ") }
        if m("\(which) (?:akkordfolgen|progressionen|chord progressions|progressions)\(know)") != nil { return Styles.progressions.map { "\($0.label): " + $0.bars.map { $0.joined(separator: " ") }.joined(separator: " – ") }.joined(separator: "\n") }
        if let g = m("\(which) (?:akkordfolgen|progressionen|chord progressions|progressions)(?: passen| gibt es| nutzt man| sind typisch| fit| work)? (?:zu|für|in|im|for|to) (.+?)(?: passen)?"), let s = Styles.all.first(where: { $0.aliases.contains(g[0]) }) {
            return "\(s.label), \(s.bpm.lowerBound)–\(s.bpm.upperBound) BPM, \(Theory.scale(s.mode).label)\n" + s.progressions.map { Styles.progression($0) }.map { "\($0.label): " + $0.bars.map { $0.joined(separator: " ") }.joined(separator: " – ") }.joined(separator: "\n")
        }
        if let g = m("(?:(?:was ist |what is )?(?:der |the )?(?:tonumfang|umfang|range)|welchen tonumfang hat|welchen umfang hat)(?: (?:von|vom|der|des|einer|eines|of))?(?: (?:the|a|an|der|die|das|dem|ein|eine))? (.+)"), let i = Orchestra.all.first(where: { $0.aliases.contains(g[0]) || $0.aliases.contains(String(g[0].dropLast())) }), !i.isDrums {
            return L("\(i.label): \(Theory.midi(i.low)) bis \(Theory.midi(i.high)), bequem \(Theory.midi(i.from)) bis \(Theory.midi(i.to)) (klingend, Live-Zählung: mittleres C = C3)", "\(i.label): \(Theory.midi(i.low)) to \(Theory.midi(i.high)), comfortable \(Theory.midi(i.from)) to \(Theory.midi(i.to)) (sounding, Live counts middle C as C3)")
        }
        // notes and chords of a key
        q = q.replacingOccurrences(of: #"\b(?:hat|haben|gibt es|sind|liegen|gehören|passen|are|does|have|in|zu|von|der|die|the|tonart|skala|tonleiter|scale|key of|of|is|there|do)\b"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard let g = Parser.match("(?:welche|what|which|zeig mir|zeig|show me) (noten|töne|notes|akkorde|chords) (\(noteWord)) (.+?) ?", q) else { return nil }
        guard let scale = Theory.scales.first(where: { $0.aliases.contains(g[2]) }), let r = Theory.root(g[1], german: ["dur", "moll"].contains { g[2].contains($0) }) else { return nil }
        let key = Key(root: r.0, scale: scale, flats: r.1 || !["#", "is"].contains(where: g[1].contains) && Theory.flats(r.0, scale))
        if ["akkorde", "chords"].contains(g[0]) { return key.label + ": " + scale.steps.indices.map { Theory.stacked(key, $0).label(key.flats) }.joined(separator: " · ") }
        return key.label + ": " + Theory.spelled(key).joined(separator: " ")
    }
}
