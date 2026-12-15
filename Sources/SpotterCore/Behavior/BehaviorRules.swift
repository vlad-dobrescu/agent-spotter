import Foundation

/// Thresholds for behavioral signals. Data, not code: override with a rules file.
/// All signals require sustained runs or repeated occurrences, never a single outlier.
public struct BehaviorRules: Codable, Equatable, Sendable {
    // Mouse
    public var strokeGapMs = 150.0
    /// A cursor step longer than this starts a new stroke and is a candidate jump.
    public var jumpPx = 400.0
    /// A jump counts only if the stroke it starts has at most this many events (a relocation, not a flick).
    public var jumpMaxEvents = 2
    public var jumpWeakCount = 5
    public var jumpModerateCount = 15
    public var straightMinEvents = 12
    public var straightMinPx = 200.0
    public var straightness = 0.9995
    public var straightWeakCount = 5
    public var straightModerateCount = 15
    // Clicks
    public var clickDwellMs = 20.0
    public var clickRunMin = 5
    // Keyboard (auto-repeats are excluded)
    public var fastIntervalMs = 35.0
    public var fastRunMin = 14
    public var shortHoldMs = 25.0
    public var shortHoldRunMin = 14
    public var burstWindowMs = 1000.0
    public var burstKeysMin = 25

    public static let `default` = BehaviorRules()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func d(_ k: CodingKeys, _ v: Double) throws -> Double {
            try c.decodeIfPresent(Double.self, forKey: k) ?? v
        }
        func i(_ k: CodingKeys, _ v: Int) throws -> Int { try c.decodeIfPresent(Int.self, forKey: k) ?? v }
        strokeGapMs = try d(.strokeGapMs, strokeGapMs)
        jumpPx = try d(.jumpPx, jumpPx)
        jumpMaxEvents = try i(.jumpMaxEvents, jumpMaxEvents)
        jumpWeakCount = try i(.jumpWeakCount, jumpWeakCount)
        jumpModerateCount = try i(.jumpModerateCount, jumpModerateCount)
        straightMinEvents = try i(.straightMinEvents, straightMinEvents)
        straightMinPx = try d(.straightMinPx, straightMinPx)
        straightness = try d(.straightness, straightness)
        straightWeakCount = try i(.straightWeakCount, straightWeakCount)
        straightModerateCount = try i(.straightModerateCount, straightModerateCount)
        clickDwellMs = try d(.clickDwellMs, clickDwellMs)
        clickRunMin = try i(.clickRunMin, clickRunMin)
        fastIntervalMs = try d(.fastIntervalMs, fastIntervalMs)
        fastRunMin = try i(.fastRunMin, fastRunMin)
        shortHoldMs = try d(.shortHoldMs, shortHoldMs)
        shortHoldRunMin = try i(.shortHoldRunMin, shortHoldRunMin)
        burstWindowMs = try d(.burstWindowMs, burstWindowMs)
        burstKeysMin = try i(.burstKeysMin, burstKeysMin)
    }
}

/// A behavioral finding. Exists only when a threshold was crossed, and carries only the counts that
/// justify it. It never changes a source classification and is never stronger than moderate.
public struct BehavioralSignal: Codable, Equatable, Sendable {
    public var id: String
    /// "hardware-consistent" (source PID 0) or "pid <n>".
    public var stream: String
    public var observation: String
    public var evidence: [String: Int]
    public var strength: SignalStrength
    public var explanation: String
    public var knownBenignCauses: [String]
}
