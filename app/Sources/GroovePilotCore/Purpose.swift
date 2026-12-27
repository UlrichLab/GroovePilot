import Foundation

enum Purpose {
    // IDs match PlugShelf's By purpose groups. Unclassified personal racks stay unclassified.
    static let rules: [(String,String,String)] = [
        ("clean","Clean up & tame",#"clean(?: up)?|aufräumen|säubern|bereinigen|zähmen|tame|de[ -]?ess\w*|zischlaute|s-laute|resonanzen|entmatschen"#),
        ("level","Level & control",#"level|control|pegel\w*|kontrolle|dynamik\w*|kompression|compression|komprimieren"#),
        ("punch","Punch & attack",#"punch\w*|attack|druck\w*|transienten\w*"#),
        ("glue","Glue",#"glue|zusammenhalt|verkleben|kleber"#),
        ("warm","Warmth & colour",#"warm\w*|wärm\w*|farbe|färbung|colou?r|sättigung|saturation"#),
        ("tone","Tone & EQ",#"tone|eq|klangformung|präsenz|presence|klarheit|brillanz|höhen|clarity"#),
        ("dirt","Amps, dirt & lo-fi",#"amps?|dirt|lo[ -]?fi|verzerrung|distortion|grit"#),
        ("space","Space & echo",#"raum|räumlichkeit|space|echo|reverb|hall|delay"#),
        ("move","Width & movement",#"breit\w*|stereobreite|width|wide|bewegung|movement"#),
        ("voice","Tuning & pitch",#"tuning|pitch|tonhöhe\w*|intonation"#),
        ("loud","Loudness",#"loudness|lautheit|lauter|laut"#),
        ("design","Sound design & effects",#"sound[ -]?design|spezialeffekte|effects"#),
        ("full","Complete channel or master",#"komplett\w*|complete|full|vollständig\w*|channel strip"#)
    ]
    static func label(_ id: String) -> String { rules.first { $0.0 == id }?.1 ?? "" }
    static func matches(_ s: String,_ p: String) -> Bool {
        s.lowercased().range(of: #"\b(?:"# + p + #")\b"#,options:.regularExpression) != nil
    }
    static func id(_ text: String) -> String? {
        let hits = rules.filter { matches(text,$0.2) }
        return hits.count == 1 ? hits[0].0 : nil
    }
    /// Nothing but purposes and instruments: "warme Vocal", but not "Clean Pop Vocal".
    static func only(_ text: String) -> Bool {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).allSatisfy { w in
            rules.contains { matches(w,$0.2) } || source(w) != nil || ["mehr","more","für","for","richtig","schöne","gute"].contains(w)
        }
    }
    static func source(_ text: String) -> String? {
        let map = [("mst","master|mastering|main"),("bus","mix[ -]?bus|mixbus|mix"),
                   ("vox.bv","backing vocals?|chor|backings?"),("vox.rap","rap"),("vox","lead vocals?|vocals?|vox|stimme|gesang|voice"),
                   ("drm.kick","kick|kickdrum|bass drum|bd"),("drm.oh","ride|crash|cymbal|becken|overheads?"),("drm.perc","tom|toms|conga|bongo|perc|rim|rim shot"),("drm.snare","snare|clap"),("drm.hats","hi[ -]?hats?|hats?"),("drm.bus","drum[ -]?bus"),
                   ("drm","drums?|schlagzeug"),("bas","bass|sub|808|synthbass"),("ins.keys","piano|keys|klavier"),
                   ("ins.agt","acoustic guitar|akustikgitarre"),("ins.egt","guitar|gitarre"),("ins.syn","synth|pad|lead")]
        return map.first { matches(text,$0.1) }?.0
    }
    static func eligible(_ c: Shelf.Chain, _ src: String?) -> Bool {
        guard !c.instrument, !c.key.isEmpty else { return false }
        guard let src else { return !c.returns }
        return c.source == src || c.source.hasPrefix(src + ".") || (src == "mst" && c.source == "bus")
    }
    static func pick(_ rows: [Shelf.Chain], purpose: String, source: String?, preferred: [String] = []) -> [Shelf.Chain] {
        let candidates = rows.filter { $0.purpose == purpose && eligible($0,source) }
        func score(_ c: Shelf.Chain) -> Int {
            let priority = preferred.firstIndex(of:c.key).map { 100 - min(99,$0) } ?? 0
            return priority + (c.missing == 0 ? 1000 : -c.missing) + (c.source == source ? 5 : 0)
        }
        return candidates.enumerated().sorted { a,b in
            let x = score(a.element), y = score(b.element)
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
    }

    static func finding(_ f: JSON) -> (String,String)? {
        let kind = f["kind"] as? String, zone = f["zone"] as? String ?? ""
        let up = f["up"] as? Bool == true
        let hz = (f["hz"] as? NSNumber)?.doubleValue ?? 0
        let at = hz > 0 ? String(format:" %.0f Hz",hz) : ""
        if kind == "res" { return ("clean",L("Mögliche Resonanz bei","Possible resonance near") + at) }
        guard kind == "range" else { return nil }
        let db = (f["db"] as? NSNumber)?.doubleValue ?? 0
        guard abs(db) <= 36, (f["reference"] as? NSNumber)?.doubleValue ?? 0 > -26 else { return nil }
        let reason = String(format:"%+.1f dB",db) + L(" zur PlugShelf-Referenz bei"," vs PlugShelf reference near") + at
        if up && ["sibilance","harsh","mud","boxy","nasal","rumble"].contains(zone) { return ("clean",reason) }
        if !up && zone == "warmth" { return ("warm",reason) }
        if !up && zone == "punch" { return ("punch",reason) }
        return ("tone",reason)
    }
}
