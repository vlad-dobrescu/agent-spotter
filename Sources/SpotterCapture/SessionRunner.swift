import Foundation
import SpotterCore

/// One consented capture session plus the environment scans around it. Shared by the CLI and the
/// menu-bar app. Call `start()` only after the user has given consent for this session.
public final class SessionRunner {
    public let rules: RuleSet
    private let session: CaptureSession
    private var envAtStart: EnvironmentReport?
    private var consentAtMs: Int64 = 0

    public init(rules: RuleSet = .builtIn(), rawExportURL: URL? = nil) throws {
        self.rules = rules
        self.session = try CaptureSession(rawExportURL: rawExportURL)
    }

    private func scan() -> EnvironmentReport {
        EnvironmentAnalyzer.analyze(EnvironmentProbe.snapshot(rules: rules), rules: rules)
    }

    public func start() throws {
        consentAtMs = Int64(Date().timeIntervalSince1970 * 1000)
        envAtStart = scan()
        try session.start()
    }

    /// Stops capture. If `revoked`, a `permission-revoked` gap is recorded first.
    public func stop(revoked: Bool = false) -> SessionReport {
        if revoked {
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            session.recordGap(CaptureGap(startT: now, endT: now, reason: .permissionRevoked, scope: .all))
        }
        let summary = session.stop()
        return SessionReport(
            summary: summary,
            environmentAtStart: envAtStart ?? EnvironmentReport(signals: [], limitations: []),
            environmentAtEnd: scan())
    }

    public func evidence(_ report: SessionReport) throws -> EvidenceReport {
        try EvidenceReport.build(
            from: report, context: HostInfo.context(rulesetVersion: rules.version, consentAtMs: consentAtMs))
    }
}
