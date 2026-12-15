import AppKit
import SpotterCapture
import SpotterCore

let app = NSApplication.shared
app.setActivationPolicy(.accessory)  // menu-bar only: no Dock icon
let controller = AppController()
app.delegate = controller
app.run()
