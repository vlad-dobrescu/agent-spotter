import Foundation

/// One captured input event. This is the ONLY per-event data the tool records.
///
/// Privacy: there is deliberately no keycode, character or text field.
/// Adding any field requires adding it to `CollectionManifest` (enforced by tests).
public struct EventRecord: Codable, Equatable, Sendable {
    /// Wall-clock time in milliseconds since the Unix epoch.
    public var t: Int64
    /// Tap point that observed the event (e.g. "annotated").
    public var tap: String
    /// Raw `CGEventType` value (e.g. 10 = key down). Not which key.
    public var type: Int
    /// `kCGEventSourceUnixProcessID`: 0 for hardware, the poster's PID for synthetic input.
    public var pid: Int64
    /// `kCGEventSourceStateID`. Context only: spoofable, not discriminating.
    public var state: Int64
    /// `kCGEventSourceUserData`. Context only: spoofable.
    public var ud: Int64
    /// `kCGEventTargetUnixProcessID`: the receiving process (informative for PostToPid).
    public var tgtPid: Int64
    /// Modifier-flag bitmask.
    public var flags: UInt64
    /// Cursor position.
    public var x: Int
    public var y: Int
    /// Keyboard hardware type (not which key). Key events only.
    public var kbType: Int64?
    /// Mouse delta. Mouse-move events only.
    public var dx: Int64?
    public var dy: Int64?
    /// OS event timestamp in nanoseconds (monotonic). Used only for timing statistics.
    public var ts: Int64?
    /// True when a key event is an auto-repeat from holding a key down. Key events only.
    public var autorepeat: Bool?

    public init(
        t: Int64, tap: String, type: Int, pid: Int64, state: Int64, ud: Int64,
        tgtPid: Int64, flags: UInt64, x: Int, y: Int,
        kbType: Int64? = nil, dx: Int64? = nil, dy: Int64? = nil, ts: Int64? = nil,
        autorepeat: Bool? = nil
    ) {
        self.t = t
        self.tap = tap
        self.type = type
        self.pid = pid
        self.state = state
        self.ud = ud
        self.tgtPid = tgtPid
        self.flags = flags
        self.x = x
        self.y = y
        self.kbType = kbType
        self.dx = dx
        self.dy = dy
        self.ts = ts
        self.autorepeat = autorepeat
    }
}
