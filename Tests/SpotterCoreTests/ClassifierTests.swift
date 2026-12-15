import Foundation
import Testing

@testable import SpotterCore

private func ev(
    t: Int64 = 1000, type: Int = 10, pid: Int64, state: Int64 = 1, ud: Int64 = 0, tgt: Int64 = 50
) -> EventRecord {
    EventRecord(
        t: t, tap: "annotated", type: type, pid: pid, state: state, ud: ud, tgtPid: tgt, flags: 0, x: 0, y: 0)
}

@Suite struct ClassifierTests {
    @Test func pidZeroIsHardwareConsistent() {
        #expect(Classifier.classify(ev(pid: 0), app: nil) == .hardwareConsistent)
    }

    @Test func stateAndUserDataDoNotChangeClassification() {
        // Spoofable fields must never flip the result (spike: state/userData are writable).
        #expect(Classifier.classify(ev(pid: 0, state: 7, ud: 99), app: nil) == .hardwareConsistent)
        #expect(
            Classifier.classify(ev(pid: 123, state: 1, ud: 0), app: SourceApp(pid: 123))
                == .syntheticAttributed)
        #expect(
            Classifier.classify(ev(pid: 123, state: 0, ud: 99), app: SourceApp(pid: 123))
                == .syntheticAttributed)
    }

    @Test func unresolvedPosterIsUnattributed() {
        #expect(Classifier.classify(ev(pid: 123), app: nil) == .syntheticUnattributed)
        let gone = SourceApp(pid: 123, unresolvedReason: "exited")
        #expect(Classifier.classify(ev(pid: 123), app: gone) == .syntheticUnattributed)
    }

    @Test func eventsInsideGapAreUnknown() {
        let gap = CaptureGap(startT: 900, endT: 1100, reason: .tapDisabled, scope: .all)
        #expect(Classifier.classify(ev(pid: 0), app: nil, gaps: [gap]) == .unknown)
        let kb = CaptureGap(startT: 900, endT: 1100, reason: .secureInput, scope: .keyboard)
        #expect(Classifier.classify(ev(type: 10, pid: 0), app: nil, gaps: [kb]) == .unknown)
        #expect(Classifier.classify(ev(type: 5, pid: 0), app: nil, gaps: [kb]) == .hardwareConsistent)
    }

    @Test func intermediaryDetection() {
        #expect(Intermediaries.isIntermediary(bundleId: "com.apple.systemevents", executablePath: nil))
        #expect(Intermediaries.isIntermediary(bundleId: nil, executablePath: "/usr/bin/osascript"))
        #expect(!Intermediaries.isIntermediary(bundleId: "com.apple.TextEdit", executablePath: "/x/TextEdit"))
    }
}

@Suite struct SummaryTests {
    @Test func aggregatesBySourceAndNeverRetainsHardwareDetail() {
        var b = SummaryBuilder()
        b.registerApp(SourceApp(pid: 200, bundleId: "com.example.agent", name: "Agent"))
        b.registerApp(SourceApp(pid: 50, bundleId: "com.apple.TextEdit", name: "TextEdit"))
        for i in 0..<10 { b.add(ev(t: Int64(i), type: 5, pid: 0)) }
        for i in 0..<4 { b.add(ev(t: Int64(100 + i), type: 10, pid: 200)) }
        b.add(ev(t: 200, type: 1, pid: 300))  // never resolved
        let s = b.build()
        #expect(s.totalEvents == 15)
        #expect(s.hardwareConsistentEvents == 10)
        #expect(s.syntheticEvents == 5)
        #expect(s.sources.count == 2)
        let agent = s.sources.first { $0.pid == 200 }
        #expect(agent?.classification == .syntheticAttributed)
        #expect(agent?.targets.first?.name == "TextEdit")
        #expect(s.sources.first { $0.pid == 300 }?.classification == .syntheticUnattributed)
        #expect(s.text.contains("evidence, not a verdict"))
    }

    @Test func realAgentFixtureReplays() throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "claude-computer-use-posttopid", withExtension: "jsonl", subdirectory: "Fixtures"
            ))
        var b = SummaryBuilder()
        for e in try JSONL.read(from: url) { b.add(e) }
        let s = b.build()
        #expect(s.hardwareConsistentEvents == 0)
        #expect(s.sources.count == 1)
        #expect(s.sources[0].count == 79)
        #expect(s.sources[0].classification == .syntheticUnattributed)  // no resolver offline
    }

    @Test func summaryHasNoVerdictFields() throws {
        let json = String(
            decoding: try SessionSummary(
                startT: 0, endT: 0, totalEvents: 0, hardwareConsistentEvents: 0, syntheticEvents: 0,
                unknownEvents: 0, sources: [], gaps: []
            ).jsonData(), as: UTF8.self
        ).lowercased()
        for word in ["verdict", "score", "cheat", "guilty"] { #expect(!json.contains(word)) }
    }
}
