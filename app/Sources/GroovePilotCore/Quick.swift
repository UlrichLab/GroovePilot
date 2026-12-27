import Foundation

enum Quick {
    static func tracks(_ s: String) -> [JSON]? {
        let start = #"(?:leg(?:e)?|erstell(?:e)?|erzeug(?:e)?|mach(?:e)?|create|add|make) (?:mir )?"#
        guard let body = Parser.match(start + #"(.+?)(?: an)?"#, s)?.first else { return nil }
        var result = [JSON]()
        let parts = body.replacingOccurrences(of: " and ", with: " und ").components(separatedBy: " und ")
        for part in parts {
            guard let m = Parser.match(#"(?:(eine|a|an|\d{1,2}) )?(?:(?:neue|new) )?(midi|audio|return)[ -]?(spur|spuren|track|tracks)"#, part) else { return nil }
            let n = Int(m[0]) ?? 1
            let plural = ["spuren", "tracks"].contains(m[2])
            guard (1...16).contains(n), result.count + n <= 16, plural == (n > 1) else { return nil }
            result += Array(repeating: ["op": "create_track", "kind": m[1]], count: n)
        }
        return result.isEmpty ? nil : result
    }

    static func query(_ text: String, prefix: String) -> String? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.lowercased().hasPrefix(prefix) else { return nil }
        return String(clean.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
