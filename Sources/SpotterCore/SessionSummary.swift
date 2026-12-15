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

    public init(startT: Int64 = 0) {
        self.startT = startT
        self.endT = startT
    }

    public mutating func registerApp(_ app: SourceApp) { apps[app.pid] = app }
    public mutating func addGap(_ gap: CaptureGap) { gaps.append(gap) }
    public func knownApp(_ pid: Int64) -> SourceApp? { apps[pid] }

    public mutating func add(_ e: EventRecord) {
        if total == 0 && startT == 0 { startT = e.t }
        endT = max(endT, e.t)
        total += 1
        switch Classifier.classify(e, app: apps[e.pid], gaps: gaps) {
        case .hardwareConsistent: hardware += 1
        case .unknown: unknown += 1
        case .syntheticAttributed, .syntheticUnattributed:
            var a = perSource[e.pid, default: Acc()]
            a.count += 1
            a.typeCounts[e.type, default: 0] += 1
            a.firstT = min(a.firstT, e.t)
            a.lastT = max(a.lastT, e.t)
            a.targets[e.tgtPid, default: 0] += 1
            perSource[e.pid] = a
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
            unknownEvents: unknown, sources: sources, gaps: gaps)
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
