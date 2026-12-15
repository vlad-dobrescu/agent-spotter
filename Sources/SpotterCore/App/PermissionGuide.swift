import Foundation

public struct PermissionItem: Equatable, Sendable {
    public let id: String
    public let title: String
    public let why: String
    public let granted: Bool
    public let required: Bool
    /// Deep link into System Settings.
    public let settingsURL: String
}

/// What the app tells the user about permissions. Pure so it can be tested without a GUI.
public enum PermissionGuide {
    public static func items(inputMonitoring: Bool, accessibility: Bool) -> [PermissionItem] {
        [
            PermissionItem(
                id: "input-monitoring", title: "Input Monitoring",
                why:
                    "Lets agent-spotter observe which process generated each mouse and keyboard event. It never records which keys you press.",
                granted: inputMonitoring, required: true,
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"),
            PermissionItem(
                id: "accessibility", title: "Accessibility (optional)",
                why:
                    "Not needed to detect anything. Only used by the developer test tool to post synthetic input. agent-spotter does not ask for it.",
                granted: accessibility, required: false,
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
        ]
    }

    public static func canCapture(inputMonitoring: Bool) -> Bool { inputMonitoring }
}
