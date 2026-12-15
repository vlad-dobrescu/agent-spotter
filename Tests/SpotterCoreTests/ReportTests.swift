import Foundation
import Testing

@testable import SpotterCore

private let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private let context = ReportContext(
    toolVersion: "test", rulesetVersion: 2, os: "macOS 99.0", arch: "arm64", hardwareClass: "MacBookPro",
    consentAtMs: 1_797_000_000_000)

private func fixtureEvents() throws -> [EventRecord] {
    let url = try #require(
        Bundle.module.url(
            forResource: "claude-computer-use-posttopid", withExtension: "jsonl", subdirectory: "Fixtures"))
    return try JSONL.read(from: url)
}

/// A fully deterministic session: the real agent fixture, resolved apps, a gap and fixed environment scans.
private func sampleSession() throws -> SessionReport {
    var b = SummaryBuilder(startT: 1_797_336_700_000)
    b.registerApp(
        SourceApp(
            pid: 44568, parentPid: 40528,
            executablePath: "/Applications/Claude.app/Contents/Helpers/app-cu-helper",
            appBundlePath: "/Applications/Claude.app", bundleId: "com.anthropic.claudefordesktop",
            name: "Claude",
            teamId: "Q6L2SF6YDW"))
    b.registerApp(SourceApp(pid: 44023, bundleId: "com.apple.TextEdit", name: "TextEdit"))
    b.addGap(
        CaptureGap(startT: 1_797_336_800_000, endT: 1_797_336_801_250, reason: .secureInput, scope: .keyboard)
    )
    for e in try fixtureEvents() { b.add(e) }
    let rules = RuleSet.builtIn()
    let env = EnvironmentAnalyzer.analyze(
        EnvironmentSnapshot(
            ownPid: 1,
            processes: [
                ProcessEntry(
                    pid: 50, path: "/Applications/Claude.app/Contents/MacOS/Claude",
                    bundleId: "com.anthropic.claudefordesktop", name: "Claude", teamId: "Q6L2SF6YDW")
            ], hvVmmPresent: false, hwModel: "MacBookPro17,1"), rules: rules)
    return SessionReport(
        summary: b.build(endT: 1_797_336_900_000), environmentAtStart: env, environmentAtEnd: env)
}

@Suite struct ReportTests {
    private func schema() throws -> SchemaValidator {
        try SchemaValidator(schemaURL: repoRoot.appendingPathComponent("schemas/report-v1.json"))
    }

    private func json(_ r: EvidenceReport) throws -> Any {
        try JSONSerialization.jsonObject(with: r.jsonData())
    }

    @Test func reportValidatesAgainstSchema() throws {
        let r = try EvidenceReport.build(from: sampleSession(), context: context)
        #expect(try schema().validate(json(r)) == [])
        #expect(!r.signals.isEmpty && r.signals.contains { $0.category == .sourceAttribution })
        #expect(r.signals.contains { $0.category == .environment })
    }

    @Test func emptySessionValidatesAndStatesNoEvents() throws {
        let empty = SessionReport(
            summary: SummaryBuilder(startT: 1000).build(endT: 2000),
            environmentAtStart: EnvironmentReport(signals: [], limitations: []),
            environmentAtEnd: EnvironmentReport(signals: [], limitations: []))
        let r = try EvidenceReport.build(from: empty, context: context)
        #expect(try schema().validate(json(r)) == [])
        #expect(r.limitations.contains { $0.contains("No input events were observed") })
    }

    @Test func schemaRejectsVerdictFieldsAndMissingBenignCauses() throws {
        let r = try EvidenceReport.build(from: sampleSession(), context: context)
        var obj = try json(r) as! [String: Any]
        obj["verdict"] = "cheating"
        #expect(!(try schema().validate(obj)).isEmpty)
        var obj2 = try json(r) as! [String: Any]
        var sigs = obj2["signals"] as! [[String: Any]]
        sigs[0]["score"] = 0.9
        obj2["signals"] = sigs
        #expect(!(try schema().validate(obj2)).isEmpty)
        var obj3 = try json(r) as! [String: Any]
        var sigs3 = obj3["signals"] as! [[String: Any]]
        sigs3[0]["known_benign_causes"] = [String]()
        obj3["signals"] = sigs3
        #expect(!(try schema().validate(obj3)).isEmpty)
    }

