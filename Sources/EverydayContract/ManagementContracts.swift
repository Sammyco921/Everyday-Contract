import Foundation

/// Request to inspect one paired device by identity.
public struct DeviceDetailRequest: Codable, Hashable, Sendable {
    public let deviceID: RemoteDeviceID

    public init(deviceID: RemoteDeviceID) {
        self.deviceID = deviceID
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case deviceID
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceDetailRequest")
        self.init(deviceID: try container.decode(RemoteDeviceID.self, forKey: .deviceID))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(deviceID, forKey: .deviceID)
    }
}

/// Authoritative paired-device summary as recorded by the Host.
public struct DeviceManagementSummary: Codable, Hashable, Sendable {
    public let deviceID: RemoteDeviceID
    public let displayName: String
    public let pairedAt: Date
    public let isRevoked: Bool

    public init(deviceID: RemoteDeviceID, displayName: String, pairedAt: Date, isRevoked: Bool) {
        self.deviceID = deviceID
        self.displayName = displayName
        self.pairedAt = pairedAt
        self.isRevoked = isRevoked
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case deviceID
        case displayName
        case pairedAt
        case isRevoked
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceManagementSummary")
        self.init(
            deviceID: try container.decode(RemoteDeviceID.self, forKey: .deviceID),
            displayName: try container.decode(String.self, forKey: .displayName),
            pairedAt: try container.decode(Date.self, forKey: .pairedAt),
            isRevoked: try container.decode(Bool.self, forKey: .isRevoked)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(deviceID, forKey: .deviceID)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(pairedAt, forKey: .pairedAt)
        try container.encode(isRevoked, forKey: .isRevoked)
    }
}

/// Result of the device-list management query: every paired device
/// identity the Host holds, including revoked ones (flagged).
public struct DeviceList: Codable, Hashable, Sendable {
    public let devices: [DeviceManagementSummary]

    public init(devices: [DeviceManagementSummary]) {
        self.devices = devices
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case devices
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceList")
        self.init(devices: try container.decode([DeviceManagementSummary].self, forKey: .devices))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(devices, forKey: .devices)
    }
}

/// Result of the device-detail management query.
public struct DeviceDetail: Codable, Hashable, Sendable {
    public let summary: DeviceManagementSummary
    /// True when the Host holds a live (non-revoked, unexpired) session
    /// record for this device. Transport liveness is not claimed.
    public let hasActiveSession: Bool

    public init(summary: DeviceManagementSummary, hasActiveSession: Bool) {
        self.summary = summary
        self.hasActiveSession = hasActiveSession
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case summary
        case hasActiveSession
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceDetail")
        self.init(
            summary: try container.decode(DeviceManagementSummary.self, forKey: .summary),
            hasActiveSession: try container.decode(Bool.self, forKey: .hasActiveSession)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(summary, forKey: .summary)
        try container.encode(hasActiveSession, forKey: .hasActiveSession)
    }
}

/// Command payload for `CommandKind.revokeDevice`. Revocation is
/// naturally idempotent: revoking an already-revoked device succeeds
/// and reports `wasRevoked == true`.
public struct DeviceRevocationRequest: Codable, Hashable, Sendable {
    public let deviceID: RemoteDeviceID

    public init(deviceID: RemoteDeviceID) {
        self.deviceID = deviceID
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case deviceID
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceRevocationRequest")
        self.init(deviceID: try container.decode(RemoteDeviceID.self, forKey: .deviceID))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(deviceID, forKey: .deviceID)
    }
}

/// Typed result of a device revocation. `isRevoked` is the Host's
/// confirmed post-state; `wasRevoked` distinguishes first revocation
/// from an idempotent replay.
public struct DeviceRevocationResult: Codable, Hashable, Sendable {
    public let deviceID: RemoteDeviceID
    public let wasRevoked: Bool
    public let isRevoked: Bool

