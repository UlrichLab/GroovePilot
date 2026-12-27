import ApplicationServices
import Foundation

public struct Answer {
    public var text: String
    public var ok: Bool
    /// Set when something would be deleted; run it with `confirm`.
    public var pending: JSON?
    public init(text: String, ok: Bool, pending: JSON? = nil) { self.text = text; self.ok = ok; self.pending = pending }
}

/// One request at a time: instant parser first, then the language model, with one corrected retry.
public final class Assistant {
    private var history: [String] = [], heard: [String] = [], chains: [Shelf.Chain] = [], last: (JSON, String, String)?
    private var recommendation: (row: Shelf.Chain,id: String,fp: String)?
    private var visible = [Shelf.Chain]()
    private let habits = Habits()
    let muse = Muse()

    public init() {}

    /// nil if the sentence is new, or what was learned does not work here; then the AI reads it again.
    private func fromHabit(_ text: String, _ st: JSON) throws -> Answer? {
        habits.moveOn()
        guard let actions = habits.actions(for: text, st) else { return nil }
        let (a, raw) = try run(actions, st, text)
        if a.ok { return a }
        habits.forgetNewest()
        return (raw["done"] as? [Any] ?? []).isEmpty ? nil : a
    }

    public func state(paramsFor: [String] = []) throws -> JSON { try Bridge.send(["cmd": "state", "params_for": paramsFor]) }

    public func resetContext() {
        history.removeAll()
        heard.removeAll()
        chains.removeAll()
        visible.removeAll()
        recommendation = nil
        last = nil
    }

    private func localSearch(_ text: String) throws -> Answer? {
        if let q = Quick.query(text, prefix: "wissen:") ?? Quick.query(text, prefix: "wissen ") ?? Quick.query(text, prefix: "help:") ?? Quick.query(text, prefix: "help ") {
            if let exact = Knowledge.shared.exactControl(q) { return Answer(text: exact, ok: true) }
            let hits = Knowledge.shared.search([q], each: 3, limit: 3)
            return Answer(text: hits.isEmpty ? L("Kein lokaler Treffer.", "No local match.") :
                hits.map { $0.title + "\n" + $0.text }.joined(separator: "\n\n"), ok: true)
        }
        return nil
    }

    private func recommendations(_ measurement: JSON, id: String, name: String, st: JSON, n: Int) throws -> Answer {
        visible = []; chains = []; recommendation = nil
        let src = id == "M" ? "mst" : id.hasPrefix("R") ? "snd" : Purpose.source(name)
        let findings = try Shelf.shared.findings(measurement,name:id == "M" ? nil : name)
        let catalog = try Shelf.shared.catalog()
        let rows = catalog.filter { Purpose.eligible($0,src) && $0.missing == 0 }
        let prefix = name + " · "
        if let issue = findings.first(where: { ["phase","mono"].contains($0["kind"] as? String) }) {
            return Answer(text:prefix + (issue["title"] as? String ?? "Stereo") + L(". Prüfe zuerst die Monosumme und die Phasenlage. Ich empfehle dafür keine automatische Chain.",". Check mono compatibility and phase before adding effects."),ok:true)
        }
        var chosen = [Shelf.Chain](), note = ""
        for f in findings {
            guard let (purpose,reason) = Purpose.finding(f) else { continue }
            let keys = f["keys"] as? [String] ?? []
            let related = Set(f["related"] as? [String] ?? [])
            let exact = Purpose.pick(rows,purpose:purpose,source:src,preferred:keys)
            let focused = exact.filter { related.contains($0.key) }
            let byAnalysis = keys.compactMap { key in rows.first { $0.key == key } }
            var seen = Set<String>()
            let linked = byAnalysis.filter { related.contains($0.key) }
            let matches = (focused + linked + exact).filter { seen.insert($0.key).inserted }
            if !matches.isEmpty { chosen = matches; note = reason + " → " + Purpose.label(purpose); break }
        }
        if chosen.isEmpty && src == nil {
            let base = try Shelf.shared.find(id == "M" ? "mastering" : ChainCommand.query(name),max:30)
                .filter { $0.missing == 0 && Purpose.eligible($0,src) }
            let (sorted,why) = try ChainCommand.rank(base,measurement)
            if let curve = measurement["average"] as? [Double] {
                let bands = Ears.balance(curve,{ _ in 0 })
                if bands.count == 8 && abs(bands[6].1 - bands[3].1) > 5 {
                    chosen = sorted
                    note = L("Grobe Orientierung · ","Rough guide · ") + why
                }
            }
        }
        guard let best = chosen.first, let fp = st["fingerprint"] as? String, !fp.isEmpty else {
            return Answer(text:prefix + L("Keine klare Empfehlung für eine verfügbare Chain. Nenne mir einen Zweck, etwa „mehr Wärme“.","No clear recommendation. Try a purpose such as warmth."),ok:true)
        }
        visible = Array(chosen.prefix(n)); chains = visible
        recommendation = (best,id,fp)
        return Answer(text:prefix + note + "\n" + L("Meine erste Wahl","First choice") + "\n" + describe(visible) + "\n" +
            L("„Lade die Empfehlung“ lädt Nr. 1 auf \(name).","“Load the recommendation” loads #1 on \(name)."),ok:true)
    }

    private func describe(_ rows: [Shelf.Chain]) -> String {
        rows.enumerated().map { i,c in
            let warn = c.missing > 0 ? L(" · \(c.missing) fehlen"," · \(c.missing) missing") : ""
            let purpose = Purpose.label(c.purpose)
            return "\(i+1). \(c.name)\(warn) — " + (purpose.isEmpty ? "" : purpose + " · ") + c.aim
        }.joined(separator:"\n")
    }

