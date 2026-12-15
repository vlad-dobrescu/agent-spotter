import Darwin
import Foundation
import SpotterCore

public enum HostInfo {
    /// Report context for this machine. Hardware is reduced to a model family (no serial, no exact identifier).
    public static func context(rulesetVersion: Int, consentAtMs: Int64?) -> ReportContext {
        var u = utsname()
        uname(&u)
        let arch = withUnsafePointer(to: &u.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) }
        }
        let model = EnvironmentProbe.sysctlString("hw.model") ?? "unknown"
        let family = String(model.prefix { $0.isLetter })
        return ReportContext(
            toolVersion: ToolInfo.version, rulesetVersion: rulesetVersion,
            os: "macOS " + ProcessInfo.processInfo.operatingSystemVersionString, arch: arch,
            hardwareClass: family.isEmpty ? "unknown" : family, consentAtMs: consentAtMs)
    }
}
