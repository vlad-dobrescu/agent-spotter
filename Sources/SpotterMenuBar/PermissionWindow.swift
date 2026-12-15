import AppKit
import CoreGraphics
import IOKit.hid
import SpotterCapture
import SpotterCore

/// Non-modal onboarding window: explains each permission, deep-links to System Settings, and
/// re-checks live (the controller polls and calls `refresh()`), so no relaunch is normally needed.
final class PermissionWindow: NSObject {
    private let window: NSWindow
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 300), styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        super.init()
        window.title = "agent-spotter permissions"
        window.isReleasedWhenClosed = false
        let open = NSButton(
            title: "Open Input Monitoring settings", target: self, action: #selector(openSettings))
        let relaunch = NSButton(title: "Relaunch agent-spotter", target: self, action: #selector(relaunch))
        let stack = NSStackView(views: [statusLabel, bodyLabel, open, relaunch])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        window.contentView = stack
        refresh()
    }

    func show() {
        refresh()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refresh() {
        let p = Permissions.current()
        let items = PermissionGuide.items(inputMonitoring: p.inputMonitoring, accessibility: p.accessibility)
        statusLabel.stringValue = items.map { "\($0.granted ? "✓" : "✗")  \($0.title)" }.joined(
            separator: "\n")
        let im = items[0]
        bodyLabel.stringValue =
            im.granted
            ? "Input Monitoring is granted. You can close this window and start a capture from the menu bar."
            : "\(im.why)\n\n1. Click “Open Input Monitoring settings”.\n2. Turn on agent-spotter in the list. If it is missing, click + under the list and choose agent-spotter from your Home > Applications folder.\n3. This window updates by itself. If it does not, click “Relaunch agent-spotter”."
        bodyLabel.preferredMaxLayoutWidth = 420
    }

    @objc private func openSettings() {
        // Adds the app to the Input Monitoring list and shows the system prompt once.
        _ = CGRequestListenEventAccess()
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        // Also attempt a real tap: this is what makes macOS list the app under Input Monitoring.
        _ = TapCapture.canCreateTap()
        let item = PermissionGuide.items(inputMonitoring: false, accessibility: false)[0]
        if let url = URL(string: item.settingsURL) { NSWorkspace.shared.open(url) }
    }

    @objc private func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-n", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }
}
