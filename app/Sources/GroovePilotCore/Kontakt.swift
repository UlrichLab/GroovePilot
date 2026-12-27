import Foundation

/// Finds the user's own Kontakt sounds for an instrument among the presets Live shows. Knows words, not products.
enum Kontakt {
    /// id | must be in the name | must not be in the name
    private static let table: [String: (String, String)] = [
        "piccolo": ("piccolo", ""), "flute": ("flute|flöte", "bass|alto|pan|piccolo"), "altoflute": ("alto flute", ""), "recorder": ("recorder", ""), "panflute": ("pan ?flute", ""), "oboe": ("oboe", "d'amore"),
        "englishhorn": ("english horn|cor anglais", ""), "clarinet": ("clarinet", "bass"), "bassclarinet": ("bass ?clarinet", ""), "bassoon": ("bassoon|fagott", "contra"), "contrabassoon": ("contra ?bassoon", ""),
        "sopranosax": ("soprano sax", ""), "altosax": ("alto sax", ""), "tenorsax": ("tenor sax", ""), "barisax": ("bari\\w* sax", ""), "horn": ("french horn|horns? (a\\d|solo|ensemble)|solo horn", "english|tuba|sax|flute"),
        "trumpet": ("trumpet", "piccolo"), "cornet": ("cornet", ""), "flugelhorn": ("fl[uü]gel", ""), "trombone": ("trombone", "bass"), "basstrombone": ("bass ?trombone", ""), "euphonium": ("euphonium", ""), "tuba": ("tuba", ""),
        "timpani": ("timpani|pauken", ""), "glockenspiel": ("glockenspiel", ""), "xylophone": ("xylophone", ""), "marimba": ("marimba", ""), "vibraphone": ("vibraphone|vibes", ""), "bells": ("tubular|chimes", ""), "crotales": ("crotale", ""), "celesta": ("celest", ""),
        "harp": ("\\bharp\\b", "mouth|jaw"), "piano": ("piano|grand", "electric|e-?piano|plucked|toy|grain"), "epiano": ("electric piano|e-?piano|rhodes|wurli|a-200|mark i", ""), "harpsichord": ("harpsichord|cembalo", ""), "organ": ("organ\\b|\\bb-?3\\b", ""), "accordion": ("accordion", ""),
        "violin": ("violin", "stroh|ensemble|violins"), "violin1": ("violins?( 1| i\\b)?", "stroh|violins? 2|violins? ii"), "violin2": ("violins?", "stroh|violins? 1\\b|violins? i\\b"), "viola": ("viola", ""), "cello": ("cello", ""), "doublebass": ("double ?bass|contrabass|basses|string bass", "trombone|flute|session bassist"),
        "strings": ("strings|string ensemble", "cello|violin|viola|solo|soloist"), "pizzicato": ("pizz", ""), "soprano": ("soprano", "sax"), "alto": ("alto", "sax|flute"), "tenor": ("tenor", "sax|horn"), "bassvoice": ("male choir|bass voice", ""),
        "guitar": ("acoustic guitar|strummed acoustic|picked acoustic", "electric"), "nylon": ("nylon", ""), "eguitar": ("electric guitar|electric (sunburst|vintage|mint)|strat|les paul|funky guitar", ""), "banjo": ("banjo", ""), "sitar": ("sitar", ""), "koto": ("koto", ""), "kalimba": ("kalimba", ""),
        "upright": ("upright bass", ""), "ebass": ("electric bass|rickenbacker|jam bass|jay-?bass|mm-?bass|bass guitar|prime bass", ""), "slapbass": ("slap", ""), "brass": ("brass|horn section|session horns", "tuba|sax|flute"), "drums": ("drums? .*(full|kit)|drummer|drums$", "pan drum|frame|loop"), "percussion": ("percussion", "swarm|loop")]
    /// Words that mean effects or ready-made phrases instead of a playable instrument.
    private static let unplayable = #"texture|loop|lick|phrase|falls?\b|\bhits?\b|grid|swarm|riser|fx\b|scape|drone|evolution|grain|walls"#
    private static let playable = [("all articulation|articulation|multi mic|master|full", 3), ("sustain|legato", 3), ("solo|ensemble", 2), ("short|stacc|spicc|sfz|trem", -3)]

    static func score(_ title: String, _ id: String) -> Int? {
        guard let (yes, no) = table[id] else { return nil }
        let t = title.lowercased(), has = { (p: String) in t.range(of: p, options: .regularExpression) != nil }
        guard has(yes), no.isEmpty || !has(no), !has(unplayable) else { return nil }
        return playable.reduce(10) { $0 + (has($1.0) ? $1.1 : 0) } - t.count / 25
    }
    /// What to ask Live's browser, which returns a few hits per question.
    static func queries(_ i: Instrument) -> [String] {
        let word = i.id == "violin1" || i.id == "violin2" ? "violin" : i.en.lowercased()
        let more = ["violin1": ["violins", "violins articulations"], "violin2": ["violins", "violins articulations"], "cello": ["cellos", "cello legato", "solo cello"], "doublebass": ["basses", "contrabass"], "strings": ["strings ensemble", "full strings"], "horn": ["horn", "horns"], "piano": ["grand", "grand open"],
                    "epiano": ["rhodes", "a-200", "electric piano"], "guitar": ["strummed acoustic"], "nylon": ["nylon"], "eguitar": ["electric", "funky guitar"], "ebass": ["rickenbacker", "jam bass"], "brass": ["session horns"], "percussion": ["percussion"], "drums": ["drums full kit"], "bassvoice": ["male choir"]][i.id] ?? []
        return ([word, "solo " + word] + more).map { $0 + " kontakt" }
    }
    static func best(_ titles: [String], _ i: Instrument) -> String? {
        titles.compactMap { t in score(t, i.id).map { (t, $0) } }.max { ($0.1, $1.0) < ($1.1, $0.0) }?.0
    }
}
