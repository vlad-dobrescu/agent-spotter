import Foundation

@testable import SpotterCore

/// Deterministic generators for behavior tests. These are MODELS of human and scripted input, not
/// recordings: no real person's timing is committed to the repository.
struct SplitMix64 {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func normal() -> Double {
        let u1 = max(uniform(), 1e-12)
        let u2 = uniform()
        return sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }
    mutating func logNormal(median: Double, sigma: Double) -> Double { median * exp(sigma * normal()) }
}

struct Stream {
    var events: [EventRecord] = []
    var clockMs = 1_000_000.0
    var x = 500.0, y = 400.0
    var pid: Int64
    var rng: SplitMix64

    init(pid: Int64 = 0, seed: UInt64) {
        self.pid = pid
        self.rng = SplitMix64(state: seed)
    }

    mutating func emit(_ type: Int, autorepeat: Bool? = nil) {
        let ns = Int64(clockMs * 1e6)
        events.append(
            EventRecord(
                t: Int64(clockMs), tap: "annotated", type: type, pid: pid, state: 1, ud: 0, tgtPid: 99,
                flags: 0, x: Int(x.rounded()), y: Int(y.rounded()), ts: ns, autorepeat: autorepeat))
    }

    mutating func wait(_ ms: Double) { clockMs += ms }

    // MARK: keyboard

    /// Person-like typing: log-normal gaps, 60-130 ms holds, 25% rollover, plus one held key (auto-repeat).
    mutating func humanTyping(keys: Int) {
        for i in 0..<keys {
            wait(rng.logNormal(median: 170, sigma: 0.45))
            emit(10, autorepeat: false)
            let hold = rng.logNormal(median: 90, sigma: 0.3)
            if rng.uniform() < 0.25 {  // rollover: next key goes down before this one comes up
                wait(hold * 0.5)
                emit(10, autorepeat: false)
                wait(hold * 0.6)
                emit(11, autorepeat: false)
                wait(hold * 0.3)
                emit(11, autorepeat: false)
            } else {
                wait(hold)
                emit(11, autorepeat: false)
            }
            if i == keys / 2 { heldKey(seconds: 2) }
        }
    }

    /// Holding a key: one down, then repeats every ~33 ms (after a 450 ms delay), then up.
    mutating func heldKey(seconds: Double) {
        wait(300)
        emit(10, autorepeat: false)
        wait(450)
        var t = 0.0
        while t < seconds * 1000 {
            emit(10, autorepeat: true)
            wait(33)
            t += 33
        }
        emit(11, autorepeat: false)
    }

    /// Software typing: fixed fast gaps and near-instant release, like an agent posting key events.
    mutating func scriptedTyping(keys: Int, gapMs: Double = 20, holdMs: Double = 10) {
        for _ in 0..<keys {
            emit(10, autorepeat: false)
            wait(holdMs)
            emit(11, autorepeat: false)
            wait(gapMs - holdMs)
        }
    }

    // MARK: mouse

    /// Curved, bell-shaped-speed stroke with small tremor at 125 Hz.
    mutating func humanStroke(to tx: Double, _ ty: Double) {
        let sx = x
        let sy = y
        let dx = tx - sx
        let dy = ty - sy
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len
        let bend = rng.normal() * 0.12 * len
        let steps = max(8, Int(len / 14))
        for i in 1...steps {
            let u = Double(i) / Double(steps)
            let ease = u * u * (3 - 2 * u)
            let off = sin(.pi * ease) * bend
            x = sx + dx * ease + nx * off + rng.normal() * 0.7
            y = sy + dy * ease + ny * off + rng.normal() * 0.7
            wait(8 + rng.uniform() * 1.5)
            emit(5)
        }
    }

    mutating func humanClick() {
        wait(rng.logNormal(median: 140, sigma: 0.3))
        emit(1)
        wait(rng.logNormal(median: 90, sigma: 0.25))
        emit(2)
    }

    /// Software stroke: constant-speed linear interpolation.
    mutating func scriptedStroke(to tx: Double, _ ty: Double) {
        let sx = x
        let sy = y
        let steps = max(12, Int(hypot(tx - sx, ty - sy) / 14))
        for i in 1...steps {
            let u = Double(i) / Double(steps)
            x = sx + (tx - sx) * u
            y = sy + (ty - sy) * u
            wait(8)
            emit(5)
        }
    }

    /// Software click: cursor appears at the target in one event, click released at once.
    mutating func teleportClick(to tx: Double, _ ty: Double) {
        wait(400)
        x = tx
        y = ty
        emit(5)
        wait(5)
        emit(1)
        wait(1)
        emit(2)
        wait(600)  // agents pause between actions
    }
}
