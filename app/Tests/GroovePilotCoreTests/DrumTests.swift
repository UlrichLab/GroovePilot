import XCTest
@testable import GroovePilotCore

final class DrumTests:XCTestCase {
    let tracks: [JSON] = [
        ["name":"909","kind":"group","id":"1"],
        ["name":"Ride","kind":"audio","id":"2","group":"1","devices":["EQ Eight"]],
        ["name":"Ride 2","kind":"audio","id":"3","group":"1","devices":["EQ Eight","Spectrum"]],
        ["name":"Bass Drum","kind":"audio","id":"4","group":"1"],
        ["name":"Track 1","kind":"audio","id":"5","group":"1"]]
    func testPlan() throws {
        let st: JSON = ["tracks":tracks,"fingerprint":"f"]
        let p = try XCTUnwrap(Drums.plan("909 vorbereiten",st)?.pending)
        let a = try XCTUnwrap(p["actions"] as? [JSON])
        XCTAssertEqual(a.filter { ($0["tracks"] as? [String]) == ["2"] }.count,1)
        XCTAssertFalse(a.contains { ["3","5"].contains(($0["tracks"] as? [String])?.first ?? "") })
        XCTAssertEqual(try Drums.track("909 Ride 2",st).0,"3")
        XCTAssertThrowsError(try Drums.track("909 Ride 3",st))
        XCTAssertThrowsError(try Drums.plan("909 Eingänge: Kick=1, Ride=2",st))
        XCTAssertThrowsError(try Drums.plan("808 Eingänge: Kick=1, Ride=1",st))
        XCTAssertNotNil(try Drums.plan("808 Eingänge: Kick=1, Ride=2",st)?.pending)
    }
    func testRoles() {
        for (s,r) in ["TR-909 Bass Drum":DrumPart.kick,"Closed Hi Hat":.hat,"Hand Clap":.clap,"Rim Shot":.rim,"Ride 2":.ride,"Low Tom":.tom,"727 Conga":.perc,"808 Snare Drum":.snare] {
            XCTAssertEqual(DrumPart.detect(s),r,s)
        }
        XCTAssertNil(DrumPart.detect("Track 7"))
        XCTAssertNil(DrumPart.detect("Kick Snare"))
        XCTAssertNotNil(DrumGuide.read("Wissen: 909 Ride"))
    }
    func testPeaks() {
        let r:JSON = ["resonances":[["hz":3500,"db":8],["hz":3530,"db":10],["hz":4800,"db":4],["hz":9000,"db":7],["hz":60,"db":13]]]
        XCTAssertEqual(Drums.peaks(r,.ride).map(\.hz),[3530,9000])
        XCTAssertTrue(Drums.peaks([:],.ride).isEmpty)
    }
    func testNeutralEQ() {
        let r:JSON = ["resonances":[["hz":3600,"db":8],["hz":1300,"db":7]]]
        var p = ["Device On=Off"]
        for b in 2...3 {
            let f = b == 2 ? "200 Hz" : "1000 Hz"
            p += ["\(b) Filter On A=On","\(b) Filter Type A=Bell","\(b) Frequency A=\(f)","\(b) Gain A=0.00 dB","\(b) Q A=0.71"]
        }
        func t() -> JSON { ["id":"1","devices":["EQ Eight"],"params":["EQ Eight":p]] }
        XCTAssertEqual(Drums.notchPlan(t(),.ride,r).count,6)
        XCTAssertTrue(Drums.notchPlan(t(),.kick,r).isEmpty)
        p[3] = "2 Frequency A=220 Hz"
        XCTAssertTrue(Drums.notchPlan(t(),.ride,r).isEmpty)
        p[0] = "Device On=On"
        XCTAssertNil(Drums.eqDefaults(t()))
    }
    func testMapping() throws {
        let st:JSON = ["tracks":tracks,"fingerprint":"f"]
        let p = try XCTUnwrap(Drums.plan("606 Spuren: Kick=Track 1, Ride=Ride 2",st)?.pending)
        XCTAssertEqual((p["actions"] as? [JSON])?.last?["op"] as? String,"group_tracks")
        XCTAssertThrowsError(try Drums.plan("606 Spuren: Ride=Track 1, Kick=Track 1",st))
    }
}
