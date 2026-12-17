import Foundation

public enum HostConditionKind: String, Codable, CaseIterable, Sendable {
    case healthy
    case degraded
    case recoveryLimited
    case storagePressure
    case inferenceUnavailable
}

public struct HostCondition: Codable, Hashable, Sendable {
    public let condition: HostConditionKind
    public let affectedObjectiveID: ObjectiveID?
    public let detail: String?

    public init(
        condition: HostConditionKind,
        affectedObjectiveID: ObjectiveID? = nil,
        detail: String? = nil
    ) {
        self.condition = condition
        self.affectedObjectiveID = affectedObjectiveID
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case condition
        case affectedObjectiveID
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "HostCondition")
        self.init(
            condition: try container.decode(HostConditionKind.self, forKey: .condition),
            affectedObjectiveID: try container.decodeIfPresent(ObjectiveID.self, forKey: .affectedObjectiveID),
            detail: try container.decodeIfPresent(String.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(condition, forKey: .condition)
        try container.encodeIfPresent(affectedObjectiveID, forKey: .affectedObjectiveID)
        try container.encodeIfPresent(detail, forKey: .detail)
    }
}

public enum ChannelStatus: String, Codable, CaseIterable, Sendable {
    case available
    case degraded
    case unavailable
}

public struct ChannelCondition: Codable, Hashable, Sendable {
    public let channel: CommunicationChannel
    public let status: ChannelStatus
    public let detail: String?

