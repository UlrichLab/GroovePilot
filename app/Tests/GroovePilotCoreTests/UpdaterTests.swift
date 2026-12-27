import CryptoKit
import XCTest
@testable import GroovePilotCore

final class UpdaterTests: XCTestCase {
    private func feed(_ v: String, digest: String? = String(repeating: "a", count: 64), host: String = "https://github.com/UlrichLab/GroovePilot", pre: Bool = false) -> Data {
        var a: JSON = ["name": "GroovePilot-\(v)-mac.zip", "browser_download_url": "\(host)/releases/download/v\(v)/GroovePilot-\(v)-mac.zip", "size": 5]
        if let digest { a["digest"] = "sha256:" + digest }
        return try! JSONSerialization.data(withJSONObject: ["tag_name": "v" + v, "draft": false, "prerelease": pre, "assets": [a]] as JSON)
    }
    func testVersions() {
        for (a, b) in [("0.10", "0.9.1"), ("v0.7.0", "0.6.0"), ("1.0", "0.99"), ("0.7.1", "0.7")] { XCTAssertTrue(Updater.newer(a, than: b)); XCTAssertFalse(Updater.newer(b, than: a)) }
        XCTAssertFalse(Updater.newer("0.7", than: "0.7.0"))
    }
    func testFeed() throws {
        XCTAssertEqual(try Updater.read(feed("0.8.0"), current: "0.7.0")?.version, "0.8.0")
        for (d, c) in [(feed("0.7.0"), "0.7.0"), (feed("0.6.0"), "0.7.0"), (feed("0.8.0", digest: nil), "0.7.0"), (feed("0.8.0", host: "https://example.com/UlrichLab/GroovePilot"), "0.7.0"), (feed("0.8.0", pre: true), "0.7.0"), (feed("0.8.0-x"), "0.7.0")] { XCTAssertNil(try Updater.read(d, current: c)) }
        XCTAssertThrowsError(try Updater.read(Data("{}".utf8), current: "0.7.0"))
    }
    func testNews() {
        let n = ["0.8.0", "0.7.0", "0.6.0"].map { News(version: $0, de: ["x"], en: ["y"]) }
        XCTAssertEqual(Updater.fresh(n, seen: "0.6.0", known: true, now: "0.8.0").map(\.version), ["0.8.0", "0.7.0"])
        XCTAssertEqual(Updater.fresh(n, seen: nil, known: true, now: "0.7.0").map(\.version), ["0.7.0"]); XCTAssertEqual(Updater.fresh(n, seen: nil, known: false, now: "0.7.0"), []); XCTAssertEqual(Updater.fresh(n, seen: "0.8.0", known: true, now: "0.8.0"), [])
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../docs/neues.json")
        let all = Updater.news(try? Data(contentsOf: file)); XCTAssertGreaterThan(all.count, 3); XCTAssertTrue(all.allSatisfy { !$0.de.isEmpty && $0.de.count == $0.en.count })
    }

    /// A small signed app is swapped in a temporary folder; damaged or wrong downloads change nothing.
    func testInstall() throws {
        let fm = FileManager.default, base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString); defer { try? fm.removeItem(at: base) }
        func sh(_ c: String) throws { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-ec", c]; p.standardError = FileHandle.nullDevice; try p.run(); p.waitUntilExit(); XCTAssertEqual(p.terminationStatus, 0, c) }
        func app(_ at: String, _ v: String) throws {
            try sh("mkdir -p '\(at)/Contents/MacOS'; cp /usr/bin/true '\(at)/Contents/MacOS/GroovePilot'; cat > '\(at)/Contents/Info.plist' <<X\n<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>local.groovepilot.app</string><key>CFBundleExecutable</key><string>GroovePilot</string><key>CFBundleShortVersionString</key><string>\(v)</string></dict></plist>\nX\ncodesign --force --sign - '\(at)'")
        }
        let old = base.appendingPathComponent("Apps/GroovePilot.app"), pack = base.path + "/pack/GroovePilot", scripts = base.appendingPathComponent("Scripts/GroovePilot"), store = base.appendingPathComponent("Previous")
        try app(old.path, "0.7.0"); try app(pack + "/GroovePilot.app", "0.8.0")
        try sh("mkdir -p '\(pack)/For Live/GroovePilot' '\(scripts.path)'; echo neu > '\(pack)/For Live/GroovePilot/ops.py'; echo alt > '\(scripts.path)/ops.py'; echo mein > '\(scripts.path)/notiz.txt'; cd '\(base.path)/pack'; ditto -c -k --keepParent GroovePilot ../new.zip")
        let data = try Data(contentsOf: base.appendingPathComponent("new.zip")), sum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        func version(_ u: URL) -> String? { NSDictionary(contentsOf: u.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String }
        func file(_ n: String) -> String? { try? String(contentsOf: scripts.appendingPathComponent(n), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) }
        func put(_ v: String, _ d: String, _ x: Data) throws { try Updater.put(x, Release(version: v, zip: URL(string: "https://github.com")!, digest: d, size: 0), app: old, scripts: scripts, store: store) }
        XCTAssertThrowsError(try put("0.8.0", String(repeating: "0", count: 64), data)); XCTAssertThrowsError(try put("0.9.0", sum, data)); XCTAssertThrowsError(try put("0.8.0", sum, data.dropLast(9)))
        XCTAssertEqual(version(old), "0.7.0"); XCTAssertEqual(file("ops.py"), "alt")
        try put("0.8.0", sum, data)
        XCTAssertEqual(version(old), "0.8.0"); XCTAssertEqual(file("ops.py"), "neu"); XCTAssertEqual(file("notiz.txt"), "mein"); XCTAssertEqual(version(store.appendingPathComponent("GroovePilot.app")), "0.7.0")
        try sh("codesign --verify --deep --strict '\(old.path)'; grep -q alt '\(store.path)/For Live/ops.py'")
    }
}
