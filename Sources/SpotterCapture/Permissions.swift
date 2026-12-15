import ApplicationServices
import CoreGraphics

/// Current TCC state for the permissions this tool can use.
public struct PermissionStatus: Equatable, Sendable {
    /// Needed for the listen-only event tap.
    public let inputMonitoring: Bool
    /// Needed only to post events (tests) and for the Accessibility hint.
    public let accessibility: Bool
}

public enum Permissions {
    public static func current() -> PermissionStatus {
        PermissionStatus(
            inputMonitoring: CGPreflightListenEventAccess(),
            accessibility: AXIsProcessTrusted()
        )
    }
}
