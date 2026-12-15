import Foundation

/// Streaming timing/shape counters for ONE source stream. Retains no events and no interval history:
/// only a few last-seen values and counters (timing is keystroke dynamics, so it is kept minimal).
struct BehaviorAccumulator: Sendable {
    // Keyboard
    private var lastKbWasDown = false
    private var downsSinceUp = 0
    private var pendingDownNs: Int64 = 0
    private var prevDownNs: Int64?
    private var fastRun = 0
    private(set) var maxFastRun = 0
    private var holdRun = 0
    private(set) var maxHoldRun = 0
    private var recentDowns: [Int64] = []
    private(set) var maxBurst = 0
    // Clicks
    private var clickDownNs: Int64?
    private var clickRun = 0
    private(set) var maxClickRun = 0
    private(set) var clicks = 0
    // Mouse strokes
    private struct Stroke {
        var startX: Double, startY: Double, lastX: Double, lastY: Double
        var path = 0.0
        var events = 1
        var entryJump = 0.0
    }
    private var stroke: Stroke?
    private var lastMouseNs: Int64?
    private(set) var jumps = 0
    private(set) var straightStrokes = 0

    mutating func add(_ e: EventRecord, rules r: BehaviorRules) {
        let ns = e.ts ?? e.t &* 1_000_000
        switch e.type {
        case 10: keyDown(ns, autorepeat: e.autorepeat ?? false, r)
        case 11: keyUp(ns, autorepeat: e.autorepeat ?? false, r)
        case 5, 6, 7, 27: position(ns, Double(e.x), Double(e.y), r)
        case 1, 3, 25:
            clickDownNs = ns
            position(ns, Double(e.x), Double(e.y), r)
        case 2, 4, 26: clickUp(ns, r)
        default: break  // flagsChanged, scroll and others are not used
        }
    }

    // MARK: keyboard

    private mutating func keyDown(_ ns: Int64, autorepeat: Bool, _ r: BehaviorRules) {
        if autorepeat { return }  // holding a key is regular by design; ignore it entirely
        if let p = prevDownNs {
            let ms = Double(ns - p) / 1e6
            if ms < r.fastIntervalMs {
                fastRun += 1
                maxFastRun = max(maxFastRun, fastRun)
            } else {
                fastRun = 0
            }
        }
        prevDownNs = ns
        pendingDownNs = ns
        downsSinceUp += 1
        lastKbWasDown = true
        let cutoff = ns - Int64(r.burstWindowMs * 1e6)
        recentDowns.removeAll { $0 < cutoff }
        recentDowns.append(ns)
        if recentDowns.count > 128 { recentDowns.removeFirst(recentDowns.count - 128) }
        maxBurst = max(maxBurst, recentDowns.count)
    }

    private mutating func keyUp(_ ns: Int64, autorepeat: Bool, _ r: BehaviorRules) {
        defer {
            downsSinceUp = 0
            lastKbWasDown = false
        }
        // Pair only an isolated down immediately followed by its up: with overlapping (rollover)
        // typing we cannot tell which key an up belongs to without keycodes, so we skip it.
        guard lastKbWasDown, downsSinceUp == 1 else { return }
        let ms = Double(ns - pendingDownNs) / 1e6
        if ms < r.shortHoldMs {
            holdRun += 1
            maxHoldRun = max(maxHoldRun, holdRun)
        } else {
            holdRun = 0
        }
    }

    // MARK: clicks

    private mutating func clickUp(_ ns: Int64, _ r: BehaviorRules) {
        guard let d = clickDownNs else { return }
        clickDownNs = nil
        clicks += 1
        if Double(ns - d) / 1e6 < r.clickDwellMs {
            clickRun += 1
            maxClickRun = max(maxClickRun, clickRun)
        } else {
            clickRun = 0
        }
    }

    // MARK: mouse

    private mutating func position(_ ns: Int64, _ x: Double, _ y: Double, _ r: BehaviorRules) {
        defer { lastMouseNs = ns }
        guard let last = lastMouseNs, var s = stroke else {
            stroke = Stroke(startX: x, startY: y, lastX: x, lastY: y)
            return
        }
        let gapMs = Double(ns - last) / 1e6
        let dist = hypot(x - s.lastX, y - s.lastY)
        if dist > r.jumpPx || gapMs > r.strokeGapMs {
            endStroke(s, r)
            stroke = Stroke(startX: x, startY: y, lastX: x, lastY: y, entryJump: dist > r.jumpPx ? dist : 0)
            return
        }
        s.path += dist
        s.events += 1
        s.lastX = x
        s.lastY = y
        stroke = s
    }

    private mutating func endStroke(_ s: Stroke, _ r: BehaviorRules) {
        if s.entryJump > r.jumpPx && s.events <= r.jumpMaxEvents { jumps += 1 }
        let disp = hypot(s.lastX - s.startX, s.lastY - s.startY)
        if s.events >= r.straightMinEvents && disp >= r.straightMinPx && s.path > 0
            && disp / s.path >= r.straightness
        {
            straightStrokes += 1
        }
    }

    /// Counters including the stroke still open.
    func finalized(_ r: BehaviorRules) -> BehaviorAccumulator {
        var a = self
        if let s = a.stroke { a.endStroke(s, r) }
        return a
    }
}
