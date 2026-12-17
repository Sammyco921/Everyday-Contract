import Foundation

public enum ContractValidationError: Error, Equatable, LocalizedError {
    case payloadKindMismatch(expected: PayloadKind, actual: PayloadKind)
    case unsupportedProtocolVersion(SemanticVersion)
    case unsupportedSchemaVersion(SemanticVersion)
    case missingSessionOrDeviceBinding
    case invalidOrigin(MessageOrigin, for: PayloadKind)
    case missingHostPosition
    case missingHostIdentity
    case missingIdempotencyKey
    case hostPositionMismatch
    case hostIdentityMismatch
    case emptyErrorCode
    case errorCodeTooLong
    case emptyErrorMessage
    case pageLimitExceeded(limit: UInt32, maximum: UInt32)
    case parameterCountExceeded(count: Int, maximum: Int)
    case parameterBytesExceeded(bytes: Int, maximum: Int)
    case jsonNestingExceeded(maximum: Int)
    case projectionPayloadMismatch(projection: ProjectionKind)
    case projectionChangeMismatch(projection: ProjectionKind)
    case messageTooLarge(bytes: Int, maximum: Int)
    case missingConversationTarget(CommandKind)
    case invalidConversationTarget(CommandKind)
    case conversationTargetMismatch
    case missingCommandPayload(CommandKind)
    case unexpectedCommandPayload(CommandKind)
    case commandParametersNotAllowed(CommandKind)
    case clientCommandCarriesHostState
    case conversationContentPositionMismatch
    case missingObjectiveCreationTarget
    case invalidObjectiveCreationTarget
    case commandResultRepresentationConflict
    case invalidApprovalTarget
    case approvalTargetMismatch
    case invalidApprovalDecisionResult(String)
    case invalidApprovalRequestDetail(String)
    case approvalHistoryLimitExceeded(limit: UInt32, maximum: UInt32)
    case approvalHistoryResultLimitExceeded(count: UInt32, maximum: UInt32)
    case approvalStatePositionMismatch
    case approvalSurfaceRequiresProtocol(required: SemanticVersion)
    case invalidDeviceTarget
    case deviceTargetMismatch
    case invalidDeviceRevocationResult(String)

    public var errorDescription: String? {
        switch self {
        case let .payloadKindMismatch(expected, actual):
            return "Envelope payload kind \(expected.rawValue) does not match payload \(actual.rawValue)."
        case let .unsupportedProtocolVersion(version):
            return "Unsupported protocol version \(version)."
        case let .unsupportedSchemaVersion(version):
            return "Unsupported schema version \(version)."
        case .missingSessionOrDeviceBinding:
            return "A session or device identity is required."
        case let .invalidOrigin(origin, kind):
            return "Message origin \(origin.rawValue) is not valid for \(kind.rawValue)."
        case .missingHostPosition:
            return "Host-authored state requires a Host position."
        case .missingHostIdentity:
            return "Host-authored state requires a Host identity."
        case .missingIdempotencyKey:
            return "A command requires an idempotency key."
        case .hostPositionMismatch:
            return "Envelope Host position does not match the projected Host position."
        case .hostIdentityMismatch:
            return "Envelope Host identity does not match the projected Host identity."
        case .emptyErrorCode:
            return "Error code must not be empty."
        case .errorCodeTooLong:
            return "Error code exceeds the contract limit."
        case .emptyErrorMessage:
            return "Error message must not be empty."
        case let .pageLimitExceeded(limit, maximum):
            return "Conversation page limit \(limit) exceeds \(maximum)."
        case let .parameterCountExceeded(count, maximum):
            return "Command parameter count \(count) exceeds \(maximum)."
        case let .parameterBytesExceeded(bytes, maximum):
            return "Command parameter payload \(bytes) bytes exceeds \(maximum)."
        case let .jsonNestingExceeded(maximum):
            return "JSON value nesting exceeds the maximum depth of \(maximum)."
        case let .projectionPayloadMismatch(projection):
            return "Snapshot payload does not match projection \(projection.rawValue)."
        case let .projectionChangeMismatch(projection):
            return "A delta change does not belong to projection \(projection.rawValue)."
        case let .messageTooLarge(bytes, maximum):
            return "Message size \(bytes) bytes exceeds \(maximum)."
        case let .missingConversationTarget(command):
            return "\(command.rawValue) requires a conversation target."
        case let .invalidConversationTarget(command):
            return "\(command.rawValue) requires a conversation target."
        case .conversationTargetMismatch:
            return "The command target and submission conversation do not match."
        case let .missingCommandPayload(command):
            return "\(command.rawValue) requires its typed command payload."
        case let .unexpectedCommandPayload(command):
            return "\(command.rawValue) does not accept that typed command payload."
        case let .commandParametersNotAllowed(command):
            return "\(command.rawValue) does not accept generic command parameters."
        case .clientCommandCarriesHostState:
            return "A Client command may not carry Host identity or Host position."
        case .conversationContentPositionMismatch:
            return "Conversation message content position does not match the envelope."
        case .missingObjectiveCreationTarget:
            return "createObjective requires a target."
        case .invalidObjectiveCreationTarget:
            return "createObjective requires the none target."
        case .commandResultRepresentationConflict:
            return "A command result cannot carry both generic and typed result representations."
        case .invalidApprovalTarget:
            return "submitApprovalDecision requires an approval target."
        case .approvalTargetMismatch:
            return "The command target and approval decision request do not match."
        case let .invalidApprovalDecisionResult(reason):
            return "Invalid approval decision result: \(reason)."
        case let .invalidApprovalRequestDetail(reason):
            return "Invalid approval request detail: \(reason)."
        case let .approvalHistoryLimitExceeded(limit, maximum):
            return "Approval history limit \(limit) exceeds \(maximum)."
        case let .approvalHistoryResultLimitExceeded(count, maximum):
            return "Approval history response has \(count) entries, exceeding \(maximum)."
        case .approvalStatePositionMismatch:
            return "Approval state position does not match the envelope."
        case let .approvalSurfaceRequiresProtocol(required):
            return "This approval payload surface requires protocol \(required)."
        case .invalidDeviceTarget:
            return "revokeDevice requires a device target."
        case .deviceTargetMismatch:
            return "The command target and device revocation request do not match."
        case let .invalidDeviceRevocationResult(reason):
            return "Invalid device revocation result: \(reason)."
        }
    }
}

