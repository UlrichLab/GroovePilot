import XCTest
@testable import GroovePilotCore

final class ChainCommandTests: XCTestCase {
    func testPairs() {
        XCTAssertEqual(ChainCommand.parse("Zeig mir drei warme Vocal-Chains."), .search("warme Vocal",3))
        XCTAssertEqual(ChainCommand.parse("Nimm die zweite auf Lead Vocals."), .load(2,"Lead Vocals"))
        XCTAssertEqual(ChainCommand.parse("Lade Chain zwei auf Bass"),.load(2,"Bass"))
        XCTAssertEqual(ChainCommand.parse("Lade Chain 1"), .load(1,nil))
        XCTAssertEqual(ChainCommand.parse("Lade die Chain Clean Pop Vocal auf Lead Vocals"), .named("Clean Pop Vocal","Lead Vocals"))
        XCTAssertEqual(ChainCommand.parse("Hör dir Lead Vocals an und schlag mir drei Chains vor"),.measure("Lead Vocals",3))
        XCTAssertEqual(ChainCommand.parse("Show me three warm vocal chains"),.search("warm vocal",3))
        XCTAssertEqual(ChainCommand.parse("Take the second on Lead Vocals"),.load(2,"Lead Vocals"))
        XCTAssertEqual(ChainCommand.parse("Zeig mir drei Chains für Techno Kick"),.search("Techno Kick",3))
        XCTAssertEqual(ChainCommand.parse("PlugShelf: Clean Pop Vocal"),.search("Clean Pop Vocal",5))
        XCTAssertNil(ChainCommand.parse("Lade EQ Eight auf Bass"))
    }
    func testNoGuess() throws {
        let st: JSON = ["tracks":[["name":"Bass","id":"0"],["name":"Bass","id":"1"],["name":"Lead Vocal","id":"2"]]]
        XCTAssertThrowsError(try ChainCommand.track("Bass",st))
        XCTAssertThrowsError(try ChainCommand.track(nil,st))
        XCTAssertEqual(try ChainCommand.track("Lead Vocals",st).0,"2")
        XCTAssertFalse(Assistant().ask("Nimm die zweite auf Bass").ok)
        XCTAssertEqual(ChainCommand.parse("Lade Chain 0"),.invalid)
    }
    func testSpectrum() throws {
        let rows = ["Warm Tape","Air"].map { Shelf.Chain(key:$0,name:$0,aim:"",use:"",plugins:"",missing:0,instrument:false,returns:false) }
        for gain in [-15.0,15.0] {
            let curve = (0..<120).map { i -> Double in
                let f = Ears.hz(i)
                return -35 - 3.01 * log2(f/1000) + (f > 4500 && f < 11000 ? gain : 0)
            }
            XCTAssertEqual(try ChainCommand.rank(rows,["average":curve]).0.first?.name, gain > 0 ? "Warm Tape":"Air")
        }
        XCTAssertThrowsError(try ChainCommand.rank(rows,[:]))
    }
}
