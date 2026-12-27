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
    private let habits = Habits()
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

    public func ask(_ text: String, status: (String) -> Void = { _ in }) -> Answer {
        do {
            let st = try state()
            let a: Answer
            if let actions = Parser(state: st).parse(text) {
                if actions.first?["op"] as? String == "undo" { habits.forgetNewest() } else { habits.moveOn() }
                a = try run(actions, st, text).0
            } else if let b = try fromHabit(text, st) {
                a = b
            } else {
                status(L("Ich überlege …", "Thinking …"))
                a = try viaBrain(text, st, status)
            }
            history.append("User: \(text)\nGroovePilot: \(a.text)")
            return a
        } catch { return Answer(text: error.localizedDescription, ok: false) }
    }

    public func confirm(_ pending: JSON, status: (String) -> Void = { _ in }) -> Answer {
        do {
            var pending = pending
            pending["actions"] = try prepare(pending["actions"] as? [JSON] ?? [], status)
            let r = try Bridge.send(pending, timeout: 130)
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
        let own = Ears.show(ids.count == 1 ? name : "", clear: true)
        defer { if own != nil { Ears.show(nil) } }
        var r = try Ears.listen {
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
            let more = actions.count > 1 ? L(" Das sind insgesamt \(actions.count) Schritte.", " That is \(actions.count) steps in total.") : ""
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