    private func localChains(_ command: ChainCommand, status: (String) -> Void) throws -> Answer {
        func display(_ rows: [Shelf.Chain], _ n: Int, note: String = "") -> Answer {
            visible = Array(rows.prefix(n))
            chains = visible
            guard !visible.isEmpty else { return Answer(text: L("Keine passende Chain in PlugShelf.","No matching PlugShelf chain."),ok:false) }
            let lines = [describe(visible)]
            let hint = L("„Lade Chain 1“ nimmt die gewählte Spur. Für eine andere Spur hängst du „auf“ und den Spurnamen an.",
                         "Say “Load chain 1” for the selected track or add “on” and the track name.")
            return Answer(text: ([note] + lines + [hint]).filter { !$0.isEmpty }.joined(separator:"\n"),ok:true)
        }
        let row: Shelf.Chain, target: String?
        var why = ""
        switch command {
        case .load, .recommended: break
        default: recommendation = nil
        }
        let st: JSON
        switch command {
        case .search, .invalid: st = [:]
        default: st = try state()
        }
        switch command {
        case .invalid:
            return Answer(text:L("Bitte genau einen Zweck oder eine Chain-Nummer und die Spur nennen.","Name a chain number and track."),ok:false)
        case .search(let q,let n):
            visible = []; chains = []
            status(L("Ich suche lokal in PlugShelf …","Searching PlugShelf locally …"))
            let exact = try Shelf.shared.find(q,max:n)
            if let purpose = Purpose.id(q), !Purpose.matches(q,"ohne|without|no|nicht|kein"),
               !exact.contains(where: { $0.name.caseInsensitiveCompare(q) == .orderedSame }) {
                let ranked = Purpose.pick(try Shelf.shared.catalog(),purpose:purpose,source:Purpose.source(q),preferred:exact.map(\.key))
                return display(ranked,n,note:Purpose.label(purpose))
            }
            let normalized = ChainCommand.query(q)
            if normalized != q.lowercased(), !exact.contains(where: { $0.name.lowercased() == q.lowercased() }) {
                let more = try Shelf.shared.find(normalized,max:n)
                var seen = Set<String>()
                return display((more + exact).filter { seen.insert($0.key).inserted },n)
            }
            return display(exact,n)
        case .measure(let phrase,let n):
            visible = []; chains = []; recommendation = nil
            let (id,name,track) = try Drums.track(phrase,st)
            status(L("Ich höre \(name) über PlugShelf ab …","Listening to \(name) through PlugShelf …"))
            let facts = try listen(["op":"hear","tracks":[id],"bars":8],st)
            guard let measurement = last?.0 else { throw BridgeError(L("Keine Messung","No measurement")) }
            if Drums.audio(track), let part = DrumPart.detect(name) {
                let info = Drums.resonanceNote(measurement,part,name)
                var (actions,lines) = Drums.tools([track])
                let kit = Drums.tracks(st).first { Drums.id($0) == track["group"] as? String }.map(Drums.name) ?? name
                let cymbal = [DrumPart.ride,.crash,.hat].contains(part) && !Drums.peaks(measurement,part).isEmpty
                let suggestions = cymbal ? nil : try? recommendations(measurement,id:id,name:name,st:st,n:n)
                let reply = [facts,info,suggestions?.text ?? ""].filter { !$0.isEmpty }.joined(separator:"\n\n")
                var expected: [String]?
                if cymbal {
                    let current = try state(paramsFor:[id])
                    guard try Drums.snapshot(current) == Drums.snapshot(st),
                          let detail = Drums.tracks(current).first(where:{Drums.id($0) == id}) else {
                        return Answer(text:reply + "\n" + L("Spuren oder Geräte geändert. Bitte neu messen.","Tracks or devices have changed. Please measure again."),ok:false)
                    }
                    let cuts = Drums.notchPlan(detail,part,measurement)
                    if !cuts.isEmpty {
                        expected = Drums.eqDefaults(detail)
                        actions += cuts
                        lines.append(L("EQ Eight im Bypass: \(cuts.count/3) schmale Absenkung(en), je −2 dB, Q 8. Nur die beiden stärksten Kandidaten.","EQ Eight bypassed: \(cuts.count/3) narrow cut(s), −2 dB each, Q 8. Only the two strongest candidates."))
                    } else if (detail["devices"] as? [String] ?? []).contains("EQ Eight") { lines.append(L("EQ bereits eingestellt oder aktiv. Seine Einstellungen bleiben erhalten.","The EQ is already set or active. Its settings stay as they are.")) }
                }
                if actions.isEmpty { return Answer(text:([reply]+lines).joined(separator:"\n"),ok:true) }
                var answer = try Drums.proposal(kit,actions,reply + L("\n\nNur Geräte vorbereiten, keine Chain laden?\n","\n\nOnly prepare devices, load no chain?\n") + lines.joined(separator:"\n"),st,grouping:false)
                if let expected { answer.pending?["eqBefore"] = expected; answer.pending?["eqTrack"] = id }
                return answer
            }
            let result = try recommendations(measurement,id:id,name:name,st:st,n:n)
            return Answer(text:facts + "\n\n" + result.text,ok:result.ok)
        case .recommended:
            guard let saved = recommendation,
                  let t = (st["tracks"] as? [JSON])?.first(where: { $0["id"] as? String == saved.id }),
                  saved.fp == st["fingerprint"] as? String, let name = t["name"] as? String else {
                throw BridgeError(L("Keine aktuelle Empfehlung für dieses Set. Analysiere die Spur erneut.","Analyze the track again to refresh the recommendation."))
            }
            row = saved.row
            target = name
        case .purpose(let purpose,let description,let phrase):
            let (id,name,_) = try ChainCommand.track(phrase,st)
            let src = id == "M" ? "mst" : id.hasPrefix("R") ? "snd" : Purpose.source(name)
            let requested = Purpose.source(description.replacingOccurrences(of:"Complete channel or master",with:"",options:.caseInsensitive))
            let source = src ?? requested
            if let src, let requested, !src.hasPrefix(requested), !requested.hasPrefix(src) {
                throw BridgeError(L("Der gewünschte Spurtyp passt nicht zu \(name).","The requested source does not match \(name)."))
            }
            let catalog = try Shelf.shared.catalog()
            let called = catalog.filter { $0.name.caseInsensitiveCompare(description) == .orderedSame }
            if called.count == 1 { (row, target) = (called[0], phrase); break }  // a chain of exactly this name
            let picks = try Shelf.shared.find(ChainCommand.query(description + " " + name),max:40)
            let rows = Purpose.pick(catalog,purpose:purpose,source:source,preferred:picks.map(\.key))
            guard let best = rows.first else {
                throw BridgeError(L("Keine Chain für \(Purpose.label(purpose)) auf \(name).","No matching \(Purpose.label(purpose)) chain for \(name)."))
            }
            if source == nil {
                return display(rows,3,note:L("Spurtyp von \(name) unklar. Wähle eine Nummer und nenne die Spur.","Unknown track type. Choose a number and name the track."))
            }
            row = best
            target = phrase
            why = Purpose.label(purpose)
        case .load(let n,let phrase):
            guard visible.indices.contains(n-1) else {
                return Answer(text:L("Diese Nummer steht nicht in der letzten Liste. Sag „Zeig mir drei Vocal-Chains“.","No such number in the last list. Try “Show me three vocal chains”."),ok:false)
            }
            row = visible[n-1]
            target = phrase
        case .named(let name,let phrase):
            let found = try Shelf.shared.find(name,max:5)
            let exact = found.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            guard exact.count == 1, let hit = exact.first else {
                return display(found,5,note:L("Kein eindeutiger Name. Bitte per Nummer wählen.","No exact match. Pick a number."))
            }
            row = hit
            target = phrase
        }
        let (id,name,track): (String,String,JSON)
        if command == .recommended, let saved = recommendation,
           let t = Drums.tracks(st).first(where:{Drums.id($0) == saved.id}) {
            (id,name,track) = (saved.id,Drums.name(t),t)
        } else { (id,name,track) = try Drums.track(target ?? "",st) }
        guard !row.key.isEmpty, let fp = st["fingerprint"] as? String, !fp.isEmpty else { throw BridgeError(L("Chain oder Set nicht eindeutig.","Chain or set is not clear.")) }
        if row.instrument && track["kind"] as? String != "midi" { throw BridgeError(L("Diese Chain braucht eine MIDI-Spur.","This chain requires a MIDI track.")) }
        if !row.instrument && track["kind"] as? String == "midi" && (track["devices"] as? [String])?.isEmpty == true {
            throw BridgeError(L("Auf dieser MIDI-Spur fehlt noch ein Instrument.","Add an instrument to that MIDI track first."))
        }
        let action: JSON = ["op":"load_chain","name":row.name,"key":row.key,"tracks":[id]]
        if row.missing > 0 {
            let req: JSON = ["cmd":"run","actions":[action],"fingerprint":fp]
            return Answer(text:L("„\(row.name)“ auf \(name): \(row.missing) Plug-ins fehlen. Trotzdem laden?",
                                 "“\(row.name)” on \(name): \(row.missing) plug-ins missing. Load anyway?"),ok:true,pending:req)
        }
        let prepared = try prepare([action],status)
        var answer = try run(prepared,st,"").0
        if !why.isEmpty { answer.text = why + " · " + answer.text }
        if answer.ok { recommendation = nil }
        return answer
    }