    public init(channel: CommunicationChannel, status: ChannelStatus, detail: String? = nil) {
        self.channel = channel
        self.status = status
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case channel
        case status
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ChannelCondition")
        self.init(
            channel: try container.decode(CommunicationChannel.self, forKey: .channel),
            status: try container.decode(ChannelStatus.self, forKey: .status),
            detail: try container.decodeIfPresent(String.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(channel, forKey: .channel)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(detail, forKey: .detail)
    }
}

public struct ApprovalNotice: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID
    public let objectiveID: ObjectiveID?
    public let hostPosition: HostPosition
    public let isConsequential: Bool

    public init(
        approvalRequestID: ApprovalRequestID,
        objectiveID: ObjectiveID? = nil,
        hostPosition: HostPosition,
        isConsequential: Bool
    ) {
        self.approvalRequestID = approvalRequestID
        self.objectiveID = objectiveID
        self.hostPosition = hostPosition
        self.isConsequential = isConsequential
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case objectiveID
        case hostPosition
        case isConsequential
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalNotice")
        self.init(
            approvalRequestID: try container.decode(ApprovalRequestID.self, forKey: .approvalRequestID),
            objectiveID: try container.decodeIfPresent(ObjectiveID.self, forKey: .objectiveID),
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            isConsequential: try container.decode(Bool.self, forKey: .isConsequential)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(approvalRequestID, forKey: .approvalRequestID)
        try container.encodeIfPresent(objectiveID, forKey: .objectiveID)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(isConsequential, forKey: .isConsequential)
    }
}

public enum RecoveryNoticeStatus: String, Codable, CaseIterable, Sendable {
    case started
    case completed
    case parkedUncertainEffects
    case integrityFailure
}

public struct RecoveryNotice: Codable, Hashable, Sendable {
    public let status: RecoveryNoticeStatus
    public let affectedObjectiveID: ObjectiveID?
    public let detail: String?

    public init(
        status: RecoveryNoticeStatus,
        affectedObjectiveID: ObjectiveID? = nil,
        detail: String? = nil
    ) {
        self.status = status
        self.affectedObjectiveID = affectedObjectiveID
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case status
        case affectedObjectiveID
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "RecoveryNotice")
        self.init(
            status: try container.decode(RecoveryNoticeStatus.self, forKey: .status),
            affectedObjectiveID: try container.decodeIfPresent(ObjectiveID.self, forKey: .affectedObjectiveID),
            detail: try container.decodeIfPresent(String.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(affectedObjectiveID, forKey: .affectedObjectiveID)
        try container.encodeIfPresent(detail, forKey: .detail)
    }
}

/// Host management status projected to the User Application. Carries the fields of
/// `HostManagementSnapshot` in contract terms so the User Application can display real
/// Host condition without the Host exposing internal service types.
public struct HostManagementStatus: Codable, Hashable, Sendable {
    public let lifecycleMode: String
    public let controlGeneration: Int64
    public let interactionYielded: Bool
    public let hostState: String
    public let readiness: String
    public let serviceCount: Int
    public let healthyServiceCount: Int
    public let persistenceHealthy: Bool
    public let auditIntegrityHealthy: Bool
    public let auditEntryCount: Int
    public let schemaVersion: Int
    public let logLevel: String
    public let inferenceProvider: String?
    public let inferenceModel: String?
    public let inferenceEndpoint: String?
    public let modelAvailability: String?
    public let modelProbed: Bool
    public let networkingManagedInterfaces: Bool
    public let networkingConfiguredEndpoint: String?
    public let communicationMailValidationComplete: Bool
    public let communicationInboundMessagesSupported: Bool
    public let storageDatabasePresent: Bool
    public let storageDatabaseBytes: Int64?
    public let storageFreeBytes: Int64?
    public let storageTotalBytes: Int64?
    public let maintenanceCanRestoreExecution: Bool
    public let maintenanceUpdateBoundary: String
    public let detail: String?
    public let relayEnabled: Bool
    public let relayHost: String?
    public let relayPublicPort: UInt32?
    public let relayRegistrationPort: UInt32?
    public let relayUseTLS: Bool
    public let relayRegistrationState: String?

    public init(
        lifecycleMode: String,
        controlGeneration: Int64,
        interactionYielded: Bool,
        hostState: String,
        readiness: String,
        serviceCount: Int,
        healthyServiceCount: Int,
        persistenceHealthy: Bool,
        auditIntegrityHealthy: Bool,
        auditEntryCount: Int,
        schemaVersion: Int,
        logLevel: String,
        inferenceProvider: String?,
        inferenceModel: String?,
        inferenceEndpoint: String?,
        modelAvailability: String?,
        modelProbed: Bool,
        networkingManagedInterfaces: Bool,
        networkingConfiguredEndpoint: String?,
        communicationMailValidationComplete: Bool,
        communicationInboundMessagesSupported: Bool,
        storageDatabasePresent: Bool,
        storageDatabaseBytes: Int64?,
        storageFreeBytes: Int64?,
        storageTotalBytes: Int64?,
        maintenanceCanRestoreExecution: Bool,
        maintenanceUpdateBoundary: String,
        detail: String? = nil,
        relayEnabled: Bool = false,
        relayHost: String? = nil,
        relayPublicPort: UInt32? = nil,
        relayRegistrationPort: UInt32? = nil,
        relayUseTLS: Bool = false,
        relayRegistrationState: String? = nil
    ) {
        self.lifecycleMode = lifecycleMode
        self.controlGeneration = controlGeneration
        self.interactionYielded = interactionYielded
        self.hostState = hostState
        self.readiness = readiness
        self.serviceCount = serviceCount
        self.healthyServiceCount = healthyServiceCount
        self.persistenceHealthy = persistenceHealthy
        self.auditIntegrityHealthy = auditIntegrityHealthy
        self.auditEntryCount = auditEntryCount
        self.schemaVersion = schemaVersion
        self.logLevel = logLevel
        self.inferenceProvider = inferenceProvider
        self.inferenceModel = inferenceModel
        self.inferenceEndpoint = inferenceEndpoint
        self.modelAvailability = modelAvailability
        self.modelProbed = modelProbed
        self.networkingManagedInterfaces = networkingManagedInterfaces
        self.networkingConfiguredEndpoint = networkingConfiguredEndpoint
        self.communicationMailValidationComplete = communicationMailValidationComplete
        self.communicationInboundMessagesSupported = communicationInboundMessagesSupported
        self.storageDatabasePresent = storageDatabasePresent
        self.storageDatabaseBytes = storageDatabaseBytes
        self.storageFreeBytes = storageFreeBytes
        self.storageTotalBytes = storageTotalBytes
        self.maintenanceCanRestoreExecution = maintenanceCanRestoreExecution
        self.maintenanceUpdateBoundary = maintenanceUpdateBoundary
        self.detail = detail
        self.relayEnabled = relayEnabled
        self.relayHost = relayHost
        self.relayPublicPort = relayPublicPort
        self.relayRegistrationPort = relayRegistrationPort
        self.relayUseTLS = relayUseTLS
        self.relayRegistrationState = relayRegistrationState
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case lifecycleMode
        case controlGeneration
        case interactionYielded
        case hostState
        case readiness
        case serviceCount
        case healthyServiceCount
        case persistenceHealthy
        case auditIntegrityHealthy
        case auditEntryCount
        case schemaVersion
        case logLevel
        case inferenceProvider
        case inferenceModel
        case inferenceEndpoint
        case modelAvailability
        case modelProbed
        case networkingManagedInterfaces
        case networkingConfiguredEndpoint
        case communicationMailValidationComplete
        case communicationInboundMessagesSupported
        case storageDatabasePresent
        case storageDatabaseBytes
        case storageFreeBytes
        case storageTotalBytes
        case maintenanceCanRestoreExecution
        case maintenanceUpdateBoundary
        case detail
        case relayEnabled
        case relayHost
        case relayPublicPort
        case relayRegistrationPort
        case relayUseTLS
        case relayRegistrationState
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "HostManagementStatus")
        self.lifecycleMode = try container.decode(String.self, forKey: .lifecycleMode)
        self.controlGeneration = try container.decode(Int64.self, forKey: .controlGeneration)
        self.interactionYielded = try container.decode(Bool.self, forKey: .interactionYielded)
        self.hostState = try container.decode(String.self, forKey: .hostState)
        self.readiness = try container.decode(String.self, forKey: .readiness)
        self.serviceCount = try container.decode(Int.self, forKey: .serviceCount)
        self.healthyServiceCount = try container.decode(Int.self, forKey: .healthyServiceCount)
        self.persistenceHealthy = try container.decode(Bool.self, forKey: .persistenceHealthy)
        self.auditIntegrityHealthy = try container.decode(Bool.self, forKey: .auditIntegrityHealthy)
        self.auditEntryCount = try container.decode(Int.self, forKey: .auditEntryCount)
        self.schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        self.logLevel = try container.decode(String.self, forKey: .logLevel)
        self.inferenceProvider = try container.decodeIfPresent(String.self, forKey: .inferenceProvider)
        self.inferenceModel = try container.decodeIfPresent(String.self, forKey: .inferenceModel)
        self.inferenceEndpoint = try container.decodeIfPresent(String.self, forKey: .inferenceEndpoint)
        self.modelAvailability = try container.decodeIfPresent(String.self, forKey: .modelAvailability)
        self.modelProbed = try container.decode(Bool.self, forKey: .modelProbed)
        self.networkingManagedInterfaces = try container.decode(Bool.self, forKey: .networkingManagedInterfaces)
        self.networkingConfiguredEndpoint = try container.decodeIfPresent(String.self, forKey: .networkingConfiguredEndpoint)
        self.communicationMailValidationComplete = try container.decode(Bool.self, forKey: .communicationMailValidationComplete)
        self.communicationInboundMessagesSupported = try container.decode(Bool.self, forKey: .communicationInboundMessagesSupported)
        self.storageDatabasePresent = try container.decode(Bool.self, forKey: .storageDatabasePresent)
        self.storageDatabaseBytes = try container.decodeIfPresent(Int64.self, forKey: .storageDatabaseBytes)
        self.storageFreeBytes = try container.decodeIfPresent(Int64.self, forKey: .storageFreeBytes)
        self.storageTotalBytes = try container.decodeIfPresent(Int64.self, forKey: .storageTotalBytes)
        self.maintenanceCanRestoreExecution = try container.decode(Bool.self, forKey: .maintenanceCanRestoreExecution)
        self.maintenanceUpdateBoundary = try container.decode(String.self, forKey: .maintenanceUpdateBoundary)
        self.detail = try container.decodeIfPresent(String.self, forKey: .detail)
        self.relayEnabled = try container.decodeIfPresent(Bool.self, forKey: .relayEnabled) ?? false
        self.relayHost = try container.decodeIfPresent(String.self, forKey: .relayHost)
        self.relayPublicPort = try container.decodeIfPresent(UInt32.self, forKey: .relayPublicPort)
        self.relayRegistrationPort = try container.decodeIfPresent(UInt32.self, forKey: .relayRegistrationPort)
        self.relayUseTLS = try container.decodeIfPresent(Bool.self, forKey: .relayUseTLS) ?? false
        self.relayRegistrationState = try container.decodeIfPresent(String.self, forKey: .relayRegistrationState)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lifecycleMode, forKey: .lifecycleMode)
        try container.encode(controlGeneration, forKey: .controlGeneration)
        try container.encode(interactionYielded, forKey: .interactionYielded)
        try container.encode(hostState, forKey: .hostState)
        try container.encode(readiness, forKey: .readiness)
        try container.encode(serviceCount, forKey: .serviceCount)
        try container.encode(healthyServiceCount, forKey: .healthyServiceCount)
        try container.encode(persistenceHealthy, forKey: .persistenceHealthy)
        try container.encode(auditIntegrityHealthy, forKey: .auditIntegrityHealthy)
        try container.encode(auditEntryCount, forKey: .auditEntryCount)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(logLevel, forKey: .logLevel)
        try container.encodeIfPresent(inferenceProvider, forKey: .inferenceProvider)
        try container.encodeIfPresent(inferenceModel, forKey: .inferenceModel)
        try container.encodeIfPresent(inferenceEndpoint, forKey: .inferenceEndpoint)
        try container.encodeIfPresent(modelAvailability, forKey: .modelAvailability)
        try container.encode(modelProbed, forKey: .modelProbed)
        try container.encode(networkingManagedInterfaces, forKey: .networkingManagedInterfaces)
        try container.encodeIfPresent(networkingConfiguredEndpoint, forKey: .networkingConfiguredEndpoint)
        try container.encode(communicationMailValidationComplete, forKey: .communicationMailValidationComplete)
        try container.encode(communicationInboundMessagesSupported, forKey: .communicationInboundMessagesSupported)
        try container.encode(storageDatabasePresent, forKey: .storageDatabasePresent)
        try container.encodeIfPresent(storageDatabaseBytes, forKey: .storageDatabaseBytes)
        try container.encodeIfPresent(storageFreeBytes, forKey: .storageFreeBytes)
        try container.encodeIfPresent(storageTotalBytes, forKey: .storageTotalBytes)
        try container.encode(maintenanceCanRestoreExecution, forKey: .maintenanceCanRestoreExecution)
        try container.encode(maintenanceUpdateBoundary, forKey: .maintenanceUpdateBoundary)
        try container.encodeIfPresent(detail, forKey: .detail)
        try container.encode(relayEnabled, forKey: .relayEnabled)
        try container.encodeIfPresent(relayHost, forKey: .relayHost)
        try container.encodeIfPresent(relayPublicPort, forKey: .relayPublicPort)
        try container.encodeIfPresent(relayRegistrationPort, forKey: .relayRegistrationPort)
        try container.encode(relayUseTLS, forKey: .relayUseTLS)
        try container.encodeIfPresent(relayRegistrationState, forKey: .relayRegistrationState)
    }
}

public enum EventPayload: Codable, Hashable, Sendable {
    case projectionChanged(ProjectionChange)
    case hostCondition(HostCondition)
    case channelCondition(ChannelCondition)
    case approvalAvailable(ApprovalNotice)
    case approvalStateChanged(ApprovalStateUpdate)
    case recoveryNotice(RecoveryNotice)
    /// Host-authored publication of actual conversation text for an owner Client.
    case conversationMessageContent(ConversationMessageContent)

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case kind
        case value
    }

