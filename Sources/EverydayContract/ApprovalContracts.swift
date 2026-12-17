import CryptoKit
import Foundation

// These types are additive. Contract 1.2.0's four-field `ApprovalNotice`, `.approvals` projection,
// and bare `submitApprovalDecision` command remain unchanged. The Host still owns binding creation,
// authentication, authorization, decisions, persistence, and publication; these values only describe
// Host-authoritative facts and typed Client intent.

public enum ApprovalBindingVersion: String, Codable, CaseIterable, Sendable {
    case v1
}

public enum ApprovalLifecycleStatus: String, Codable, CaseIterable, Sendable {
    case pending
    case approved
    case rejected
    case expired
    case invalidated
    case consumed
}

public enum ApprovalDecisionKind: String, Codable, CaseIterable, Sendable {
    case approve
    case reject
}

public enum ApprovalDecisionStatus: String, Codable, CaseIterable, Sendable {
    case committed
    case duplicate
    case conflict
    case invalidRequest
    case unauthorized
    case expired
    case invalidated
    case bindingMismatch
    case unavailable
}

public enum ApprovalStateChangeKind: String, Codable, CaseIterable, Sendable {
    case requestCreated
    case decisionCommitted
    case invalidated
    case expired
    case consumed
}

public enum ApprovalActionIDKind: ContractIdentifierKind {
    public static let displayName = "approval action identifier"
}
public enum ApprovalOperationIDKind: ContractIdentifierKind {
    public static let displayName = "approval operation identifier"
}
public enum ApprovalArtifactIDKind: ContractIdentifierKind {
    public static let displayName = "approval artifact identifier"
}
public enum ApprovalApplicationIDKind: ContractIdentifierKind {
    public static let displayName = "approval application identifier"
}
public enum ApprovalAccountIDKind: ContractIdentifierKind {
    public static let displayName = "approval account identifier"
}
public enum ApprovalCapabilityIDKind: ContractIdentifierKind {
    public static let displayName = "approval capability identifier"
}
public enum ApprovalTargetKind: ContractIdentifierKind {
    public static let displayName = "approval target"
}
public enum ApprovalDecisionIDKind: ContractIdentifierKind {
    public static let displayName = "approval decision identifier"
}

public typealias ApprovalActionID = ContractIdentifier<ApprovalActionIDKind>
public typealias ApprovalOperationID = ContractIdentifier<ApprovalOperationIDKind>
public typealias ApprovalArtifactID = ContractIdentifier<ApprovalArtifactIDKind>
public typealias ApprovalApplicationID = ContractIdentifier<ApprovalApplicationIDKind>
public typealias ApprovalAccountID = ContractIdentifier<ApprovalAccountIDKind>
public typealias ApprovalCapabilityID = ContractIdentifier<ApprovalCapabilityIDKind>
public typealias ApprovalTarget = ContractIdentifier<ApprovalTargetKind>
public typealias ApprovalDecisionID = ContractIdentifier<ApprovalDecisionIDKind>

public struct ApprovalDigest: Codable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init?(_ rawValue: String) {
        guard rawValue.utf8.count == 64,
              rawValue.unicodeScalars.allSatisfy({ scalar in
                  (scalar.value >= 48 && scalar.value <= 57) ||
                  (scalar.value >= 97 && scalar.value <= 102)
              }) else {
            return nil
        }
        self.rawValue = rawValue
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        guard let digest = Self(value) else {
            throw ContractDecodingError.invalidIdentifier(type: "SHA-256 digest")
        }
        self = digest
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }
}

public struct ApprovalActionDescriptor: Codable, Hashable, Sendable {
    public let actionID: ApprovalActionID
    public let actionVersion: UInt64
    public let capability: ApprovalCapabilityID
    public let target: ApprovalTarget
    public let normalizedParameters: [String: JSONValue]

