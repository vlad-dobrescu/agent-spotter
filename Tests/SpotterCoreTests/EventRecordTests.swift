import Foundation
import Testing

@testable import SpotterCore

private func fixtureURL() throws -> URL {
    try #require(
        Bundle.module.url(
            forResource: "claude-computer-use-posttopid", withExtension: "jsonl",
            subdirectory: "Fixtures"))
}

@Suite struct EventRecordTests {
    @Test func decodesRealAgentFixture() throws {
        let events = try JSONL.read(from: fixtureURL())
        #expect(events.count == 79)
        #expect(events.allSatisfy { $0.pid != 0 })  // agent events carry a non-zero source PID
        #expect(Set(events.map(\.tap)) == ["annotated"])
    }

    @Test func roundTripIsLossless() throws {
        let events = try JSONL.read(from: fixtureURL())
        #expect(JSONL.decode(try JSONL.encode(events)) == events)
    }

    @Test func skipsNonEventLines() {
        let text = """
            {"tap":"annotated","started":true}

            {"t":1,"tap":"annotated","type":5,"pid":0,"state":1,"ud":0,"tgtPid":10,"flags":0,"x":1,"y":2}
            """
        #expect(JSONL.decode(Data(text.utf8)).count == 1)
    }
}
