import AppKit
import CoreGraphics
import SpotterCapture
import SpotterCore

if let i = CommandLine.arguments.firstIndex(of: "--probe-permission"), i + 1 < CommandLine.arguments.count {
    // Fresh-process permission probe. macOS keeps honoring a revoked Input Monitoring grant in a process
    // that already holds it ("until it is quit"), so the running app asks a brand-new instance instead.
    let granted = Permissions.current().inputMonitoring
    try? (granted ? "granted" : "denied").write(
        toFile: CommandLine.arguments[i + 1], atomically: true, encoding: .utf8)
    exit(0)
}

if CommandLine.arguments.contains("--diagnose") {
    // Developer aid: report this app's own permission state (launch with `open -n --args --diagnose`).
    let p = Permissions.current()
    let line =
        "inputMonitoring=\(p.inputMonitoring) accessibility=\(p.accessibility) tapCreated=\(TapCapture.canCreateTap())\n"
    try? line.write(toFile: "/tmp/agent-spotter-diag.txt", atomically: true, encoding: .utf8)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)  // menu-bar only: no Dock icon
let controller = AppController()
app.delegate = controller
app.run()
