/// Built-in rules, embedded so the binary is self-contained. `spotter env --rules <file>` overrides them.
/// Add entries via pull request. Set `verified: true` only for identifiers observed on a real machine.
enum DefaultRules {
    static let json = #"""
        {
          "version": 2,
          "apps": [
            {
              "id": "claude-desktop", "name": "Claude desktop app (computer use)", "category": "ai-agent",
              "bundleIds": ["com.anthropic.claudefordesktop"], "teamIds": ["Q6L2SF6YDW"],
              "executableNames": ["app-cu-helper"], "strength": "moderate", "verified": true,
              "benignCauses": ["Normal chat use; computer use is only active when a task is running"]
            },
            {
              "id": "chatgpt-desktop", "name": "ChatGPT desktop app", "category": "ai-agent",
              "bundleIds": ["com.openai.chat"], "strength": "moderate", "verified": false,
              "benignCauses": ["Normal chat use; agent features need explicit permissions and a running task"]
            },
            {
              "id": "anydesk", "name": "AnyDesk", "category": "remote-control",
              "bundleIds": ["com.philandro.anydesk"], "strength": "moderate", "verified": false,
              "benignCauses": ["IT support", "Accessing your own machine remotely"]
            },
            {
              "id": "teamviewer", "name": "TeamViewer", "category": "remote-control",
              "bundleIds": ["com.teamviewer.TeamViewer"], "strength": "moderate", "verified": false,
              "benignCauses": ["IT support", "Accessing your own machine remotely"]
            },
            {
              "id": "parsec", "name": "Parsec", "category": "remote-control",
              "bundleIds": ["tv.parsec.www"], "strength": "moderate", "verified": false,
              "benignCauses": ["Game streaming", "Remote access to your own machine"]
            },
            {
              "id": "rustdesk", "name": "RustDesk", "category": "remote-control",
              "bundleIds": ["com.carriez.rustdesk"], "strength": "moderate", "verified": false,
              "benignCauses": ["IT support", "Accessing your own machine remotely"]
            },
            {
              "id": "zoom", "name": "Zoom", "category": "remote-control",
              "bundleIds": ["us.zoom.xos"], "strength": "weak", "verified": false,
              "benignCauses": ["Video calls (remote control is a separate opt-in feature)"]
            },
            {
              "id": "hammerspoon", "name": "Hammerspoon", "category": "automation",
              "bundleIds": ["org.hammerspoon.Hammerspoon"], "strength": "moderate", "verified": false,
              "benignCauses": ["Window management and personal automation"]
            },
            {
              "id": "keyboard-maestro", "name": "Keyboard Maestro Engine", "category": "automation",
              "bundleIds": ["com.stairways.keyboardmaestro.engine"], "strength": "moderate", "verified": false,
              "benignCauses": ["Personal macros and shortcuts"]
            },
            {
              "id": "bettertouchtool", "name": "BetterTouchTool", "category": "automation",
              "bundleIds": ["com.hegenberg.BetterTouchTool"], "strength": "weak", "verified": false,
              "benignCauses": ["Custom trackpad and keyboard gestures"]
            },
            {
              "id": "cliclick", "name": "cliclick", "category": "automation",
              "executableNames": ["cliclick"], "strength": "moderate", "verified": false,
              "benignCauses": ["Developer scripting"]
            },
            {
              "id": "karabiner", "name": "Karabiner-Elements", "category": "input-remapper",
              "bundleIds": ["org.pqrs.Karabiner-Elements.Settings"],
              "executableNames": ["karabiner_grabber", "karabiner_console_user_server", "Karabiner-VirtualHIDDevice-Daemon"],
              "strength": "weak", "verified": false,
              "benignCauses": ["Keyboard remapping for ergonomics or layouts"]
            },
            {
              "id": "linearmouse", "name": "LinearMouse", "category": "input-remapper",
              "bundleIds": ["com.lujjjh.LinearMouse"], "strength": "weak", "verified": false,
              "benignCauses": ["Mouse acceleration and button settings"]
            }
          ],
          "virtualHid": {
            "allowedVendorIds": [1452],
            "suspectDevices": [
              {"vendorId": 5824, "productId": 10203, "name": "Karabiner DriverKit virtual keyboard"}
            ],
            "driverExtensionPrefixes": ["org.pqrs.Karabiner"]
          },
          "taps": {
            "systemPathPrefixes": ["/System/", "/usr/libexec/", "/usr/sbin/", "/usr/bin/", "/Library/Apple/"]
          }
        }
        """#
}