    public init(
        actionID: ApprovalActionID,
        actionVersion: UInt64,
        capability: ApprovalCapabilityID,
        target: ApprovalTarget,
        normalizedParameters: [String: JSONValue]
    ) {
        self.actionID = actionID
        self.actionVersion = actionVersion
        self.capability = capability
        self.target = target
        self.normalizedParameters = normalizedParameters
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case actionID
        case actionVersion
        case capability
        case target
        case normalizedParameters
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalActionDescriptor"
        )
        self.init(
            actionID: try container.decode(ApprovalActionID.self, forKey: .actionID),
            actionVersion: try container.decode(UInt64.self, forKey: .actionVersion),
            capability: try container.decode(ApprovalCapabilityID.self, forKey: .capability),
            target: try container.decode(ApprovalTarget.self, forKey: .target),
            normalizedParameters: try container.decode(
                [String: JSONValue].self,
                forKey: .normalizedParameters
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(actionID, forKey: .actionID)
        try container.encode(actionVersion, forKey: .actionVersion)
        try container.encode(capability, forKey: .capability)
        try container.encode(target, forKey: .target)
        try container.encode(normalizedParameters, forKey: .normalizedParameters)
    }
}

public struct ApprovalArtifactBinding: Codable, Hashable, Sendable {
    public let artifactID: ApprovalArtifactID
    public let version: UInt64
    public let contentDigest: ApprovalDigest

    public init(artifactID: ApprovalArtifactID, version: UInt64, contentDigest: ApprovalDigest) {
        self.artifactID = artifactID
        self.version = version
        self.contentDigest = contentDigest
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case artifactID
        case version
        case contentDigest
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalArtifactBinding"
        )
        self.init(
            artifactID: try container.decode(ApprovalArtifactID.self, forKey: .artifactID),
            version: try container.decode(UInt64.self, forKey: .version),
            contentDigest: try container.decode(ApprovalDigest.self, forKey: .contentDigest)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(artifactID, forKey: .artifactID)
        try container.encode(version, forKey: .version)
        try container.encode(contentDigest, forKey: .contentDigest)
    }
}

/// The fields covered by the Host's canonical binding digest.
public struct ApprovalBindingPayload: Codable, Hashable, Sendable {
    public let bindingVersion: ApprovalBindingVersion
    public let objectiveID: ObjectiveID?
    public let operationID: ApprovalOperationID
    public let action: ApprovalActionDescriptor
    public let applicationID: ApprovalApplicationID
    public let accountID: ApprovalAccountID?
    public let artifact: ApprovalArtifactBinding?

    public init(
        bindingVersion: ApprovalBindingVersion = .v1,
        objectiveID: ObjectiveID? = nil,
        operationID: ApprovalOperationID,
        action: ApprovalActionDescriptor,
        applicationID: ApprovalApplicationID,
        accountID: ApprovalAccountID? = nil,
        artifact: ApprovalArtifactBinding? = nil
    ) {
        self.bindingVersion = bindingVersion
        self.objectiveID = objectiveID
        self.operationID = operationID
        self.action = action
        self.applicationID = applicationID
        self.accountID = accountID
        self.artifact = artifact
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case bindingVersion
        case objectiveID
        case operationID
        case action
        case applicationID
        case accountID
        case artifact
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalBindingPayload"
        )
        self.init(
            bindingVersion: try container.decode(
                ApprovalBindingVersion.self,
                forKey: .bindingVersion
            ),
            objectiveID: try container.decodeIfPresent(ObjectiveID.self, forKey: .objectiveID),
            operationID: try container.decode(ApprovalOperationID.self, forKey: .operationID),
            action: try container.decode(ApprovalActionDescriptor.self, forKey: .action),
            applicationID: try container.decode(ApprovalApplicationID.self, forKey: .applicationID),
            accountID: try container.decodeIfPresent(ApprovalAccountID.self, forKey: .accountID),
            artifact: try container.decodeIfPresent(ApprovalArtifactBinding.self, forKey: .artifact)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(bindingVersion, forKey: .bindingVersion)
        try container.encodeIfPresent(objectiveID, forKey: .objectiveID)
        try container.encode(operationID, forKey: .operationID)
        try container.encode(action, forKey: .action)
        try container.encode(applicationID, forKey: .applicationID)
        try container.encodeIfPresent(accountID, forKey: .accountID)
        try container.encodeIfPresent(artifact, forKey: .artifact)
    }

    /// A canonical, sorted-key representation. Both applications derive the same digest from the
    /// same payload; the Host still decides whether that payload is the operation actually requested.
    public func canonicalData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public func sha256Digest() throws -> ApprovalDigest {
        let hash = SHA256.hash(data: try canonicalData())
        let hex = hash.map { String(format: "%02x", $0) }.joined()
        guard let digest = ApprovalDigest(hex) else {
            throw ContractDecodingError.invalidIdentifier(type: "SHA-256 digest")
        }
        return digest
    }
}

public struct ApprovalActionBinding: Codable, Hashable, Sendable {
    public let payload: ApprovalBindingPayload
    public let canonicalDigest: ApprovalDigest

