import Foundation
import ApplicationServices

enum DrumPart: String, CaseIterable {
    case kick, snare, clap, rim, hat, ride, crash, tom, perc
    static func detect(_ s: String) -> DrumPart? {
        let terms: [(DrumPart,String)] = [
            (.ride,"ride|ridebecken|ridecymbal|rd"),(.crash,"crash|crashbecken|crashcymbal|cymbal|cy"),
            (.hat,"hi ?hats?|hats?|closedhat|openhat|hh|chh|ohh|ch|oh"),
            (.kick,"kicks?|bass ?drum|bd"),(.snare,"snare(?: ?drum)?|sd"),(.clap,"claps?|hand ?clap|cp"),
            (.rim,"rim(?: ?shot)?|rs|clave[s]?"),(.tom,"tom[s]?|lowtom|midtom|hitom|lt|mt|ht"),
            (.perc,"congas?|bongos?|maracas?|shakers?|tambourine|timbales?|agogo|cabasa|guiro|quijada|cowbell|whistle|wood ?block|perc(?:ussion)?|cb|tamb|bell|triangle|cuica")]
        let x = s.lowercased().replacingOccurrences(of:"[^a-zäöüß]+",with:" ",options:.regularExpression)
        let found = terms.filter { Purpose.matches(x,$0.1) }.map(\.0)
        return found.count == 1 ? found.first : nil
    }
    var tools: [String] {
        switch self {
        case .kick: return ["EQ Eight","Drum Buss","Utility","Spectrum"]
        case .snare,.clap,.tom: return ["EQ Eight","Compressor","Spectrum"]
        case .ride,.hat,.crash: return ["EQ Eight","Spectrum"]
        case .rim,.perc: return ["EQ Eight","Utility","Spectrum"]
        }
    }
    var reference: String {
        switch self {
        case .ride,.crash: return "cym"
        case .hat: return "hats"
        case .tom: return "toms"
        case .rim: return "perc"
        default: return rawValue
        }
    }
}

