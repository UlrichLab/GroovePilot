import Foundation

public enum Provider {
    /// "Off", "Ollama", "Online" (the program in assistant.json) or "Online2" (its entry "second").
    public static var current: String {
        if let local = ProcessInfo.processInfo.environment["GROOVEPILOT_LOCAL"] { return local == "1" ? "Ollama" : "Online" }
        guard let p = UserDefaults.standard.string(forKey: "provider") else { return UserDefaults.standard.bool(forKey: "localAI") ? "Ollama" : "Online" }
        return ["Off", "Ollama", "Online2"].contains(p) ? p : "Online"
    }
    static var second: JSON? { Brain.setup?["second"] as? JSON }
    /// What the window offers. Names of the online programs come from assistant.json.
    public static var choices: [(id: String, name: String)] {
        var out = [("Off", "0 Tokens"), ("Online", Brain.setup?["name"] as? String ?? "Online")]
        if let second { out.append(("Online2", second["name"] as? String ?? "Online 2")) }
        return out + [("Ollama", "Ollama")]
    }

    static func decode(_ data: Data, schema: String) throws -> JSON {
        let bad = BridgeError(L("Das KI-Programm hat ungültig geantwortet. Bitte anders formulieren.", "The AI program gave an invalid answer. Please rephrase."))
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let form = try? JSONSerialization.jsonObject(with: Data(schema.utf8)) as? JSON,
              valid(obj, form), let actions = obj["actions"] as? [JSON], actions.count <= 64 else { throw bad }
        return obj
    }

    private static func valid(_ value: Any, _ rule: JSON) -> Bool {
        switch rule["type"] as? String {
        case "object":
            guard let obj = value as? JSON, let fields = rule["properties"] as? [String: JSON],
                  (rule["required"] as? [String] ?? []).allSatisfy({ obj[$0] != nil }) else { return false }
            return obj.allSatisfy { key, item in fields[key].map { valid(item, $0) } ?? false }
        case "array":
            guard let arr = value as? [Any], let item = rule["items"] as? JSON,
                  arr.count <= (rule["maxItems"] as? Int ?? Int.max) else { return false }
            return arr.allSatisfy { valid($0, item) }
        case "string":
            guard let s = value as? String else { return false }
            return (rule["enum"] as? [String])?.contains(s) ?? true
        case "number", "boolean":
            guard let n = value as? NSNumber else { return false }
            return (CFGetTypeID(n) == CFBooleanGetTypeID()) == (rule["type"] as? String == "boolean")
        default: return false
        }
    }
}