/// Structural and semantic validation shared by both applications. It is deliberately limited to
/// contract rules; no Host execution state or User Application view state is evaluated here.
public enum ContractValidator {
    public static func validate(_ message: ContractMessage) throws {
        let envelope = message.envelope
        let payloadKind = message.payload.payloadKind
        guard envelope.payloadKind == payloadKind else {
            throw ContractValidationError.payloadKindMismatch(
                expected: envelope.payloadKind,
                actual: payloadKind
            )
        }

        guard let profile = ContractProfiles.profile(for: envelope.protocolVersion),
              profile.supportedProtocolRange.supports(envelope.protocolVersion) else {
            throw ContractValidationError.unsupportedProtocolVersion(envelope.protocolVersion)
        }
        guard envelope.schemaVersion == profile.schemaVersion else {
            throw ContractValidationError.unsupportedSchemaVersion(envelope.schemaVersion)
        }

        // The profile selected by the envelope governs the wire surface, not just the version numbers.
        // Relabeling a 1.3.0-only approval message as 1.2.0 must not make it acceptable to a 1.2.0 peer.
        try validateApprovalSurface(for: message.payload, profile: profile)

        if payloadKind != .heartbeat, envelope.sessionID == nil, envelope.deviceID == nil {
            throw ContractValidationError.missingSessionOrDeviceBinding
        }

        try validateOrigin(envelope.origin, payloadKind: payloadKind)

        switch message.payload {
        case let .request(request):
            try validateRequest(request, envelope: envelope)
        case let .response(response):
            try validateResponse(response, envelope: envelope)
        case let .event(event):
            try requireHostState(envelope)
            try validateEvent(event, envelope: envelope)
        case let .acknowledgement(acknowledgement):
            if acknowledgement.meaning == .completionOutcome, envelope.origin == .host {
                try requireHostState(envelope)
            }
        case let .error(error):
            try validateError(error)
        case .heartbeat:
            break
        }
    }

    private static func validateOrigin(_ origin: MessageOrigin, payloadKind: PayloadKind) throws {
        switch payloadKind {
        case .request:
            guard origin == .client else {
                throw ContractValidationError.invalidOrigin(origin, for: payloadKind)
            }
        case .response, .event:
            guard origin == .host else {
                throw ContractValidationError.invalidOrigin(origin, for: payloadKind)
            }
        case .acknowledgement, .error, .heartbeat:
            break
        }
    }

    /// 1.2.0 keeps its four-field approval notice, `.approvals` projection, and bare
    /// `submitApprovalDecision` command. Every typed approval detail, history, decision, and
    /// approval-detail projection query/synchronization-open request belongs only to 1.3.0, even if
    /// a peer relabels the envelope. The envelope profile governs both request and response surfaces.
    private static func validateApprovalSurface(
        for payload: MessagePayload,
        profile: ContractProfile
    ) throws {
        guard profile.protocolVersion < .v1_3_0 else { return }

        func requireCurrent() throws {
            throw ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)
        }

