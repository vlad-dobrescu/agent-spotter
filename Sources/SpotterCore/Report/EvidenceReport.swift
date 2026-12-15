import CryptoKit
import Foundation

/// The versioned, public evidence report (schema: `schemas/report-v1.json`).
/// Evidence, not a verdict: there is deliberately no verdict, score or accusation field anywhere.
public struct EvidenceReport: Codable, Equatable, Sendable {
    public static let schemaVersion = "1"

    public var schemaVersion: String
    public var toolVersion: String
    public var rulesetVersion: Int
    public var session: SessionInfo
    public var signals: [Signal]
    public var captureGaps: [Gap]
    public var limitations: [String]
    public var collectionManifest: ManifestInfo
    public var integrity: Integrity?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case toolVersion = "tool_version"
        case rulesetVersion = "ruleset_version"
        case session, signals
        case captureGaps = "capture_gaps"
        case limitations
        case collectionManifest = "collection_manifest"
        case integrity
    }

    // MARK: types

    public enum Scalar: Codable, Equatable, Sendable {
        case string(String)
        case int(Int)
        case bool(Bool)

        public init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) {
                self = .bool(b)
            } else if let i = try? c.decode(Int.self) {
                self = .int(i)
            } else {
                self = .string(try c.decode(String.self))
            }
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .string(let s): try c.encode(s)
            case .int(let i): try c.encode(i)
            case .bool(let b): try c.encode(b)
            }
        }

        public var text: String {
            switch self {
            case .string(let s): s
            case .int(let i): String(i)
            case .bool(let b): String(b)
            }
        }
    }

    public struct EventCounts: Codable, Equatable, Sendable {
        public var total: Int
        public var hardwareConsistent: Int
        public var otherProcesses: Int
        public var unknown: Int
        enum CodingKeys: String, CodingKey {
            case total
            case hardwareConsistent = "hardware_consistent"
            case otherProcesses = "other_processes"
            case unknown
        }
    }

    public struct SessionInfo: Codable, Equatable, Sendable {
        public var startedAt: String
        public var endedAt: String
        public var durationMs: Int
        public var consentAt: String?
        public var os: String
        public var arch: String
        public var hardwareClass: String
        public var events: EventCounts
        enum CodingKeys: String, CodingKey {
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case durationMs = "duration_ms"
            case consentAt = "consent_at"
            case os, arch
            case hardwareClass = "hardware_class"
            case events
        }
    }

    public struct App: Codable, Equatable, Sendable {
        public var pid: Int
        public var name: String?
        public var bundleId: String?
        public var path: String?
        public var teamId: String?
        public var parentPid: Int?
        public var isRelayTool: Bool
        enum CodingKeys: String, CodingKey {
            case pid, name
            case bundleId = "bundle_id"
            case path
            case teamId = "team_id"
            case parentPid = "parent_pid"
            case isRelayTool = "is_relay_tool"
        }
    }

    public enum Category: String, Codable, Sendable {
        case sourceAttribution = "source-attribution"
        case environment, behavioral
        case axHint = "ax-hint"
    }

    public struct Signal: Codable, Equatable, Sendable {
        public var id: String
        public var category: Category
        public var observation: String
        public var evidence: [String: Scalar]
        public var strength: SignalStrength
        public var explanation: String
        public var knownBenignCauses: [String]
        public var attributedApp: App?
        enum CodingKeys: String, CodingKey {
            case id, category, observation, evidence, strength, explanation
            case knownBenignCauses = "known_benign_causes"
            case attributedApp = "attributed_app"
        }
    }

    public struct Gap: Codable, Equatable, Sendable {
        public var startedAt: String
        public var endedAt: String
        public var durationMs: Int
        public var reason: String
        public var scope: String
        public var note: String
        enum CodingKeys: String, CodingKey {
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case durationMs = "duration_ms"
            case reason, scope, note
        }
    }

    public struct ManifestInfo: Codable, Equatable, Sendable {
        public struct Field: Codable, Equatable, Sendable {
            public var name: String
            public var description: String
        }
        public var eventFields: [Field]
        public var processFields: [String]
        public var environmentScan: [String]
        public var timingPolicy: String
        public var neverCollected: [String]
        enum CodingKeys: String, CodingKey {
            case eventFields = "event_fields"
            case processFields = "process_fields"
            case environmentScan = "environment_scan"
            case timingPolicy = "timing_policy"
            case neverCollected = "never_collected"
        }

        public static var current: ManifestInfo {
            ManifestInfo(
                eventFields: CollectionManifest.fields.map {
                    Field(name: $0.name, description: $0.description)
                },
                processFields: CollectionManifest.processFields,
                environmentScan: CollectionManifest.environmentScan,
                timingPolicy: CollectionManifest.timingPolicy,
                neverCollected: CollectionManifest.neverCollected)
        }
    }

    public struct Integrity: Codable, Equatable, Sendable {
        public var algorithm: String
        public var hash: String
        /// Reserved for the hosted service. The open-source client never signs.
        public var signature: String?
    }

    // MARK: integrity

    /// Canonical body: compact JSON, sorted keys, integrity omitted. The hash guards against accidental
    /// corruption and edits; it is NOT tamper-proof (this client is open source and runs on the user's machine).
    func canonicalBody() throws -> Data {
        var copy = self
        copy.integrity = nil
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(copy)
    }

    public mutating func seal() throws {
        let digest = SHA256.hash(data: try canonicalBody())
        integrity = Integrity(
            algorithm: "sha256", hash: digest.map { String(format: "%02x", $0) }.joined(), signature: nil)
    }

    public func verifyIntegrity() -> Bool {
        guard let integrity, integrity.algorithm == "sha256", let body = try? canonicalBody() else {
            return false
        }
        return SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined() == integrity.hash
    }

    // MARK: IO

    public func jsonData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> EvidenceReport {
        try JSONDecoder().decode(EvidenceReport.self, from: data)
    }
}
