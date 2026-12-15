import Foundation

extension EvidenceReport {
    /// Human-readable rendering of the same data. Evidence only: no verdict wording.
    public var markdown: String {
        var m = "# agent-spotter evidence report\n\n"
        m +=
            "> Evidence, not a verdict. Every signal lists benign causes; interpretation is up to the reader.\n\n"
        m += "## Session\n\n"
        m += "| | |\n|---|---|\n"
        m += "| Started | \(session.startedAt) |\n| Ended | \(session.endedAt) |\n"
        m += "| Duration | \(session.durationMs) ms |\n"
        if let c = session.consentAt { m += "| Consent given | \(c) |\n" }
        m += "| Host | \(session.os), \(session.arch), \(session.hardwareClass) |\n"
        m +=
            "| Events | \(session.events.total) total: \(session.events.hardwareConsistent) hardware-consistent, "
        m += "\(session.events.otherProcesses) from other processes, \(session.events.unknown) unknown |\n"
        m += "| Tool | agent-spotter \(toolVersion), rules v\(rulesetVersion), schema v\(schemaVersion) |\n\n"

        m += "## Signals\n\n"
        if signals.isEmpty { m += "No signals.\n\n" }
        let order: [Category] = [.sourceAttribution, .environment, .behavioral, .axHint]
        for cat in order {
            let group = signals.filter { $0.category == cat }
            if group.isEmpty { continue }
            m += "### \(cat.rawValue)\n\n"
            for s in group {
                m += "- **[\(s.strength.rawValue)] \(s.observation)** (`\(s.id)`)\n"
                if let a = s.attributedApp {
                    var line = "  - App: \(a.name ?? "pid \(a.pid)") (pid \(a.pid))"
                    if let b = a.bundleId { line += ", bundle `\(b)`" }
                    if let t = a.teamId { line += ", team `\(t)`" }
                    m += line + (a.isRelayTool ? ", relay tool" : "") + "\n"
                }
                let ev = s.evidence.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.text)" }.joined(
                    separator: ", ")
                m += "  - Evidence: \(ev)\n"
                m += "  - Why it matters: \(s.explanation)\n"
                m += "  - Benign causes: \(s.knownBenignCauses.joined(separator: "; "))\n"
            }
            m += "\n"
        }

        if !captureGaps.isEmpty {
            m += "## Capture gaps\n\n"
            for g in captureGaps {
                m +=
                    "- \(g.reason) (\(g.scope)), \(g.durationMs) ms, \(g.startedAt) to \(g.endedAt). \(g.note)\n"
            }
            m += "\n"
        }
        m += "## Limitations\n\n" + limitations.map { "- \($0)" }.joined(separator: "\n") + "\n\n"
        m += "## What was collected\n\n"
        m += "Per event: " + collectionManifest.eventFields.map(\.name).joined(separator: ", ") + ".\n\n"
        m += "Never collected: " + collectionManifest.neverCollected.joined(separator: "; ") + ".\n\n"
        m += collectionManifest.timingPolicy + "\n\n"
        if let i = integrity { m += "Integrity (\(i.algorithm)): `\(i.hash)`\n" }
        return m
    }
}
