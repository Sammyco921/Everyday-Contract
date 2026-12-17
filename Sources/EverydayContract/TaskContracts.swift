import Foundation

// Contract surfaces for task inspection, artifacts/deliverables metadata,
// and clarification/owner-input workflow. These are Host-authored facts or typed Client intent;
// they do not grant authority or imply execution.

public enum ClarificationStatus: String, Codable, CaseIterable, Sendable {
    case pending
    case answered
    case cancelled
    case expired
}

public struct ClarificationRequest: Codable, Hashable, Sendable {
    public let clarificationRequestID: ClarificationRequestID
    public let objectiveID: ObjectiveID
    public let workItemID: WorkItemID?
    public let prompt: String
    public let status: ClarificationStatus
    public let createdAt: Date
    public let response: String?
    public let respondedAt: Date?

    public init(
        clarificationRequestID: ClarificationRequestID,
        objectiveID: ObjectiveID,
        workItemID: WorkItemID? = nil,
        prompt: String,
        status: ClarificationStatus,
        createdAt: Date,
        response: String? = nil,
        respondedAt: Date? = nil
    ) {
        self.clarificationRequestID = clarificationRequestID
        self.objectiveID = objectiveID
        self.workItemID = workItemID
        self.prompt = prompt
        self.status = status
        self.createdAt = createdAt
        self.response = response
        self.respondedAt = respondedAt
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case clarificationRequestID
        case objectiveID
        case workItemID
        case prompt
        case status
        case createdAt
        case response
        case respondedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ClarificationRequest")
        self.init(
            clarificationRequestID: try container.decode(ClarificationRequestID.self, forKey: .clarificationRequestID),
            objectiveID: try container.decode(ObjectiveID.self, forKey: .objectiveID),
            workItemID: try container.decodeIfPresent(WorkItemID.self, forKey: .workItemID),
            prompt: try container.decode(String.self, forKey: .prompt),
            status: try container.decode(ClarificationStatus.self, forKey: .status),
            createdAt: try container.decode(Date.self, forKey: .createdAt),
            response: try container.decodeIfPresent(String.self, forKey: .response),
            respondedAt: try container.decodeIfPresent(Date.self, forKey: .respondedAt)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clarificationRequestID, forKey: .clarificationRequestID)
        try container.encode(objectiveID, forKey: .objectiveID)
        try container.encodeIfPresent(workItemID, forKey: .workItemID)
        try container.encode(prompt, forKey: .prompt)
        try container.encode(status, forKey: .status)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(response, forKey: .response)
        try container.encodeIfPresent(respondedAt, forKey: .respondedAt)
    }
}

public struct TaskWorkItemSummary: Codable, Hashable, Sendable {
    public let workItemID: WorkItemID
    public let title: String
    public let state: String
    public let sequence: UInt32
    public let verificationState: VerificationState
    public let resultSummary: String?

    public init(
        workItemID: WorkItemID,
        title: String,
        state: String,
        sequence: UInt32,
        verificationState: VerificationState,
        resultSummary: String? = nil
    ) {
        self.workItemID = workItemID
        self.title = title
        self.state = state
        self.sequence = sequence
        self.verificationState = verificationState
        self.resultSummary = resultSummary
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case workItemID, title, state, sequence, verificationState, resultSummary
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "TaskWorkItemSummary")
        self.init(
            workItemID: try container.decode(WorkItemID.self, forKey: .workItemID),
            title: try container.decode(String.self, forKey: .title),
            state: try container.decode(String.self, forKey: .state),
            sequence: try container.decode(UInt32.self, forKey: .sequence),
            verificationState: try container.decode(VerificationState.self, forKey: .verificationState),
            resultSummary: try container.decodeIfPresent(String.self, forKey: .resultSummary)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(workItemID, forKey: .workItemID)
        try container.encode(title, forKey: .title)
        try container.encode(state, forKey: .state)
        try container.encode(sequence, forKey: .sequence)
        try container.encode(verificationState, forKey: .verificationState)
        try container.encodeIfPresent(resultSummary, forKey: .resultSummary)
    }
}

public enum TaskArtifactKind: String, Codable, CaseIterable, Sendable {
    case file
    case document
    case data
    case report
    case other
}

