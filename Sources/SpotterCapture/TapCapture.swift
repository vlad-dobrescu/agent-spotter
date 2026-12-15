import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SpotterCore
import os

/// One listen-only event tap at the annotated-session point (the only tap that sees events
/// posted at every level, including `CGEventPostToPid`). The callback only copies fields into a
/// locked buffer; a worker drains it. Never reads keycodes or characters.
public final class TapCapture: @unchecked Sendable {
    public struct StartError: Error, CustomStringConvertible {
        public let description: String
    }

    private struct State {
        var events: [SpotterCore.EventRecord] = []
        var gaps: [CaptureGap] = []
        var dropped = 0
        var lastEventT: Int64 = 0
        var droppedSince: Int64?
        var secureSince: Int64?
        var stopping = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let capacity: Int
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var port: CFMachPort?

    public init(capacity: Int = 500_000) { self.capacity = capacity }

    private static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    public func start() throws {
        let ready = DispatchSemaphore(value: 0)
        var failure: String?
        let t = Thread { [self] in
            let types: [CGEventType] = [
                .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .mouseMoved,
                .leftMouseDragged, .rightMouseDragged, .otherMouseDown, .otherMouseUp, .scrollWheel,
                .keyDown, .keyUp, .flagsChanged,
            ]
            var mask: CGEventMask = 0
            for ty in types { mask |= (1 << CGEventMask(ty.rawValue)) }
            guard
                let p = CGEvent.tapCreate(
                    tap: .cgAnnotatedSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                    eventsOfInterest: mask, callback: tapCallback,
                    userInfo: Unmanaged.passUnretained(self).toOpaque())
            else {
                failure = "could not create the event tap (is Input Monitoring granted?)"
                ready.signal()
                return
            }
            port = p
            runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(nil, p, 0), .commonModes)
            CGEvent.tapEnable(tap: p, enable: true)
            // Secure Event Input silently blinds keyboard capture: track it as a keyboard gap.
            let timer = Timer(timeInterval: 0.25, repeats: true) { [self] _ in pollSecureInput() }
            RunLoop.current.add(timer, forMode: .common)
            ready.signal()
            CFRunLoopRun()
        }
        t.name = "spotter.tap"
        t.qualityOfService = .userInteractive
        thread = t
        t.start()
        ready.wait()
        if let failure { throw StartError(description: failure) }
    }

    public func stop() {
        // Our own disable below makes the OS report "tap disabled"; it must not be treated as a gap.
        state.withLock { $0.stopping = true }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let runLoop { CFRunLoopStop(runLoop) }
        closeSecureGap()
    }

    /// Returns buffered events and gaps recorded since the last call.
    public func drain() -> (events: [SpotterCore.EventRecord], gaps: [CaptureGap]) {
        state.withLock { s in
            let out = (s.events, s.gaps)
            s.events.removeAll(keepingCapacity: true)
            s.gaps.removeAll()
            if s.dropped > 0, let since = s.droppedSince {
                let g = CaptureGap(startT: since, endT: Self.nowMs(), reason: .bufferOverflow, scope: .all)
                s.dropped = 0
                s.droppedSince = nil
                return (out.0, out.1 + [g])
            }
            return out
        }
    }

    // MARK: callback side (must stay O(1))

    fileprivate func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if state.withLock({ $0.stopping }) { return }
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            let now = Self.nowMs()
            state.withLock { s in
                s.gaps.append(
                    CaptureGap(
                        startT: s.lastEventT == 0 ? now : s.lastEventT, endT: now, reason: .tapDisabled,
                        scope: .all))
            }
            return
        }
        let f = { (k: CGEventField) in event.getIntegerValueField(k) }
        let loc = event.location
        let isKey = type == .keyDown || type == .keyUp || type == .flagsChanged
        let now = Self.nowMs()
        let rec = SpotterCore.EventRecord(
            t: now, tap: "annotated", type: Int(type.rawValue), pid: f(.eventSourceUnixProcessID),
            state: f(.eventSourceStateID), ud: f(.eventSourceUserData), tgtPid: f(.eventTargetUnixProcessID),
            flags: event.flags.rawValue, x: Int(loc.x), y: Int(loc.y),
            kbType: isKey ? f(.keyboardEventKeyboardType) : nil,
            dx: type == .mouseMoved ? f(.mouseEventDeltaX) : nil,
            dy: type == .mouseMoved ? f(.mouseEventDeltaY) : nil, ts: Int64(event.timestamp),
            autorepeat: (type == .keyDown || type == .keyUp) ? f(.keyboardEventAutorepeat) != 0 : nil)
        state.withLock { s in
            s.lastEventT = now
            if s.events.count >= capacity {
                s.dropped += 1
                if s.droppedSince == nil { s.droppedSince = now }
            } else {
                s.events.append(rec)
            }
        }
    }

    private func pollSecureInput() {
        let on = IsSecureEventInputEnabled()
        let now = Self.nowMs()
        state.withLock { s in
            if on {
                if s.secureSince == nil { s.secureSince = now }
            } else if let since = s.secureSince {
                s.secureSince = nil
                s.gaps.append(CaptureGap(startT: since, endT: now, reason: .secureInput, scope: .keyboard))
            }
        }
    }

    private func closeSecureGap() {
        let now = Self.nowMs()
        state.withLock { s in
            guard let since = s.secureSince else { return }
            s.secureSince = nil
            s.gaps.append(CaptureGap(startT: since, endT: now, reason: .secureInput, scope: .keyboard))
        }
    }

    /// Quick check that a tap can be created with the current permissions.
    public static func canCreateTap() -> Bool {
        let c = TapCapture(capacity: 1)
        do {
            try c.start()
            c.stop()
            return true
        } catch { return false }
    }
}

private func tapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, info: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let info {
        Unmanaged<TapCapture>.fromOpaque(info).takeUnretainedValue().handle(type: type, event: event)
    }
    return Unmanaged.passUnretained(event)
}
