import Foundation
import Testing

@testable import SpotterCore

private let rules = RuleSet.builtIn()
private func snap(
    processes: [ProcessEntry] = [], taps: [EventTapEntry] = [], hid: [HIDDeviceEntry] = [],
    ext: [SystemExtensionEntry] = [], vm: Bool? = false, model: String? = "MacBookPro17,1"
) -> EnvironmentSnapshot {
    EnvironmentSnapshot(
        ownPid: 1, processes: processes, eventTaps: taps, hidDevices: hid, systemExtensions: ext,
        hvVmmPresent: vm, hwModel: model)
}

@Suite struct RulesTests {
    @Test func builtInRulesAreWellFormed() {
        #expect(!rules.apps.isEmpty)
        var ids = Set<String>()
        for r in rules.apps {
            #expect(ids.insert(r.id).inserted, "duplicate rule id \(r.id)")
            #expect(!r.benignCauses.isEmpty, "\(r.id) needs benign causes")
            #expect(!(r.bundleIds.isEmpty && r.executableNames.isEmpty), "\(r.id) has no matchers")
            if !r.verified { #expect(r.teamIds.isEmpty, "unverified rule \(r.id) must not assert team IDs") }
        }
    }
}

@Suite struct EnvironmentAnalyzerTests {
    @Test func matchesAgentAppByBundleId() {
        let p = ProcessEntry(
            pid: 50, path: "/Applications/Claude.app/Contents/MacOS/Claude",
            bundleId: "com.anthropic.claudefordesktop", name: "Claude", teamId: "Q6L2SF6YDW")
        let r = EnvironmentAnalyzer.analyze(snap(processes: [p]), rules: rules)
        let s = r.signals.first { $0.id == "env.app.claude-desktop" }
        #expect(s != nil)
        #expect(s?.category == "ai-agent")
        #expect(s?.evidence["teamIdMismatch"] == nil)
    }

    @Test func flagsTeamMismatchForLookAlike() {
        let p = ProcessEntry(
            pid: 50, path: "/x/Fake.app/Contents/MacOS/Fake",
            bundleId: "com.anthropic.claudefordesktop", name: "Fake", teamId: "EVILTEAM00")
        let r = EnvironmentAnalyzer.analyze(snap(processes: [p]), rules: rules)
        #expect(r.signals.first?.evidence["teamIdMismatch"] != nil)
    }

    @Test func matchesHelperByExecutableName() {
        let p = ProcessEntry(pid: 60, path: "/Applications/Claude.app/Contents/Helpers/app-cu-helper")
        let r = EnvironmentAnalyzer.analyze(snap(processes: [p]), rules: rules)
        #expect(r.signals.first?.evidence["matchedBy"] == "executable-name")
    }

    @Test func ignoresUnrelatedProcessesAndOwnPid() {
        let p = ProcessEntry(
            pid: 70, path: "/Applications/Safari.app/Contents/MacOS/Safari", bundleId: "com.apple.Safari")
        let own = ProcessEntry(pid: 1, path: "/x/cliclick")
        #expect(EnvironmentAnalyzer.analyze(snap(processes: [p, own]), rules: rules).signals.isEmpty)
    }

    @Test func vmDetected() {
        let a = EnvironmentAnalyzer.analyze(snap(vm: true), rules: rules)
        #expect(a.signals.contains { $0.id == "env.vm.guest" })
        let b = EnvironmentAnalyzer.analyze(snap(vm: nil, model: "VirtualMac2,1"), rules: rules)
        #expect(b.signals.contains { $0.id == "env.vm.guest" })
        #expect(EnvironmentAnalyzer.analyze(snap(), rules: rules).signals.isEmpty)
    }

    @Test func activeThirdPartyTapFlaggedSystemAndOwnIgnored() {
        let procs = [
            ProcessEntry(pid: 100, path: "/System/Library/CoreServices/Something"),
            ProcessEntry(pid: 200, path: "/Applications/Remap.app/Contents/MacOS/Remap", name: "Remap"),
            ProcessEntry(pid: 300, path: "/Applications/Rec.app/Contents/MacOS/Rec", name: "Rec"),
        ]
        let taps = [
            EventTapEntry(tappingPid: 100, location: 0, isActive: true, enabled: true),
            EventTapEntry(tappingPid: 200, location: 0, isActive: true, enabled: true),
            EventTapEntry(tappingPid: 300, location: 1, isActive: false, enabled: true),
            EventTapEntry(tappingPid: 1, location: 2, isActive: false, enabled: true),
            EventTapEntry(tappingPid: 200, location: 0, isActive: true, enabled: false),
        ]
        let r = EnvironmentAnalyzer.analyze(snap(processes: procs, taps: taps), rules: rules)
        let active = r.signals.filter { $0.id == "env.tap.active" }
        #expect(active.count == 1)
        #expect(active[0].evidence["pid"] == "200")
        let lo = r.signals.first { $0.id == "env.tap.listen-only" }
        #expect(lo?.strength == .weak)
        #expect(lo?.evidence["apps"] == "Rec")
    }