    public init(payload: ApprovalBindingPayload, canonicalDigest: ApprovalDigest) {
        self.payload = payload
        self.canonicalDigest = canonicalDigest
    }

    public init(payload: ApprovalBindingPayload) throws {
        self.init(payload: payload, canonicalDigest: try payload.sha256Digest())
    }

    public func hasValidDigest() -> Bool {
        (try? payload.sha256Digest()) == canonicalDigest
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case payload
        case canonicalDigest
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalActionBinding")
        self.init(
            payload: try container.decode(ApprovalBindingPayload.self, forKey: .payload),
            canonicalDigest: try container.decode(ApprovalDigest.self, forKey: .canonicalDigest)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(payload, forKey: .payload)
        try container.encode(canonicalDigest, forKey: .canonicalDigest)
    }
}

/// A Host-authoritative approval request carrying enough detail for an owner to inspect the exact
/// operation. Client display acknowledgements are never part of this value.
public struct ApprovalRequestDetail: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID
    public let objectiveID: ObjectiveID?
    public let operationID: ApprovalOperationID
    public let hostPosition: HostPosition
    public let isConsequential: Bool
    public let status: ApprovalLifecycleStatus
    public let createdAt: Date
    public let expiresAt: Date?
    public let invalidatedAt: Date?
    public let decisionID: ApprovalDecisionID?
    public let decidedAt: Date?
    public let consumedAt: Date?
    public let operationDetail: String?
    public let binding: ApprovalActionBinding

    public init(
        approvalRequestID: ApprovalRequestID,
        objectiveID: ObjectiveID? = nil,
        operationID: ApprovalOperationID,
        hostPosition: HostPosition,
        isConsequential: Bool,
        status: ApprovalLifecycleStatus,
        createdAt: Date,
        expiresAt: Date? = nil,
        invalidatedAt: Date? = nil,
        consumedAt: Date? = nil,
        decisionID: ApprovalDecisionID? = nil,
        decidedAt: Date? = nil,
        operationDetail: String? = nil,
        binding: ApprovalActionBinding
    ) {
        self.approvalRequestID = approvalRequestID
        self.objectiveID = objectiveID
        self.operationID = operationID
        self.hostPosition = hostPosition
        self.isConsequential = isConsequential
        self.status = status
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.invalidatedAt = invalidatedAt
        self.consumedAt = consumedAt
        self.decisionID = decisionID
        self.decidedAt = decidedAt
        self.operationDetail = operationDetail
        self.binding = binding
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case objectiveID
        case operationID
        case hostPosition
        case isConsequential
        case status
        case createdAt
        case expiresAt
        case invalidatedAt
        case consumedAt
        case decisionID
        case decidedAt
        case operationDetail
        case binding
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalRequestDetail"
        )
        self.init(
            approvalRequestID: try container.decode(
                ApprovalRequestID.self,
                forKey: .approvalRequestID
            ),
            objectiveID: try container.decodeIfPresent(ObjectiveID.self, forKey: .objectiveID),
            operationID: try container.decode(ApprovalOperationID.self, forKey: .operationID),
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            isConsequential: try container.decode(Bool.self, forKey: .isConsequential),
            status: try container.decode(ApprovalLifecycleStatus.self, forKey: .status),
            createdAt: try container.decode(Date.self, forKey: .createdAt),
            expiresAt: try container.decodeIfPresent(Date.self, forKey: .expiresAt),
            invalidatedAt: try container.decodeIfPresent(Date.self, forKey: .invalidatedAt),
            consumedAt: try container.decodeIfPresent(Date.self, forKey: .consumedAt),
            decisionID: try container.decodeIfPresent(ApprovalDecisionID.self, forKey: .decisionID),
            decidedAt: try container.decodeIfPresent(Date.self, forKey: .decidedAt),
            operationDetail: try container.decodeIfPresent(String.self, forKey: .operationDetail),
            binding: try container.decode(ApprovalActionBinding.self, forKey: .binding)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(approvalRequestID, forKey: .approvalRequestID)
        try container.encodeIfPresent(objectiveID, forKey: .objectiveID)
        try container.encode(operationID, forKey: .operationID)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(isConsequential, forKey: .isConsequential)
        try container.encode(status, forKey: .status)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(expiresAt, forKey: .expiresAt)
        try container.encodeIfPresent(invalidatedAt, forKey: .invalidatedAt)
        try container.encodeIfPresent(consumedAt, forKey: .consumedAt)
        try container.encodeIfPresent(decisionID, forKey: .decisionID)
        try container.encodeIfPresent(decidedAt, forKey: .decidedAt)
        try container.encodeIfPresent(operationDetail, forKey: .operationDetail)
        try container.encode(binding, forKey: .binding)
    }
}

/// Client intent to decide one exact Host-issued request. The binding digest is an echo for mismatch
/// detection only; the Host must independently establish the binding from its authoritative record.
public struct ApprovalDecisionSubmission: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID
    public let decisionID: ApprovalDecisionID
    public let decision: ApprovalDecisionKind
    public let observedBindingDigest: ApprovalDigest