    static func reportState(_ text: String, _ st: JSON) -> String? {
        Parser(state: st).answer(text)
    }

    /// Recognised as a chain or listening command, but not clear enough for the rules: with an AI chosen, the AI gets it.
    private func forAI(_ command: ChainCommand) -> Bool {
        guard Provider.current != "Off" else { return false }
        switch command {
        case .invalid: return true
        case .measure(let phrase, _): return (try? Drums.track(phrase, state())) == nil
        default: return false
        }
    }

    /// "Say overwrite if that is okay": keeps the request, so that a yes or "überschreiben" is enough.
    private func askToOverwrite(_ a: Answer, _ r: JSON, _ actions: [JSON], _ st: JSON) -> Answer {
        guard !a.ok, a.pending == nil, r["failed_index"] as? Int == 0, a.text.contains("„überschreiben“") || a.text.contains("“overwrite”"),
              actions.allSatisfy({ Parser.overwritable.contains($0["op"] as? String ?? "") }) else { return a }
        return Answer(text: a.text, ok: true, pending: ["cmd": "run", "actions": actions.map { $0.merging(["overwrite": true]) { $1 } }, "fingerprint": st["fingerprint"] ?? ""])
    }

    public func ask(_ text: String, status: (String) -> Void = { _ in }) -> Answer {
        do {
            if let target=MixRacks.command(text) {return try MixRacks.propose(state(),target)}
            if ["mixreport","mix report","mixbericht","welche spuren haben resonanzen","show mix report"].contains(text.lowercased().trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))) {
                return Answer(text:try Ears.mixReport(state()),ok:true)
            }
            if let guide = DrumGuide.read(text) { return guide }
            let kitText = Drums.german(text)
            if kitText.range(of: #"(?i)^(?:tr[ -]?)?(?:909|808|727|606|drums)\s+(?:vorbereiten|eingänge|samples|spuren)\b"#,options:.regularExpression) != nil {
                if let plan = try Drums.plan(kitText,try state()) { return plan }
                throw BridgeError(L("Kit-Plan unklar. Beispiel: 909 vorbereiten aus Drumkit","Kit plan unclear. Example: Prepare 909 from Drumkit"))
            }
            if let command = ChainCommand.parse(text), !forAI(command) {
                if case .search = command {} else { habits.moveOn() }  // undo now means the chain, not a learned sentence
                let result = try localChains(command,status:status)
                history.append("User: \(text)\nGroovePilot: \(result.text.prefix(700))")
                return result
            }
            if let result = try localSearch(text) {
                history.append("User: \(text)\nGroovePilot: \(result.text.prefix(700))")
                return result
            }
            let st = try state()
            let a: Answer, parser = Parser(state: st)
            if let result = parser.answer(text) {
                a = Answer(text: result, ok: true)
            } else if let actions = parser.parse(text) {
                if actions.first?["op"] as? String == "undo" { habits.forgetNewest() } else { habits.moveOn() }
                let (done, raw) = try run(actions, st, text)
                a = askToOverwrite(done, raw, actions, st)
            } else if let song = try LoopSong.answer(text, st) {
                habits.moveOn()
                a = song
            } else if let made = try muse.answer(text, st, parser) {
                habits.moveOn()
                a = made
            } else if let note = parser.note(text, strict: false) {
                a = Answer(text: note, ok: false)
            } else if let b = try fromHabit(text, st) {
                a = b
            } else {
                guard Provider.current != "Off" else {
                    if let note = parser.note(text, strict: true) { return Answer(text: note, ok: false) }
                    return Answer(text: L("Nicht eindeutig erkannt. Im Modus „0 Tokens“ bleibt die KI aus. Beispiele unter Zahnrad → Befehlsliste.", "No clear match. AI is off. See Settings → Command list."), ok: false)
                }
                status(L("Ich überlege …", "Thinking …"))
                a = try viaBrain(text, st, status)
            }
            history.append("User: \(text)\nGroovePilot: \(a.text)")
            return a
        } catch { return Answer(text: error.localizedDescription, ok: false) }
    }

    private func confirmDrums(_ pending:JSON,_ status:(String)->Void) throws -> Answer {
        let st = try state()
        guard try Drums.snapshot(st) == pending["drumState"] as? String,
              let ops = pending["actions"] as? [JSON], let kit = pending["drumKit"] as? String else {
            throw BridgeError(L("Spuren oder Geräte wurden geändert. Bitte den Plan erneut anfordern.","Tracks or devices have changed. Please ask for the plan again."))
        }
        if let before = pending["eqBefore"] as? [String], let id = pending["eqTrack"] as? String {
            let fresh = try state(paramsFor:[id])
            guard let t = Drums.tracks(fresh).first(where:{Drums.id($0)==id}), Drums.eqDefaults(t) == before else {
                throw BridgeError(L("Der EQ wurde inzwischen geändert. Bitte neu analysieren.","The EQ has changed in the meantime. Please analyze again."))
            }
        }
        let split = ["split_pads","split_outputs"].contains(ops.first?["op"] as? String)
        status(L("Ich bereite \(kit) vor …","Preparing \(kit) …"))
        let req:JSON = ["cmd":"run","actions":ops,"fingerprint":pending["fingerprint"] ?? ""]
        let result = try Bridge.send(req,timeout:240)
        guard result["ok"] as? Bool == true else { return report(result,req) }
        var lines = result["done"] as? [String] ?? [], partly = false
        if split, let group = result["group"] as? JSON, let ids = group["ids"] as? [String] {
            let after = try state()
            guard after["fingerprint"] as? String == group["fingerprint"] as? String else {
                throw BridgeError(L("Audiospuren angelegt, aber das Set wurde geändert. Keine Geräte ergänzt.","Audio tracks created, but the set has changed. No devices added."))
            }
            let (tools,description) = Drums.tools(Drums.tracks(after).filter { ids.contains(Drums.id($0)) })
            if !tools.isEmpty {
                status(L("Ich ergänze die Geräte …","Adding the devices …"))
                let r = try Bridge.send(["cmd":"run","actions":tools,"fingerprint":after["fingerprint"] ?? ""],timeout:240)
                if r["ok"] as? Bool != true {
                    partly = true
                    lines.append(L("Geräte nur teilweise eingerichtet: ","Devices only partly set up: ") + (r["error"] as? String ?? L("Fehler","error")))
                } else { lines += description }
            } else { lines += description }
        }
        if let wish = result["group"] as? JSON {
            do {
                guard AXIsProcessTrusted() else { throw BridgeError(L("Fenstersteuerung nicht freigegeben.","Window control is not allowed.")) }
                try LiveWindow.group(wish)
                lines.append(L("Gruppe \(kit) angelegt.","Group \(kit) created."))
            } catch {
                lines.append(error.localizedDescription + L(" Gruppierung prüfen. Falls nötig, Quelle und Einzelspuren gemeinsam mit ⌘G als „\(kit)“ gruppieren."," Check the grouping. If needed, group the source and the single tracks with ⌘G as “\(kit)”."))
                return Answer(text:lines.joined(separator:"\n"),ok:false)
            }
        }
        return Answer(text: lines.joined(separator:"\n"), ok:!partly)
    }

    public func confirm(_ pending: JSON, status: (String) -> Void = { _ in }) -> Answer {
        habits.moveOn()
        do {
            if let target=pending["mixTarget"] as? String {
                let st=try state(), plans=try Ears.call("/api/mix/status",post:["plans":true])
                guard !target.isEmpty, plans["revision"] as? String==pending["revision"] as? String,
                      try Drums.snapshot(st)==pending["snapshot"] as? String else {throw BridgeError(L("Messung oder Set geändert. Bitte erneut auswählen.","Measurement or set has changed. Please choose again."))}
                let rows=try MixRacks.candidates(st,plans,target)
                var completed=[String]()
                for row in rows {
                    do {
                        status("PlugShelf · "+Drums.name(row))
                        let action=try MixRacks.build(row)
                        let current=try state()
                        guard current["fingerprint"] as? String==st["fingerprint"] as? String,
                              try Ears.call("/api/mix/status",post:["plans":true])["revision"] as? String==pending["revision"] as? String else {throw BridgeError(L("Set oder Analyse geändert.","Set or analysis has changed."))}
                        _ = try MixRacks.candidates(current,plans,"#"+Drums.id(row))
                        let answer=try run([action],current,"Mixrack").0
                        guard answer.ok,answer.pending==nil else {throw BridgeError(answer.text)}
                        completed.append(answer.text)
                    } catch {return Answer(text:(completed+[Drums.name(row)+" · "+error.localizedDescription]).joined(separator:"\n"),ok:false)}
                }
                return Answer(text:completed.joined(separator:"\n"),ok:!completed.isEmpty)
            }
            if pending["drumKit"] != nil { return try confirmDrums(pending,status) }
            var pending = pending
            pending["actions"] = try prepare(pending["actions"] as? [JSON] ?? [], status)
            let slow = pending.removeValue(forKey: "music") != nil  // many tracks with sounds
            let r = try Bridge.send(pending, timeout: slow ? 900 : 130)
            if r["needs_confirmation"] as? Bool == true {  // a suggestion that would delete something
                var again = pending
                again["confirmed"] = r["error"]
                return Answer(text: r["error"] as? String ?? L("Wirklich löschen?", "Really delete?"), ok: true, pending: again)
            }
            let a = report(r, pending)
            history.append("User: \(L("Ja", "Yes"))\nGroovePilot: \(a.text)")
            return a
        } catch { return Answer(text: error.localizedDescription, ok: false) }
    }

    /// Recording can overwrite takes, so it only starts at once when the words really ask for it.
    static func asksToRecord(_ text: String) -> Bool {
        let t = text.lowercased()
        return [#"\b(starte?|start|beginne?)\b.*\b(aufnahme|recording)\b"#, #"\baufnahme\b.*\b(starten|start|los|ab|beginnen|läuft)\b"#, #"^\W*aufnahme\W*$"#,
                #"\bnimm\b.*\bauf\b(?! (die|den|der|dem|das)\b)"#, #"\b(aufnehmen|einspielen|einsingen|record)\b"#].contains { t.range(of: $0, options: .regularExpression) != nil }
    }

    /// Questions never change the set by themselves; at most they end in an offer.
    static func isQuestion(_ text: String) -> Bool {
        let t = text.lowercased()
        let ask = #"\b(empfiehl\w*|empfehl\w*|empfohlen|tipps?|vorschl[aä]g\w*|vorschlagen|schlägst|würdest du|soll(te)? ich|was (tun|kann ich|mach\w* ich|hilft)|recommend\w*|suggest\w*|advice|should i)\b"#
        if t.range(of: ask, options: .regularExpression) != nil { return true }
        return t.range(of: #"^\W*(was|wie|warum|wieso|weshalb|wo|wofür|wozu|wann|welche[rsn]?|what|how|why|where|when|which)\b"#, options: .regularExpression) != nil
    }

    /// The app asks for the go-ahead itself, once and at the end.
    static func withoutQuestion(_ t: String) -> String { t.replacingOccurrences(of: #"\s*(Soll|Möchtest|Willst|Should|Shall|Want|Would you)[^.!?]*\?\s*$"#, with: "", options: .regularExpression) }

    private func viaBrain(_ text: String, _ st: JSON, _ status: (String) -> Void) throws -> Answer {
        // Parameter lists are long, so send them only for tracks that may be meant.
        let said = text.lowercased()
        let named = (st["tracks"] as? [JSON] ?? []).filter { t in
            (t["name"] as? String ?? "").lowercased().split { !$0.isLetter && !$0.isNumber }.contains { $0.count > 2 && said.contains($0) }
        }.compactMap { $0["id"] as? String }
        let music = said.range(of: #"\b(akkord|melodie|bassl|noten?\b|hook|riff|beat|groove|drum|arp|pattern|chord|note|kick|skala|ton(art|leiter))"#, options: .regularExpression) != nil
        let midi = music ? (st["tracks"] as? [JSON] ?? []).filter { $0["kind"] as? String == "midi" }.compactMap { $0["id"] as? String }.prefix(4) : []
        let ids = Array(Set(named.prefix(8) + midi + [st["selected_track"] as? String].compactMap { $0 }))
        let plugins = (try? Bridge.send(["cmd": "plugins"]))?["plugins"] as? [String] ?? []
        let full = try state(paramsFor: ids)
        let known = Knowledge.shared
        var devices = known.devices(in: said)
        let earlier = heard.isEmpty ? nil : heard.joined(separator: "\n\n")
        var first = try Brain.interpret(text, state: full, plugins: plugins, history: history, heard: earlier, chains: chains.isEmpty ? nil : list(chains), devices: devices)
        if let wish = first.actions.first(where: { $0["op"] as? String == "find_chain" }) {
            status(L("Ich suche in PlugShelf …", "Searching PlugShelf …"))
            let found = try Shelf.shared.find(wish["name"] as? String ?? text)
            if found.isEmpty { return Answer(text: L("Dazu finde ich in PlugShelf keine Chain. Nenn mir das Instrument, den Stil oder den Charakter.", "I find no chain for this in PlugShelf. Name the instrument, the style or the character."), ok: true) }
            chains = found
            recommendation = nil
            visible = Array(found.prefix(6))
            first = try Brain.interpret(text, state: full, plugins: plugins, history: history, chains: list(found) + "\nThis search was just made for the present request; find_chain is not available any more.", devices: devices)
            first.actions.removeAll { ["find_chain", "hear"].contains($0["op"] as? String) }
            first.lookup = []; first.suggest = true
            first.text = Assistant.withoutQuestion(first.text)
            first.text += (first.text.isEmpty ? "" : "\n\n") + found.prefix(6).enumerated().map { "\($0 + 1). \($1.name) (\($1.plugins))" }.joined(separator: "\n")
        }
        var facts = ""
        if let wish = first.actions.first(where: { $0["op"] as? String == "hear" }) {
            status(L("Ich höre zu …", "I'm listening …"))
            facts = try listen(wish, st)
            status(L("Ich überlege …", "Thinking …"))
            let chain = (full["tracks"] as? [JSON] ?? []).flatMap { $0["devices"] as? [String] ?? [] }.joined(separator: " ").lowercased()
            devices = known.devices(in: said + " eq eight compressor utility limiter " + chain, explained: 2)
            first = try Brain.interpret(text, state: full, plugins: plugins, history: history, knowledge: [Knowledge.render(known.search([text])), Shelf.shared.sound(text)].compactMap { $0 }.joined(separator: "\n\n"), heard: heard.joined(separator: "\n\n") + "\n\nThe last measurement was made just now for the present request. Answer the request from it in reply; hear and lookup are not available any more.", devices: devices, thorough: true)
            first.actions.removeAll { $0["op"] as? String == "hear" }
            first.suggest = true
            if first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { first.text = first.actions.isEmpty ? L("Ich habe zugehört, aber keine Einschätzung bekommen. Frag mich gern noch einmal dazu.", "I listened but got no assessment. Feel free to ask me again.") : L("Das würde ich nach dem Hören ändern.", "This is what I would change after listening.") }
            first.text = Assistant.withoutQuestion(first.text) + "\n\n" + facts
            if let (r, id, name) = last {
                let moves = id.isEmpty ? [] : Ears.moves(first.actions, track: id)
                if !moves.isEmpty, Ears.chart(r, name: name, what: id == "M" ? "mix" : Shelf.shared.instrument(name) ?? "mix", moves: moves) {
                    first.text += "\n" + L("In PlugShelf siehst du unter Freq Charts die Kurve jetzt und mit meinem Vorschlag.", "In PlugShelf, Freq Charts shows the curve now and with my suggestion.")
                }
            }
        }
        if !facts.isEmpty, let (measurement,id,name) = last, !id.isEmpty,
           let suggestion = try? recommendations(measurement,id:id,name:name,st:st,n:3) {
            first.text += "\n\n" + suggestion.text
        }
        if facts.isEmpty, !first.lookup.isEmpty {
            let hits = known.search(first.lookup)
            devices = known.devices(in: said + " " + first.lookup.joined(separator: " ").lowercased(), explained: 2)
            // PlugShelf adds frequencies and fitting chains; without it the answer comes from the built-in knowledge alone
            let sound = Assistant.aboutSound(text) ? Shelf.shared.sound(text) : nil
            if sound != nil, let l = try? Shelf.shared.find(text, max: 5), !l.isEmpty { chains = l }
            first = try Brain.interpret(text, state: full, plugins: plugins, history: history, knowledge: [Knowledge.render(hits), sound].compactMap { $0 }.joined(separator: "\n\n"), heard: earlier, chains: sound == nil || chains.isEmpty ? nil : list(chains), devices: devices, thorough: true)
        }
        if let show = first.actions.first(where: { $0["op"] as? String == "show_spectrum" }) { return try spectrum(show, full) }
        first.actions = try resolve(first.actions, full)
        if first.actions.isEmpty { return Answer(text: first.text.isEmpty ? L("Das habe ich nicht verstanden.", "I did not understand that.") : first.text, ok: true) }
        let harmless = first.actions.allSatisfy { ["levels", "browse"].contains($0["op"] as? String) }
        if !harmless, first.suggest || Assistant.isQuestion(text) {
            let req: JSON = ["cmd": "run", "actions": first.actions, "fingerprint": full["fingerprint"] ?? ""]
            let said = Assistant.withoutQuestion(first.text)  // asked once, below
            let n = first.actions.count
            return Answer(text: said + "\n\n" + L("Soll ich das so machen? (\(n) \(n == 1 ? "Schritt" : "Schritte"))", "Shall I do that? (\(n) \(n == 1 ? "step" : "steps"))"), ok: true, pending: req)
        }
        let (a, raw) = try run(prepare(first.actions, status), full, text)
        if a.ok, a.pending == nil { habits.learn(text, first.actions, full) }
        guard !a.ok, a.pending == nil, raw["failed_index"] != nil else { return a }

        let done = raw["done"] as? [String] ?? []
        let sent = String(data: try JSONSerialization.data(withJSONObject: first.actions), encoding: .utf8)!
        let after = try state(paramsFor: (try state()["tracks"] as? [JSON] ?? []).compactMap { $0["id"] as? String }.filter { ids.contains($0) })
        var second = try Brain.interpret(text, state: after, plugins: plugins, history: history, devices: devices,
                                          failure: "Sent: \(sent)\nAlready done: \(done)\nThen failed: \(raw["error"] ?? "")")
        second.actions.removeAll { ["find_chain", "hear"].contains($0["op"] as? String) }
        let prefix = done.isEmpty ? "" : done.joined(separator: "\n") + "\n"
        if second.actions.isEmpty { return Answer(text: prefix + (second.text.isEmpty ? a.text : second.text), ok: false) }
        var b = try run(prepare(resolve(second.actions, after), status), after, text).0
        b.text = prefix + b.text
        return b
    }

    /// Lets Live play and PlugShelf measure; keeps the last two measurements to compare.
    private func listen(_ wish: JSON, _ st: JSON) throws -> String {
        var said = ""
        let ids = (wish["tracks"] as? [Any] ?? []).map { "\($0)" }.filter { $0 != "M" }
        let name = (st["tracks"] as? [JSON] ?? []).first { $0["id"] as? String == ids.first }?["name"] as? String ?? ids.first
        // PlugShelf's analyzer shows the same at the same time: the track with an ear of its own, or the master, on which it plays alone
        let own = Ears.show(ids.count == 1 ? name : "", front: ids.count == 1 && DrumPart.detect(name ?? "") != nil, clear: true)
        defer { if own != nil { Ears.show(nil) } }
        let kind = Drums.tracks(st).first { Drums.id($0) == ids.first }?["kind"] as? String ?? "audio"
        let source: JSON = ids.isEmpty ? [:] : ["name":ids.count == 1 ? name ?? "Track" : "Solo × \(ids.count)", "kind":ids.count == 1 ? kind : "group","id":ids.count == 1 ? ids[0] : ""]
        var r = try Ears.listen(source:source) {
            let b = try Bridge.send(["cmd": "run", "actions": [wish], "fingerprint": st["fingerprint"] ?? ""], timeout: 960)
            guard b["ok"] as? Bool == true else { throw BridgeError(b["error"] as? String ?? L("Live hat nichts abgespielt.", "Live played nothing.")) }
            said = (b["done"] as? [String] ?? []).first ?? ""
        }
        let sig = (st["signature"] as? String ?? "4/4").split(separator: "/").compactMap { Double($0) }
        let bar = (sig.count == 2 ? sig[0] * 4 / sig[1] : 4) * 60 / (st["tempo"] as? Double ?? 120)
        let start = said.range(of: #"(?<=Takt |bar )\d+"#, options: .regularExpression).flatMap { Double(said[$0]) } ?? 1
        let (style, refs) = Ears.style(), clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss"
        // its filters are finer than Song Analysis, above all in the bass
        if let own, let v = Ears.values(own && ids.count == 1 ? name ?? "" : ""), let c = v["average"] as? [Any], c.count == 120, (v["seconds"] as? Double ?? 0) > 5 { r["average"] = c }
        last = (r, ids.count == 1 ? ids[0] : ids.isEmpty ? "M" : "", ids.isEmpty ? L("Der ganze Mix", "The whole mix") : name ?? "")
        let judged = ids.count > 1 ? "" : Shelf.shared.judge(r, name: name).map { "\nPlugShelf's own assessment, by its rules of thumb:\n" + $0 } ?? ""
        heard = heard.suffix(1) + ["at \(clock.string(from: Date())), " + Ears.render(r, what: said, whole: (wish["tracks"] as? [Any] ?? []).isEmpty, start: start, barSeconds: bar, style: style, refs: refs) + judged]
        return "\(Ears.short(r)) (\(said))"
    }

    // MARK: chains from PlugShelf

    static func aboutSound(_ text: String) -> Bool {
        text.lowercased().range(of: #"kling|sound|matsch|dumpf|dünn|scharf|schrill|warm|druck|fett|breit|\beq\b|frequen|mix|master|chain|kette|vocal|gesang|stimme|kick|bass|snare|drums|synth|gitarre|guitar|muddy|thin|harsh|dull|punch|wide|boom"#, options: .regularExpression) != nil
    }

    private func spectrum(_ a: JSON, _ st: JSON) throws -> Answer {
        let id = (a["tracks"] as? [Any])?.first.map { "\($0)" } ?? "M"
        let name = id == "M" ? "" : (st["tracks"] as? [JSON] ?? []).first { $0["id"] as? String == id }?["name"] as? String ?? id
        if a["on"] as? Bool == false { Ears.show(nil); return Answer(text: L("Der Analyzer zeigt wieder alles wie vorher.", "The analyzer shows everything as before."), ok: true) }
        guard let found = Ears.show(name, front: true) else {
            throw BridgeError(L("Dafür muss PlugShelf offen und neuer als 0.14.0 sein.", "For this PlugShelf must be open and newer than 0.14.0."))
        }
        if found { return Answer(text: name.isEmpty ? L("Der Analyzer in PlugShelf zeigt den Master.", "PlugShelf's analyzer shows the master.") : L("Der Analyzer in PlugShelf zeigt nur \(name).", "PlugShelf's analyzer shows only \(name)."), ok: true) }
        // without PlugShelf Track on it, the track is only heard alone on the master
        return Answer(text: L("PlugShelf hört \(name) noch nicht einzeln, der Analyzer zeigt den Master. Soll ich \(name) dafür auf Solo schalten? Ohne Solo geht es, wenn du in PlugShelf im Analyzer „+ Track“ drückst.",
                              "PlugShelf does not hear \(name) on its own yet, the analyzer shows the master. Shall I solo \(name) for this? Without solo it works once you press “+ Track” in PlugShelf's analyzer."),
                      ok: true, pending: ["cmd": "run", "actions": [["op": "solo", "tracks": [id]] as JSON], "fingerprint": st["fingerprint"] ?? ""])
    }

    private func list(_ l: [Shelf.Chain]) -> String {
        l.enumerated().map { "\($0 + 1). \"\($1.name)\" for: \($1.use). \($1.aim) Plug-ins: \($1.plugins)\($1.instrument ? " (brings its own instrument)" : "")\($1.returns ? " (for a return track)" : "")" }.joined(separator: "\n")
    }

    /// Settles which chain is meant, so that a question to the user already names it.
    private func resolve(_ actions: [JSON], _ st: JSON) throws -> [JSON] {
        try actions.map { a in
            guard a["op"] as? String == "load_chain" else { return a }
            var a = a
            let q = a["name"] as? String ?? "", hit: Shelf.Chain?
            if q.isEmpty, let n = a["number"] as? NSNumber {
                guard chains.indices.contains(n.intValue - 1) else { throw BridgeError(L("Diese Nummer steht nicht in der letzten Liste.", "This number is not in the last list.")) }
                hit = chains[n.intValue - 1]
            } else {
                let l = try Shelf.shared.find(q)
                let id = (a["tracks"] as? [Any])?.first.map { "\($0)" } ?? st["selected_track"] as? String
                let t = (st["tracks"] as? [JSON] ?? []).first { $0["id"] as? String == id }
                // a track that plays already gets effects, an empty MIDI track an instrument, unless a chain was named
                let new = (id?.hasPrefix("N") == true) ? actions.filter { $0["op"] as? String == "create_track" } : []
                let made = new.isEmpty ? nil : new[min(new.count - 1, Int(id!.dropFirst()) ?? 0)]
                let empty = (t?["kind"] ?? made?["kind"]) as? String == "midi" && (t?["devices"] as? [Any] ?? []).isEmpty && !actions.contains { $0["op"] as? String == "insert_device" }
                let same = l.first { $0.name.lowercased() == q.lowercased() }
                hit = same ?? (t == nil && made == nil ? nil : l.first { $0.instrument == empty }) ?? l.first
            }
            guard let hit else { throw BridgeError(L("Zu „\(q)“ finde ich in PlugShelf keine Chain.", "I find no chain for “\(q)” in PlugShelf.")) }
            a["name"] = hit.name; a["key"] = hit.key; a["number"] = nil
            if (a["tracks"] as? [Any] ?? []).isEmpty { a["tracks"] = [st["selected_track"] as? String ?? "0"] }
            return a
        }
    }

    /// Has the racks written; from then on they load like any other file. Only after the user agreed.
    private func prepare(_ actions: [JSON], _ status: (String) -> Void) throws -> [JSON] {
        try actions.map { a in
            guard a["op"] as? String == "load_chain" else { return a }
            let name = a["name"] as? String ?? ""
            status(L("PlugShelf baut „\(name)“ …", "PlugShelf is building “\(name)” …"))
            var r = try Shelf.shared.build(a["key"] as? String ?? "")
            r["op"] = "load_rack"; r["name"] = name; r["tracks"] = a["tracks"]; r["overwrite"] = a["overwrite"]; r["macros"] = nil
            return r
        }
    }

    private func run(_ actions: [JSON], _ st: JSON, _ text: String) throws -> (Answer, JSON) {
        var req: JSON = ["cmd": "run", "actions": actions, "fingerprint": st["fingerprint"] ?? ""]
        if actions.contains(where: { ["record", "record_clip"].contains($0["op"] as? String) }), !Assistant.asksToRecord(text) {
            return (Answer(text: L("Soll ich dafür wirklich die Aufnahme starten?", "Should I really start recording for this?"), ok: true, pending: req), [:])
        }
        let r = try Bridge.send(req, timeout: 130)  // automation is played in
        if r["needs_confirmation"] as? Bool == true {
            let question = r["error"] as? String ?? L("Wirklich löschen?", "Really delete?")
            req["confirmed"] = question  // the bridge checks that this still describes the same things
            let along = Parser(state: st).inside(actions.filter { $0["op"] as? String == "delete_track" }.flatMap { $0["tracks"] as? [String] ?? [] }).compactMap { $0["name"] as? String }
            let group = along.isEmpty ? "" : L(" Mit der Gruppe verschwinden auch: ", " The group takes along: ") + along.joined(separator: ", ") + "."
            let more = group + (actions.count > 1 ? L(" Das sind insgesamt \(actions.count) Schritte.", " That is \(actions.count) steps in total.") : "")
            return (Answer(text: question + more, ok: true, pending: req), r)
        }
        return (report(r, req), r)
    }

    private func report(_ r: JSON, _ req: JSON) -> Answer {
        let done = (r["done"] as? [String] ?? []).joined(separator: "\n")
        if r["ok"] as? Bool == true {
            var lines = [done]
            if let wish = r["group"] as? JSON {
                let n = (wish["ids"] as? [Any])?.count ?? 0, name = wish["name"] as? String ?? ""
                do {
                    try LiveWindow.group(wish)
                    lines.append(L("\(n) Spuren liegen jetzt in der Gruppe\(name.isEmpty ? "" : " „\(name)“").", "\(n) tracks are now in the group\(name.isEmpty ? "" : " “\(name)”")."))
                } catch { return Answer(text: done + "\n" + L("Gruppieren ging nicht: ", "Grouping did not work: ") + error.localizedDescription, ok: false) }
            }
            for wish in r["window"] as? [JSON] ?? [] {
                do { if let note = try LiveWindow.change(wish) { lines.append(note) } } catch {
                    return Answer(text: (lines + [L("In Lives Fenster ging es nicht: ", "It did not work in Live's window: ") + error.localizedDescription]).joined(separator: "\n"), ok: false)
                }
            }
            return Answer(text: lines.joined(separator: "\n"), ok: true)
        }
        return Answer(text: [done, r["error"] as? String ?? L("Unbekannter Fehler", "Unknown error")].filter { !$0.isEmpty }.joined(separator: "\n"), ok: false)
    }
}
