// Dev/test tool: posts harmless synthetic input (a tiny mouse nudge and the F13 key) through
// several mechanisms so integration tests can check detection. It is a separate executable so
// its process ID differs from the capturing process. Needs Accessibility permission to post.
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())

func opt(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

func source(_ name: String) -> CGEventSource? {
    switch name {
    case "hid": return CGEventSource(stateID: .hidSystemState)
    case "session": return CGEventSource(stateID: .combinedSessionState)
    case "private": return CGEventSource(stateID: .privateState)
    default: return nil
    }
}

func location(_ name: String) -> CGEventTapLocation {
    switch name {
    case "session": return .cgSessionEventTap
    case "annotated": return .cgAnnotatedSessionEventTap
    default: return .cghidEventTap
    }
}

/// Mouse nudge (+3 px and back) and F13 down/up.
func testEvents(_ src: CGEventSource?) -> [CGEvent] {
    let p = CGEvent(source: nil)?.location ?? .zero
    var out: [CGEvent] = []
    for dx in [3.0, 0.0] {
        if let e = CGEvent(
            mouseEventSource: src, mouseType: .mouseMoved,
            mouseCursorPosition: CGPoint(x: p.x + dx, y: p.y), mouseButton: .left)
        {
            out.append(e)
        }
    }
    for down in [true, false] {
        if let e = CGEvent(keyboardEventSource: src, virtualKey: 105, keyDown: down) { out.append(e) }
    }
    return out
}

func applySpoof(_ e: CGEvent) {
    guard let spec = opt("--spoof") else { return }  // e.g. pid=1234,state=7,ud=99
    for kv in spec.split(separator: ",") {
        let parts = kv.split(separator: "=")
        guard parts.count == 2, let v = Int64(parts[1]) else { continue }
        switch parts[0] {
        case "pid": e.setIntegerValueField(.eventSourceUnixProcessID, value: v)
        case "state": e.setIntegerValueField(.eventSourceStateID, value: v)
        case "ud": e.setIntegerValueField(.eventSourceUserData, value: v)
        default: break
        }
    }
}

guard CGPreflightPostEventAccess() else {
    print("{\"error\":\"posting events needs the Accessibility permission for this terminal\"}")
    exit(2)
}

let mode = args.first ?? "post"
let label = opt("--label") ?? mode
let t0 = nowMs()

switch mode {
case "post":
    let src = source(opt("--src") ?? "hid")
    let loc = location(opt("--loc") ?? "hid")
    for e in testEvents(src) {
        applySpoof(e)
        e.post(tap: loc)
        usleep(60_000)
    }
case "pid":
    guard let target = opt("--target").flatMap({ pid_t($0) }) else {
        print("{\"error\":\"pid mode needs --target <pid>\"}")
        exit(1)
    }
    for e in testEvents(source(opt("--src") ?? "hid")) {
        e.postToPid(target)
        usleep(60_000)
    }
case "osascript":
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", "tell application \"System Events\" to key code 105"]
    try? p.run()
    p.waitUntilExit()
case "flood":
    // mouseMoved at the CURRENT cursor position (the cursor does not move), for CPU measurement.
    let seconds = Double(opt("--seconds") ?? "10") ?? 10
    let rate = Double(opt("--rate") ?? "1000") ?? 1000
    let src = source("hid")
    let pos = CGEvent(source: nil)?.location ?? .zero
    let end = Date().addingTimeInterval(seconds)
    var sent = 0
    while Date() < end {
        CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: pos, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        sent += 1
        usleep(UInt32(1_000_000 / rate))
    }
    print("{\"sent\":\(sent)}")
case "secure":
    // Hold Secure Event Input and post keys: shows whether keyboard capture goes blind.
    EnableSecureEventInput()
    sleep(1)
    for e in testEvents(source("hid")) where e.type == .keyDown || e.type == .keyUp {
        e.post(tap: .cghidEventTap)
        usleep(60_000)
    }
    sleep(1)
    DisableSecureEventInput()
default:
    print("{\"error\":\"unknown mode\"}")
    exit(1)
}
usleep(300_000)
print("{\"synth\":\"\(label)\",\"mode\":\"\(mode)\",\"pid\":\(getpid()),\"t0\":\(t0),\"t1\":\(nowMs())}")
