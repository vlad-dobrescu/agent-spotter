/// The exact list of per-event fields this tool collects.
/// `spotter --manifest` prints it; tests fail if `EventRecord` and this list diverge.
public enum CollectionManifest {
    public struct Field: Equatable, Sendable {
        public let name: String
        public let description: String
    }

    public static let fields: [Field] = [
        .init(name: "t", description: "Wall-clock time of the event (ms since epoch)"),
        .init(name: "tap", description: "Event-tap point that observed the event"),
        .init(
            name: "type",
            description: "Event type code (mouse move, click, key down/up, scroll); not which key"),
        .init(name: "pid", description: "Source process ID of the event (0 = hardware)"),
        .init(name: "state", description: "Event source state ID (context only)"),
        .init(name: "ud", description: "Event source user data (context only)"),
        .init(name: "tgtPid", description: "Target process ID of the event"),
        .init(name: "flags", description: "Modifier-flag bitmask (shift/ctrl/opt/cmd state)"),
        .init(name: "x", description: "Cursor X position"),
        .init(name: "y", description: "Cursor Y position"),
        .init(name: "kbType", description: "Keyboard hardware type code (not which key)"),
        .init(name: "dx", description: "Mouse horizontal delta (mouse-move events)"),
        .init(name: "dy", description: "Mouse vertical delta (mouse-move events)"),
        .init(name: "ts", description: "OS event timestamp (ns), used only for timing statistics"),
        .init(
            name: "autorepeat",
            description: "Whether a key event is an auto-repeat from holding a key (not which key)"),
    ]

    /// Per-process fields resolved for NON-hardware source PIDs and their targets (not per event).
    public static let processFields: [String] = [
        "pid", "parent pid", "executable path", "enclosing .app path", "bundle id", "app name",
        "code-signing team id",
    ]

    /// What `spotter env` reads. Only matches against the rule list are reported.
    public static let environmentScan: [String] = [
        "running process list (read in memory to match known apps; only matches are reported)",
        "event taps registered by other processes", "attached input devices (vendor, product, transport)",
        "installed system extensions (names and bundle IDs)", "whether this Mac is a virtual machine",
    ]

    /// How timing is used. Timing statistics are keystroke dynamics, so they are handled conservatively.
    public static let timingPolicy =
        "Timing statistics are computed on the fly from event timestamps; raw intervals are never stored, and a report contains counts only for a flag that fired (nothing at all when nothing fired)."

    /// Things this tool never collects.
    public static let neverCollected: [String] = [
        "keycodes or characters typed", "screen contents", "clipboard", "network traffic",
        "window titles or document contents",
    ]

    public static var text: String {
        var out = "agent-spotter collects these per-event fields and nothing else:\n"
        for f in fields { out += "  \(f.name): \(f.description)\n" }
        out += "For processes that post events (non-zero source PID) and their targets it also resolves: "
        out += processFields.joined(separator: ", ") + ".\n"
        out +=
            "The environment scan (`spotter env`) reads: " + environmentScan.joined(separator: "; ") + ".\n"
        out += timingPolicy + "\n"
        out += "Never collected: " + neverCollected.joined(separator: "; ") + ".\n"
        return out
    }
}