public struct TaskArtifactSummary: Codable, Hashable, Sendable {
    public let artifactID: ContentReferenceID
    public let label: String
    public let kind: TaskArtifactKind
    public let contentReferenceID: ContentReferenceID?
    public let availability: ContentAvailabilityStatus
    public let integrity: ContentIntegrity?
    public let producedAt: Date?
    public let detail: String?

    public init(
        artifactID: ContentReferenceID,
        label: String,
        kind: TaskArtifactKind,
        contentReferenceID: ContentReferenceID? = nil,
        availability: ContentAvailabilityStatus,
        integrity: ContentIntegrity? = nil,
        producedAt: Date? = nil,
        detail: String? = nil
    ) {
        self.artifactID = artifactID
        self.label = label
        self.kind = kind
        self.contentReferenceID = contentReferenceID
        self.availability = availability
        self.integrity = integrity
        self.producedAt = producedAt
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case artifactID, label, kind, contentReferenceID, availability, integrity, producedAt, detail
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "TaskArtifactSummary")
        self.init(
            artifactID: try container.decode(ContentReferenceID.self, forKey: .artifactID),
            label: try container.decode(String.self, forKey: .label),
            kind: try container.decode(TaskArtifactKind.self, forKey: .kind),
            contentReferenceID: try container.decodeIfPresent(ContentReferenceID.self, forKey: .contentReferenceID),
            availability: try container.decode(ContentAvailabilityStatus.self, forKey: .availability),
            integrity: try container.decodeIfPresent(ContentIntegrity.self, forKey: .integrity),
            producedAt: try container.decodeIfPresent(Date.self, forKey: .producedAt),
            detail: try container.decodeIfPresent(String.self, forKey: .detail)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(artifactID, forKey: .artifactID)
        try container.encode(label, forKey: .label)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(contentReferenceID, forKey: .contentReferenceID)
        try container.encode(availability, forKey: .availability)
        try container.encodeIfPresent(integrity, forKey: .integrity)
        try container.encodeIfPresent(producedAt, forKey: .producedAt)
        try container.encodeIfPresent(detail, forKey: .detail)
    }
}

public struct TaskDetail: Codable, Hashable, Sendable {
    public let objectiveID: ObjectiveID
    public let hostPosition: HostPosition
    public let statement: ObjectiveStatement
    public let status: TaskStatus
    public let blocker: String?
    public let verificationState: VerificationState
    public let completedWorkItemCount: UInt32
    public let remainingWorkItemCount: UInt32
    public let elapsedMilliseconds: UInt64
    public let planVersion: UInt64?
    public let workItems: [TaskWorkItemSummary]
    public let artifacts: [TaskArtifactSummary]
    public let clarificationRequests: [ClarificationRequest]
    public let resultSummary: String?

    public init(
        objectiveID: ObjectiveID,
        hostPosition: HostPosition,
        statement: ObjectiveStatement,
        status: TaskStatus,
        blocker: String? = nil,
        verificationState: VerificationState,
        completedWorkItemCount: UInt32,
        remainingWorkItemCount: UInt32,
        elapsedMilliseconds: UInt64,
        planVersion: UInt64? = nil,
        workItems: [TaskWorkItemSummary] = [],
        artifacts: [TaskArtifactSummary] = [],
        clarificationRequests: [ClarificationRequest] = [],
        resultSummary: String? = nil
    ) {
        self.objectiveID = objectiveID
        self.hostPosition = hostPosition
        self.statement = statement
        self.status = status
        self.blocker = blocker
        self.verificationState = verificationState
        self.completedWorkItemCount = completedWorkItemCount
        self.remainingWorkItemCount = remainingWorkItemCount
        self.elapsedMilliseconds = elapsedMilliseconds
        self.planVersion = planVersion
        self.workItems = workItems
        self.artifacts = artifacts
        self.clarificationRequests = clarificationRequests
        self.resultSummary = resultSummary
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case objectiveID, hostPosition, statement, status, blocker, verificationState
        case completedWorkItemCount, remainingWorkItemCount, elapsedMilliseconds
        case planVersion, workItems, artifacts, clarificationRequests, resultSummary
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "TaskDetail")
        self.init(
            objectiveID: try container.decode(ObjectiveID.self, forKey: .objectiveID),
            hostPosition: try container.decode(HostPosition.self, forKey: .hostPosition),
            statement: try container.decode(ObjectiveStatement.self, forKey: .statement),
            status: try container.decode(TaskStatus.self, forKey: .status),
            blocker: try container.decodeIfPresent(String.self, forKey: .blocker),
            verificationState: try container.decode(VerificationState.self, forKey: .verificationState),
            completedWorkItemCount: try container.decode(UInt32.self, forKey: .completedWorkItemCount),
            remainingWorkItemCount: try container.decode(UInt32.self, forKey: .remainingWorkItemCount),
            elapsedMilliseconds: try container.decode(UInt64.self, forKey: .elapsedMilliseconds),
            planVersion: try container.decodeIfPresent(UInt64.self, forKey: .planVersion),
            workItems: try container.decode([TaskWorkItemSummary].self, forKey: .workItems),
            artifacts: try container.decode([TaskArtifactSummary].self, forKey: .artifacts),
            clarificationRequests: try container.decode([ClarificationRequest].self, forKey: .clarificationRequests),
            resultSummary: try container.decodeIfPresent(String.self, forKey: .resultSummary)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(objectiveID, forKey: .objectiveID)
        try container.encode(hostPosition, forKey: .hostPosition)
        try container.encode(statement, forKey: .statement)
        try container.encode(status, forKey: .status)
        try container.encodeIfPresent(blocker, forKey: .blocker)
        try container.encode(verificationState, forKey: .verificationState)
        try container.encode(completedWorkItemCount, forKey: .completedWorkItemCount)
        try container.encode(remainingWorkItemCount, forKey: .remainingWorkItemCount)
        try container.encode(elapsedMilliseconds, forKey: .elapsedMilliseconds)
        try container.encodeIfPresent(planVersion, forKey: .planVersion)
        try container.encode(workItems, forKey: .workItems)
        try container.encode(artifacts, forKey: .artifacts)
        try container.encode(clarificationRequests, forKey: .clarificationRequests)
        try container.encodeIfPresent(resultSummary, forKey: .resultSummary)
    }
}

