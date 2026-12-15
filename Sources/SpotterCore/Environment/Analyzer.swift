import Foundation

/// Turns a snapshot plus rules into evidence signals. Pure: no OS calls, fully unit-testable.
/// Every signal carries known benign causes; none is a verdict.
public enum EnvironmentAnalyzer {
    public static let limitations: [String] = [
        "Another app's Accessibility or Screen Recording grant cannot be read without Full Disk Access, so a running agent app is reported without knowing whether it was granted control.",
        "Accessibility-API actions generate no input events, so they cannot be seen by the event tap.",
        "Input from a second machine through a hardware USB emulator is not detectable in software.",
        "Matching uses a built-in list of known apps; unknown or renamed tools are not recognised.",
        "An active event tap or virtual driver can make injected input look like hardware input.",
    ]

    public static func analyze(_ snap: EnvironmentSnapshot, rules: RuleSet) -> EnvironmentReport {
        var signals: [EnvironmentSignal] = []
        signals += appSignals(snap, rules)
        signals += vmSignals(snap)
        signals += tapSignals(snap, rules)
        signals += hidSignals(snap, rules)
        return EnvironmentReport(signals: signals, limitations: limitations)
    }

    // MARK: known apps

    private static func appSignals(_ snap: EnvironmentSnapshot, _ rules: RuleSet) -> [EnvironmentSignal] {
        var out: [EnvironmentSignal] = []
        for rule in rules.apps {
            var matched: [(ProcessEntry, String)] = []
            for p in snap.processes where p.pid != snap.ownPid {
                let exe = p.path.map { ($0 as NSString).lastPathComponent } ?? p.name
                if let b = p.bundleId, rule.bundleIds.contains(b) {
                    matched.append((p, "bundle-id"))
                } else if let exe, rule.executableNames.contains(exe) {
                    matched.append((p, "executable-name"))
                }
            }
            guard let first = matched.first else { continue }
            var evidence: [String: String] = [
                "processes": "\(matched.count)",
                "pids": matched.map { String($0.0.pid) }.prefix(8).joined(separator: ","),
                "matchedBy": first.1,
                "ruleVerified": rule.verified ? "yes" : "no (identifier not yet confirmed on a machine)",
            ]
            if let b = first.0.bundleId { evidence["bundleId"] = b }
            if let t = first.0.teamId { evidence["teamId"] = t }
            if let p = first.0.path { evidence["path"] = p }
            if !rule.teamIds.isEmpty, let t = first.0.teamId, !rule.teamIds.contains(t) {
                evidence["teamIdMismatch"] =
                    "expected \(rule.teamIds.joined(separator: "/")), found \(t) (possible look-alike)"
            }
            out.append(
                EnvironmentSignal(
                    id: "env.app.\(rule.id)", category: rule.category.rawValue,
                    observation: "\(rule.name) is running", evidence: evidence, strength: rule.strength,
                    explanation: explanation(for: rule.category), knownBenignCauses: rule.benignCauses))
        }
        return out
    }

    private static func explanation(for c: AppCategory) -> String {
        switch c {
        case .aiAgent:
            return
                "This app can operate the computer (mouse, keyboard, screen) when granted permissions and given a task. Running is not use."
        case .remoteControl:
            return
                "Remote-control software can inject input from another machine. Whether a session is active is not visible here."
        case .automation:
            return "Automation tools can synthesise input events from scripts or macros."
        case .inputRemapper:
            return "Input remappers sit between the hardware and apps and can change or create input events."
        }
    }

    // MARK: virtual machine

    private static func vmSignals(_ snap: EnvironmentSnapshot) -> [EnvironmentSignal] {
        let model = snap.hwModel ?? ""
        guard snap.hvVmmPresent == true || model.hasPrefix("VirtualMac") else { return [] }
        return [
            EnvironmentSignal(
                id: "env.vm.guest", category: "virtual-machine",
                observation: "This macOS is running inside a virtual machine",
                evidence: [
                    "hv_vmm_present": snap.hvVmmPresent.map { $0 ? "1" : "0" } ?? "unknown", "hwModel": model,
                ],
                strength: .moderate,
                explanation:
                    "Input to a guest can come from the host, which a guest-side detector cannot see.",
                knownBenignCauses: [
                    "Testing software in a VM", "Managed corporate virtual desktops", "Cloud Mac instances",
                ])
        ]
    }

    // MARK: event taps

