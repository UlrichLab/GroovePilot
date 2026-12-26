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
    private var history: [String] = [], heard: [String] = []
    public init() {}

    public func state(paramsFor: [String] = []) throws -> JSON { try Bridge.send(["cmd": "state", "params_for": paramsFor]) }

    public func ask(_ text: String, status: (String) -> Void = { _ in }) -> Answer {
        do {
            let st = try state()
            let a: Answer
            if let actions = Parser(state: st).parse(text) {
                a = try run(actions, st, text).0
            } else {
                status(L("Ich überlege …", "Thinking …"))
                a = try viaBrain(text, st, status)
            }
            history.append("User: \(text)\nGroovePilot: \(a.text)")
            return a
        } catch { return Answer(text: error.localizedDescription, ok: false) }
    }

    public func confirm(_ pending: JSON) -> Answer {
        do {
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
        var first = try Brain.interpret(text, state: full, plugins: plugins, history: history, heard: earlier, devices: devices)
        var facts = ""
        if let wish = first.actions.first(where: { $0["op"] as? String == "hear" }) {
            status(L("Ich höre zu …", "I'm listening …"))
            facts = try listen(wish, st)
            status(L("Ich überlege …", "Thinking …"))
            let chain = (full["tracks"] as? [JSON] ?? []).flatMap { $0["devices"] as? [String] ?? [] }.joined(separator: " ").lowercased()
            devices = known.devices(in: said + " eq eight compressor utility limiter " + chain, explained: 2)
            first = try Brain.interpret(text, state: full, plugins: plugins, history: history, knowledge: Knowledge.render(known.search([text])), heard: heard.joined(separator: "\n\n") + "\n\nThe last measurement was made just now for the present request. Answer the request from it in reply; hear and lookup are not available any more.", devices: devices, thorough: true)
            first.actions.removeAll { $0["op"] as? String == "hear" }
            first.suggest = true
            if first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { first.text = first.actions.isEmpty ? L("Ich habe zugehört, aber keine Einschätzung bekommen. Frag mich gern noch einmal dazu.", "I listened but got no assessment. Feel free to ask me again.") : L("Das würde ich nach dem Hören ändern.", "This is what I would change after listening.") }
            first.text = first.text.replacingOccurrences(of: #"\s*(Soll|Möchtest|Willst|Should|Shall|Want|Would you)[^.!?]*\?\s*$"#, with: "", options: .regularExpression) + "\n\n" + facts
        }
        if facts.isEmpty, !first.lookup.isEmpty {
            let hits = known.search(first.lookup)
            devices = known.devices(in: said + " " + first.lookup.joined(separator: " ").lowercased(), explained: 2)
            first = try Brain.interpret(text, state: full, plugins: plugins, history: history, knowledge: Knowledge.render(hits), heard: earlier, devices: devices, thorough: true)
        }
        if first.actions.isEmpty { return Answer(text: first.text.isEmpty ? L("Das habe ich nicht verstanden.", "I did not understand that.") : first.text, ok: true) }
        let harmless = first.actions.allSatisfy { ["levels", "browse"].contains($0["op"] as? String) }
        if !harmless, first.suggest || Assistant.isQuestion(text) {
            let req: JSON = ["cmd": "run", "actions": first.actions, "fingerprint": full["fingerprint"] ?? ""]
            let said = first.text.replacingOccurrences(of: #"\s*(Soll|Möchtest|Willst|Should|Shall|Want|Would you)[^.!?]*\?\s*$"#, with: "", options: .regularExpression)  // asked once, below
            let n = first.actions.count
            return Answer(text: said + "\n\n" + L("Soll ich das so machen? (\(n) \(n == 1 ? "Schritt" : "Schritte"))", "Shall I do that? (\(n) \(n == 1 ? "step" : "steps"))"), ok: true, pending: req)
        }
        let (a, raw) = try run(first.actions, full, text)
        guard !a.ok, a.pending == nil, raw["failed_index"] != nil else { return a }

        let done = raw["done"] as? [String] ?? []
        let sent = String(data: try JSONSerialization.data(withJSONObject: first.actions), encoding: .utf8)!
        let after = try state(paramsFor: (try state()["tracks"] as? [JSON] ?? []).compactMap { $0["id"] as? String }.filter { ids.contains($0) })
        let second = try Brain.interpret(text, state: after, plugins: plugins, history: history, devices: devices,
                                          failure: "Sent: \(sent)\nAlready done: \(done)\nThen failed: \(raw["error"] ?? "")")
        let prefix = done.isEmpty ? "" : done.joined(separator: "\n") + "\n"
        if second.actions.isEmpty { return Answer(text: prefix + (second.text.isEmpty ? a.text : second.text), ok: false) }
        var b = try run(second.actions, after, text).0
        b.text = prefix + b.text
        return b
    }

    /// Lets Live play and PlugShelf measure; keeps the last two measurements to compare.
    private func listen(_ wish: JSON, _ st: JSON) throws -> String {
        var said = ""
        let r = try Ears.listen {
            let b = try Bridge.send(["cmd": "run", "actions": [wish], "fingerprint": st["fingerprint"] ?? ""], timeout: 960)
            guard b["ok"] as? Bool == true else { throw BridgeError(b["error"] as? String ?? L("Live hat nichts abgespielt.", "Live played nothing.")) }
            said = (b["done"] as? [String] ?? []).first ?? ""
        }
        let sig = (st["signature"] as? String ?? "4/4").split(separator: "/").compactMap { Double($0) }
        let bar = (sig.count == 2 ? sig[0] * 4 / sig[1] : 4) * 60 / (st["tempo"] as? Double ?? 120)
        let start = said.range(of: #"(?<=Takt |bar )\d+"#, options: .regularExpression).flatMap { Double(said[$0]) } ?? 1
        let (style, refs) = Ears.style(), clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss"
        heard = heard.suffix(1) + ["at \(clock.string(from: Date())), " + Ears.render(r, what: said, whole: (wish["tracks"] as? [Any] ?? []).isEmpty, start: start, barSeconds: bar, style: style, refs: refs)]
        return "\(Ears.short(r)) (\(said))"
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
        if r["ok"] as? Bool == true { return Answer(text: done, ok: true) }
        return Answer(text: [done, r["error"] as? String ?? L("Unbekannter Fehler", "Unknown error")].filter { !$0.isEmpty }.joined(separator: "\n"), ok: false)
    }
}