        switch payload {
        case let .request(request):
            switch request {
            case let .query(query):
                switch query.query {
                case .approvalHistory:
                    try requireCurrent()
                case let .projection(projection):
                    if projection == .approvalDetails { try requireCurrent() }
                case .taskDetail:
                    try requireCurrent()
                case .deviceList, .deviceDetail, .modelInventory:
                    try requireCurrent()
                case .conversationPage, .contentAvailability:
                    break
                }
            case let .command(command):
                if command.command == .submitApprovalDecision, command.payload != nil {
                    try requireCurrent()
                }
                if command.command == .answerClarification {
                    try requireCurrent()
                }
                if command.command == .revokeDevice, command.payload != nil {
                    try requireCurrent()
                }
            case let .synchronize(synchronize):
                switch synchronize.operation {
                case let .open(projection, _):
                    if projection == .approvalDetails { try requireCurrent() }
                case let .applied(projection, _):
                    if projection == .approvalDetails { try requireCurrent() }
                }
            }
        case let .response(response):
            switch response {
            case let .queryResult(result):
                switch result {
                case let .projection(snapshot):
                    if snapshot.projection == .approvalDetails || usesTypedApprovalDetails(snapshot.payload) {
                        try requireCurrent()
                    }
                case .approvalHistory:
                    try requireCurrent()
                case .taskDetail:
                    try requireCurrent()
                case .deviceList, .deviceDetail, .modelInventory:
                    try requireCurrent()
                case .conversationPage, .contentAvailability:
                    break
                }
            case let .commandResult(result):
                if let typed = result.typedResult {
                    switch typed {
                    case .approvalDecision:
                        try requireCurrent()
                    case .clarificationAnswer:
                        try requireCurrent()
                    case .deviceRevocation:
                        try requireCurrent()
                    case .objectiveCreation:
                        break
                    }
                }
            case let .synchronization(synchronization):
                switch synchronization {
                case let .snapshot(snapshot):
                    if snapshot.projection == .approvalDetails || usesTypedApprovalDetails(snapshot.payload) {
                        try requireCurrent()
                    }
                case let .delta(delta):
                    if delta.projection == .approvalDetails { try requireCurrent() }
                    for change in delta.changes {
                        if isTypedApprovalDetailChange(change) { try requireCurrent() }
                    }
                case .applied, .unavailable:
                    break
                }
            }
        case let .event(event):
            switch event {
            case .approvalStateChanged:
                try requireCurrent()
            case let .projectionChanged(change):
                if isTypedApprovalDetailChange(change) { try requireCurrent() }
            case .approvalAvailable, .hostCondition, .channelCondition, .recoveryNotice,
                 .conversationMessageContent:
                break
            }
        case .acknowledgement, .error, .heartbeat:
            break
        }
    }

    private static func usesTypedApprovalDetails(_ payload: ProjectionPayload) -> Bool {
        if case .approvalDetails = payload { return true }
        return false
    }

    private static func isTypedApprovalDetailChange(_ change: ProjectionChange) -> Bool {
        if case .approvalDetailUpserted = change { return true }
        if case .approvalDetailRemoved = change { return true }
        return false
    }

    private static func validateRequest(
        _ request: RequestPayload,
        envelope: MessageEnvelope
    ) throws {
        switch request {
        case let .query(query):
            switch query.query {
            case let .conversationPage(page):
                guard page.limit <= ContractLimits.maximumPageSize else {
                    throw ContractValidationError.pageLimitExceeded(
                        limit: page.limit,
                        maximum: ContractLimits.maximumPageSize
                    )
                }
            case let .approvalHistory(history):
                guard history.limit <= ContractLimits.maximumPageSize else {
                    throw ContractValidationError.approvalHistoryLimitExceeded(
                        limit: history.limit,
                        maximum: ContractLimits.maximumPageSize
                    )
                }
            case .projection, .contentAvailability, .taskDetail, .deviceList, .deviceDetail,
                 .modelInventory:
                break
            }
        case let .command(command):
            guard envelope.idempotencyKey != nil else {
                throw ContractValidationError.missingIdempotencyKey
            }
            switch command.command {
            case .submitConversationMessage:
                try validateConversationMessageSubmission(command, envelope: envelope)
            case .createObjective:
                try validateObjectiveCreation(command, envelope: envelope)
            case .submitApprovalDecision:
                try validateApprovalDecisionSubmission(command, envelope: envelope)
            case .answerClarification:
                try validateClarificationAnswer(command, envelope: envelope)
            case .revokeDevice:
                try validateDeviceRevocation(command, envelope: envelope)
            default:
                guard command.payload == nil else {
                    throw ContractValidationError.unexpectedCommandPayload(command.command)
                }
                try validateJSONMetadata(command.parameters)
            }
        case .synchronize:
            break
        }
    }

    private static func validateConversationMessageSubmission(
        _ command: CommandRequest,
        envelope: MessageEnvelope
    ) throws {
        guard let target = command.target else {
            throw ContractValidationError.missingConversationTarget(command.command)
        }
        guard case let .conversation(targetConversationID) = target else {
            throw ContractValidationError.invalidConversationTarget(command.command)
        }
        guard let payload = command.payload else {
            throw ContractValidationError.missingCommandPayload(command.command)
        }
        guard case let .conversationMessageSubmission(submission) = payload else {
            throw ContractValidationError.unexpectedCommandPayload(command.command)
        }
        guard submission.conversationID == targetConversationID else {
            throw ContractValidationError.conversationTargetMismatch
        }
        guard command.parameters.isEmpty else {
            throw ContractValidationError.commandParametersNotAllowed(command.command)
        }
        guard envelope.hostIdentity == nil, envelope.hostPosition == nil else {
            throw ContractValidationError.clientCommandCarriesHostState
        }
    }

    private static func validateObjectiveCreation(
        _ command: CommandRequest,
        envelope: MessageEnvelope
    ) throws {
        guard let target = command.target else {
            throw ContractValidationError.missingObjectiveCreationTarget
        }
        guard case ContractTarget.none = target else {
            throw ContractValidationError.invalidObjectiveCreationTarget
        }
        guard let payload = command.payload else {
            throw ContractValidationError.missingCommandPayload(command.command)
        }
        guard case .objectiveCreation = payload else {
            throw ContractValidationError.unexpectedCommandPayload(command.command)
        }
        guard command.parameters.isEmpty else {
            throw ContractValidationError.commandParametersNotAllowed(command.command)
        }
        guard envelope.hostIdentity == nil, envelope.hostPosition == nil else {
            throw ContractValidationError.clientCommandCarriesHostState
        }
    }

    private static func validateApprovalDecisionSubmission(
        _ command: CommandRequest,
        envelope: MessageEnvelope
    ) throws {
        guard let target = command.target else {
            throw ContractValidationError.invalidApprovalTarget
        }
        guard case let .approval(targetRequestID) = target else {
            throw ContractValidationError.invalidApprovalTarget
        }
        guard let payload = command.payload else {
            throw ContractValidationError.missingCommandPayload(command.command)
        }
        guard case let .approvalDecisionSubmission(submission) = payload else {
            throw ContractValidationError.unexpectedCommandPayload(command.command)
        }
        guard submission.approvalRequestID == targetRequestID else {
            throw ContractValidationError.approvalTargetMismatch
        }
        guard command.parameters.isEmpty else {
            throw ContractValidationError.commandParametersNotAllowed(command.command)
        }
        guard envelope.hostIdentity == nil, envelope.hostPosition == nil else {
            throw ContractValidationError.clientCommandCarriesHostState
        }
    }

    private static func validateClarificationAnswer(
        _ command: CommandRequest,
        envelope: MessageEnvelope
    ) throws {
        guard let target = command.target else {
            throw ContractValidationError.missingConversationTarget(command.command)
        }
        guard case let .objective(targetObjectiveID) = target else {
            throw ContractValidationError.invalidConversationTarget(command.command)
        }
        guard let payload = command.payload else {
            throw ContractValidationError.missingCommandPayload(command.command)
        }
        guard case let .clarificationAnswer(submission) = payload else {
            throw ContractValidationError.unexpectedCommandPayload(command.command)
        }
        guard submission.objectiveID == targetObjectiveID else {
            throw ContractValidationError.conversationTargetMismatch
        }
        guard command.parameters.isEmpty else {
            throw ContractValidationError.commandParametersNotAllowed(command.command)
        }
        guard envelope.hostIdentity == nil, envelope.hostPosition == nil else {
            throw ContractValidationError.clientCommandCarriesHostState
        }
    }

    private static func validateDeviceRevocation(
        _ command: CommandRequest,
        envelope: MessageEnvelope
    ) throws {
        guard let target = command.target else {
            throw ContractValidationError.invalidDeviceTarget
        }
        guard case let .device(targetDeviceID) = target else {
            throw ContractValidationError.invalidDeviceTarget
        }
        guard let payload = command.payload else {
            throw ContractValidationError.missingCommandPayload(command.command)
        }
        guard case let .deviceRevocation(request) = payload else {
            throw ContractValidationError.unexpectedCommandPayload(command.command)
        }
        guard request.deviceID.rawValue == targetDeviceID.rawValue else {
            throw ContractValidationError.deviceTargetMismatch
        }
        guard command.parameters.isEmpty else {
            throw ContractValidationError.commandParametersNotAllowed(command.command)
        }
        guard envelope.hostIdentity == nil, envelope.hostPosition == nil else {
            throw ContractValidationError.clientCommandCarriesHostState
        }
    }

    private static func validateResponse(
        _ response: ResponsePayload,
        envelope: MessageEnvelope
    ) throws {
        switch response {
        case let .queryResult(result):
            switch result {
            case let .projection(snapshot):
                try validateHostAuthoredSnapshot(snapshot, envelope: envelope)
            case let .conversationPage(page):
                try requireHostState(envelope)
                try validatePageSize(page)
                guard envelope.hostPosition == page.hostPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
            case .contentAvailability:
                // Availability and integrity are committed Host-reported facts about a content item.
                try requireHostState(envelope)
            case let .approvalHistory(history):
                try requireHostState(envelope)
                guard envelope.hostPosition == history.hostPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
                try validateApprovalHistory(history)
            case let .taskDetail(detail):
                try requireHostState(envelope)
                guard envelope.hostPosition == detail.hostPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
                try validateTaskDetail(detail)
            case .deviceList, .deviceDetail, .modelInventory:
                try requireHostState(envelope)
            }
        case let .commandResult(result):
            // Command outcomes may be positionless when no committed position applies. If a position
            // is reported, the envelope must carry Host state and agree with it.
            if let position = result.hostPosition {
                try requireHostState(envelope)
                guard envelope.hostPosition == position else {
                    throw ContractValidationError.hostPositionMismatch
                }
            }
            guard result.result == nil || result.typedResult == nil else {
                throw ContractValidationError.commandResultRepresentationConflict
            }
            if let payload = result.result {
                try validateJSONMetadata(payload)
                try validateGenericApprovalResult(payload, status: result.status)
            }
            if case let .approvalDecision(decisionResult) = result.typedResult {
                try validateApprovalDecisionResult(
                    decisionResult,
                    envelope: envelope,
                    commandStatus: result.status,
                    acceptedMessageID: result.acceptedMessageID
                )
            }
            if case let .deviceRevocation(revocationResult) = result.typedResult {
                guard revocationResult.isRevoked else {
                    throw ContractValidationError.invalidDeviceRevocationResult(
                        "a completed revocation result must confirm the revoked post-state"
                    )
                }
            }
        case let .synchronization(synchronization):
            switch synchronization {
            case let .snapshot(snapshot):
                try validateHostAuthoredSnapshot(snapshot, envelope: envelope)
            case let .delta(delta):
                try requireHostState(envelope)
                guard envelope.hostPosition == delta.toPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
                guard envelope.hostIdentity == delta.hostIdentity else {
                    throw ContractValidationError.hostIdentityMismatch
                }
                try validateDeltaConsistency(delta)
            case let .applied(position):
                try requireHostState(envelope)
                guard envelope.hostPosition == position else {
                    throw ContractValidationError.hostPositionMismatch
                }
            case let .unavailable(error):
                try validateError(error)
            }
        }
    }

    private static func validateHostAuthoredSnapshot(
        _ snapshot: ProjectionSnapshot,
        envelope: MessageEnvelope
    ) throws {
        try requireHostState(envelope)
        guard envelope.hostPosition == snapshot.hostPosition else {
            throw ContractValidationError.hostPositionMismatch
        }
        guard envelope.hostIdentity == snapshot.hostIdentity else {
            throw ContractValidationError.hostIdentityMismatch
        }
        try validateSnapshotConsistency(snapshot)
    }

    private static func validateSnapshotConsistency(_ snapshot: ProjectionSnapshot) throws {
        guard projectionKind(for: snapshot.payload) == snapshot.projection else {
            throw ContractValidationError.projectionPayloadMismatch(projection: snapshot.projection)
        }
        if case let .conversations(page) = snapshot.payload {
            try validatePageSize(page)
            guard page.hostPosition == snapshot.hostPosition else {
                throw ContractValidationError.hostPositionMismatch
            }
        }
        if case let .approvalDetails(details) = snapshot.payload {
            for detail in details {
                try validateApprovalDetail(detail)
            }
        }
    }

    private static func validateDeltaConsistency(_ delta: ProjectionDelta) throws {
        for change in delta.changes {
            guard projectionKind(for: change) == delta.projection else {
                throw ContractValidationError.projectionChangeMismatch(projection: delta.projection)
            }
            if case let .approvalAvailable(notice) = change {
                guard notice.hostPosition == delta.toPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
            }
            if case let .approvalDetailUpserted(detail) = change {
                guard detail.hostPosition == delta.toPosition else {
                    throw ContractValidationError.approvalStatePositionMismatch
                }
                try validateApprovalDetail(detail)
            }
        }
    }

    private static func validateEvent(_ event: EventPayload, envelope: MessageEnvelope) throws {
        switch event {
        case let .approvalAvailable(notice):
            guard envelope.hostPosition == notice.hostPosition else {
                throw ContractValidationError.hostPositionMismatch
            }
        case let .projectionChanged(change):
            if case let .approvalAvailable(notice) = change {
                guard envelope.hostPosition == notice.hostPosition else {
                    throw ContractValidationError.hostPositionMismatch
                }
            }
            if case let .approvalDetailUpserted(detail) = change {
                guard envelope.hostPosition == detail.hostPosition else {
                    throw ContractValidationError.approvalStatePositionMismatch
                }
                try validateApprovalDetail(detail)
            }
        case let .approvalStateChanged(update):
            guard envelope.hostPosition == update.hostPosition,
                  update.detail.hostPosition == update.hostPosition else {
                throw ContractValidationError.approvalStatePositionMismatch
            }
            try validateApprovalDetail(update.detail)
            try validateStateChangeKind(update)
        case let .conversationMessageContent(content):
            guard envelope.hostPosition == content.hostPosition else {
                throw ContractValidationError.conversationContentPositionMismatch
            }
        case .hostCondition, .channelCondition, .recoveryNotice:
            break
        }
    }

    private static func validatePageSize(_ page: ConversationPage) throws {
        guard page.items.count <= Int(ContractLimits.maximumPageSize) else {
            throw ContractValidationError.pageLimitExceeded(
                limit: UInt32(clamping: page.items.count),
                maximum: ContractLimits.maximumPageSize
            )
        }
    }

    /// Applies the shared JSON metadata limits to command parameters and command-result metadata.
    /// The existing `parameter*` errors are reused on both sides to preserve the public error surface;
    /// they report the same limit violation regardless of which side carried the metadata.
    private static func validateJSONMetadata(_ metadata: [String: JSONValue]) throws {
        guard metadata.count <= ContractLimits.maximumParameterCount else {
            throw ContractValidationError.parameterCountExceeded(
                count: metadata.count,
                maximum: ContractLimits.maximumParameterCount
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let bytes = try encoder.encode(metadata).count
        guard bytes <= ContractLimits.maximumParameterBytes else {
            throw ContractValidationError.parameterBytesExceeded(
                bytes: bytes,
                maximum: ContractLimits.maximumParameterBytes
            )
        }
        try validateJSONNesting(metadata.values)
    }

    private static func validateJSONNesting(_ values: Dictionary<String, JSONValue>.Values) throws {
        for value in values {
            guard value.nestingDepth <= ContractLimits.maximumJSONNestingDepth else {
                throw ContractValidationError.jsonNestingExceeded(
                    maximum: ContractLimits.maximumJSONNestingDepth
                )
            }
        }
    }

    private static func validateTaskDetail(_ detail: TaskDetail) throws {
        guard detail.workItems.count <= Int(ContractLimits.maximumPageSize),
              detail.artifacts.count <= Int(ContractLimits.maximumPageSize),
              detail.clarificationRequests.count <= Int(ContractLimits.maximumPageSize) else {
            throw ContractValidationError.pageLimitExceeded(
                limit: UInt32(clamping: max(detail.workItems.count, detail.artifacts.count, detail.clarificationRequests.count)),
                maximum: ContractLimits.maximumPageSize
            )
        }
        for request in detail.clarificationRequests {
            guard request.objectiveID == detail.objectiveID else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "clarification request objective mismatch"
                )
            }
            if request.status == .answered {
                guard request.response != nil, request.respondedAt != nil else {
                    throw ContractValidationError.invalidApprovalRequestDetail(
                        "answered clarification missing response evidence"
                    )
                }
            }
        }
    }

    private static func projectionKind(for payload: ProjectionPayload) -> ProjectionKind {
        switch payload {
        case .tasks: return .tasks
        case .conversations: return .conversations
        case .approvals: return .approvals
        case .approvalDetails: return .approvalDetails
        case .hostStatus: return .hostStatus
        case .channelStatus: return .channelStatus
        }
    }

    private static func projectionKind(for change: ProjectionChange) -> ProjectionKind {
        switch change {
        case .taskUpserted, .taskRemoved: return .tasks
        case .conversationMessageAppended, .conversationUpdated: return .conversations
        case .approvalAvailable: return .approvals
        case .approvalDetailUpserted, .approvalDetailRemoved: return .approvalDetails
        case .hostConditionChanged: return .hostStatus
        case .channelConditionChanged: return .channelStatus
        }
    }

    private static func validateApprovalDetail(_ detail: ApprovalRequestDetail) throws {
        guard detail.binding.hasValidDigest() else {
            throw ContractValidationError.invalidApprovalRequestDetail("binding digest mismatch")
        }
        guard detail.objectiveID == detail.binding.payload.objectiveID,
              detail.operationID == detail.binding.payload.operationID else {
            throw ContractValidationError.invalidApprovalRequestDetail(
                "detail does not describe the bound operation"
            )
        }
        guard detail.binding.payload.bindingVersion == .v1 else {
            throw ContractValidationError.invalidApprovalRequestDetail("unsupported binding version")
        }
        try validateJSONMetadata(detail.binding.payload.action.normalizedParameters)
        if let text = detail.operationDetail {
            guard text.unicodeScalars.count <= ContractLimits.maximumApprovalDetailUnicodeScalars,
                  text.utf8.count <= ContractLimits.maximumApprovalDetailUTF8Bytes else {
                throw ContractValidationError.invalidApprovalRequestDetail("operation detail exceeds limits")
            }
        }
        if let expiration = detail.expiresAt {
            guard expiration > detail.createdAt else {
                throw ContractValidationError.invalidApprovalRequestDetail("expiration precedes creation")
            }
        }
        if let invalidation = detail.invalidatedAt {
            guard invalidation >= detail.createdAt else {
                throw ContractValidationError.invalidApprovalRequestDetail("invalidation precedes creation")
            }
        }
        switch detail.status {
        case .pending:
            guard detail.decisionID == nil, detail.decidedAt == nil, detail.invalidatedAt == nil else {
                throw ContractValidationError.invalidApprovalRequestDetail("pending request has terminal fields")
            }
        case .approved, .rejected:
            guard detail.decisionID != nil, detail.decidedAt != nil,
                  let decidedAt = detail.decidedAt, decidedAt >= detail.createdAt else {
                throw ContractValidationError.invalidApprovalRequestDetail("decided request lacks decision evidence")
            }
            guard detail.invalidatedAt == nil else {
                throw ContractValidationError.invalidApprovalRequestDetail("decided request is also invalidated")
            }
        case .expired:
            guard detail.expiresAt != nil, detail.decisionID == nil, detail.decidedAt == nil else {
                throw ContractValidationError.invalidApprovalRequestDetail("expired request has decision evidence")
            }
        case .invalidated:
            guard detail.invalidatedAt != nil, detail.decisionID == nil, detail.decidedAt == nil else {
                throw ContractValidationError.invalidApprovalRequestDetail("invalidated request has decision evidence")
            }
        case .consumed:
            guard detail.decisionID != nil, detail.decidedAt != nil, detail.consumedAt != nil,
                  detail.invalidatedAt == nil else {
                throw ContractValidationError.invalidApprovalRequestDetail("consumed request lacks consumption evidence")
            }
        }
    }

    private static func validateStateChangeKind(_ update: ApprovalStateUpdate) throws {
        switch update.changeKind {
        case .requestCreated:
            guard update.detail.status == .pending else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "requestCreated change does not describe a pending request"
                )
            }
        case .decisionCommitted:
            guard update.detail.status == .approved || update.detail.status == .rejected else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "decisionCommitted change lacks terminal decision evidence"
                )
            }
        case .invalidated:
            guard update.detail.status == .invalidated, update.detail.invalidatedAt != nil else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "invalidated change lacks invalidation evidence"
                )
            }
        case .expired:
            guard update.detail.status == .expired, update.detail.expiresAt != nil else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "expired change lacks expiry evidence"
                )
            }
        case .consumed:
            guard update.detail.status == .consumed, update.detail.consumedAt != nil else {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "consumed change lacks consumption evidence"
                )
            }
        }
    }

    /// A generic command result is never an authoritative approval. Closed approval-decision keys
    /// belong only in the typed result; benign failure metadata remains valid.
    private static let approvalAuthorityResultKeys: Set<String> = [
        "approvalDecision", "approvalRequestID", "decisionID", "decision",
        "committedAt", "updatedState", "observedBindingDigest", "typedResult"
    ]

    private static func validateGenericApprovalResult(
        _ metadata: [String: JSONValue],
        status: CommandStatus
    ) throws {
        guard status == .completed || status == .accepted else { return }
        guard !metadata.keys.contains(where: { approvalAuthorityResultKeys.contains($0) }) else {
            throw ContractValidationError.invalidApprovalDecisionResult(
                "generic command result cannot carry approval authority"
            )
        }
    }

    /// Applied to both decision responses and history entries. A duplicate replay must retain the
    /// original decision, terminal status, decision identity, and evidence; only `wasDuplicate` may
    /// differ.
    private static func validateApprovalCommit(
        _ commit: ApprovalDecisionCommit,
        expectedHostPosition: HostPosition? = nil,
        maximumHostPosition: HostPosition? = nil
    ) throws {
        if let expectedHostPosition, commit.hostPosition != expectedHostPosition {
            throw ContractValidationError.hostPositionMismatch
        }
        if let maximumHostPosition,
           commit.hostPosition > maximumHostPosition || commit.updatedState.hostPosition > maximumHostPosition {
            throw ContractValidationError.invalidApprovalDecisionResult("history commit is newer than history")
        }
        guard commit.updatedState.hostPosition == commit.hostPosition else {
            throw ContractValidationError.invalidApprovalDecisionResult(
                "commit position does not match updated state"
            )
        }
        guard commit.updatedState.approvalRequestID == commit.approvalRequestID,
              commit.updatedState.decisionID == commit.decisionID else {
            throw ContractValidationError.invalidApprovalDecisionResult("updated state is not correlated")
        }
        guard commit.updatedState.status != .pending else {
            throw ContractValidationError.invalidApprovalDecisionResult("committed request remains pending")
        }
        let terminalStatus: ApprovalLifecycleStatus
        switch commit.decision {
        case .approve: terminalStatus = .approved
        case .reject: terminalStatus = .rejected
        }
        guard commit.updatedState.status == terminalStatus else {
            throw ContractValidationError.invalidApprovalDecisionResult(
                "committed decision contradicts updated state"
            )
        }
        guard let decidedAt = commit.updatedState.decidedAt, decidedAt <= commit.committedAt else {
            throw ContractValidationError.invalidApprovalDecisionResult(
                "decision evidence postdates the commit"
            )
        }
        try validateApprovalDetail(commit.updatedState)
    }

    private static func validateApprovalDecisionResult(
        _ result: ApprovalDecisionResult,
        envelope: MessageEnvelope,
        commandStatus: CommandStatus,
        acceptedMessageID: MessageID?
    ) throws {
        // The wire has no command-kind field, so a typed result cannot be tied to a specific
        // submission purely by Contract. When a causation anchor is present it must agree with the
        // accepted message; absence of both anchors remains legal for legacy peers.
        if let causationID = envelope.causationID {
            guard let acceptedMessageID else {
                throw ContractValidationError.invalidApprovalDecisionResult(
                    "causation requires an accepted message identifier"
                )
            }
            guard acceptedMessageID.rawValue == causationID.rawValue else {
                throw ContractValidationError.invalidApprovalDecisionResult(
                    "accepted message does not match causation"
                )
            }
        }
        switch result {
        case let .committed(commit):
            guard commandStatus == .completed else {
                throw ContractValidationError.invalidApprovalDecisionResult(
                    "committed decision has a non-terminal command status"
                )
            }
            try validateApprovalCommit(commit, expectedHostPosition: envelope.hostPosition)
        case let .rejected(rejection):
            guard commandStatus == .rejected else {
                throw ContractValidationError.invalidApprovalDecisionResult(
                    "rejected decision has a non-rejection command status"
                )
            }
            guard rejection.approvalRequestID != nil else {
                throw ContractValidationError.invalidApprovalDecisionResult(
                    "rejection does not identify an approval request"
                )
            }
            guard !rejection.code.isEmpty,
                  rejection.code.count <= ContractLimits.maximumErrorCodeLength,
                  !rejection.message.isEmpty else {
                throw ContractValidationError.invalidApprovalDecisionResult("rejection text is invalid")
            }
            guard rejection.status != .committed, rejection.status != .duplicate else {
                throw ContractValidationError.invalidApprovalDecisionResult("rejection status is not a failure")
            }
        }
    }

    private static func validateApprovalHistory(_ history: ApprovalHistory) throws {
        guard history.entries.count <= Int(ContractLimits.maximumPageSize) else {
            throw ContractValidationError.approvalHistoryResultLimitExceeded(
                count: UInt32(clamping: history.entries.count),
                maximum: ContractLimits.maximumPageSize
            )
        }
        var previousPosition = HostPosition(0)
        var previousRequestID: String?
        var seenRequestIDs: Set<String> = []
        for entry in history.entries {
            try validateApprovalDetail(entry.detail)
            guard entry.detail.hostPosition <= history.hostPosition else {
                throw ContractValidationError.invalidApprovalRequestDetail("history entry is newer than history")
            }
            if entry.detail.hostPosition < previousPosition ||
                (entry.detail.hostPosition == previousPosition &&
                 previousRequestID.map { entry.detail.approvalRequestID.rawValue < $0 } == true) {
                throw ContractValidationError.invalidApprovalRequestDetail(
                    "history is not deterministically ordered"
                )
            }
            guard seenRequestIDs.insert(entry.detail.approvalRequestID.rawValue).inserted else {
                throw ContractValidationError.invalidApprovalRequestDetail("history repeats a request")
            }
            previousPosition = entry.detail.hostPosition
            previousRequestID = entry.detail.approvalRequestID.rawValue
            if let commit = entry.commit {
                guard commit.approvalRequestID == entry.detail.approvalRequestID,
                      commit.updatedState == entry.detail else {
                    throw ContractValidationError.invalidApprovalDecisionResult(
                        "history commit is not correlated with its detail"
                    )
                }
                try validateApprovalCommit(commit, maximumHostPosition: history.hostPosition)
            } else {
                guard entry.detail.status != .approved, entry.detail.status != .rejected else {
                    throw ContractValidationError.invalidApprovalDecisionResult(
                        "decided history entry lacks a commit"
                    )
                }
            }
        }
    }

    private static func requireHostState(_ envelope: MessageEnvelope) throws {
        guard envelope.hostPosition != nil else {
            throw ContractValidationError.missingHostPosition
        }
        guard envelope.hostIdentity != nil else {
            throw ContractValidationError.missingHostIdentity
        }
    }

    private static func validateError(_ error: ErrorPayload) throws {
        guard !error.code.isEmpty else {
            throw ContractValidationError.emptyErrorCode
        }
        guard error.code.count <= ContractLimits.maximumErrorCodeLength else {
            throw ContractValidationError.errorCodeTooLong
        }
        guard !error.message.isEmpty else {
            throw ContractValidationError.emptyErrorMessage
        }
    }
}
