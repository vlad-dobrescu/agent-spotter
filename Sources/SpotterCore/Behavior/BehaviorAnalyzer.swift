import Foundation

enum BehaviorAnalyzer {
    static func signals(_ acc: BehaviorAccumulator, stream: String, rules r: BehaviorRules)
        -> [BehavioralSignal]
    {
        let a = acc.finalized(r)
        var out: [BehavioralSignal] = []
        let keyBenign = [
            "Keyboard firmware macros (QMK/ZMK)",
            "Barcode scanners and card readers (they type as a keyboard)",
            "Text expanders and clipboard managers", "Stenography keyboards",
            "Accessibility and dictation tools",
        ]
        let mouseBenign = [
            "Apps and games that warp the cursor", "Universal Control, Sidecar and multi-display switching",
            "Screen sharing and remote desktop", "Gaming-mouse macros",
            "Mouse Keys and other accessibility features",
        ]
        if a.maxFastRun >= r.fastRunMin {
            out.append(
                BehavioralSignal(
                    id: "behavior.key.fast-run", stream: stream,
                    observation: "Sustained run of keystrokes faster than a person types",
                    evidence: ["longestRun": a.maxFastRun, "intervalBelowMs": Int(r.fastIntervalMs)],
                    strength: .moderate,
                    explanation:
                        "Consecutive key presses (auto-repeat excluded) arrived closer together than fast human typing allows.",
                    knownBenignCauses: keyBenign))
        }
        if a.maxHoldRun >= r.shortHoldRunMin {
            out.append(
                BehavioralSignal(
                    id: "behavior.key.short-hold", stream: stream,
                    observation: "Sustained run of keys released almost instantly after being pressed",
                    evidence: ["longestRun": a.maxHoldRun, "holdBelowMs": Int(r.shortHoldMs)],
                    strength: .weak,
                    explanation:
                        "Human keypresses are held for tens of milliseconds; software often releases immediately.",
                    knownBenignCauses: keyBenign))
        }
        if a.maxBurst >= r.burstKeysMin {
            out.append(
                BehavioralSignal(
                    id: "behavior.key.burst-rate", stream: stream,
                    observation: "Key-press rate above what people sustain",
                    evidence: ["keysInWindow": a.maxBurst, "windowMs": Int(r.burstWindowMs)],
                    strength: .weak,
                    explanation: "More key presses in one second than typical sustained human typing.",
                    knownBenignCauses: keyBenign))
        }
        if a.maxClickRun >= r.clickRunMin {
            out.append(
                BehavioralSignal(
                    id: "behavior.click.instant-release", stream: stream,
                    observation: "Repeated clicks released almost instantly",
                    evidence: ["longestRun": a.maxClickRun, "holdBelowMs": Int(r.clickDwellMs)],
                    strength: .weak,
                    explanation: "Human clicks are held for tens of milliseconds.",
                    knownBenignCauses: mouseBenign))
        }
        if a.jumps >= r.jumpWeakCount {
            out.append(
                BehavioralSignal(
                    id: "behavior.mouse.cursor-jumps", stream: stream,
                    observation: "The cursor repeatedly relocated across the screen in one or two events",
                    evidence: ["jumps": a.jumps, "minDistancePx": Int(r.jumpPx)],
                    strength: a.jumps >= r.jumpModerateCount ? .moderate : .weak,
                    explanation:
                        "A person moves the cursor along a path; software can place it at a target directly.",
                    knownBenignCauses: mouseBenign))
        }
        if a.straightStrokes >= r.straightWeakCount {
            out.append(
                BehavioralSignal(
                    id: "behavior.mouse.straight-strokes", stream: stream,
                    observation: "Repeated long cursor movements along an almost perfectly straight line",
                    evidence: ["strokes": a.straightStrokes, "minLengthPx": Int(r.straightMinPx)],
                    strength: a.straightStrokes >= r.straightModerateCount ? .moderate : .weak,
                    explanation:
                        "Hand-driven cursor paths curve and wobble; interpolated software paths do not.",
                    knownBenignCauses: mouseBenign))
        }
        return out
    }
}
