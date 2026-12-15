import Foundation

public struct TargetSummary: Codable, Equatable, Sendable {
    public var pid: Int64
    public var name: String?
    public var bundleId: String?
    public var count: Int
}

/// Aggregated evidence about one non-hardware source process.
public struct SourceSummary: Codable, Equatable, Sendable {
    public var classification: SourceClass
    public var pid: Int64
    public var app: SourceApp?
    public var count: Int
    public var typeCounts: [String: Int]
    public var firstT: Int64
    public var lastT: Int64
    public var targets: [TargetSummary]
}

/// Aggregated session evidence. Deliberately has no verdict or score.
public struct SessionSummary: Codable, Equatable, Sendable {
    public var startT: Int64
    public var endT: Int64
    public var totalEvents: Int
    public var hardwareConsistentEvents: Int
    public var syntheticEvents: Int
    public var unknownEvents: Int
    public var sources: [SourceSummary]
    public var gaps: [CaptureGap]
    /// Behavioral findings per stream. Empty when nothing crossed a threshold. Never alters classification.
    public var behavior: [BehavioralSignal]

    public init(
        startT: Int64, endT: Int64, totalEvents: Int, hardwareConsistentEvents: Int, syntheticEvents: Int,
        unknownEvents: Int, sources: [SourceSummary], gaps: [CaptureGap], behavior: [BehavioralSignal] = []
    ) {
        self.startT = startT
        self.endT = endT
        self.totalEvents = totalEvents
        self.hardwareConsistentEvents = hardwareConsistentEvents
        self.syntheticEvents = syntheticEvents
        self.unknownEvents = unknownEvents
        self.sources = sources
        self.gaps = gaps
        self.behavior = behavior
    }
}

/// Folds events into a `SessionSummary` without retaining them (aggregation is the default).
public struct SummaryBuilder: Sendable {
    private struct Acc {
        var count = 0
        var typeCounts: [Int: Int] = [:]
        var firstT: Int64 = .max
        var lastT: Int64 = .min
        var targets: [Int64: Int] = [:]
    }

    private var startT: Int64
    private var endT: Int64
    private var total = 0
    private var hardware = 0
    private var unknown = 0
    private var perSource: [Int64: Acc] = [:]
    private var apps: [Int64: SourceApp] = [:]
    private var gaps: [CaptureGap] = []
    private var behaviorRules: BehaviorRules
    private var streams: [Int64: BehaviorAccumulator] = [:]

    public init(startT: Int64 = 0, behavior: BehaviorRules = .default) {
        self.behaviorRules = behavior
        self.startT = startT
        self.endT = startT
    }

    public mutating func registerApp(_ app: SourceApp) { apps[app.pid] = app }
    public mutating func addGap(_ gap: CaptureGap) { gaps.append(gap) }
    public func knownApp(_ pid: Int64) -> SourceApp? { apps[pid] }

    public mutating func add(_ e: EventRecord) {
        if total == 0 && startT == 0 { startT = e.t }
        if e.t > endT { endT = e.t }
        total += 1
        streams[e.pid, default: BehaviorAccumulator()].add(e, rules: behaviorRules)
        // Fast path: no gaps and hardware-consistent (the common case for human input).
        if e.pid == 0 && gaps.isEmpty {
            hardware += 1
            return
        }
        switch Classifier.classify(e, app: nil, gaps: gaps) {
        case .hardwareConsistent: hardware += 1
        case .unknown: unknown += 1
        case .syntheticAttributed, .syntheticUnattributed:
            // Mutate in place: copying the accumulator per event would allocate.
            perSource[e.pid, default: Acc()].count += 1
            perSource[e.pid]!.typeCounts[e.type, default: 0] += 1
            if e.t < perSource[e.pid]!.firstT { perSource[e.pid]!.firstT = e.t }
            if e.t > perSource[e.pid]!.lastT { perSource[e.pid]!.lastT = e.t }
            perSource[e.pid]!.targets[e.tgtPid, default: 0] += 1
        }
    }

