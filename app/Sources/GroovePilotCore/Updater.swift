import CryptoKit
import Foundation

/// Looks for a newer release on GitHub, installs it after a yes, and keeps the list of what is new.
/// Only the public release page is asked; nothing about this Mac or the set is sent.
public struct Release: Equatable {
    public let version: String, zip: URL, digest: String, size: Int
}

public struct News: Decodable, Equatable {
    public let version: String, de: [String], en: [String]
    public var lines: [String] { Language.english ? en : de }
    public static func text(_ list: [News]) -> String { list.map { n in L("Neu in \(n.version)", "New in \(n.version)") + "\n" + n.lines.map { "• " + $0 }.joined(separator: "\n") }.joined(separator: "\n\n") }
}

public enum Updater {
    static let repo = "UlrichLab/GroovePilot"
    public static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// "0.10" is newer than "0.9.1".
    public static func newer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { s.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 } }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }
        return false
    }

    // MARK: looking

    /// The newest release if it is newer and complete, else nil.
    public static func check(current: String = version) throws -> Release? {
        try read(get(URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!, limit: 2_000_000), current: current)
    }

    static func read(_ data: Data, current: String) throws -> Release? {
        guard let r = try? JSONSerialization.jsonObject(with: data) as? JSON, let tag = r["tag_name"] as? String else { throw BridgeError(L("GitHub hat keine Versionsliste geliefert.", "GitHub returned no list of versions.")) }
        let v = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        guard v.range(of: #"^\d+(\.\d+){1,3}$"#, options: .regularExpression) != nil, r["draft"] as? Bool != true, r["prerelease"] as? Bool != true, newer(v, than: current) else { return nil }
        // only the expected file from the expected place, and only with a checksum
        guard let a = (r["assets"] as? [JSON] ?? []).first(where: { $0["name"] as? String == "GroovePilot-\(v)-mac.zip" }), let s = a["browser_download_url"] as? String,
              s == "https://github.com/\(repo)/releases/download/\(tag)/GroovePilot-\(v)-mac.zip", let url = URL(string: s),
              let d = a["digest"] as? String, d.range(of: #"^sha256:[0-9a-f]{64}$"#, options: .regularExpression) != nil else { return nil }
        return Release(version: v, zip: url, digest: String(d.dropFirst(7)), size: (a["size"] as? NSNumber)?.intValue ?? 0)
    }

    private static func get(_ url: URL, limit: Int, timeout: TimeInterval = 20) throws -> Data {
        var q = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        q.setValue("GroovePilot", forHTTPHeaderField: "User-Agent")
        let done = DispatchSemaphore(value: 0), box = Box()
        URLSession(configuration: .ephemeral).dataTask(with: q) { d, r, e in
            if let d, (r as? HTTPURLResponse)?.statusCode == 200 { box.data = d }
            done.signal()
        }.resume()
        done.wait()
        guard let d = box.data, d.count <= limit else { throw BridgeError(L("GitHub ist gerade nicht erreichbar.", "GitHub cannot be reached right now.")) }
        return d
    }
    private final class Box: @unchecked Sendable { var data: Data? }

    // MARK: installing

    static var scripts: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Ableton/User Library/Remote Scripts/GroovePilot") }
    static var store: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/GroovePilot/Previous version") }

    /// Downloads, checks and swaps. The old app is kept. Returns whether Live already uses the new files.
    public static func install(_ r: Release, status: (String) -> Void) throws -> Bool {
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app" else { throw BridgeError(L("Das geht nur in der fertigen App.", "This only works in the finished app.")) }
        status(L("Version \(r.version) wird geladen …", "Loading version \(r.version) …"))
        let data = try get(r.zip, limit: 300_000_000, timeout: 300)
        status(L("Version \(r.version) wird geprüft und eingebaut …", "Checking and installing version \(r.version) …"))
        try put(data, r, app: app, scripts: scripts, store: store)
        return (try? Bridge.send(["cmd": "reload"]))?["reloaded"] as? Bool == true
    }

    static func put(_ data: Data, _ r: Release, app: URL, scripts: URL, store: URL) throws {
        let fm = FileManager.default, broken = BridgeError(L("Der Download ist beschädigt oder unvollständig. Es wurde nichts geändert.", "The download is damaged or incomplete. Nothing was changed."))
        guard !app.path.contains("/AppTranslocation/"), fm.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            throw BridgeError(L("GroovePilot darf sich an diesem Ort nicht ersetzen. Zieh die App in den Programme-Ordner und versuch es noch einmal.", "GroovePilot may not replace itself in this place. Move the app to the Applications folder and try again."))
        }
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == r.digest else { throw broken }
        // on the same disk as the app, so that the swap itself cannot stop halfway
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? fm.removeItem(at: work) }
        let zip = work.appendingPathComponent("new.zip"), out = work.appendingPathComponent("new")
        try data.write(to: zip)
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path]) else { throw broken }
        let fresh = out.appendingPathComponent("GroovePilot/GroovePilot.app"), live = out.appendingPathComponent("GroovePilot/For Live/GroovePilot")
        let info = NSDictionary(contentsOf: fresh.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == r.version, info?["CFBundleIdentifier"] as? String == "local.groovepilot.app",
              fm.fileExists(atPath: live.appendingPathComponent("ops.py").path), run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path]) else { throw broken }
        // keep what is there now
        try? fm.removeItem(at: store)
        try fm.createDirectory(at: store, withIntermediateDirectories: true)
        try fm.copyItem(at: app, to: store.appendingPathComponent("GroovePilot.app"))
        let had = fm.fileExists(atPath: scripts.path), old = store.appendingPathComponent("For Live")
        if had { try fm.copyItem(at: scripts, to: old) } else { try fm.createDirectory(at: scripts, withIntermediateDirectories: true) }
        do {
            for f in try fm.contentsOfDirectory(at: live, includingPropertiesForKeys: nil) where f.pathExtension == "py" {
                try Data(contentsOf: f).write(to: scripts.appendingPathComponent(f.lastPathComponent), options: .atomic)
            }
            _ = try fm.replaceItemAt(app, withItemAt: fresh)
        } catch {  // the app and the files in Live belong together
            if had { for f in (try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "py" { try? Data(contentsOf: f).write(to: scripts.appendingPathComponent(f.lastPathComponent), options: .atomic) } }
            throw error
        }
    }

    private static func run(_ tool: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    /// Opens the app again as soon as this process has ended.
    public static func reopen() throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"", "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        try p.run()
    }

    // MARK: what is new

    static func news(_ data: Data?) -> [News] { data.flatMap { try? JSONDecoder().decode([News].self, from: $0) } ?? [] }
    public static var bundled: [News] { news(Bundle.main.url(forResource: "neues", withExtension: "json").flatMap { try? Data(contentsOf: $0) }) }
    /// What a version found online brings; empty if that cannot be read.
    public static func preview(_ r: Release, since current: String = version) -> [News] {
        news(URL(string: "https://raw.githubusercontent.com/\(repo)/v\(r.version)/docs/neues.json").flatMap { try? get($0, limit: 1_000_000) }).filter { newer($0.version, than: current) && !newer($0.version, than: r.version) }
    }

    /// To show once after an update. `seen` is the version that ran last, `known` whether the app was used before that was remembered.
    static func fresh(_ all: [News], seen: String?, known: Bool, now: String) -> [News] {
        guard let seen else { return known ? all.filter { $0.version == now } : [] }
        return all.filter { newer($0.version, than: seen) && !newer($0.version, than: now) }
    }
    public static func afterUpdate() -> [News] {
        let d = UserDefaults.standard, seen = d.string(forKey: "seenVersion")
        defer { d.set(version, forKey: "seenVersion") }
        return seen == version ? [] : fresh(bundled, seen: seen, known: d.object(forKey: "NSWindow Frame main") != nil, now: version)
    }
}
