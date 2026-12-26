import Foundation

/// The one language setting: speech recognition, window, answers and voice follow it.
public enum Language {
    /// "de-DE" or "en-US". Until the user chooses, the Mac's own language decides.
    public static var system: String { (Locale.preferredLanguages.first ?? "").hasPrefix("de") ? "de-DE" : "en-US" }
    nonisolated(unsafe) public static var current: String =
        ProcessInfo.processInfo.environment["GROOVEPILOT_LANG"].map { $0 == "en" ? "en-US" : "de-DE" } ?? UserDefaults.standard.string(forKey: "language") ?? system
    public static var english: Bool { current.hasPrefix("en") }
}

public func L(_ german: String, _ english: String) -> String { Language.english ? english : german }