public struct TaskDetailRequest: Codable, Hashable, Sendable {
    public let objectiveID: ObjectiveID

    public init(objectiveID: ObjectiveID) {
        self.objectiveID = objectiveID
    }

    private enum CodingKeys: String, CodingKey, CaseIterable { case objectiveID }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "TaskDetailRequest")
        self.init(objectiveID: try container.decode(ObjectiveID.self, forKey: .objectiveID))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(objectiveID, forKey: .objectiveID)
    }
}

public struct ClarificationAnswerSubmission: Codable, Hashable, Sendable {
    public let clarificationRequestID: ClarificationRequestID
    public let objectiveID: ObjectiveID
    public let body: ConversationMessageBody

    public init(clarificationRequestID: ClarificationRequestID, objectiveID: ObjectiveID, body: ConversationMessageBody) {
        self.clarificationRequestID = clarificationRequestID
        self.objectiveID = objectiveID
        self.body = body
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case clarificationRequestID, objectiveID, body
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ClarificationAnswerSubmission")
        self.init(
            clarificationRequestID: try container.decode(ClarificationRequestID.self, forKey: .clarificationRequestID),
            objectiveID: try container.decode(ObjectiveID.self, forKey: .objectiveID),
            body: try container.decode(ConversationMessageBody.self, forKey: .body)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clarificationRequestID, forKey: .clarificationRequestID)
        try container.encode(objectiveID, forKey: .objectiveID)
        try container.encode(body, forKey: .body)
    }
}

public struct ClarificationAnswerResult: Codable, Hashable, Sendable {
    public let clarificationRequestID: ClarificationRequestID
    public let objectiveID: ObjectiveID
    public let accepted: Bool

    public init(clarificationRequestID: ClarificationRequestID, objectiveID: ObjectiveID, accepted: Bool) {
        self.clarificationRequestID = clarificationRequestID
        self.objectiveID = objectiveID
        self.accepted = accepted
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case clarificationRequestID, objectiveID, accepted
    }

    public init(from decoder: Decoder) throws {
        let container = try strictContainer(CodingKeys.self, from: decoder, type: "ClarificationAnswerResult")
        self.init(
            clarificationRequestID: try container.decode(ClarificationRequestID.self, forKey: .clarificationRequestID),
            objectiveID: try container.decode(ObjectiveID.self, forKey: .objectiveID),
            accepted: try container.decode(Bool.self, forKey: .accepted)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clarificationRequestID, forKey: .clarificationRequestID)
        try container.encode(objectiveID, forKey: .objectiveID)
        try container.encode(accepted, forKey: .accepted)
    }
}