    @Test func virtualHidAppleVendorAllowedOthersFlagged() {
        let apple = HIDDeviceEntry(
            vendorId: 1452, productId: 34304, transport: "Virtual", product: "TouchBarUserDevice")
        let other = HIDDeviceEntry(vendorId: 9999, productId: 1, transport: "Virtual", product: "Mystery")
        let suspect = HIDDeviceEntry(vendorId: 5824, productId: 10203, transport: "USB", product: "x")
        let usb = HIDDeviceEntry(vendorId: 1452, productId: 833, transport: "USB", product: "Keyboard")
        let r = EnvironmentAnalyzer.analyze(snap(hid: [apple, other, suspect, usb]), rules: rules)
        #expect(r.signals.filter { $0.id == "env.hid.virtual-device" }.count == 2)
    }

    @Test func driverExtensionFlaggedCameraExtensionIgnored() {
        let kb = SystemExtensionEntry(
            category: "com.apple.system_extension.driver_extension", teamId: "G43BCU2T37",
            bundleId: "org.pqrs.Karabiner-DriverKit-VirtualHIDDevice", name: "Karabiner",
            state: "activated enabled")
        let cam = SystemExtensionEntry(
            category: "com.apple.system_extension.cmio", teamId: "2MMRE5MTB8",
            bundleId: "com.obsproject.obs-studio.mac-camera-extension", name: "OBS Virtual Camera",
            state: "activated waiting for user")
        let r = EnvironmentAnalyzer.analyze(snap(ext: [kb, cam]), rules: rules)
        #expect(r.signals.map(\.id) == ["env.sysext.virtual-input-driver"])
    }

    @Test func everySignalHasBenignCausesAndNoVerdictWords() throws {
        let procs = [
            ProcessEntry(pid: 50, bundleId: "us.zoom.xos"),
            ProcessEntry(pid: 51, bundleId: "org.hammerspoon.Hammerspoon"),
        ]
        let taps = [EventTapEntry(tappingPid: 51, location: 0, isActive: true, enabled: true)]
        let r = EnvironmentAnalyzer.analyze(snap(processes: procs, taps: taps, vm: true), rules: rules)
        #expect(r.signals.count >= 4)
        for s in r.signals { #expect(!s.knownBenignCauses.isEmpty, "\(s.id) lacks benign causes") }
        let json = String(decoding: try r.jsonData(), as: UTF8.self).lowercased()
        for w in ["verdict", "cheat", "guilty"] { #expect(!json.contains(w)) }
    }

    @Test func reportNeverContainsUnmatchedProcesses() throws {
        let noise = ProcessEntry(
            pid: 80, path: "/Applications/PrivateThing.app/Contents/MacOS/PrivateThing",
            bundleId: "com.example.private", name: "PrivateThing")
        let r = EnvironmentAnalyzer.analyze(snap(processes: [noise]), rules: rules)
        #expect(!String(decoding: try r.jsonData(), as: UTF8.self).contains("PrivateThing"))
    }
}

@Suite struct SystemExtensionParserTests {
    @Test func parsesRealOutput() {
        let text = """
            1 extension(s)
            --- com.apple.system_extension.cmio (Go to 'System Settings' to modify)
            enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
            \t*\t2MMRE5MTB8\tcom.obsproject.obs-studio.mac-camera-extension (31.1.2/16531765140)\tOBS Virtual Camera\t[activated waiting for user]
            --- com.apple.system_extension.driver_extension (enabled)
            enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
            *\t*\tG43BCU2T37\torg.pqrs.Karabiner-DriverKit-VirtualHIDDevice (1.0/1)\torg.pqrs.Karabiner-DriverKit-VirtualHIDDevice\t[activated enabled]
            """
        let e = SystemExtensionParser.parse(text)
        #expect(e.count == 2)
        #expect(e[0].category == "com.apple.system_extension.cmio")
        #expect(e[0].bundleId == "com.obsproject.obs-studio.mac-camera-extension")
        #expect(e[1].bundleId == "org.pqrs.Karabiner-DriverKit-VirtualHIDDevice")
        #expect(e[1].state == "activated enabled")
    }
}

@Suite struct SessionReportTests {
    @Test func detectsSignalsThatAppearedMidSession() {
        let early = EnvironmentAnalyzer.analyze(snap(), rules: rules)
        let tapProc = ProcessEntry(
            pid: 200, path: "/Applications/Remap.app/Contents/MacOS/Remap", name: "Remap")
        let late = EnvironmentAnalyzer.analyze(
            snap(
                processes: [tapProc],
                taps: [EventTapEntry(tappingPid: 200, location: 0, isActive: true, enabled: true)]),
            rules: rules)
        #expect(late.newSignals(since: early).map(\.id) == ["env.tap.active"])
        #expect(late.newSignals(since: late).isEmpty)
    }
}