    private enum Kind: String, Codable, Sendable {
        case projectionChanged
        case hostCondition
        case channelCondition
        case approvalAvailable
        case approvalStateChanged
        case recoveryNotice
        case conversationMessageContent
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "EventPayload")
        switch try container.decode(Kind.self, forKey: .kind) {
        case .projectionChanged:
            self = .projectionChanged(try container.decode(ProjectionChange.self, forKey: .value))
        case .hostCondition:
            self = .hostCondition(try container.decode(HostCondition.self, forKey: .value))
        case .channelCondition:
            self = .channelCondition(try container.decode(ChannelCondition.self, forKey: .value))
        case .approvalAvailable:
            self = .approvalAvailable(try container.decode(ApprovalNotice.self, forKey: .value))
        case .approvalStateChanged:
            self = .approvalStateChanged(try container.decode(ApprovalStateUpdate.self, forKey: .value))
        case .recoveryNotice:
            self = .recoveryNotice(try container.decode(RecoveryNotice.self, forKey: .value))
        case .conversationMessageContent:
            self = .conversationMessageContent(
                try container.decode(ConversationMessageContent.self, forKey: .value)
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .projectionChanged(value):
            try container.encode(Kind.projectionChanged, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .hostCondition(value):
            try container.encode(Kind.hostCondition, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .channelCondition(value):
            try container.encode(Kind.channelCondition, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .approvalAvailable(value):
            try container.encode(Kind.approvalAvailable, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .approvalStateChanged(value):
            try container.encode(Kind.approvalStateChanged, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .recoveryNotice(value):
            try container.encode(Kind.recoveryNotice, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .conversationMessageContent(value):
            try container.encode(Kind.conversationMessageContent, forKey: .kind)
            try container.encode(value, forKey: .value)
        }
    }
}
