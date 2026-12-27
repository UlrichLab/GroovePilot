import Foundation

/// Hears Live through PlugShelf's Song Analysis (local server, started and read from outside). Sound never leaves PlugShelf; only its numbers arrive here.
enum Ears {
    static var base: String { ProcessInfo.processInfo.environment["PLUGSHELF_URL"] ?? "http://127.0.0.1:47900" }

    static func call(_ path: String, post: JSON? = nil) throws -> JSON {
        var r = URLRequest(url: URL(string: base + path)!, timeoutInterval: 6)
        if let post {
            r.httpMethod = "POST"; r.setValue("1", forHTTPHeaderField: "X-PlugShelf")
            r.httpBody = try JSONSerialization.data(withJSONObject: post)
        }
        var data: Data?
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: r) { d, _, _ in data = d; done.signal() }.resume()
        done.wait()
        guard let data, let o = try? JSONSerialization.jsonObject(with: data) as? JSON else {
            throw BridgeError(L("Zum Hören brauche ich PlugShelf. Bitte öffne es und sag es noch einmal.", "To listen I need PlugShelf. Please open it and say it again."))
        }
        return o
    }

    /// Runs `play` while PlugShelf listens to Live and returns what it measured.
    static func mixReport(_ st:JSON) throws -> String {
        let reply = try call("/api/mix/status",post:[:])
        guard let report = reply["report"] as? String, !report.isEmpty,
              let key = reply["fingerprint"] as? String, key == st["fingerprint"] as? String else {
            return L("Bitte in PlugShelf → Song Analysis die Spuren dieses Sets messen.", "Measure this set in PlugShelf → Song Analysis first.")
        }
        return report
    }

    static func listen(source: JSON = [:], _ play: () throws -> Void) throws -> JSON {
        let before = try call("/api/listen")
        if ["waiting", "running"].contains(before["state"] as? String ?? "") { throw BridgeError(L("PlugShelf hört gerade schon selbst zu. Beende die Analyse dort zuerst.", "PlugShelf is already listening. End the analysis there first.")) }
        _ = try call("/api/listen/start", post: ["kind": "live", "source":source])
        var st: JSON = [:]
        let mine = { () throws -> Int in try call("/api/listen")["run"] as? Int ?? -1 }
        let run = try mine()
        func stop() { if (try? mine()) == run { _ = try? call("/api/listen/stop", post: [:]) } }  // never someone else's analysis
        for _ in 0..<40 {
            st = try call("/api/listen")
            if st["ready"] as? Bool == true || st["state"] as? String == "error" { break }
            Thread.sleep(forTimeInterval: 0.15)
        }
        if st["state"] as? String == "error" { throw BridgeError(message(st["msg"] as? String ?? "")) }
        guard st["ready"] as? Bool == true else { stop(); throw BridgeError(L("PlugShelf bekommt keine Verbindung zum Ton von Live.", "PlugShelf can't connect to Live's sound.")) }
        do { try play() } catch { stop(); throw error }
        st = try call("/api/listen")
        if st["state"] as? String == "waiting" { stop(); throw BridgeError(st["sound"] as? Bool == true ? L("Dort ist es fast still, ich habe nichts gehört.", "It is almost silent there, I heard nothing.") : L("Bei PlugShelf kam kein Ton an. Ist an der Stelle Musik, und darf PlugShelf den Systemton aufnehmen (Systemeinstellungen › Datenschutz)?", "No sound reached PlugShelf. Is there music at that place, and may PlugShelf record system audio (System Settings › Privacy)?")) }
        stop()
        for _ in 0..<40 {
            st = try call("/api/listen")
            guard st["run"] as? Int == run else { throw BridgeError(L("In PlugShelf wurde inzwischen eine andere Analyse gestartet.", "Another analysis was started in PlugShelf in the meantime.")) }
            if let r = st["result"] as? JSON { return r }
            if st["state"] as? String == "error" { throw BridgeError(message(st["msg"] as? String ?? "")) }
            Thread.sleep(forTimeInterval: 0.15)
        }
        throw BridgeError(L("PlugShelf ist mit der Messung nicht fertig geworden.", "PlugShelf did not finish measuring."))
    }

    // MARK: PlugShelf's Live Analyzer and Freq Charts (from the version after 0.14.0 on; an older one just shows nothing)

    /// Lets the analyzer show one track alone, "" the master, nil: as before. Nil when it can't; false: PlugShelf has no ear of its own on that track.
    @discardableResult
    static func show(_ track: String?, front: Bool = false, clear: Bool = false) -> Bool? {
        var b: JSON = ["alone": track ?? NSNull()]
        if front { b["front"] = true }
        if clear { b["clear"] = true }
        return (try? call("/api/analyzer", post: b))?["found"] as? Bool
    }
    /// What the analyzer has measured since the last clear.
    static func values(_ track: String) -> JSON? { (try? call("/api/analyzer", post: ["values": track]))?["values"] as? JSON }

    /// The measured curve in Freq Charts, with what the EQ in `moves` would make of it.
    @discardableResult
    static func chart(_ r: JSON, name: String, what: String, moves: [JSON]) -> Bool {
        let now = list(r, "average"); guard now.count == 120 else { return false }
        return (try? call("/api/freq", post: ["name": name, "what": what, "now": now.map { $0.isFinite ? $0 : -160 }, "moves": moves]))?["ok"] as? Bool == true
    }
    /// The bands of an EQ Eight that `actions` set on the track with this id.
    static func moves(_ actions: [JSON], track id: String) -> [JSON] {
        func number(_ s: String) -> Double? {
            guard let r = s.range(of: #"[-−+]?\d+([.,]\d+)?"#, options: .regularExpression), let v = Double(s[r].replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")) else { return nil }
            return s.range(of: #"\d\s*k"#, options: [.regularExpression, .caseInsensitive]) != nil ? v * 1000 : v
        }
        var bands: [Int: JSON] = [:]
        for a in actions where a["op"] as? String == "param" && (a["tracks"] as? [Any] ?? []).contains(where: { "\($0)" == id }) && (a["device"] as? String ?? "").hasPrefix("EQ Eight") {
            guard let p = a["param"] as? String, let n = p.first.flatMap({ Int(String($0)) }) else { continue }
            let v = (a["value"] as? String) ?? (a["value"] as? NSNumber)?.stringValue ?? "", t = v.lowercased()
            if p.contains("Frequency") { bands[n, default: [:]]["hz"] = number(v) }
            if p.contains("Gain") { bands[n, default: [:]]["gain"] = number(v) }
            if p.contains("Resonance") { bands[n, default: [:]]["q"] = number(v) }
            if p.contains("Filter Type") {
                bands[n, default: [:]]["kind"] = t.contains("low cut") || t.contains("high-pass") ? "lowcut" : t.contains("high cut") || t.contains("low-pass") ? "highcut" : t.contains("low shelf") ? "lowshelf" : t.contains("high shelf") ? "highshelf" : "bell"
                if t.contains("48") { bands[n]?["steep"] = 8 }
            }
        }
        return bands.sorted { $0.key < $1.key }.map(\.value).filter { b in b["hz"] != nil && ((b["kind"] as? String)?.hasSuffix("cut") == true || (b["gain"] as? Double ?? 0) != 0) }.map { b in
            var b = b; if b["gain"] == nil { b["gain"] = 0 }; return b }
    }

    static func message(_ m: String) -> String {
        if m.hasPrefix("Too short") { return L("Das war zu kurz oder zu leise zum Messen.", "That was too short or too quiet to measure.") }
        if m.contains("Live is not running") { return L("PlugShelf sieht noch keinen Ton von Live. Drück in Live einmal kurz Play und versuch es dann noch einmal.", "PlugShelf sees no sound from Live yet. Press play in Live once and try again.") }
        if m.contains("does not let") { return L("macOS erlaubt PlugShelf nicht, Live zu hören. Schalt es ein unter Systemeinstellungen › Datenschutz & Sicherheit › Bildschirm- & Systemaudioaufnahme.", "macOS does not let PlugShelf hear Live. Turn it on in System Settings › Privacy & Security › Screen & System Audio Recording.") }
        return L("PlugShelf meldet: ", "PlugShelf says: ") + m
    }

    static func style() -> (String, [JSON]) {
        let s = (try? call("/api/user"))?["settings"] as? JSON
        return (s?["songStyle"] as? String ?? "all", s?["songRefs"] as? [JSON] ?? [])
    }

    // MARK: balance, worked out as in PlugShelf's Analysis tab

    static func hz(_ i: Int) -> Double { 20 * pow(2, (Double(i) + 0.5) / 12) }
    /// 772 number-one hits against pink noise, and per style: name, slope 100 Hz to 10 kHz from the same study, estimated extra below 150 Hz.
    private static let hits: [(Double, Double)] = [(20, -20), (30, -8), (42, 1), (60, 7), (100, 6.6), (200, 4.6), (500, 2), (1000, 0), (2000, -2), (4000, -4), (6300, -5.8), (10000, -8.5), (14000, -13), (20000, -26)]
    private static let styles: [String: (String, Double, Double)] = ["pop": ("pop", -0.9433, 0), "hiphop": ("hip-hop", -0.8141, 6), "electronic": ("techno, house, electronic", -0.7461, 5), "rnb": ("R&B", -1.0336, -2), "soul": ("soul", -1.0303, 0),
                                                                     "jazz": ("jazz", -1.2929, -3), "rock": ("rock", -0.9793, 0), "disco": ("disco", -0.8042, 0), "folk": ("folk", -1.1824, 0)]
    /// PlugShelf's soft line through those points.
    private static func hitLine(_ f: Double) -> Double {
        let x = hits.map { log2($0.0) }, y = hits.map { $0.1 }, n = x.count, v = log2(f)
        let d = (0..<n - 1).map { (y[$0 + 1] - y[$0]) / (x[$0 + 1] - x[$0]) }
        let m = (0..<n).map { i in i == 0 ? d[0] : i == n - 1 ? d[n - 2] : d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) }
        if v <= x[0] { return y[0] - (x[0] - v) * max(24, d[0]) }
        if v >= x[n - 1] { return y[n - 1] - (v - x[n - 1]) * max(24, -d[n - 2]) }
        let i = (0..<n - 1).last { v > x[$0] } ?? 0, h = x[i + 1] - x[i], t = (v - x[i]) / h, u = 1 - t
        return y[i] * (1 + 2 * t) * u * u + m[i] * h * t * u * u + y[i + 1] * t * t * (3 - 2 * t) - m[i + 1] * h * t * t * u
    }
    static func target(_ style: String) -> (Double) -> Double {
        { f in
            let h = hitLine(f)
            guard let s = styles[style] else { return h }
            return h + (s.1 + 0.877) * 6.02 * log2(max(100, min(10000, f)) / 1000) + s.2 * max(0, min(1, log2(150 / f) / 1.2))
        }
    }
    static let zones: [(String, Double, Double)] = [("sub 30-60 Hz", 30, 60), ("bass 60-120 Hz", 60, 120), ("upper bass 120-250 Hz", 120, 250), ("low mids 250-500 Hz", 250, 500), ("mids 500-2000 Hz", 500, 2000),
                                                    ("upper mids 2-5 kHz", 2000, 5000), ("presence 5-10 kHz", 5000, 10000), ("air 10-15 kHz", 10000, 15000)]
    /// Difference to `target` per zone in dB, smoothed to a third of an octave and laid over it by the median.
    static func balance(_ curve: [Double], _ target: (Double) -> Double) -> [(String, Double)] {
        let v = curve.enumerated().map { $1 + 3.01 * log2(hz($0) / 1000) }
        let s = v.indices.map { i -> Double in let w = v[max(0, i - 2)...min(v.count - 1, i + 2)]; return 10 * log10(w.map { pow(10, $0 / 10) }.reduce(0, +) / Double(w.count)) }
        let d = s.indices.map { s[$0] - target(hz($0)) }
        let middle = s.indices.filter { hz($0) > 60 && hz($0) < 10000 && target(hz($0)) > -18 }.map { d[$0] }.sorted()
        guard !middle.isEmpty else { return [] }
        let lift = middle[middle.count / 2]
        return zones.compactMap { z in
            let l = d.indices.filter { hz($0) >= z.1 && hz($0) < z.2 }.map { d[$0] - lift }
            return l.isEmpty ? nil : (z.0, l.reduce(0, +) / Double(l.count))
        }
    }

    private static func num(_ o: JSON, _ k: String) -> Double? { (o[k] as? NSNumber)?.doubleValue }
    private static func list(_ o: JSON, _ k: String) -> [Double] { (o[k] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? .nan } }

    /// The measurement in words for the language model. `start`: bar where listening began, `barSeconds`: length of a bar.
    static func render(_ r: JSON, what: String, whole mix: Bool, start: Double, barSeconds: Double, style: String, refs: [JSON]) -> String {
        func f(_ k: String, _ unit: String) -> String { num(r, k).map { String(format: "%.1f ", $0) + unit } ?? "unknown" }
        var out = ["heard: \(what)", "integrated \(f("integrated", "LUFS")), loudest 3 s \(f("shortMax", "LUFS")), loudness range \(f("lra", "LU")), true peak \(f("truePeak", "dBTP"))"]
        if let c = num(r, "correlation") { out.append(String(format: "stereo correlation %.2f (1 mono, 0 wide, below 0 cancels in mono)", c) + (num(r, "lowCorrelation").map { String(format: ", in the bass %.2f", $0) } ?? "") + (num(r, "balance").map { String(format: ", left minus right %.1f dB", $0) } ?? "")) }
        let curve = list(r, "average").map { $0.isFinite ? $0 : -160 }
        let text = { (l: [(String, Double)]) in l.map { String(format: "%@ %+.0f", $0.0, $0.1) }.joined(separator: ", ") }
        if curve.count == 120 {
            if mix {
                out.append("balance against \(styles[style].map { "the usual \($0.0) record" } ?? "the average of number-one hits") in dB (within 3 is normal, a difference is not a mistake; amount of bass per style is an estimate): " + text(balance(curve, target(style))))
                for ref in refs.suffix(3) where ref["what"] as? String == "mix" {
                    let c = list(ref, "curve"); guard c.count == 120 else { continue }
                    let t = { (x: Double) -> Double in let i = max(0, min(119, Int(12 * log2(x / 20)))); return (c[i].isFinite ? c[i] : -160) + 3.01 * log2(x / 1000) }
                    out.append("balance against the user's reference \"\(ref["name"] as? String ?? "")\" in dB: " + text(balance(curve, t)))
                }
            } else { out.append("spectrum tilt-free, against pink noise in dB, around its own middle: " + text(balance(curve, { _ in 0 }))) }
        }
        let res = (r["resonances"] as? [JSON] ?? []).prefix(5).compactMap { x in num(x, "hz").map { String(format: "%.0f Hz (+%.0f dB, %.0f %% of the time)", $0, num(x, "db") ?? 0, 100 * (num(x, "share") ?? 0)) } }
        out.append("possible resonances (held notes look the same): " + (res.isEmpty ? "none" : res.joined(separator: ", ")))
        let s = list(r, "shorts")
        if s.count > 12, barSeconds > 0 {
            let step = max(8, s.count / 12)
            out.append("loudness over time: " + stride(from: 0, to: s.count - 3, by: step).map { i in
                let part = s[i..<min(s.count, i + step)].filter { $0.isFinite }
                return String(format: "bar %.0f %.1f", start + (Double(i) / barSeconds).rounded(.down), part.isEmpty ? -70 : part.reduce(0, +) / Double(part.count)) }.joined(separator: ", ") + " LUFS")
        }
        if let t = r["tempo"] as? JSON, let b = num(t, "bpm") { out.append(String(format: "tempo by ear %.1f BPM", b)) }
        if let k = r["key"] as? JSON, let n = k["name"] as? String { out.append("key by ear, often wrong, an estimate only: \(n) \(k["minor"] as? Bool == true ? "minor" : "major")") }
        return out.joined(separator: "\n")
    }

    /// The same as one line for the user.
    static func short(_ r: JSON) -> String {
        func f(_ k: String) -> String { num(r, k).map { String(format: "%.1f", $0).replacingOccurrences(of: ".", with: L(",", ".")).replacingOccurrences(of: "-", with: "−") } ?? "?" }
        return L("Gemessen", "Measured") + ": \(f("integrated")) LUFS, True Peak \(f("truePeak")) dB"
    }
}