    public init(deviceID: RemoteDeviceID, wasRevoked: Bool, isRevoked: Bool) {
        self.deviceID = deviceID
        self.wasRevoked = wasRevoked
        self.isRevoked = isRevoked
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case deviceID
        case wasRevoked
        case isRevoked
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "DeviceRevocationResult")
        self.init(
            deviceID: try container.decode(RemoteDeviceID.self, forKey: .deviceID),
            wasRevoked: try container.decode(Bool.self, forKey: .wasRevoked),
            isRevoked: try container.decode(Bool.self, forKey: .isRevoked)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(deviceID, forKey: .deviceID)
        try container.encode(wasRevoked, forKey: .wasRevoked)
        try container.encode(isRevoked, forKey: .isRevoked)
    }
}

/// One installed-model inventory entry. The three states are kept
/// distinct: *available* = installed (present in this list),
/// *loaded* = resident in the inference runtime right now,
/// *active* = the model the Host is configured to serve with.
public struct ModelInventoryEntry: Codable, Hashable, Sendable {
    public let modelID: String
    public let digest: String?
    public let family: String?
    public let parameterSize: String?
    public let quantizationLevel: String?
    public let advertisedContextLength: UInt32?
    public let supportsToolCalling: Bool?
    public let isLoaded: Bool
    public let isActive: Bool

    public init(
        modelID: String,
        digest: String? = nil,
        family: String? = nil,
        parameterSize: String? = nil,
        quantizationLevel: String? = nil,
        advertisedContextLength: UInt32? = nil,
        supportsToolCalling: Bool? = nil,
        isLoaded: Bool,
        isActive: Bool
    ) {
        self.modelID = modelID
        self.digest = digest
        self.family = family
        self.parameterSize = parameterSize
        self.quantizationLevel = quantizationLevel
        self.advertisedContextLength = advertisedContextLength
        self.supportsToolCalling = supportsToolCalling
        self.isLoaded = isLoaded
        self.isActive = isActive
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case modelID
        case digest
        case family
        case parameterSize
        case quantizationLevel
        case advertisedContextLength
        case supportsToolCalling
        case isLoaded
        case isActive
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ModelInventoryEntry")
        self.init(
            modelID: try container.decode(String.self, forKey: .modelID),
            digest: try container.decodeIfPresent(String.self, forKey: .digest),
            family: try container.decodeIfPresent(String.self, forKey: .family),
            parameterSize: try container.decodeIfPresent(String.self, forKey: .parameterSize),
            quantizationLevel: try container.decodeIfPresent(String.self, forKey: .quantizationLevel),
            advertisedContextLength: try container.decodeIfPresent(UInt32.self, forKey: .advertisedContextLength),
            supportsToolCalling: try container.decodeIfPresent(Bool.self, forKey: .supportsToolCalling),
            isLoaded: try container.decode(Bool.self, forKey: .isLoaded),
            isActive: try container.decode(Bool.self, forKey: .isActive)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(modelID, forKey: .modelID)
        try container.encodeIfPresent(digest, forKey: .digest)
        try container.encodeIfPresent(family, forKey: .family)
        try container.encodeIfPresent(parameterSize, forKey: .parameterSize)
        try container.encodeIfPresent(quantizationLevel, forKey: .quantizationLevel)
        try container.encodeIfPresent(advertisedContextLength, forKey: .advertisedContextLength)
        try container.encodeIfPresent(supportsToolCalling, forKey: .supportsToolCalling)
        try container.encode(isLoaded, forKey: .isLoaded)
        try container.encode(isActive, forKey: .isActive)
    }
}

/// Result of the model-inventory management query (read-only).
/// `detail` carries a fixed-vocabulary explanation when inventory is
/// unavailable (e.g. inference not configured); models is then empty.
public struct ModelInventory: Codable, Hashable, Sendable {
    public let models: [ModelInventoryEntry]
    public let activeModelID: String?
    public let detail: String?

    public init(models: [ModelInventoryEntry], activeModelID: String? = nil, detail: String? = nil) {
        self.models = models
        self.activeModelID = activeModelID
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case models
        case activeModelID
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ModelInventory")
        self.init(
            models: try container.decode([ModelInventoryEntry].self, forKey: .models),
            activeModelID: try container.decodeIfPresent(String.self, forKey: .activeModelID),
            detail: try container.decodeIfPresent(String.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(models, forKey: .models)
        try container.encodeIfPresent(activeModelID, forKey: .activeModelID)
        try container.encodeIfPresent(detail, forKey: .detail)
    }
}
