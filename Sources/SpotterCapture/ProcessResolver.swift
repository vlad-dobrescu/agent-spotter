import Darwin
import Foundation
import Security
import SpotterCore

/// Resolves a PID to the app that owns it. Resolution is eager: short-lived posters
/// (osascript, helper tools) can exit within milliseconds. The cache is keyed on PID and
/// process start time so a reused PID is never mis-attributed. Not thread-safe: use from one queue.
public final class ProcessResolver {
    private var cache: [Int64: (start: UInt64, app: SourceApp)] = [:]

    public init() {}

    public func resolve(_ pid: Int64) -> SourceApp {
        let info = Self.bsdInfo(pid)
        if let cached = cache[pid] {
            // Process gone (info nil): the cached identity is the best we have.
            if info == nil || cached.start == info!.start { return cached.app }
        }
        guard let info else {
            return SourceApp(pid: pid, unresolvedReason: "process exited before it could be identified")
        }
        let app = Self.build(pid: pid, parent: info.parent)
        cache[pid] = (info.start, app)
        return app
    }

    private static func bsdInfo(_ pid: Int64) -> (start: UInt64, parent: Int64)? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(Int32(pid), PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return (info.pbi_start_tvsec &* 1_000_000 &+ info.pbi_start_tvusec, Int64(info.pbi_ppid))
    }

    private static func build(pid: Int64, parent: Int64) -> SourceApp {
        var buf = [CChar](repeating: 0, count: 4096)
        let n = proc_pidpath(Int32(pid), &buf, UInt32(buf.count))
        let path = n > 0 ? String(cString: buf) : nil
        let bundlePath = path.flatMap(outermostApp)
        let bundle = bundlePath.flatMap { Bundle(path: $0) }
        let bundleId = bundle?.bundleIdentifier
        let name =
            (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? path.map { ($0 as NSString).lastPathComponent }
        return SourceApp(
            pid: pid, parentPid: parent, executablePath: path, appBundlePath: bundlePath,
            bundleId: bundleId, name: name, teamId: teamId(pid),
            isIntermediary: Intermediaries.isIntermediary(bundleId: bundleId, executablePath: path))
    }

    /// Outermost enclosing `.app`, so `Claude.app/Contents/Helpers/app-cu-helper` resolves to Claude.app.
    public static func outermostApp(_ path: String) -> String? {
        var parts: [String] = []
        for comp in (path as NSString).pathComponents {
            parts.append(comp)
            if comp.hasSuffix(".app") { return NSString.path(withComponents: parts) }
        }
        return nil
    }

    private static func teamId(_ pid: Int64) -> String? {
        var guest: SecCode?
        let attrs = [kSecGuestAttributePid: pid] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attrs, [], &guest) == errSecSuccess, let guest else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(guest, [], &staticCode) == errSecSuccess, let staticCode else {
            return nil
        }
        var dict: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &dict) == errSecSuccess,
            let d = dict as? [String: Any]
        else { return nil }
        return d[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
