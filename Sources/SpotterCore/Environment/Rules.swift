import Foundation

public enum AppCategory: String, Codable, Sendable {
    case aiAgent = "ai-agent"
    case remoteControl = "remote-control"
    case automation
    case inputRemapper = "input-remapper"
}

/// A known app or tool. Matching: bundle ID, code-signing team ID, or exact executable name.
public struct AppRule: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var category: AppCategory
    public var bundleIds: [String] = []
    public var teamIds: [String] = []
    public var executableNames: [String] = []
    public var strength: SignalStrength
    /// True only if the identifiers were observed on a real machine.
    public var verified: Bool
    public var benignCauses: [String]

    enum CodingKeys: String, CodingKey {
        case id, name, category, bundleIds, teamIds, executableNames, strength, verified, benignCauses
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(AppCategory.self, forKey: .category)
        bundleIds = try c.decodeIfPresent([String].self, forKey: .bundleIds) ?? []
        teamIds = try c.decodeIfPresent([String].self, forKey: .teamIds) ?? []
        executableNames = try c.decodeIfPresent([String].self, forKey: .executableNames) ?? []
        strength = try c.decode(SignalStrength.self, forKey: .strength)
        verified = try c.decode(Bool.self, forKey: .verified)
        benignCauses = try c.decode([String].self, forKey: .benignCauses)
    }
}

public struct SuspectDevice: Codable, Equatable, Sendable {
    public var vendorId: Int
    public var productId: Int
    public var name: String
}

public struct VirtualHIDRules: Codable, Equatable, Sendable {
    /// Virtual HID devices from these vendors are expected (Apple's own Touch Bar device, etc.).
    public var allowedVendorIds: [Int]
    public var suspectDevices: [SuspectDevice]
    /// Driver-extension bundle ID prefixes known to implement virtual input devices.
    public var driverExtensionPrefixes: [String]
}

public struct TapRules: Codable, Equatable, Sendable {
    /// Taps by processes under these path prefixes are treated as part of the OS.
    public var systemPathPrefixes: [String]
}

public struct RuleSet: Codable, Equatable, Sendable {
    public var version: Int
    public var apps: [AppRule]
    public var virtualHid: VirtualHIDRules
    public var taps: TapRules
    public var behavior: BehaviorRules

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        apps = try c.decode([AppRule].self, forKey: .apps)
        virtualHid = try c.decode(VirtualHIDRules.self, forKey: .virtualHid)
        taps = try c.decode(TapRules.self, forKey: .taps)
        behavior = try c.decodeIfPresent(BehaviorRules.self, forKey: .behavior) ?? .default
    }

    public static func load(from data: Data) throws -> RuleSet {
        try JSONDecoder().decode(RuleSet.self, from: data)
    }

    public static func builtIn() -> RuleSet {
        // The built-in JSON is validated by tests, so a failure here is a programming error.
        try! load(from: Data(DefaultRules.json.utf8))
    }
}
