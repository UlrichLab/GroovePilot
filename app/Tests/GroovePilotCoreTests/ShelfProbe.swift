import XCTest
@testable import GroovePilotCore

/// Needs a running PlugShelf; only reads from it. SHELF_PROBE=1 swift test --filter ShelfProbe
final class ShelfProbe: XCTestCase {
    override func setUpWithError() throws { if ProcessInfo.processInfo.environment["SHELF_PROBE"] == nil { throw XCTSkip("only with PlugShelf") } }

    func testChains() throws {
        let l = try Shelf.shared.find("fette Techno-Kick ohne Hall")
        XCTAssertTrue(l[0].name.contains("Kick")); XCTAssertFalse(l[0].aim.isEmpty); XCTAssertTrue(l[0].use.contains("Drums"))
        let t = Date()
        XCTAssertEqual(try Shelf.shared.find("clean pop vocal").first?.name, "Clean Pop Vocal")
        XCTAssertTrue(try Shelf.shared.find("Xylophon Quatsch 9000").isEmpty)
        XCTAssertLessThan(-t.timeIntervalSinceNow, 1)
    }
    func testSound() throws {
        let s = try XCTUnwrap(Shelf.shared.sound("die Snare und die Backing Vocals klingen matschig"))
        XCTAssertTrue(s.contains("Snare:") && s.contains("Backing vocals:") && s.contains("Mud 200-400"))
        // pink noise with a hump at 300 Hz
        let curve = (0..<120).map { i -> Double in let f = Ears.hz(i); return -3.01 * log2(f / 1000) + (f > 220 && f < 420 ? 9 : 0) - 30 }
        let r: JSON = ["average": curve, "integrated": -9.0, "truePeak": 0.8, "lra": 5, "correlation": 0.5, "lowCorrelation": 0.2, "seconds": 90, "resonances": [Any](), "clips": 3, "shortMax": -8.0]
        let mix = try XCTUnwrap(Shelf.shared.judge(r, name: nil)); 
        XCTAssertTrue(mix.contains("boxy") && mix.contains("True peak"))
        XCTAssertNotNil(Shelf.shared.judge(r, name: "Kick 909")); XCTAssertNil(Shelf.shared.judge(r, name: "Audio 7"))
    }
}
