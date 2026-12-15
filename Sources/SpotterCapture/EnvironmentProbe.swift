import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.hid
import SpotterCore

/// Gathers raw environment facts for `EnvironmentAnalyzer`. macOS-only; nothing here needs a permission
/// beyond what the OS allows any user process to read.
public enum EnvironmentProbe {
    public static func snapshot(rules: RuleSet) -> EnvironmentSnapshot {
        EnvironmentSnapshot(
            ownPid: Int64(getpid()), processes: processes(rules: rules), eventTaps: eventTaps(),
            hidDevices: hidDevices(), systemExtensions: systemExtensions(),
            hvVmmPresent: sysctlInt("kern.hv_vmm_present").map { $0 != 0 }, hwModel: sysctlString("hw.model"))
    }

    // MARK: processes

    static func processes(rules: RuleSet) -> [ProcessEntry] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(count) + 32)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        let resolver = ProcessResolver()
        var bundleCache: [String: (id: String?, name: String?)] = [:]
        let wantedBundles = Set(rules.apps.flatMap(\.bundleIds))
        let wantedExes = Set(rules.apps.flatMap(\.executableNames))
        var out: [ProcessEntry] = []
        for pid in pids.prefix(Int(n)) where pid > 0 {
            var buf = [CChar](repeating: 0, count: 4096)
            guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { continue }
            let path = String(cString: buf)
            var bundleId: String?
            var name: String? = (path as NSString).lastPathComponent
            if let app = ProcessResolver.outermostApp(path) {
                if bundleCache[app] == nil {
                    let b = Bundle(path: app)
                    bundleCache[app] = (
                        b?.bundleIdentifier,
                        (b?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                            ?? (b?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    )
                }
                bundleId = bundleCache[app]?.id
                name = bundleCache[app]?.name ?? name
            }
            var teamId: String?
            let exe = (path as NSString).lastPathComponent
            // Code-signing lookups are slow: do them only for processes that match a rule.
            if (bundleId.map(wantedBundles.contains) ?? false) || wantedExes.contains(exe) {
                teamId = resolver.resolve(Int64(pid)).teamId
            }
            out.append(
                ProcessEntry(pid: Int64(pid), path: path, bundleId: bundleId, name: name, teamId: teamId))
        }
        return out
    }

    // MARK: event taps

    static func eventTaps() -> [EventTapEntry] {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else { return [] }
        var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
        guard CGGetEventTapList(count, &list, &count) == .success else { return [] }
        return list.prefix(Int(count)).map {
            EventTapEntry(
                tappingPid: Int64($0.tappingProcess), location: Int($0.tapPoint.rawValue),
                isActive: $0.options == .defaultTap, enabled: $0.enabled)
        }
    }

    // MARK: HID devices

    static func hidDevices() -> [HIDDeviceEntry] {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(mgr, nil)
        let devices = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>) ?? []
        func str(_ d: IOHIDDevice, _ k: String) -> String? {
            IOHIDDeviceGetProperty(d, k as CFString) as? String
        }
        func int(_ d: IOHIDDevice, _ k: String) -> Int? {
            (IOHIDDeviceGetProperty(d, k as CFString) as? NSNumber)?.intValue
        }
        var seen = Set<String>()
        var out: [HIDDeviceEntry] = []
        for d in devices {
            let e = HIDDeviceEntry(
                vendorId: int(d, kIOHIDVendorIDKey), productId: int(d, kIOHIDProductIDKey),
                transport: str(d, kIOHIDTransportKey), product: str(d, kIOHIDProductKey))
            let key = "\(e.transport ?? "")|\(e.vendorId ?? -1)|\(e.productId ?? -1)|\(e.product ?? "")"
            if seen.insert(key).inserted { out.append(e) }
        }
        return out
    }

    // MARK: system extensions

    static func systemExtensions() -> [SystemExtensionEntry] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/systemextensionsctl")
        p.arguments = ["list"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return SystemExtensionParser.parse(String(decoding: data, as: UTF8.self))
    }

    // MARK: sysctl

    static func sysctlInt(_ name: String) -> Int32? {
        var v: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &v, &size, nil, 0) == 0 ? v : nil
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
}