    private func behaviorSignals() -> [BehavioralSignal] {
        streams.keys.sorted().flatMap { pid -> [BehavioralSignal] in
            let label = pid == 0 ? "hardware-consistent" : "pid \(pid)"
            return BehaviorAnalyzer.signals(streams[pid]!, stream: label, rules: behaviorRules)
        }
    }

    public func build(endT: Int64? = nil) -> SessionSummary {
        let sources = perSource.map { pid, a -> SourceSummary in
            let app = apps[pid]
            let cls: SourceClass =
                (app != nil && app?.unresolvedReason == nil) ? .syntheticAttributed : .syntheticUnattributed
            let targets = a.targets.map { tpid, n in
                TargetSummary(pid: tpid, name: apps[tpid]?.name, bundleId: apps[tpid]?.bundleId, count: n)
            }.sorted { $0.count > $1.count }
            return SourceSummary(
                classification: cls, pid: pid, app: app, count: a.count,
                typeCounts: Dictionary(
                    uniqueKeysWithValues: a.typeCounts.map { (EventTypes.name($0.key), $0.value) }),
                firstT: a.firstT, lastT: a.lastT, targets: targets)
        }.sorted { $0.firstT < $1.firstT }
        return SessionSummary(
            startT: startT, endT: endT ?? self.endT, totalEvents: total,
            hardwareConsistentEvents: hardware, syntheticEvents: sources.reduce(0) { $0 + $1.count },
            unknownEvents: unknown, sources: sources, gaps: gaps, behavior: behaviorSignals())
    }
}

extension SessionSummary {
    /// Human-readable rendering. Evidence only: no verdict wording.
    public var text: String {
        var out = "Session: \(totalEvents) events observed\n"
        out += "  hardware-consistent (source PID 0): \(hardwareConsistentEvents)\n"
        out += "  from other processes (non-zero source PID): \(syntheticEvents)\n"
        if unknownEvents > 0 { out += "  in capture gaps (unknown): \(unknownEvents)\n" }
        for s in sources {
            out +=
                "\n[\(s.classification.rawValue)] \(s.app?.displayName ?? "pid \(s.pid)") (pid \(s.pid)), \(s.count) events\n"
            if let a = s.app {
                if let id = a.bundleId { out += "  bundle: \(id)\n" }
                if let p = a.appBundlePath ?? a.executablePath { out += "  path: \(p)\n" }
                if let t = a.teamId { out += "  team: \(t)\n" }
                if let pp = a.parentPid { out += "  parent pid: \(pp)\n" }
                if a.isIntermediary {
                    out += "  note: relay tool; the original caller is not visible\n"
                }
                if let r = a.unresolvedReason { out += "  unresolved: \(r)\n" }
            }
            let types = s.typeCounts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(
                separator: ", ")
            out += "  events: \(types)\n"
            for t in s.targets { out += "  into: \(t.name ?? "pid \(t.pid)") x\(t.count)\n" }
        }
        if behavior.isEmpty {
            out += "\nBehavioral flags: none.\n"
        } else {
            out +=
                "\nBehavioral flags (supporting evidence only; they do not change the source classification):\n"
            for b in behavior {
                let ev = b.evidence.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(
                    separator: ", ")
                out += "  [\(b.strength.rawValue)] \(b.stream): \(b.observation) (\(ev))\n"
            }
        }
        if !gaps.isEmpty {
            out += "\nCapture gaps (absence of events in these periods is NOT evidence of human input):\n"
            for g in gaps {
                out += "  \(g.reason.rawValue) (\(g.scope.rawValue)): \(g.endT - g.startT) ms\n"
            }
        }
        out += "\nKnown benign causes for non-zero source PIDs include accessibility tools, input methods,\n"
        out += "remote-desktop and Universal Control. This is evidence, not a verdict.\n"
        return out
    }

    public func jsonData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try e.encode(self)
    }
}