enum Drums {
    static func tracks(_ s: JSON) -> [JSON] { s["tracks"] as? [JSON] ?? [] }
    static func name(_ t: JSON) -> String { t["name"] as? String ?? "" }
    static func id(_ t: JSON) -> String { t["id"] as? String ?? "" }
    static func audio(_ t: JSON) -> Bool { t["kind"] as? String == "audio" }
    static func group(_ kit:String,_ st:JSON) -> [JSON] {
        tracks(st).filter { $0["kind"] as? String == "group" && name($0).lowercased() == kit.lowercased() }
    }
    static func children(_ g:JSON,_ st:JSON) -> [JSON] {
        tracks(st).filter { $0["group"] as? String == id(g) && audio($0) }
    }
    static func track(_ phrase:String,_ st:JSON) throws -> (String,String,JSON) {
        if let m = Parser.match(#"(?i)(?:tr[ -]?)?(909|808|727|606|drums) (.+)"#,phrase) {
            let groups = group(m[0],st)
            if groups.count > 1 { throw BridgeError(L("Mehrere Gruppen heißen ","Several groups are called ") + m[0]) }
            if let g = groups.first {
                let hits = children(g,st).filter { Parser.key(name($0)) == Parser.key(m[1]) || Parser.key(name($0)) == Parser.key(phrase) }
                guard hits.count == 1, let t = hits.first else { throw BridgeError(L("Nicht eindeutig. Verfügbare Spuren: ","Not clear. Available tracks: ") + children(g,st).map(name).joined(separator:", ")) }
                return (id(t),name(t),t)
            }
        }
        let exact = tracks(st).filter { name($0).caseInsensitiveCompare(phrase) == .orderedSame }
        guard exact.count <= 1 else { throw BridgeError(L("Mehrere Spuren heißen ","Several tracks are called ") + phrase) }
        let result = try exact.first.map { (id($0),name($0),$0) } ?? ChainCommand.track(phrase.isEmpty ? nil : phrase,st)
        if result.2["kind"] as? String == "midi", DrumPart.detect(result.1) == nil,
           (result.2["devices"] as? [String] ?? []).contains(where:{ $0.lowercased().contains("drum rack") }) {
            throw BridgeError(L("Das ist ein ganzes Rack. Für eine Einzelmessung zuerst die Pads aufteilen.","This is a whole rack. To measure one sound, split the pads first."))
        }
        return result
    }
    static func tools(_ rows:[JSON]) -> ([JSON],[String]) {
        var ops = [JSON](), lines = [String]()
        for t in rows where audio(t) {
            let title = name(t), devices = (t["devices"] as? [String] ?? []).map(Parser.key)
            guard let part = DrumPart.detect(title) else { lines.append(title + L(" · Funktion unklar, übersprungen"," · function unclear, skipped")); continue }
            let missing = part.tools.filter { !devices.contains(Parser.key($0)) }
            guard !missing.isEmpty else { continue }
            for d in missing {
                ops.append(["op":"insert_device","tracks":[id(t)],"device":d])
                if d != "Spectrum" { ops.append(["op":"device_off","tracks":[id(t)],"device":d]) }
            }
            lines.append(title + " → " + missing.joined(separator:", "))
        }
        return (ops,lines)
    }
    static func peaks(_ r:JSON,_ part:DrumPart) -> [(hz:Double,db:Double,share:Double?)] {
        let candidates = (r["resonances"] as? [JSON] ?? []).compactMap { x -> (Double,Double,Double?)? in
            guard let hz = (x["hz"] as? NSNumber)?.doubleValue, let db = (x["db"] as? NSNumber)?.doubleValue,
                  hz.isFinite,db.isFinite, hz >= ([.ride,.hat,.crash].contains(part) ? 250 : 35), hz < 15500, db >= 6 else { return nil }
            let share = (x["share"] as? NSNumber)?.doubleValue
            return (hz,db,share)
        }.sorted { $0.1 > $1.1 }
        var result = [(Double,Double,Double?)]()
        for peak in candidates where !result.contains(where: { abs(log2($0.0/peak.0)) < 1.0/12 }) {
            result.append(peak)
            if result.count == 3 { break }
        }
        return result
    }
    static func resonanceNote(_ r:JSON,_ part:DrumPart,_ title:String) -> String {
        let peaks = peaks(r,part)
        guard !peaks.isEmpty else { return L("PlugShelf meldet keine ausgeprägte schmale Spitze ab 6 dB. Kein pauschaler EQ-Cut.","PlugShelf reports no pronounced narrow peak of 6 dB or more. No general EQ cut.") }
        let values = peaks.map { p in
            String(format:"%.0f Hz · +%.1f dB",p.hz,p.db) + (p.share.map { String(format:L(" · %.0f %% der Messzeit"," · %.0f %% of the time measured"),$0*100) } ?? "")
        }
        var note = L("Mögliche Resonanzen auf \(title)\n","Possible resonances on \(title)\n") + values.joined(separator:"\n")
        if [.ride,.crash,.hat].contains(part) {
            let moves: [JSON] = peaks.map { ["kind":"bell","hz":$0.hz,"gain":-2.0,"q":8.0] }
            if Ears.chart(r,name:title,what:part.reference,moves:moves) { note += L("\nPlugShelf Freq Charts zeigt −2 dB bei Q 8 als Vorschau. Kein EQ geändert.","\nPlugShelf Freq Charts shows −2 dB at Q 8 as a preview. No EQ was changed.") }
            note += L("\nNur bei störendem Pfeifen absenken. Für metallischen Charakter die Spitze lassen und lieber Anschlag, Stimmung oder Ausklang variieren.","\nCut only if the whistling disturbs. For a metallic character keep the peak and vary velocity, tuning or decay instead.")
        } else { note += L("\nAuch gestimmte Grundtöne erzeugen Peaks. Vor einer Absenkung im Mix gegenhören.","\nTuned fundamentals cause peaks too. Listen in the mix before cutting.") }
        return note
    }
    static func snapshot(_ st:JSON) throws -> String {
        let list = tracks(st).map { t in ["id","kind","group","name","devices"].map { t[$0] ?? NSNull() } }
        return try JSONSerialization.data(withJSONObject:list).base64EncodedString()
    }
    static func proposal(_ kit:String,_ actions:[JSON],_ plan:String,_ st:JSON,grouping:Bool) throws -> Answer {
        guard !actions.isEmpty else { return Answer(text:plan + L("\nKeine neuen Geräte nötig.","\nNo new devices needed."),ok:true) }
        guard let fp = st["fingerprint"] as? String, !fp.isEmpty else { throw BridgeError(L("Live-Status fehlt.","Live's state is missing.")) }
        let help = grouping && !AXIsProcessTrusted() ? L("\nFenstersteuerung fehlt. Dann bleiben die Einzelspuren ungruppiert. Wähle sie anschließend mit der Quelle aus und gruppiere sie mit ⌘G als „\(kit)“.","\nWindow control is not allowed, so the single tracks stay ungrouped. Select them with the source afterwards and group them with ⌘G as “\(kit)”.") : ""
        let req: JSON = ["cmd":"run","fingerprint":fp,"actions":actions,"drumKit":kit,"drumState":try snapshot(st),"drumGroup":grouping]
        return Answer(text:plan + L("\nNeue Effekte werden auf Bypass gestellt. Spectrum bleibt aktiv. Vorhandene Geräte bleiben erhalten.","\nNew effects are bypassed. Spectrum stays active. Existing devices are kept.") + help + L("\nSo vorbereiten?","\nPrepare it like this?"),ok:true,pending:req)
    }
}

