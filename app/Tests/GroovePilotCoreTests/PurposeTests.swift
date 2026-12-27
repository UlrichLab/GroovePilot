import XCTest
@testable import GroovePilotCore

final class PurposeTests: XCTestCase {
    func testRequests() {
        XCTAssertEqual(ChainCommand.parse("Lade eine Chain für mehr Wärme auf Lead Vocals"),.purpose("warm","mehr Wärme","Lead Vocals"))
        XCTAssertEqual(ChainCommand.parse("Lade eine Punch-Chain auf Kick"),.purpose("punch","Punch","Kick"))
        XCTAssertEqual(ChainCommand.parse("Load a chain for Glue on Drum Bus"),.purpose("glue","Glue","Drum Bus"))
        XCTAssertEqual(ChainCommand.parse("Analysiere Lead Vocals"),.measure("Lead Vocals",3))
        XCTAssertEqual(ChainCommand.parse("Hör dir die Kick an"),.measure("Kick",3))
        XCTAssertEqual(ChainCommand.parse("Analysiere den Mix"),.measure("Master",3))
        XCTAssertEqual(ChainCommand.parse("Lade die Empfehlung"),.recommended)
        XCTAssertEqual(ChainCommand.parse("Lade eine Chain für Wärme ohne Hall auf Bass"),.invalid)
        for (id,label,_) in Purpose.rules { XCTAssertEqual(Purpose.id(label),id,label) }
    }
    func testFiltering() {
        func row(_ key:String,_ p:String,_ src:String,_ missing:Int = 0) -> Shelf.Chain {
            .init(key:key,name:"x",aim:"",use:"",plugins:"",missing:missing,instrument:false,returns:false,purpose:p,source:src)
        }
        let rows = [row("a","warm","drm.kick"),row("b","warm","vox.lead",2),row("c","warm","vox.lead"),row("d","tone","vox.lead")]
        XCTAssertEqual(Purpose.pick(rows,purpose:"warm",source:"vox").map(\.key),["c","b"])
        XCTAssertNil(Purpose.id("Foo"))
        XCTAssertNil(Purpose.finding(["kind":"range","up":true,"zone":"rumble","db":97.4,"reference":-99]))
        XCTAssertEqual(ChainCommand.parse("Lade eine Chain nach Purpose Warmth & colour auf Bass"),.purpose("warm","Warmth & colour","Bass"))
        XCTAssertEqual(Purpose.finding(["kind":"res","hz":330])?.0,"clean")
        XCTAssertEqual(Purpose.finding(["kind":"range","up":false,"zone":"warmth"])?.0,"warm")
        XCTAssertFalse(Assistant().ask("Lade die Empfehlung").ok)
    }
}
