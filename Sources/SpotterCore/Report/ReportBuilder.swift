import Foundation

public struct ReportContext: Sendable {
    public var toolVersion: String
    public var rulesetVersion: Int
    public var os: String
    public var arch: String
    /// Model family only (e.g. "MacBookPro"), never the exact identifier or a serial number.
    public var hardwareClass: String
    public var consentAtMs: Int64?

    public init(
        toolVersion: String, rulesetVersion: Int, os: String, arch: String, hardwareClass: String,
        consentAtMs: Int64?
    ) {
        self.toolVersion = toolVersion
        self.rulesetVersion = rulesetVersion
        self.os = os
        self.arch = arch
        self.hardwareClass = hardwareClass
        self.consentAtMs = consentAtMs
    }
}

public enum ToolInfo {
    public static let version = "0.0.1-dev"
}

extension EvidenceReport {
    public static func build(from s: SessionReport, context c: ReportContext) throws -> EvidenceReport {
        let sum = s.summary
        var signals: [Signal] = []
        signals += sum.sources.map { sourceSignal($0, sessionStart: sum.startT) }
        signals += environmentSignals(start: s.environmentAtStart, end: s.environmentAtEnd)
        signals += sum.behavior.map(behaviorSignal)

        let gaps = sum.gaps.map { g in
            Gap(
                startedAt: iso(g.startT), endedAt: iso(g.endT), durationMs: Int(g.endT - g.startT),
                reason: g.reason.rawValue, scope: g.scope.rawValue,
                note:
                    "Capture was impaired in this period. Absence of events here is NOT evidence of human input."
            )
        }
        var limitations = EnvironmentAnalyzer.limitations
        limitations.insert(
            "This report is evidence, not a verdict. Every signal lists benign causes; interpretation is up to the reader.",
            at: 0)
        if !gaps.isEmpty {
            limitations.append("\(gaps.count) capture gap(s) occurred; see capture_gaps.")
        }
        if sum.totalEvents == 0 {
            limitations.append(
                "No input events were observed in this session, so no input-based evidence exists.")
        }
        limitations.append(
            "Source attribution relies on the event source process ID. An active event tap or virtual input driver can make injected input look like hardware input."
        )

        var r = EvidenceReport(
            schemaVersion: schemaVersion, toolVersion: c.toolVersion, rulesetVersion: c.rulesetVersion,
            session: SessionInfo(
                startedAt: iso(sum.startT), endedAt: iso(sum.endT),
                durationMs: Int(max(0, sum.endT - sum.startT)),
                consentAt: c.consentAtMs.map(iso), os: c.os, arch: c.arch, hardwareClass: c.hardwareClass,
                events: EventCounts(
                    total: sum.totalEvents, hardwareConsistent: sum.hardwareConsistentEvents,
                    otherProcesses: sum.syntheticEvents, unknown: sum.unknownEvents)),
            signals: signals, captureGaps: gaps, limitations: limitations,
            collectionManifest: .current, integrity: nil)
        try r.seal()
        return r
    }

    // MARK: mapping

    private static func iso(_ ms: Int64) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// Replaces `/Users/<name>/` with `~/` so reports do not carry the account name.
    static func redact(_ path: String) -> String {
        path.replacingOccurrences(of: "^/Users/[^/]+/", with: "~/", options: .regularExpression)
    }

    private static func app(_ a: SourceApp?) -> App? {
        guard let a else { return nil }
        return App(
            pid: Int(a.pid), name: a.name, bundleId: a.bundleId,
            path: (a.appBundlePath ?? a.executablePath).map(redact),
            teamId: a.teamId, parentPid: a.parentPid.map(Int.init), isRelayTool: a.isIntermediary)
    }

    private static func sourceSignal(_ s: SourceSummary, sessionStart: Int64) -> Signal {
        let name = s.app?.displayName ?? "pid \(s.pid)"
        let relay = s.app?.isIntermediary ?? false
        var ev: [String: Scalar] = [
            "events": .int(s.count), "first_seen_offset_ms": .int(Int(s.firstT - sessionStart)),
            "source_pid": .int(Int(s.pid)),
            "span_ms": .int(Int(s.lastT - s.firstT)),
        ]
        for (type, n) in s.typeCounts {
            ev["count_" + type.replacingOccurrences(of: "-", with: "_")] = .int(n)
        }
        if !s.targets.isEmpty {
            ev["targets"] = .string(
                s.targets.prefix(5).map { "\($0.name ?? "pid \($0.pid)") x\($0.count)" }.joined(
                    separator: ", "))
        }
        if let r = s.app?.unresolvedReason { ev["unresolved"] = .string(r) }
        let attributed = s.classification == .syntheticAttributed
        return Signal(
            id: attributed ? "source.synthetic-attributed" : "source.synthetic-unattributed",
            category: .sourceAttribution,
            observation: relay
                ? "\(name) (a relay tool) posted \(s.count) input events"
                : "\(name) posted \(s.count) input events (non-zero source process ID)",
            evidence: ev, strength: attributed && !relay ? .strong : .moderate,
            explanation: relay
                ? "These events came from a relay tool (such as AppleScript's System Events). The process that asked it to type is not visible."
                : "A non-zero source process ID means another process posted these events instead of hardware. Writing the field cannot fake it, but an active event tap can hide it (see environment signals).",
            knownBenignCauses: [
                "Accessibility and assistive technology", "Input methods and dictation",
                "Remote desktop, KVM and Universal Control", "Automation the user started on purpose",
            ],
            attributedApp: app(s.app))
    }

    private static func environmentSignals(start: EnvironmentReport, end: EnvironmentReport) -> [Signal] {
        func key(_ s: EnvironmentSignal) -> String {
            s.id + "|" + (s.evidence["pid"] ?? s.evidence["pids"] ?? "")
        }
        let atStart = Set(start.signals.map(key))
        let atEnd = Set(end.signals.map(key))
        var all = end.signals
        all += start.signals.filter { !atEnd.contains(key($0)) }
        return all.map { e in
            var ev: [String: Scalar] = e.evidence.mapValues { .string(redact($0)) }
            let k = key(e)
            ev["observed_at"] = .string(
                atStart.contains(k) && atEnd.contains(k)
                    ? "start and end"
                    : (atEnd.contains(k) ? "end only (appeared during session)" : "start only"))
            return Signal(
                id: e.id, category: .environment, observation: e.observation, evidence: ev,
                strength: e.strength,
                explanation: e.explanation, knownBenignCauses: e.knownBenignCauses, attributedApp: nil)
        }.sorted { ($0.id, $0.observation) < ($1.id, $1.observation) }
    }

    private static func behaviorSignal(_ b: BehavioralSignal) -> Signal {
        var ev: [String: Scalar] = b.evidence.mapValues { .int($0) }
        ev["stream"] = .string(b.stream)
        return Signal(
            id: b.id, category: .behavioral, observation: b.observation, evidence: ev, strength: b.strength,
            explanation: b.explanation, knownBenignCauses: b.knownBenignCauses, attributedApp: nil)
    }
}
