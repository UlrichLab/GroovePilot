import XCTest
@testable import GroovePilotCore

final class MixRackTests:XCTestCase {
    let a:JSON=["id":"2","name":"Ride","auto":true,"slots":[["live":"EQ Eight","set":["Presence":[-2.0,"dB"]]]]]
    func testCommands(){
        XCTAssertEqual(MixRacks.command("Lade Mixrack auf Ride 2"),"ride 2")
        XCTAssertEqual(MixRacks.command("Lade Mixracks"),"*")
        XCTAssertEqual(MixRacks.command("Load mix rack on #2"),"#2")
        XCTAssertNil(MixRacks.command("Lade Chain 1"))
    }
    func testTarget() throws {
        var b=a;b["id"]="3";b["auto"]=false
        let st:JSON=["tracks":[a,b],"fingerprint":"f"]
        var plans:JSON=["busy":false,"fingerprint":"f","offers":[a,b]]
        XCTAssertThrowsError(try MixRacks.candidates(st,plans,"ride"))
        XCTAssertEqual(try MixRacks.candidates(st,plans,"#3").count,1)
        XCTAssertEqual(try MixRacks.candidates(st,plans,"*").count,1)
        plans["fingerprint"]="other"
        XCTAssertThrowsError(try MixRacks.candidates(st,plans,"#2"))
        XCTAssertThrowsError(try MixRacks.slots(["slots":[["live":"External","set":["Gain":[0,"dB"]]]]]))
    }
}