    public init(
        approvalRequestID: ApprovalRequestID,
        decisionID: ApprovalDecisionID,
        decision: ApprovalDecisionKind,
        observedBindingDigest: ApprovalDigest
    ) {
        self.approvalRequestID = approvalRequestID
        self.decisionID = decisionID
        self.decision = decision
        self.observedBindingDigest = observedBindingDigest
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case decisionID
        case decision
        case observedBindingDigest
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalDecisionSubmission"
        )
        self.init(
            approvalRequestID: try container.decode(
                ApprovalRequestID.self,
                forKey: .approvalRequestID
            ),
            decisionID: try container.decode(ApprovalDecisionID.self, forKey: .decisionID),
            decision: try container.decode(ApprovalDecisionKind.self, forKey: .decision),
            observedBindingDigest: try container.decode(
                ApprovalDigest.self,
                forKey: .observedBindingDigest
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(approvalRequestID, forKey: .approvalRequestID)
        try container.encode(decisionID, forKey: .decisionID)
        try container.encode(decision, forKey: .decision)
        try container.encode(observedBindingDigest, forKey: .observedBindingDigest)
    }
}

/// Host-authoritative committed decision. `wasDuplicate` reports idempotent replay - it never changes
/// an already committed decision.
public struct ApprovalDecisionCommit: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID
    public let decisionID: ApprovalDecisionID
    public let decision: ApprovalDecisionKind
    public let hostPosition: HostPosition
    public let committedAt: Date
    public let wasDuplicate: Bool
    public let updatedState: ApprovalRequestDetail

    public init(
        approvalRequestID: ApprovalRequestID,
        decisionID: ApprovalDecisionID,
        decision: ApprovalDecisionKind,
        hostPosition: HostPosition,
        committedAt: Date,
        wasDuplicate: Bool,
        updatedState: ApprovalRequestDetail
    ) {
        self.approvalRequestID = approvalRequestID
        self.decisionID = decisionID
        self.decision = decision
        self.hostPosition = hostPosition
        self.committedAt = committedAt
        self.wasDuplicate = wasDuplicate
        self.updatedState = updatedState
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case decisionID
        case decision
        case hostPosition
        case committedAt
        case wasDuplicate
        case updatedState
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalDecisionCommit")
        self.init(
            approvalRequestID: try container.decode(
                ApprovalRequestID.self,
                forKey: .approvalRequestID
            ),
            decisionID: try container.decode(ApprovalDecisionID.self, forKey: .decisionID),
            decision: try container.decode(ApprovalDecisionKind.self, forKey: .decision),
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            committedAt: try container.decode(Date.self, forKey: .committedAt),
            wasDuplicate: try container.decode(Bool.self, forKey: .wasDuplicate),
            updatedState: try container.decode(ApprovalRequestDetail.self, forKey: .updatedState)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(approvalRequestID, forKey: .approvalRequestID)
        try container.encode(decisionID, forKey: .decisionID)
        try container.encode(decision, forKey: .decision)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(committedAt, forKey: .committedAt)
        try container.encode(wasDuplicate, forKey: .wasDuplicate)
        try container.encode(updatedState, forKey: .updatedState)
    }
}

/// A typed failure result. The status distinguishes stale, expired, conflicted, unauthorized, and
/// other rejections so the Client never has to invent a local outcome.
public struct ApprovalDecisionRejection: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID?
    public let decisionID: ApprovalDecisionID
    public let status: ApprovalDecisionStatus
    public let code: String
    public let message: String

