import Foundation

/// The app (process) that posted or received events, resolved while it was alive.
public struct SourceApp: Codable, Equatable, Sendable {
    public var pid: Int64
    public var parentPid: Int64?
    public var executablePath: String?
    /// Outermost enclosing `.app` bundle, so a helper binary resolves to its parent app.
    public var appBundlePath: String?
    public var bundleId: String?
    public var name: String?
    public var teamId: String?
    /// True for tools that relay input on behalf of another caller (e.g. AppleScript's System Events).
    public var isIntermediary: Bool
    /// Set when the process could not be resolved (usually: it exited first).
    public var unresolvedReason: String?

    public init(
        pid: Int64, parentPid: Int64? = nil, executablePath: String? = nil,
        appBundlePath: String? = nil, bundleId: String? = nil, name: String? = nil,
        teamId: String? = nil, isIntermediary: Bool = false, unresolvedReason: String? = nil
    ) {
        self.pid = pid
        self.parentPid = parentPid
        self.executablePath = executablePath
        self.appBundlePath = appBundlePath
        self.bundleId = bundleId
        self.name = name
        self.teamId = teamId
        self.isIntermediary = isIntermediary
        self.unresolvedReason = unresolvedReason
    }

    public var displayName: String {
        name ?? executablePath.map { ($0 as NSString).lastPathComponent } ?? "pid \(pid)"
    }
}

/// Tools that relay input for some other caller. We can name the relay, not the real caller.
public enum Intermediaries {
    public static let bundleIds: Set<String> = ["com.apple.systemevents"]
    public static let executableNames: Set<String> = ["osascript", "cliclick", "System Events"]

    public static func isIntermediary(bundleId: String?, executablePath: String?) -> Bool {
        if let bundleId, bundleIds.contains(bundleId) { return true }
        if let executablePath {
            return executableNames.contains((executablePath as NSString).lastPathComponent)
        }
        return false
    }
}
