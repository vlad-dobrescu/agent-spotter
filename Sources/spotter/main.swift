import ArgumentParser
import Foundation
import SpotterCapture
import SpotterCore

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
    static let configuration = CommandConfiguration(abstract: "Start a consent-gated capture session.")
    func run() throws { throw ValidationError("not implemented yet") }
}

struct Report: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Write the evidence report for a session.")
    func run() throws { throw ValidationError("not implemented yet") }
}

struct Env: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "One-shot environment scan.")
    func run() throws { throw ValidationError("not implemented yet") }
}

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Check permissions and self-test.")
    func run() throws {
        let p = Permissions.current()
        print("Input Monitoring (needed for capture): \(p.inputMonitoring ? "granted" : "missing")")
        print("Accessibility (optional): \(p.accessibility ? "granted" : "not granted")")
    }
}

struct Replay: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Summarize a recorded JSONL event file.")
    @Argument(help: "Path to a JSONL event file.") var path: String

    func run() throws {
        let events = try JSONL.read(from: URL(fileURLWithPath: path))
        let nonZero = events.filter { $0.pid != 0 }
        print("\(events.count) events, \(nonZero.count) with a non-zero source PID")
        for pid in Set(nonZero.map(\.pid)).sorted() { print("  source pid \(pid)") }
    }
}

Spotter.main()
