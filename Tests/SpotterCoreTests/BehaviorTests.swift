import Foundation
import Testing

@testable import SpotterCore

private func summarize(_ events: [EventRecord]) -> SessionSummary {
    var b = SummaryBuilder()
    for e in events { b.add(e) }
    return b.build()
}

@Suite struct BehaviorTests {
    @Test func humanLikeInputProducesNoFlags() {
        for seed in [1, 2, 3, 4, 5] as [UInt64] {
            var s = Stream(seed: seed)
            for i in 0..<40 {
                s.humanStroke(to: 200 + Double((i * 137) % 900), 150 + Double((i * 89) % 500))
                s.humanClick()
                if i % 5 == 0 { s.humanTyping(keys: 40) }
            }
            let summary = summarize(s.events)
            #expect(summary.behavior.isEmpty, "seed \(seed): \(summary.behavior.map(\.id))")
        }
    }

    @Test func autoRepeatIsIgnored() {
        var s = Stream(seed: 9)
        s.heldKey(seconds: 5)  // ~150 regular, fast repeats
        #expect(summarize(s.events).behavior.isEmpty)
    }

    @Test func scriptedTypingIsFlaggedAtMostModerate() {
        var s = Stream(seed: 10)
        s.scriptedTyping(keys: 120)
        let b = summarize(s.events).behavior
        #expect(
            Set(b.map(\.id)).isSuperset(of: [
                "behavior.key.fast-run", "behavior.key.short-hold", "behavior.key.burst-rate",
            ]))
        #expect(b.allSatisfy { $0.strength != .strong })
        #expect(b.allSatisfy { $0.stream == "hardware-consistent" })
    }

    @Test func scriptedMouseIsFlagged() {
        var s = Stream(seed: 11)
        for i in 0..<20 {
            s.scriptedStroke(to: 100 + Double((i * 211) % 1000), 100 + Double((i * 97) % 600))
            s.teleportClick(to: 100 + Double((i * 331) % 1000), 100 + Double((i * 173) % 600))
        }
        let ids = Set(summarize(s.events).behavior.map(\.id))
        #expect(ids.contains("behavior.mouse.straight-strokes"))
        #expect(ids.contains("behavior.mouse.cursor-jumps"))
        #expect(ids.contains("behavior.click.instant-release"))
    }

    @Test func flagsNeverChangeClassificationAndStayBelowStrong() {
        var s = Stream(pid: 0, seed: 12)
        s.scriptedTyping(keys: 200)
        let summary = summarize(s.events)
        #expect(summary.hardwareConsistentEvents == s.events.count)  // PID 0 stays hardware-consistent
        #expect(summary.syntheticEvents == 0)
        #expect(summary.behavior.allSatisfy { $0.strength != .strong })
    }

    @Test func noStatsAreReportedWhenNothingFires() throws {
        var s = Stream(seed: 13)
        s.humanTyping(keys: 60)
        let summary = summarize(s.events)
        #expect(summary.behavior.isEmpty)
        #expect(summary.text.contains("Behavioral flags: none."))
    }

    @Test func realAgentFixtureCorroboratesOnItsOwnStream() throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "claude-computer-use-posttopid", withExtension: "jsonl", subdirectory: "Fixtures"
            ))
        let summary = summarize(try JSONL.read(from: url))
        let streams = Set(summary.behavior.map(\.stream))
        #expect(streams == ["pid 44568"])
        #expect(summary.behavior.contains { $0.id == "behavior.key.fast-run" })
    }

    @Test func eventsWithoutTimestampFieldStillWork() {
        var s = Stream(seed: 14)
        s.scriptedTyping(keys: 60)
        let stripped = s.events.map { e -> EventRecord in
            var c = e
            c.ts = nil
            return c
        }
        #expect(summarize(stripped).behavior.contains { $0.id == "behavior.key.fast-run" })
    }
}
