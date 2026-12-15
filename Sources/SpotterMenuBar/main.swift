import AppKit
import CoreGraphics
import SpotterCapture
import SpotterCore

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