    private static func tapSignals(_ snap: EnvironmentSnapshot, _ rules: RuleSet) -> [EnvironmentSignal] {
        let byPid = Dictionary(snap.processes.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        var listenOnly: [String] = []
        var out: [EnvironmentSignal] = []
        for t in snap.eventTaps where t.enabled && t.tappingPid != snap.ownPid {
            let proc = byPid[t.tappingPid]
            if let path = proc?.path, rules.taps.systemPathPrefixes.contains(where: { path.hasPrefix($0) }) {
                continue
            }
            let label =
                proc?.name ?? proc?.path.map { ($0 as NSString).lastPathComponent } ?? "pid \(t.tappingPid)"
            if t.isActive {
                var ev = ["pid": "\(t.tappingPid)", "location": locationName(t.location)]
                if let p = proc?.path { ev["path"] = p }
                if let b = proc?.bundleId { ev["bundleId"] = b }
                out.append(
                    EnvironmentSignal(
                        id: "env.tap.active", category: "event-tap",
                        observation: "\(label) has an active event tap (can modify or drop input events)",
                        evidence: ev, strength: .moderate,
                        explanation:
                            "An active tap can rewrite events, including the source process ID, so injected input could look like hardware input.",
                        knownBenignCauses: [
                            "Keyboard and mouse remappers", "Accessibility and assistive software",
                            "Window managers and hotkey tools",
                        ]))
            } else {
                listenOnly.append(label)
            }
        }
        if !listenOnly.isEmpty {
            out.append(
                EnvironmentSignal(
                    id: "env.tap.listen-only", category: "event-tap",
                    observation:
                        "\(listenOnly.count) other app(s) observe input events through listen-only taps",
                    evidence: ["apps": Array(Set(listenOnly)).sorted().prefix(10).joined(separator: ", ")],
                    strength: .weak,
                    explanation: "Listen-only taps cannot change input. Listed for context only.",
                    knownBenignCauses: [
                        "Hotkey utilities", "Screen recorders", "Password managers", "Input remappers",
                    ]))
        }
        return out
    }

    private static func locationName(_ l: Int) -> String {
        switch l {
        case 0: "hid"
        case 1: "session"
        case 2: "annotated-session"
        default: "location-\(l)"
        }
    }

    // MARK: virtual HID

    private static func hidSignals(_ snap: EnvironmentSnapshot, _ rules: RuleSet) -> [EnvironmentSignal] {
        var out: [EnvironmentSignal] = []
        let benign = [
            "Input remappers", "Virtual keyboards and assistive devices", "Remote-desktop and KVM software",
        ]
        for d in snap.hidDevices {
            let suspect = rules.virtualHid.suspectDevices.first {
                $0.vendorId == d.vendorId && $0.productId == d.productId
            }
            let isVirtual = d.transport == "Virtual"
            let allowed = d.vendorId.map { rules.virtualHid.allowedVendorIds.contains($0) } ?? false
            guard suspect != nil || (isVirtual && !allowed) else { continue }
            out.append(
                EnvironmentSignal(
                    id: "env.hid.virtual-device", category: "virtual-hid",
                    observation:
                        "A virtual input device is present: \(suspect?.name ?? d.product ?? "unnamed")",
                    evidence: [
                        "transport": d.transport ?? "unknown", "vendorId": d.vendorId.map(String.init) ?? "?",
                        "productId": d.productId.map(String.init) ?? "?",
                    ],
                    strength: .moderate,
                    explanation:
                        "Virtual input devices produce events that look like hardware input (source process ID 0).",
                    knownBenignCauses: benign))
        }
        for e in snap.systemExtensions where e.category.hasSuffix("driver_extension") {
            let known = rules.virtualHid.driverExtensionPrefixes.contains { e.bundleId.hasPrefix($0) }
            guard known else { continue }
            out.append(
                EnvironmentSignal(
                    id: "env.sysext.virtual-input-driver", category: "virtual-hid",
                    observation:
                        "A known virtual-input driver extension is installed: \(e.name ?? e.bundleId)",
                    evidence: [
                        "bundleId": e.bundleId, "state": e.state ?? "unknown", "teamId": e.teamId ?? "?",
                    ],
                    strength: .moderate,
                    explanation: "Such drivers can inject input that looks like hardware input.",
                    knownBenignCauses: benign))
        }
        return out
    }
}

/// Parses `systemextensionsctl list` output.
public enum SystemExtensionParser {
    public static func parse(_ text: String) -> [SystemExtensionEntry] {
        var category = ""
        var out: [SystemExtensionEntry] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(raw)
            if line.hasPrefix("--- ") {
                category = String(line.dropFirst(4).split(separator: " ").first ?? "")
                continue
            }
            let f = line.components(separatedBy: "\t")
            guard f.count >= 5, f.first(where: { $0.hasPrefix("enabled") }) == nil else { continue }
            let state = f.last.flatMap { $0.hasPrefix("[") ? String($0.dropFirst().dropLast()) : nil }
            let fields = f.filter { !$0.isEmpty && $0 != "*" }
            // fields: teamID, "bundleID (version)", name, [state]
            guard fields.count >= 3 else { continue }
            let bundleId = fields[1].components(separatedBy: " (").first ?? fields[1]
            out.append(
                SystemExtensionEntry(
                    category: category, teamId: fields[0], bundleId: bundleId,
                    name: fields.count >= 4 ? fields[2] : nil, state: state))
        }
        return out
    }
}
