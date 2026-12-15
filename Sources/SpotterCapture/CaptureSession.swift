import Foundation
import SpotterCore

/// A consent-gated capture session. Aggregates by default; raw event export is opt-in.
public final class CaptureSession: @unchecked Sendable {
    private let tap = TapCapture()
    private let resolver = ProcessResolver()
    private let queue = DispatchQueue(label: "spotter.worker")
    private var timer: DispatchSourceTimer?
    private var builder = SummaryBuilder()
    private var seenPids = Set<Int64>()
    private var raw: FileHandle?
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private var startT: Int64 = 0

    public init(rawExportURL: URL? = nil) throws {
        if let url = rawExportURL {
            FileManager.default.createFile(atPath: url.path, contents: nil)
            raw = try FileHandle(forWritingTo: url)
        }
    }

    public func start() throws {
        startT = Int64(Date().timeIntervalSince1970 * 1000)
        builder = SummaryBuilder(startT: startT)
        try tap.start()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.05, repeating: 0.05)
        t.setEventHandler { [self] in drainOnce() }
        t.resume()
        timer = t
    }

    /// Records a gap from outside the tap (e.g. a revoked permission). Safe from any thread.
    public func recordGap(_ gap: CaptureGap) {
        queue.sync { builder.addGap(gap) }
    }

    public func stop() -> SessionSummary {
        tap.stop()
        timer?.cancel()
        return queue.sync {
            drainOnce()
            try? raw?.close()
            return builder.build(endT: Int64(Date().timeIntervalSince1970 * 1000))
        }
    }

    private func drainOnce() {
        let (events, gaps) = tap.drain()
        for g in gaps { builder.addGap(g) }
        for e in events {
            // Resolve eagerly, on first sight: short-lived posters may exit within milliseconds.
            if e.pid != 0 {
                for pid in [e.pid, e.tgtPid] where pid > 0 && !seenPids.contains(pid) {
                    seenPids.insert(pid)
                    builder.registerApp(resolver.resolve(pid))
                }
            }
            builder.add(e)
            if let raw, var line = try? encoder.encode(e) {
                line.append(UInt8(ascii: "\n"))
                try? raw.write(contentsOf: line)
            }
        }
    }
}