    public init(
        approvalRequestID: ApprovalRequestID?,
        decisionID: ApprovalDecisionID,
        status: ApprovalDecisionStatus,
        code: String,
        message: String
    ) {
        self.approvalRequestID = approvalRequestID
        self.decisionID = decisionID
        self.status = status
        self.code = code
        self.message = message
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case decisionID
        case status
        case code
        case message
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(
            CodingKeys.self,
            from: decoder,
            type: "ApprovalDecisionRejection"
        )
        self.init(
            approvalRequestID: try container.decodeIfPresent(
                ApprovalRequestID.self,
                forKey: .approvalRequestID
            ),
            decisionID: try container.decode(ApprovalDecisionID.self, forKey: .decisionID),
            status: try container.decode(ApprovalDecisionStatus.self, forKey: .status),
            code: try container.decode(String.self, forKey: .code),
            message: try container.decode(String.self, forKey: .message)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(approvalRequestID, forKey: .approvalRequestID)
        try container.encode(decisionID, forKey: .decisionID)
        try container.encode(status, forKey: .status)
        try container.encode(code, forKey: .code)
        try container.encode(message, forKey: .message)
    }
}

public enum ApprovalDecisionResult: Codable, Hashable, Sendable {
    case committed(ApprovalDecisionCommit)
    case rejected(ApprovalDecisionRejection)

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case kind
        case value
    }

    private enum Kind: String, Codable, Sendable {
        case committed
        case rejected
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalDecisionResult")
        switch try container.decode(Kind.self, forKey: .kind) {
        case .committed:
            self = .committed(try container.decode(ApprovalDecisionCommit.self, forKey: .value))
        case .rejected:
            self = .rejected(try container.decode(ApprovalDecisionRejection.self, forKey: .value))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .committed(value):
            try container.encode(Kind.committed, forKey: .kind)
            try container.encode(value, forKey: .value)
        case let .rejected(value):
            try container.encode(Kind.rejected, forKey: .kind)
            try container.encode(value, forKey: .value)
        }
    }
}

public struct ApprovalHistoryEntry: Codable, Hashable, Sendable {
    public let detail: ApprovalRequestDetail
    public let commit: ApprovalDecisionCommit?

    public init(detail: ApprovalRequestDetail, commit: ApprovalDecisionCommit? = nil) {
        self.detail = detail
        self.commit = commit
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case detail
        case commit
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalHistoryEntry")
        self.init(
            detail: try container.decode(ApprovalRequestDetail.self, forKey: .detail),
            commit: try container.decodeIfPresent(ApprovalDecisionCommit.self, forKey: .commit)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(detail, forKey: .detail)
        try container.encodeIfPresent(commit, forKey: .commit)
    }
}

public struct ApprovalHistory: Codable, Hashable, Sendable {
    public let hostPosition: HostPosition
    public let generatedAt: Date
    public let entries: [ApprovalHistoryEntry]

    public init(hostPosition: HostPosition, generatedAt: Date, entries: [ApprovalHistoryEntry]) {
        self.hostPosition = hostPosition
        self.generatedAt = generatedAt
        self.entries = entries
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case hostPosition
        case generatedAt
        case entries
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalHistory")
        self.init(
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            generatedAt: try container.decode(Date.self, forKey: .generatedAt),
            entries: try container.decode([ApprovalHistoryEntry].self, forKey: .entries)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(generatedAt, forKey: .generatedAt)
        try container.encode(entries, forKey: .entries)
    }
}

public struct ApprovalHistoryRequest: Codable, Hashable, Sendable {
    public let approvalRequestID: ApprovalRequestID?
    public let limit: UInt32

    public init(approvalRequestID: ApprovalRequestID? = nil, limit: UInt32) {
        self.approvalRequestID = approvalRequestID
        self.limit = limit
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case approvalRequestID
        case limit
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalHistoryRequest")
        self.init(
            approvalRequestID: try container.decodeIfPresent(
                ApprovalRequestID.self,
                forKey: .approvalRequestID
            ),
            limit: try container.decode(UInt32.self, forKey: .limit)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(approvalRequestID, forKey: .approvalRequestID)
        try container.encode(limit, forKey: .limit)
    }
}

public struct ApprovalStateUpdate: Codable, Hashable, Sendable {
    public let changeKind: ApprovalStateChangeKind
    public let hostPosition: HostPosition
    public let detail: ApprovalRequestDetail

    public init(
        changeKind: ApprovalStateChangeKind,
        hostPosition: HostPosition,
        detail: ApprovalRequestDetail
    ) {
        self.changeKind = changeKind
        self.hostPosition = hostPosition
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case changeKind
        case hostPosition
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ApprovalStateUpdate")
        self.init(
            changeKind: try container.decode(ApprovalStateChangeKind.self, forKey: .changeKind),
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            detail: try container.decode(ApprovalRequestDetail.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(changeKind, forKey: .changeKind)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(detail, forKey: .detail)
    }
}
