import Foundation

extension Parser {
    // All patterns match a whole instruction. Keep user-supplied names in their original case.
    func studio(_ text: String, _ s: String) -> [JSON]? {
        guard !text.contains("?"), !text.contains(";"), !text.contains("\n") else { return nil }
        func match(_ p: String) -> [String]? { Self.match(p, s) }
        func raw(_ p: String) -> [String]? {
            Self.match("(?i)" + p, text.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".!"))))
        }
        func one(_ op: String, _ fields: JSON = [:]) -> [JSON] {
            [fields.merging(["op": op]) { $1 }]
        }
        func target(_ op: String, _ phrase: String, _ extra: JSON = [:]) -> [JSON]? {
            guard let ids = resolve(phrase.lowercased()), ids.count == 1 else { return nil }
            return one(op, extra.merging(["tracks": ids]) { $1 })
        }
        if let m = match(#"(?:mach(?:e)? |turn )?(.+?) (?:um |by )?(\d+(?:\.\d+)?) db (up|down|louder|quieter|lauter|leiser)"#),
           let n = Double(m[1]), let id = resolve(m[0]), id.count == 1 {
            return one("volume", ["tracks":id,"change_db":["down","quieter","leiser"].contains(m[2]) ? -n : n])
        }
        let name = #"([\p{L}\d][\p{L}\d _+#.-]{0,47})"#
        func safe(_ n: String) -> Bool {
            n.range(of: #"(?i)\b(und|and|dann|aber|nicht|oder|danach|bitte)\b"#, options: .regularExpression) == nil
        }
        if let m = raw(#"(?:erstelle?|erzeuge?|create|add) (?:mir )?(?:eine|einen|a|an) (midi|audio|return)[ -]?(?:spur|track) (?:namens|mit dem namen|named|called) "# + name), safe(m[1]) {
            return one("create_track", ["kind": m[0].lowercased(), "name": m[1]])
        }
        if let m = raw(#"benenne? (?:die )?spur (.+?) in "# + name + " um"), safe(m[1]) {
            return target("rename", m[0], ["name":m[1]])
        }
        if let m = raw(#"(?:setze? (?:einen )?|set (?:a )?)marker (?:namens |mit dem namen |called |named )?"# + name + #" (?:bei|auf|at) (?:takt|bar) ([1-9]\d{0,4})"#), safe(m[0]), let b = Int(m[1]) {
            return one("set_marker", ["name":m[0], "bar":b])
        }
        if let m = raw(#"erstelle? (?:eine )?szene namens "# + name), safe(m[0]) { return one("create_scene", ["name":m[0]]) }
        if let m = match(#"(?:wähle?|selektiere?|select) (?:die )?(?:spur |track )?(.+?)(?: aus)?"#) { return target("select_track", m[0]) }
        if let m = match(#"(?:dupliziere?|duplicate) (?:die )?(?:spur|track) (.+)"#) { return target("duplicate_track", m[0]) }
        if let m = match(#"monitoring (?:auf |für )?(.+?) (?:auf )?(in|auto|off|aus)"#) {
            return target("monitor", m[0], ["mode":m[1] == "aus" ? "off" : m[1]])
        }
        if let m = match(#"(?:neue|erstelle eine) take[ -]?lane (?:auf|für) (.+)"#) { return target("add_take_lane", m[0]) }
        if let m = match(#"färbe? (spur .+|clip) (rot|orange|gelb|grün|türkis|blau|lila|pink|grau|weiß|schwarz)"#),
           let color = ["rot":"red","orange":"orange","gelb":"yellow","grün":"green","türkis":"turquoise","blau":"blue","lila":"purple","pink":"pink","grau":"grey","weiß":"white","schwarz":"black"][m[1]] {
            return m[0] == "clip" ? one("clip_color", ["color":color]) : target("color", m[0], ["color":color])
        }
        let devices = ["EQ Eight","EQ Three","Compressor","Glue Compressor","Utility","Saturator","Limiter","Reverb","Delay","Echo","Auto Filter","Drum Buss","Gate","Chorus-Ensemble","Phaser-Flanger","Hybrid Reverb","Spectrum","Tuner","Pedal","Amp","Redux","Roar","Multiband Dynamics","Channel EQ","Auto Pan"]
        if let m = match(#"(?:lade?|setze?|füge?|load|add|insert) (?:1 |eine |das |den |a |an )?(.+?) (?:auf|on|to|onto) (.+?)(?: ein)?"#),
           let device = devices.first(where: { Parser.clean($0) == m[0] }) {
            return target("insert_device", m[1], ["device":device])
        }
        if let m = match(#"(?:schalte? |mach |turn |switch )?(.+?) (?:auf|on) (.+?) (an|aus|on|off)"#) ?? match(#"(?:turn|switch) (on|off) (.+?) on (.+)"#).map({ [$0[1], $0[2], $0[0]] }), let d = devices.first(where: { Parser.clean($0) == m[0] }) {
            return target(["an","on"].contains(m[2]) ? "device_on" : "device_off", m[1], ["device":d])
        }
        if let m = match(#"erstelle? (?:einen |1 )?midi[ -]?clip auf (.+?) (?:ab|bei) takt (\d+) (?:für )?(\d+) takte?(?: lang)?"#),
           let b = Int(m[1]), b > 0, let n = Int(m[2]), (1...256).contains(n) {
            return target("create_clip",m[0],["at_bar":b,"bars":n])
        }
        if let m = match(#"(?:teile?|schneide?|split) (?:den |the )?clip (?:bei takt|at bar|bei bar|at takt) (\d+)"#), let b = Int(m[0]), b > 0 { return one("split_clip",["bar":b]) }
        if let m = match(#"(?:quantisiere?|quantize) (?:den |the )?clip (?:auf |to )?(1/4|1/8t?|1/16t?|1/32)(?: (?:mit |at |with )?(\d+) ?(?:%|prozent))?"#),
           let n = Int(m[1].isEmpty ? "100" : m[1]), (1...100).contains(n) {
            return one("quantize", ["grid":m[0].uppercased(),"number":n])
        }
        if let m = match(#"(?:transponiere? )?(?:den )?clip (?:um )?(\d+) halbt(?:on|öne) (hoch|runter|höher|tiefer)"#),
           let n = Int(m[0]), (1...48).contains(n) { return one("transpose", ["number":["hoch","höher"].contains(m[1]) ? n : -n]) }
        if let m = match(#"(?:transpose )?(?:the )?clip (up|down)(?: by)? (\d+) semitones?"#) ?? match(#"(?:transpose )?(?:the )?clip(?: by)? (\d+) semitones? (up|down)"#).map({ [$0[1], $0[0]] }),
           let n = Int(m[1]), (1...48).contains(n) { return one("transpose", ["number": m[0] == "up" ? n : -n]) }
        if let m = match(#"clip[ -]?gain (?:auf )?(-?\d+(?:\.\d+)?) db"#), let v = Double(m[0]) { return one("clip_gain", ["db":v]) }
        if let m = match(#"(warp|clip[ -]?loop|overdub) (an|aus|on|off)"#) {
            return one(m[0].hasPrefix("clip") ? "clip_loop" : m[0], ["on":["an","on"].contains(m[1])])
        }
        if let m = match(#"clip[ -]?loop (?:auf )?(\d+) takte?"#), let n = Int(m[0]), (1...256).contains(n) { return one("clip_loop",["bars":n,"on":true]) }
        if let m = match(#"clip (aktivieren|deaktivieren)"#) { return one(m[0] == "aktivieren" ? "clip_on" : "clip_off") }
        if match(#"midi[ -]?loop verdoppeln"#) != nil { return one("double_loop") }
        if match(#"(?:noten|notes) legato"#) != nil { return one("edit_notes",["mode":"legato"]) }
        if let m = match(#"(velocity|anschlagstärke) (?:auf |to )?(\d+)"#), let n = Int(m[1]), (1...127).contains(n) {
            return one("edit_notes", ["mode":"velocity","number":n])
        }
        if let m = match(#"(humanize|wahrscheinlichkeit|notenlänge) (?:auf )?(\d+) ?(?:%|prozent)"#),
           let n = Int(m[1]), (1...(m[0] == "notenlänge" ? 400 : 100)).contains(n) {
            return one("edit_notes", ["mode":m[0] == "notenlänge" ? "length" : m[0] == "humanize" ? "humanize" : "probability","number":n])
        }
        if let m = match(#"aufnahmequantisierung (?:auf )?(aus|1/4|1/8t?|1/16t?|1/32)"#) {
            return one("record_quantize", ["grid":m[0] == "aus" ? "off" : m[0].uppercased()])
        }
        if match("midi einfangen|capture midi") != nil { return one("capture") }
        if match("neue szene|erstelle eine szene|new scene") != nil { return one("create_scene") }
        if let m = match(#"(?:dupliziere?|duplicate) (?:szene|scene) ([1-9]\d*)"#) { return one("duplicate_scene",["scene":m[0]]) }
        if match("zurück zum arrangement|back to arrangement") != nil { return one("back_to_arrangement") }
        if let m = match(#"(?:(?:starte?|spiele?) ab takt|(?:start|play) from bar) (\d+)"#), let b = Int(m[0]), b > 0 { return one("play", ["bar":b]) }
        return nil
    }
}

public enum Dictation {
    public static func choices(_ texts: [String], state: JSON) -> [String] {
        let options = texts.filter { !$0.isEmpty }
        guard options.count == 2 else { return options }
        if options[0].lowercased() == options[1].lowercased() { return [options[0]] }
        let parser = Parser(state: state)
        if let a = parser.parse(options[0]), let b = parser.parse(options[1]),
           (a as NSArray).isEqual(to: b) { return [options[0]] }
        return options
    }
}
