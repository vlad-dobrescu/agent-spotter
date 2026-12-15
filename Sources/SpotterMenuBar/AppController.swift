import AppKit
import CoreGraphics
import SpotterCapture
import SpotterCore

/// Menu-bar front end. All state transitions go through `AppStateMachine`; this class only performs
/// the effects (dialogs, capture) and renders the state (icon, menu).
final class AppController: NSObject, NSApplicationDelegate {
    private var model = AppModel(permissionOK: Permissions.current().inputMonitoring)
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var runner: SessionRunner?
    private var lastSession: (report: SessionReport, evidence: EvidenceReport)?
    private var pendingWarning: String?
    private var quitAfterReview = false
    private var pollTimer: Timer?
    private var permissionWindow: PermissionWindow?

    // MARK: lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog(
            "agent-spotter launch: inputMonitoring=%d accessibility=%d",
            Permissions.current().inputMonitoring, Permissions.current().accessibility)
        render()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.pollPermission() }
        RunLoop.main.add(t, forMode: .common)  // keeps polling while a modal dialog is up
        pollTimer = t
        if !model.permissionOK { send(.startRequested) }  // first-run onboarding
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.isCapturing {
            send(.quitRequested)
            return .terminateCancel
        }
        return .terminateNow
    }

    // MARK: state machine

    private func send(_ event: AppEvent) {
        let (next, effects) = AppStateMachine.reduce(model, event)
        model = next
        render()
        for fx in effects { perform(fx) }
        render()
    }

    private var lastProbe = Date.distantPast
    private var probeInFlight = false

    private func pollPermission() {
        permissionWindow?.refresh()
        if model.isCapturing {
            // A running process keeps its grant after revocation, so ask a fresh instance (every ~4 s).
            if Date().timeIntervalSince(lastProbe) >= 4 {
                freshProbe { [weak self] ok in self?.applyProbe(ok) }
            }
            return
        }
        let ok = Permissions.current().inputMonitoring
        if ok != model.permissionOK { send(.permissionChanged(ok)) }
    }

    private func applyProbe(_ granted: Bool) {
        if granted != model.permissionOK { send(.permissionChanged(granted)) }
    }

    /// Launches a new instance of this app that reports its own permission state, then reads the answer.
    private func freshProbe(_ done: @escaping (Bool) -> Void) {
        guard !probeInFlight else { return }
        probeInFlight = true
        lastProbe = Date()
        let out =
            NSTemporaryDirectory() + "agent-spotter-probe-\(ProcessInfo.processInfo.processIdentifier).txt"
        try? FileManager.default.removeItem(atPath: out)
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        cfg.activates = false
        cfg.addsToRecentItems = false
        cfg.arguments = ["--probe-permission", out]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: cfg) {
            [weak self] _, error in
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) {
                let text = try? String(contentsOfFile: out, encoding: .utf8)
                DispatchQueue.main.async {
                    self?.probeInFlight = false
                    // Only a definite "denied" counts; if the probe failed, keep capturing and retry.
                    if error == nil, let text { done(text == "granted") }
                }
            }
        }
    }

    private func perform(_ fx: AppEffect) {
        switch fx {
        case .showPermissionGuide: showPermissionWindow()
        case .showConsent: askConsent()
        case .startCapture: startCapture()
        case .stopCapture(let revoked): stopCapture(revoked: revoked)
        case .showReview: showReview()
        case .showWarning(let msg):
            if model.phase == .reviewing {
                pendingWarning = msg  // shown inside the review dialog
            } else {
                alert("agent-spotter", msg)
                send(.warningAcknowledged)
            }
        case .confirmQuitWhileCapturing:
            let a = NSAlert()
            a.messageText = "Capture is running"
            a.informativeText = "Stop capturing, review the result, and then quit?"
            a.addButton(withTitle: "Stop and quit")
            a.addButton(withTitle: "Keep capturing")
            NSApp.activate(ignoringOtherApps: true)
            if a.runModal() == .alertFirstButtonReturn {
                quitAfterReview = true
                send(.stopRequested)
            }
        case .quit: NSApp.terminate(nil)
        }
    }

    // MARK: effects

    private func askConsent() {
        let a = NSAlert()
        a.messageText = "Start capturing input events?"
        a.informativeText =
            "agent-spotter will observe mouse and keyboard events on this Mac to see which process generated them. It never records which keys you press. Data stays on this Mac until you choose to save a report. A red REC indicator stays in the menu bar while capture runs."
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 180))
        tv.string = CollectionManifest.text
        tv.isEditable = false
        tv.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        let scroll = NSScrollView(frame: tv.frame)
        scroll.documentView = tv
        scroll.hasVerticalScroller = true
        a.accessoryView = scroll
        a.addButton(withTitle: "Start capture")
        a.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        send(a.runModal() == .alertFirstButtonReturn ? .consentGiven : .consentDeclined)
    }

    private func startCapture() {
        do {
            let r = try SessionRunner()
            try r.start()
            runner = r
        } catch {
            runner = nil
            send(
                .captureFailed(
                    "Could not start capture: \(error). Check Input Monitoring in System Settings."))
        }
    }

    private func stopCapture(revoked: Bool) {
        guard let r = runner else { return }
        runner = nil
        let report = r.stop(revoked: revoked)
        if let evidence = try? r.evidence(report) {
            lastSession = (report, evidence)
        } else {
            lastSession = nil
        }
        send(.captureStopped)
    }

    private func showReview() {
        defer {
            pendingWarning = nil
            send(.warningAcknowledged)
            send(.reviewFinished)
            if quitAfterReview { NSApp.terminate(nil) }
        }
        guard let s = lastSession else {
            alert("agent-spotter", "The session ended, but the report could not be built.")
            return
        }
        let e = s.evidence
        var text = pendingWarning.map { $0 + "\n\n" } ?? ""
        text += "Events observed: \(e.session.events.total) "
        text +=
            "(\(e.session.events.hardwareConsistent) hardware-consistent, \(e.session.events.otherProcesses) from other processes).\n"
        if e.signals.isEmpty { text += "\nNo signals.\n" }
        for sig in e.signals.prefix(12) { text += "\n[\(sig.strength.rawValue)] \(sig.observation)" }
        if e.signals.count > 12 { text += "\n…and \(e.signals.count - 12) more (in the saved report)." }
        if !e.captureGaps.isEmpty {
            text += "\n\n\(e.captureGaps.count) capture gap(s): absence of events there is not evidence."
        }
        text += "\n\nThis is evidence, not a verdict. Nothing is saved unless you choose Save."
        let a = NSAlert()
        a.messageText = "Capture finished"
        a.informativeText = text
        a.addButton(withTitle: "Save report…")
        a.addButton(withTitle: "Discard")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { save(e) }
    }

    private func save(_ e: EvidenceReport) {
        let p = NSSavePanel()
        p.nameFieldStringValue = "agent-spotter-report.json"
        p.message = "Saves the JSON report and a Markdown copy next to it."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try e.jsonData().write(to: url)
            try Data(e.markdown.utf8).write(to: url.deletingPathExtension().appendingPathExtension("md"))
        } catch {
            alert("Could not save", "\(error)")
        }
    }

    private func showPermissionWindow() {
        if permissionWindow == nil { permissionWindow = PermissionWindow() }
        permissionWindow?.show()
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }

    // MARK: rendering

    private func render() {
        guard let button = statusItem.button else { return }
        let (symbol, tint, title): (String, NSColor?, String) =
            switch model.icon {
            case .recording: ("record.circle.fill", .systemRed, " REC")
            case .warning: ("exclamationmark.triangle.fill", .systemOrange, "")
            case .attention: ("exclamationmark.triangle", nil, "")
            case .idle: ("eye", nil, "")
            }
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "agent-spotter")
        img?.isTemplate = tint == nil
        button.image = img
        button.contentTintColor = tint
        button.title = title
        button.toolTip = model.isCapturing ? "agent-spotter is capturing input events" : "agent-spotter"
        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let m = NSMenu()
        let status =
            switch model.phase {
            case .capturing: "● Capturing: observing input events"
            case .needsPermission: "Input Monitoring is needed"
            case .awaitingConsent: "Waiting for consent…"
            case .reviewing: "Reviewing the finished session…"
            case .ready: "Ready (not capturing)"
            }
        let header = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        header.isEnabled = false
        m.addItem(header)
        if let w = model.warning {
            let wi = NSMenuItem(title: "⚠︎ " + w, action: nil, keyEquivalent: "")
            wi.isEnabled = false
            m.addItem(wi)
        }
        m.addItem(.separator())
        let start = NSMenuItem(title: "Start capture…", action: #selector(startTapped), keyEquivalent: "")
        start.target = self
        start.isEnabled = model.canStart || model.phase == .needsPermission
        m.addItem(start)
        let stop = NSMenuItem(title: "Stop capture", action: #selector(stopTapped), keyEquivalent: "")
        stop.target = self
        stop.isEnabled = model.canStop
        m.addItem(stop)
        m.addItem(.separator())
        for (title, sel) in [
            ("Permissions…", #selector(permissionsTapped)), ("What is collected…", #selector(manifestTapped)),
            ("Scan environment…", #selector(scanTapped)), ("About agent-spotter", #selector(aboutTapped)),
        ] {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            i.target = self
            m.addItem(i)
        }
        m.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(quitTapped), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)
        return m
    }

    @objc private func startTapped() {
        if probeInFlight {
            send(.startRequested)
            return
        }
        // Re-check with a fresh process first: the in-process answer can be stale after a revocation.
        freshProbe { [weak self] ok in
            guard let self else { return }
            if ok != self.model.permissionOK { self.send(.permissionChanged(ok)) }
            self.send(.startRequested)
        }
    }

    @objc private func stopTapped() { send(.stopRequested) }
    @objc private func quitTapped() { send(.quitRequested) }
    @objc private func permissionsTapped() { showPermissionWindow() }
    @objc private func manifestTapped() { alert("What agent-spotter collects", CollectionManifest.text) }
    @objc private func aboutTapped() {
        alert(
            "agent-spotter \(ToolInfo.version)",
            "Detects when software, not a human, is controlling the mouse and keyboard.\nApache-2.0. https://github.com/vlad-dobrescu/agent-spotter\n\nNote: macOS can hide menu-bar items when the bar is full; if the REC indicator is not visible, make room or stop capture."
        )
    }

    @objc private func scanTapped() {
        DispatchQueue.global().async {
            let rules = RuleSet.builtIn()
            let report = EnvironmentAnalyzer.analyze(EnvironmentProbe.snapshot(rules: rules), rules: rules)
            DispatchQueue.main.async { self.alert("Environment scan", report.text) }
        }
    }
}