    @Test func noVerdictWordsAnywhere() throws {
        let text = String(
            decoding: try EvidenceReport.build(from: sampleSession(), context: context).jsonData(),
            as: UTF8.self
        )
        .lowercased()
        for w in ["\"verdict\"", "\"score\"", "cheating", "guilty"] { #expect(!text.contains(w)) }
    }

    @Test func gapsAndLimitationsAreVisible() throws {
        let r = try EvidenceReport.build(from: sampleSession(), context: context)
        #expect(r.captureGaps.count == 1)
        #expect(r.captureGaps[0].reason == "secure-input")
        #expect(r.limitations.contains { $0.contains("capture gap") })
        #expect(r.collectionManifest.eventFields.map(\.name).contains("pid"))
        #expect(
            !r.collectionManifest.eventFields.map(\.name).contains {
                $0.lowercased().contains("key") && $0 != "kbType"
            })
    }

    @Test func integrityHashVerifiesAndDetectsEdits() throws {
        var r = try EvidenceReport.build(from: sampleSession(), context: context)
        #expect(r.verifyIntegrity())
        let reloaded = try EvidenceReport.decode(r.jsonData())
        #expect(reloaded == r)
        #expect(reloaded.verifyIntegrity())
        r.signals[0].observation = "edited"
        #expect(!r.verifyIntegrity())
    }

    @Test func outputIsDeterministic() throws {
        let a = try EvidenceReport.build(from: sampleSession(), context: context).jsonData()
        let b = try EvidenceReport.build(from: sampleSession(), context: context).jsonData()
        #expect(a == b)
    }

    @Test func matchesGoldenFile() throws {
        let data = try EvidenceReport.build(from: sampleSession(), context: context).jsonData()
        let golden = repoRoot.appendingPathComponent("Tests/SpotterCoreTests/Fixtures/golden-report.json")
        if ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" {
            try data.write(to: golden)
            return
        }
        let expected = try Data(contentsOf: golden)
        #expect(
            data == expected,
            "report format changed: review the diff, then regenerate with UPDATE_GOLDEN=1 swift test")
    }

    @Test func homeDirectoryIsRedacted() {
        #expect(EvidenceReport.redact("/Users/alice/Projects/x/tool") == "~/Projects/x/tool")
        #expect(EvidenceReport.redact("/Applications/Claude.app") == "/Applications/Claude.app")
    }

    @Test func markdownContainsKeySections() throws {
        let md = try EvidenceReport.build(from: sampleSession(), context: context).markdown
        for s in [
            "# agent-spotter evidence report", "## Signals", "## Limitations", "## What was collected",
            "Benign causes",
        ] {
            #expect(md.contains(s), "missing \(s)")
        }
        #expect(md.contains("Evidence, not a verdict"))
    }
}

@Suite struct EnvironmentMergeTests {
    @Test func helperProcessChurnDoesNotDuplicateAppSignals() throws {
        func scan(_ pids: [Int64]) -> EnvironmentReport {
            let procs = pids.map {
                ProcessEntry(
                    pid: $0, path: "/Applications/Claude.app/Contents/MacOS/Claude",
                    bundleId: "com.anthropic.claudefordesktop")
            }
            return EnvironmentAnalyzer.analyze(
                EnvironmentSnapshot(ownPid: 1, processes: procs), rules: RuleSet.builtIn())
        }
        let session = SessionReport(
            summary: SummaryBuilder(startT: 1000).build(endT: 2000), environmentAtStart: scan([10, 11]),
            environmentAtEnd: scan([10, 12, 13]))
        let r = try EvidenceReport.build(from: session, context: context)
        #expect(r.signals.filter { $0.id == "env.app.claude-desktop" }.count == 1)
    }
}
