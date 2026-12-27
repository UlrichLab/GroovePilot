import Foundation

/// A language model on this Mac, run by Ollama. Nothing leaves the Mac and it costs nothing, but it understands less.
public enum LocalAI {
    /// Set in the window under the gear; GROOVEPILOT_LOCAL=1 for tests.
    public static var on: Bool { ProcessInfo.processInfo.environment["GROOVEPILOT_LOCAL"].map { $0 == "1" } ?? UserDefaults.standard.bool(forKey: "localAI") }
    static var address: String { ProcessInfo.processInfo.environment["GROOVEPILOT_OLLAMA"] ?? "http://127.0.0.1:11434" }

    public struct Model { public let name: String, bytes: Int64 }

    /// The installed models, smallest first; nil if Ollama is not running.
    public static func models() -> [Model]? {
        guard let r = try? call("/api/tags", nil, 3) else { return nil }
        return (r["models"] as? [JSON] ?? []).compactMap { m in (m["name"] as? String).map { Model(name: $0, bytes: (m["size"] as? NSNumber)?.int64Value ?? 0) } }
            .filter { !$0.name.contains("embed") }.sorted { $0.bytes < $1.bytes }
    }

    /// The largest model that leaves room for Live (a quarter of the memory), otherwise the smallest there is.
    public static func usable() throws -> (name: String, tight: Bool) {
        guard let all = models() else { throw BridgeError(L("Ollama läuft nicht. Öffne die App Ollama oder schalte unter dem Zahnrad auf die Online-KI.", "Ollama is not running. Open the app Ollama or switch to the online AI under the gear.")) }
        let room = Int64(ProcessInfo.processInfo.physicalMemory / 4)
        if let m = all.last(where: { $0.bytes <= room }) { return (m.name, false) }
        guard let m = all.first else { throw BridgeError(L("In Ollama ist noch kein Modell installiert.", "No model is installed in Ollama yet.")) }
        return (m.name, true)
    }

    static func ask(system: String, prompt: String, schema: String) throws -> JSON {
        let form = try JSONSerialization.jsonObject(with: Data(schema.utf8))
        let r = try call("/api/chat", ["model": usable().name, "stream": false, "think": false, "format": form, "keep_alive": "5m",
                                       "options": ["temperature": 0, "num_ctx": 12288] as JSON,
                                       "messages": [["role": "system", "content": system], ["role": "user", "content": prompt]]], 120)
        guard let t = (r["message"] as? JSON)?["content"] as? String, let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? JSON else {
            throw BridgeError(L("Die lokale KI hat nicht brauchbar geantwortet. ", "The local AI gave no usable answer. ") + (r["error"] as? String ?? ""))
        }
        return o
    }

    private static func call(_ path: String, _ body: JSON?, _ seconds: Double) throws -> JSON {
        var q = URLRequest(url: URL(string: address + path)!, timeoutInterval: seconds)
        if let body { q.httpMethod = "POST"; q.httpBody = try JSONSerialization.data(withJSONObject: body); q.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var got: Data?
        URLSession.shared.dataTask(with: q) { d, _, _ in got = d; done.signal() }.resume()
        done.wait()
        guard let got, let r = (try? JSONSerialization.jsonObject(with: got)) as? JSON else { throw BridgeError(L("Die lokale KI antwortet nicht.", "The local AI does not answer.")) }
        return r
    }
}
