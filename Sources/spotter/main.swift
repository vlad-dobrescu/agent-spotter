import ArgumentParser
import Foundation
import SpotterCapture
import SpotterCore

setvbuf(stdout, nil, _IOLBF, 0)  // line-buffer so banners show when output is redirected

struct Spotter: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "spotter",
        abstract: "Detect when an AI agent, not a human, is controlling the mouse and keyboard.",
        version: "0.0.1-dev",
        subcommands: [Run.self, Report.self, Env.self, Doctor.self, Replay.self]
    )

    @Flag(help: "Print the exact list of fields collected, then exit.")
    var manifest = false

    func run() throws {
        if manifest {
            print(CollectionManifest.text, terminator: "")
        } else {
            print(Spotter.helpMessage())
        }
    }
}

struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Start a consent-gated capture session and print aggregated evidence at the end.")

    @Flag(help: "Give consent non-interactively (otherwise you are asked).")
    var consent = false

    @Option(help: "Stop after this many seconds (default: run until Ctrl-C).")
    var duration: Double?

    @Option(help: "Debug: write the raw session summary (unstable internal format) to this path.")
    var json: String?

    @Option(help: "Write the versioned evidence report (JSON, schema v1) to this path.")
    var report: String?

    @Option(help: "Write the evidence report as Markdown to this path.")
    var markdown: String?

    @Option(help: "Opt in to raw event export (JSONL, no keycodes) to this path.")
    var raw: String?

    func run() throws {
        let p = Permissions.current()
        guard p.inputMonitoring else {
            throw ValidationError(
                "Input Monitoring is not granted. Grant it to your terminal in System Settings > Privacy & Security, then re-run `spotter doctor`."
            )
        }
        print(
            """
            agent-spotter will observe mouse and keyboard events on this Mac to see which process posted them.
            It never records which keys you press. Run `spotter --manifest` for the exact fields.
            Data stays on this machine. Press Ctrl-C to stop.
            """)
        if !consent {
            print("Start capture? [y/N] ", terminator: "")
            guard let a = readLine(), a.lowercased().hasPrefix("y") else {
                print("Not started.")
                return
            }
        }
        let consentAt = Int64(Date().timeIntervalSince1970 * 1000)
        let rules = RuleSet.builtIn()
        func scan() -> EnvironmentReport {
            EnvironmentAnalyzer.analyze(EnvironmentProbe.snapshot(rules: rules), rules: rules)
        }
        let envAtStart = scan()
        let session = try CaptureSession(rawExportURL: raw.map { URL(fileURLWithPath: $0) })
        try session.start()
        print("● CAPTURING (agent-spotter is observing input events). Ctrl-C to stop.")

        let finish = {
            let summary = session.stop()
            let report = SessionReport(
                summary: summary, environmentAtStart: envAtStart, environmentAtEnd: scan())
            print("\n" + report.text, terminator: "")
            if let json, let data = try? report.jsonData() {
                try? data.write(to: URL(fileURLWithPath: json))
            }
            if self.report != nil || markdown != nil {
                let ctx = HostInfo.context(rulesetVersion: rules.version, consentAtMs: consentAt)
                if let evidence = try? EvidenceReport.build(from: report, context: ctx) {
                    if let path = self.report, let data = try? evidence.jsonData() {
                        try? data.write(to: URL(fileURLWithPath: path))
                    }
                    if let path = markdown {
                        try? Data(evidence.markdown.utf8).write(to: URL(fileURLWithPath: path))
                    }
                } else {
                    print("could not build the evidence report")
                }
            }
            Darwin.exit(0)
        }
        signal(SIGINT, SIG_IGN)
        let sig = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        sig.setEventHandler(handler: finish)
        sig.resume()
        if let duration {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: finish)
        }
        dispatchMain()
    }
}

struct Report: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Verify and render a saved evidence report (JSON from `spotter run --report`).")

    @Argument(help: "Path to an evidence report JSON file.") var path: String

    @Option(help: "Output format: markdown or json.") var format = "markdown"

    func run() throws {
        let report = try EvidenceReport.decode(Data(contentsOf: URL(fileURLWithPath: path)))
        guard report.verifyIntegrity() else {
            throw ValidationError("integrity check failed: the file was modified or is not a valid report")
        }
        if format == "json" {
            FileHandle.standardOutput.write(try report.jsonData())
            print()
        } else {
            print(report.markdown, terminator: "")
        }
    }
}

struct Env: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract:
            "One-shot environment scan: known agent and remote-control apps, VM, virtual input devices, event taps."
    )

    @Option(help: "Write the environment report as JSON to this path.")
    var json: String?

    @Option(help: "Use a custom rules file instead of the built-in list.")
    var rules: String?

    func run() throws {
        let ruleSet: RuleSet
        if let rules {
            ruleSet = try RuleSet.load(from: Data(contentsOf: URL(fileURLWithPath: rules)))
        } else {
            ruleSet = RuleSet.builtIn()
        }
        let report = EnvironmentAnalyzer.analyze(EnvironmentProbe.snapshot(rules: ruleSet), rules: ruleSet)
        print(report.text, terminator: "")
        if let json { try report.jsonData().write(to: URL(fileURLWithPath: json)) }
    }
}

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Check permissions and self-test.")
    func run() throws {
        let p = Permissions.current()
        print("Input Monitoring (needed for capture): \(p.inputMonitoring ? "granted" : "missing")")
        print("Accessibility (optional): \(p.accessibility ? "granted" : "not granted")")
        let ok = TapCapture.canCreateTap()
        print("Event tap self-test: \(ok ? "ok" : "FAILED (cannot create tap)")")
        if !ok { throw ExitCode.failure }
    }
}

struct Replay: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Summarize a recorded JSONL event file offline (processes cannot be resolved offline).")
    @Argument(help: "Path to a JSONL event file.") var path: String

    func run() throws {
        var builder = SummaryBuilder()
        for e in try JSONL.read(from: URL(fileURLWithPath: path)) { builder.add(e) }
        print(builder.build().text, terminator: "")
    }
}

Spotter.main()
