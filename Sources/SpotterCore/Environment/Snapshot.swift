import Foundation

public enum SignalStrength: String, Codable, Sendable {
    /// Weak: consistent with ordinary use; context only.
    case weak
    /// Moderate: a capability or setup commonly used for automation or remote input.
    case moderate
    /// Strong: directly implies non-human input.
    case strong
}

public struct ProcessEntry: Codable, Equatable, Sendable {
    public var pid: Int64
    public var path: String?
    public var bundleId: String?
    public var name: String?
    public var teamId: String?
    public init(
        pid: Int64, path: String? = nil, bundleId: String? = nil, name: String? = nil, teamId: String? = nil
    ) {
        self.pid = pid
        self.path = path
        self.bundleId = bundleId
        self.name = name
        self.teamId = teamId
    }
}

public struct EventTapEntry: Codable, Equatable, Sendable {
    public var tappingPid: Int64
    /// `CGEventTapLocation` raw value (0 = HID, 1 = session, 2 = annotated session).
    public var location: Int
    /// True for an active filter (can modify or drop events); false for listen-only.
    public var isActive: Bool
    public var enabled: Bool
    public init(tappingPid: Int64, location: Int, isActive: Bool, enabled: Bool) {
        self.tappingPid = tappingPid
        self.location = location
        self.isActive = isActive
        self.enabled = enabled
    }
}

public struct HIDDeviceEntry: Codable, Equatable, Sendable {
    public var vendorId: Int?
    public var productId: Int?
    public var transport: String?
    public var product: String?
    public init(vendorId: Int? = nil, productId: Int? = nil, transport: String? = nil, product: String? = nil)
    {
        self.vendorId = vendorId
        self.productId = productId
        self.transport = transport
        self.product = product
    }
}

public struct SystemExtensionEntry: Codable, Equatable, Sendable {
    public var category: String
    public var teamId: String?
    public var bundleId: String
    public var name: String?
    public var state: String?
    public init(category: String, teamId: String?, bundleId: String, name: String?, state: String?) {
        self.category = category
        self.teamId = teamId
        self.bundleId = bundleId
        self.name = name
        self.state = state
    }
}

/// Raw facts gathered by the macOS probes. The full process list is used only for matching in memory;
/// the report contains matches only.
public struct EnvironmentSnapshot: Codable, Equatable, Sendable {
    public var ownPid: Int64
    public var processes: [ProcessEntry]
    public var eventTaps: [EventTapEntry]
    public var hidDevices: [HIDDeviceEntry]
    public var systemExtensions: [SystemExtensionEntry]
    public var hvVmmPresent: Bool?
    public var hwModel: String?

    public init(
        ownPid: Int64, processes: [ProcessEntry] = [], eventTaps: [EventTapEntry] = [],
        hidDevices: [HIDDeviceEntry] = [], systemExtensions: [SystemExtensionEntry] = [],
        hvVmmPresent: Bool? = nil, hwModel: String? = nil
    ) {
        self.ownPid = ownPid
        self.processes = processes
        self.eventTaps = eventTaps
        self.hidDevices = hidDevices
        self.systemExtensions = systemExtensions
        self.hvVmmPresent = hvVmmPresent
        self.hwModel = hwModel
    }
}

public struct EnvironmentSignal: Codable, Equatable, Sendable {
    public var id: String
    public var category: String
    public var observation: String
    public var evidence: [String: String]
    public var strength: SignalStrength
    public var explanation: String
    public var knownBenignCauses: [String]
}

public struct EnvironmentReport: Codable, Equatable, Sendable {
    public var schema = "environment-v0"
    public var signals: [EnvironmentSignal]
    public var limitations: [String]

    public init(signals: [EnvironmentSignal], limitations: [String]) {
        self.signals = signals
        self.limitations = limitations
    }

    public func jsonData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try e.encode(self)
    }

    public var text: String {
        if signals.isEmpty { return "No environment signals found.\n" + limitationsText }
        var out = ""
        for s in signals {
            out += "[\(s.strength.rawValue)] \(s.observation)\n"
            for (k, v) in s.evidence.sorted(by: { $0.key < $1.key }) { out += "    \(k): \(v)\n" }
            out += "    why it matters: \(s.explanation)\n"
            out += "    benign causes: \(s.knownBenignCauses.joined(separator: "; "))\n"
        }
        return out + limitationsText
    }

    private var limitationsText: String {
        "\nLimitations:\n" + limitations.map { "  - \($0)" }.joined(separator: "\n")
            + "\nThis is evidence, not a verdict.\n"
    }
}

extension EnvironmentReport {
    /// Signals present here but not in `earlier` (matched on id plus the process ID, when present).
    public func newSignals(since earlier: EnvironmentReport) -> [EnvironmentSignal] {
        func key(_ s: EnvironmentSignal) -> String {
            s.id + "|" + (s.evidence["pid"] ?? s.evidence["pids"] ?? "")
        }
        let before = Set(earlier.signals.map(key))
        return signals.filter { !before.contains(key($0)) }
    }
}

/// Everything a capture session produces: aggregated source evidence plus environment scans taken at
/// the start and end (an agent can be launched mid-session).
public struct SessionReport: Codable, Equatable, Sendable {
    public var summary: SessionSummary
    public var environmentAtStart: EnvironmentReport
    public var environmentAtEnd: EnvironmentReport

    public init(
        summary: SessionSummary, environmentAtStart: EnvironmentReport, environmentAtEnd: EnvironmentReport
    ) {
        self.summary = summary
        self.environmentAtStart = environmentAtStart
        self.environmentAtEnd = environmentAtEnd
    }

    public var text: String {
        var out = summary.text
        out += "\nEnvironment at end of session:\n" + environmentAtEnd.text
        let fresh = environmentAtEnd.newSignals(since: environmentAtStart)
        if !fresh.isEmpty {
            out += "\nAppeared during the session:\n"
            for s in fresh { out += "  - \(s.observation)\n" }
        }
        return out
    }

    public func jsonData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try e.encode(self)
    }
}