extension Drums {
    /// The English forms of the kit commands in the words the rules below read.
    static func german(_ text:String) -> String {
        let kit = #"((?:tr[ -]?)?(?:909|808|727|606|drums))"#
        var t = text.trimmingCharacters(in:.whitespacesAndNewlines)
        for (p,r) in [("(?i)^prepare (?:the )?" + kit + #"\b(?: from (.+))?$"#,"$1 vorbereiten aus $2"),("(?i)^" + kit + #" prepare\b"#,"$1 vorbereiten"),
                      ("(?i)^" + kit + #" inputs\s*:"#,"$1 Eingänge:"),("(?i)^" + kit + #" tracks\s*:"#,"$1 Spuren:")] {
            t = t.replacingOccurrences(of:p,with:r,options:.regularExpression)
        }
        return t.replacingOccurrences(of:#" vorbereiten aus [.!]?$"#,with:" vorbereiten",options:.regularExpression)
    }
    static func plan(_ text:String,_ st:JSON) throws -> Answer? {
        let q = text.trimmingCharacters(in:.whitespacesAndNewlines.union(.init(charactersIn:".!")))
        func m(_ p:String) -> [String]? { Parser.match("(?i)" + p,q) }
        let kitPattern = #"(?:tr[ -]?)?(909|808|727|606|drums)"#
        let setup = m(kitPattern + #" vorbereiten(?: aus (.+))?"#)
        let sources = m(kitPattern + #" (Eingänge|Samples|Spuren):\s*(.+)"#)
        guard let kit = (setup ?? sources)?.first else { return nil }
        let gs = group(kit,st)
        guard gs.count <= 1 else { throw BridgeError(L("Mehrere Gruppen heißen \(kit). Bitte eindeutig benennen.","Several groups are called \(kit). Please give them different names.")) }
        if let g = gs.first {
            guard sources == nil, setup?[1].isEmpty == true else { throw BridgeError(L("Gruppe \(kit) existiert bereits. Nutze „\(kit) vorbereiten“ für die vorhandenen Audiospuren.","Group \(kit) already exists. Say “Prepare \(kit)” for its audio tracks.")) }
            let rows = children(g,st)
            guard !rows.isEmpty else { throw BridgeError(L("Keine separaten Audiospuren in \(kit).","No separate audio tracks in \(kit).")) }
            let (actions,lines) = tools(rows)
            return try proposal(kit,actions,([kit] + lines).joined(separator:"\n"),st,grouping:false)
        }
        let list = tracks(st)
        var ops = [JSON](), ids = [String](), notes = [String](), virtual = [JSON]()
        if let sources {
            let mode = sources[1].lowercased()
            let pairs = sources[2].split(separator:",",omittingEmptySubsequences:false)
            guard (1...24).contains(pairs.count) else { throw BridgeError(L("Bitte 1 bis 24 Quellen angeben.","Please name 1 to 24 sources.")) }
            var labels = Set<String>(), channels = Set<Int>()
            for pair in pairs {
                let x = pair.components(separatedBy:"=").map { $0.trimmingCharacters(in:.whitespaces) }
                guard x.count == 2, !x[1].isEmpty, DrumPart.detect(x[0]) != nil, labels.insert(Parser.key(x[0])).inserted else {
                    throw BridgeError(L("Eindeutige Zuordnung nötig. Beispiel: Kick=Track 1, Ride=Track 2","A clear assignment is needed. Example: Kick=Track 1, Ride=Track 2"))
                }
                let key:String
                if mode == "spuren" {
                    let (i,_,t) = try track(x[1],st)
                    guard audio(t), !ids.contains(i) else { throw BridgeError(L("Nur verschiedene Audiospuren zuordnen.","Assign different audio tracks only.")) }
                    key = i
                    var copy = t; copy["name"] = x[0]; virtual.append(copy)
                    if name(t) != x[0] { ops.append(["op":"rename","tracks":[i],"name":x[0]]) }
                } else {
                    key = "N\(ids.count)"
                    ops.append(["op":"create_track","kind":"audio","name":x[0]])
                    virtual.append(["kind":"audio","name":x[0],"id":key])
                    if mode == "eingänge" {
                        guard let ch = Int(x[1]), ch > 0, channels.insert(ch).inserted else { throw BridgeError(L("Pro Drum einen eigenen Mono-Eingang angeben.","Name a mono input of its own for each drum.")) }
                        ops += [["op":"route","direction":"input","name":"Ext. In","tracks":[key]],
                                ["op":"channel","direction":"input","name":String(ch),"tracks":[key]],
                                ["op":"monitor","mode":"auto","tracks":[key]]]
                    } else {
                        let query = x[1]
                        let hits = try Bridge.send(["cmd":"finds","kind":"sample","name":query])["finds"] as? [[String]] ?? []
                        guard let first = hits.first?.first, (first as NSString).deletingPathExtension.caseInsensitiveCompare(query) == .orderedSame || first.caseInsensitiveCompare(query) == .orderedSame else {
                            throw BridgeError(L("Exakter Sample-Name nötig für \(query). Treffer: ","The exact sample name is needed for \(query). Found: ") + hits.compactMap{$0.first}.joined(separator:", "))
                        }
                        ops.append(["op":"load_sound","kind_of_sound":"sample","tracks":[key],"name":query,"scene":"1"])
                    }
                }
                ids.append(key); notes.append(x[1] + " → " + x[0])
            }
            if mode == "spuren" {
                let parents = Set(list.filter { ids.contains(id($0)) }.map { $0["group"] as? String ?? "-" })
                guard parents.count == 1 else { throw BridgeError(L("Diese Spuren liegen in verschiedenen Gruppen.","These tracks are in different groups.")) }
                notes.insert(L("Die angegebenen Spuren werden umbenannt und gemeinsam gruppiert.","The named tracks are renamed and grouped together."),at:0)
            } else { notes.insert(mode == "samples" ? L("Neue Audiospuren mit Session-Clips in Szene 1.","New audio tracks with session clips in scene 1.") : L("Neue Audiospuren mit Ext. In und Monitoring Auto. Keine Aufnahme.","New audio tracks with Ext. In and monitoring Auto. No recording."),at:0) }
        } else {
            let phrase = setup?[1] ?? ""
            let explicit = phrase.lowercased().hasPrefix("plugin ") || phrase.lowercased().hasPrefix("plug-in ")
            let title = phrase.replacingOccurrences(of:#"(?i)^plug-?in "#,with:"",options:.regularExpression)
            let matched = list.filter { t in
                let s = name(t) + " " + ((t["devices"] as? [String]) ?? []).joined(separator:" ")
                return Purpose.matches(s,"(?:tr[ -]?)?" + kit.lowercased())
            }
            if !title.isEmpty || (matched.count == 1 && matched.first?["kind"] as? String == "midi") {
                let t:JSON
                if title.isEmpty { t = matched[0] } else { t = try ChainCommand.track(title,st).2 }
                guard t["kind"] as? String == "midi", t["group"] == nil else {
                    throw BridgeError(L("Für getrennte Ausgänge brauche ich eine ungruppierte MIDI-Quelle. Ein Stereo-Mix enthält keine separaten Drum-Ausgänge.","Separate outputs need an ungrouped MIDI source. A stereo mix has no separate drum outputs."))
                }
                let key = id(t)
                let full = try Bridge.send(["cmd":"state","params_for":[key]])
                guard try snapshot(st) == snapshot(full) else { throw BridgeError(L("Das Set hat sich geändert.","The set has changed.")) }
                let racks = tracks(full).first(where:{id($0)==key})?["racks"] as? [JSON] ?? []
                let pads = racks.compactMap { $0["pads"] as? [String:String] }
                guard (explicit && pads.isEmpty) || (!explicit && pads.count == 1 && !pads[0].isEmpty) else {
                    throw BridgeError(L("Kein eindeutiges Drum Rack. Für ein Multi-Out-Plug-in: „\(kit) vorbereiten aus Plugin \(name(t))“.","No clear Drum Rack. For a multi-out plug-in: “Prepare \(kit) from plugin \(name(t))”."))
                }
                let inputs = try Bridge.send(["cmd":"inputs"])["inputs"] as? [String:[Any]] ?? [:]
                guard !inputs.values.contains(where:{ ($0.first as? String) == name(t) || ($0.first as? String)?.hasSuffix("-"+name(t)) == true }) else {
                    throw BridgeError(L("Es gibt bereits Audiospuren aus \(name(t)). Nutze „\(kit) Spuren: Kick=Track 1, Ride=Track 2“ mit der echten Zuordnung.","There already are audio tracks from \(name(t)). Say “\(kit) tracks: Kick=Track 1, Ride=Track 2” with the real assignment."))
                }
                let detail = explicit ? L("Alle angebotenen Plug-in-Ausgänge. Der Hauptausgang bleibt aktiv. Auf doppelten Ton prüfen.","All outputs the plug-in offers. The main output stays active. Check for doubled sound.") :
                    L("\(pads[0].count) Pads. Die Quelle geht auf Sends Only. ","\(pads[0].count) pads. The source goes to Sends Only. ") + pads[0].keys.sorted().map { $0+" "+(pads[0][$0] ?? "") }.joined(separator:", ")
                let plan = L("\(name(t)) → Gruppe \(kit)\n\(detail)\nNeue Audiospuren mit Monitoring In werden scharfgeschaltet. Keine Aufnahme. Geräte je erkanntem Drum-Typ.","\(name(t)) → group \(kit)\n\(detail)\nNew audio tracks with monitoring In are armed. No recording. Devices by recognised drum type.")
                return try proposal(kit,[["op":explicit ? "split_outputs" : "split_pads","tracks":[key],"name":kit]],plan,st,grouping:true)
            }
            virtual = matched.filter { audio($0) && $0["group"] == nil && DrumPart.detect(name($0)) != nil }
            guard virtual.count >= 2 else { throw BridgeError(L("Keine eindeutigen Einzelspuren. Nutze „\(kit) vorbereiten aus Drumkit“ oder „\(kit) Spuren: Kick=Track 1, Ride=Track 2“.","No clear single tracks. Say “Prepare \(kit) from Drumkit” or “\(kit) tracks: Kick=Track 1, Ride=Track 2”.")) }
            ids = virtual.map(id)
        }
        let (actions,lines) = tools(virtual)
        ops += actions
        ops.append(["op":"group_tracks","tracks":ids,"name":kit])
        return try proposal(kit,ops,([L("Gruppe \(kit)","Group \(kit)")] + notes + lines).joined(separator:"\n"),st,grouping:true)
    }
}

extension Drums {
    static func eqDefaults(_ t:JSON) -> [String]? {
        let devices = t["devices"] as? [String] ?? []
        guard devices.filter({Parser.key($0) == "eqeight"}).count == 1, devices.contains("EQ Eight"),
              let p = (t["params"] as? JSON)?["EQ Eight"] as? [String], p.contains("Device On=Off") else { return nil }
        return p
    }
    static func notchPlan(_ track:JSON,_ part:DrumPart,_ r:JSON) -> [JSON] {
        guard [.hat,.ride,.crash].contains(part) else { return [] }
        guard let p = eqDefaults(track) else { return [] }
        var result = [JSON]()
        for (i,v) in peaks(r,part).prefix(2).enumerated() {
            let b = i+2
            let freq = b == 2 ? "200 Hz" : "1000 Hz"
            guard ["\(b) Filter On A=On","\(b) Filter Type A=Bell","\(b) Q A=0.71","\(b) Gain A=0.00 dB","\(b) Frequency A=\(freq)"].allSatisfy(p.contains) else { return [] }
            let params = [("Frequency","\(Int(v.hz.rounded())) Hz"),("Q","8"),("Gain","-2 dB")]
            for (key,value) in params {
                result.append(["op":"param","tracks":[id(track)],"device":"EQ Eight","param":"\(b) \(key) A","value":value])
            }
        }
        return result
    }
}
