import Foundation

/// Evidence class for an event's source. This is evidence, not a verdict.
public enum SourceClass: String, Codable, Sendable {
    /// Source PID 0: consistent with hardware input (an upstream active tap could also produce this).
    case hardwareConsistent = "hardware-consistent"
    /// Non-zero source PID and the posting process was identified.
    case syntheticAttributed = "synthetic-attributed"
    /// Non-zero source PID but the process could not be identified (usually it exited first).
    case syntheticUnattributed = "synthetic-unattributed"
    /// The event falls inside a period where capture was impaired.
    case unknown
}

/// A period where capture was impaired. Absence of events in a gap is not evidence of human input.
public struct CaptureGap: Codable, Equatable, Sendable {
    public enum Reason: String, Codable, Sendable {
        case tapDisabled = "tap-disabled"
        case secureInput = "secure-input"
        case bufferOverflow = "buffer-overflow"
        case permissionRevoked = "permission-revoked"
    }
    public enum Scope: String, Codable, Sendable { case all, keyboard }

    public var startT: Int64
    public var endT: Int64
    public var reason: Reason
    public var scope: Scope

    public init(startT: Int64, endT: Int64, reason: Reason, scope: Scope) {
        self.startT = startT
        self.endT = endT
        self.reason = reason
        self.scope = scope
    }

    func covers(_ e: EventRecord) -> Bool {
        guard e.t >= startT && e.t <= endT else { return false }
        return scope == .all || EventTypes.isKeyboard(e.type)
    }
}

public enum Classifier {
    /// Classify on source PID only. State ID and user data are spoofable and not used.
    public static func classify(_ e: EventRecord, app: SourceApp?, gaps: [CaptureGap] = []) -> SourceClass {
        if gaps.contains(where: { $0.covers(e) }) { return .unknown }
        if e.pid == 0 { return .hardwareConsistent }
        if let app, app.unresolvedReason == nil { return .syntheticAttributed }
        return .syntheticUnattributed
    }
}

public enum EventTypes {
    public static func isKeyboard(_ type: Int) -> Bool { type == 10 || type == 11 || type == 12 }

    public static func name(_ type: Int) -> String {
        switch type {
        case 1: "left-down"
        case 2: "left-up"
        case 3: "right-down"
        case 4: "right-up"
        case 5: "mouse-move"
        case 6: "left-drag"
        case 7: "right-drag"
        case 10: "key-down"
        case 11: "key-up"
        case 12: "modifier-change"
        case 22: "scroll"
        case 25: "other-down"
        case 26: "other-up"
        default: "type-\(type)"
        }
    }
}
