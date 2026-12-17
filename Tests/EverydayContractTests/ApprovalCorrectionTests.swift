import EverydayContract
import Foundation
import Testing

@Suite("Approval surface correction guarantees")
struct ApprovalCorrectionTests {
    private static let digest = "5203894db77b42fe9fd1bd68db0a642beeef4c4f4a2cade76c8443d7b290396f"

    private func date(_ value: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)!
    }

    private func id<T: ContractIdentifierKind>(
        _ rawValue: String,
        as kind: T.Type = T.self
    ) -> ContractIdentifier<T> {
        ContractIdentifier<T>(rawValue: rawValue)!
    }

    private func binding(
        operationID: String = "op-1",
        objectiveID: String? = "objective-1"
    ) throws -> ApprovalActionBinding {
        let payload = ApprovalBindingPayload(
            objectiveID: objectiveID.map { id($0, as: ObjectiveIDKind.self) },
            operationID: id(operationID, as: ApprovalOperationIDKind.self),
            action: ApprovalActionDescriptor(
                actionID: id("act-1", as: ApprovalActionIDKind.self),
                actionVersion: 1,
                capability: id("write-artifact", as: ApprovalCapabilityIDKind.self),
                target: id("artifact:report", as: ApprovalTargetKind.self),
                normalizedParameters: ["path": .string("/tmp/report.txt")]
            ),
            applicationID: id("app-notes", as: ApprovalApplicationIDKind.self)
        )
        return try ApprovalActionBinding(payload: payload)
    }

    private func detail(
        requestID: String = "approval-1",
        operationID: String = "op-1",
        position: UInt64 = 49,
        status: ApprovalLifecycleStatus = .pending,
        decisionID: String? = nil,
        decidedAt: String? = nil,
        invalidatedAt: String? = nil,
        expiresAt: String? = "2026-11-28T19:30:00Z",
        binding: ApprovalActionBinding? = nil
    ) throws -> ApprovalRequestDetail {
        ApprovalRequestDetail(
            approvalRequestID: id(requestID, as: ApprovalRequestIDKind.self),
            objectiveID: id("objective-1", as: ObjectiveIDKind.self),
            operationID: id(operationID, as: ApprovalOperationIDKind.self),
            hostPosition: HostPosition(position),
            isConsequential: true,
            status: status,
            createdAt: date("2026-11-28T19:00:00Z"),
            expiresAt: expiresAt.map { date($0) },
            invalidatedAt: invalidatedAt.map { date($0) },
            decisionID: decisionID.map { id($0, as: ApprovalDecisionIDKind.self) },
            decidedAt: decidedAt.map { date($0) },
            binding: try binding ?? self.binding()
        )
    }

    private func clientEnvelope(
        messageID: String = "msg-client",
        correlationID: String = "corr-client",
        idempotency: String? = "idem-client"
    ) -> MessageEnvelope {
        MessageEnvelope(
            messageID: id(messageID, as: MessageIDKind.self),
            correlationID: id(correlationID, as: CorrelationIDKind.self),
            sessionID: id("session-001", as: SessionIDKind.self),
            payloadKind: .request,
            idempotencyKey: idempotency.map { id($0, as: IdempotencyKeyKind.self) },
            origin: .client
        )
    }

    private func hostEnvelope(
        messageID: String = "msg-host",
        correlationID: String = "corr-host",
        causationID: String? = nil,
        position: UInt64,
        payloadKind: PayloadKind = .response
    ) -> MessageEnvelope {
        MessageEnvelope(
            messageID: id(messageID, as: MessageIDKind.self),
            correlationID: id(correlationID, as: CorrelationIDKind.self),
            causationID: causationID.map { id($0, as: CausationIDKind.self) },
            sessionID: id("session-001", as: SessionIDKind.self),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            hostPosition: HostPosition(position),
            payloadKind: payloadKind,
            origin: .host
        )
    }

    private func relabeledAsBaseline(_ name: String) throws -> Data {
        var text = String(decoding: try fixtureData(name), as: UTF8.self)
        text = text.replacingOccurrences(
            of: "\"protocolVersion\": \"1.3.0\"",
            with: "\"protocolVersion\": \"1.2.0\""
        )
        text = text.replacingOccurrences(
            of: "\"schemaVersion\": \"1.3.0\"",
            with: "\"schemaVersion\": \"1.2.0\""
        )
        return Data(text.utf8)
    }

    private func commit(
        decision: ApprovalDecisionKind = .approve,
        status: ApprovalLifecycleStatus = .approved,
        decisionID: String = "decision-1",
        position: UInt64 = 49,
        decidedAt: String = "2026-11-28T19:05:00Z",
        committedAt: String = "2026-11-28T19:05:00Z",
        wasDuplicate: Bool = false,
        binding: ApprovalActionBinding? = nil
    ) throws -> ApprovalDecisionCommit {
        let detail = try self.detail(
            position: position,
            status: status,
            decisionID: decisionID,
            decidedAt: decidedAt,
            binding: binding
        )
        return ApprovalDecisionCommit(
            approvalRequestID: detail.approvalRequestID,
            decisionID: detail.decisionID!,
            decision: decision,
            hostPosition: HostPosition(position),
            committedAt: date(committedAt),
            wasDuplicate: wasDuplicate,
            updatedState: detail
        )
    }

    private func decisionMessage(
        _ commit: ApprovalDecisionCommit,
        status: CommandStatus = .completed,
        acceptedMessageID: String? = "msg-client",
        causationID: String? = nil,
        envelopePosition: UInt64 = 49
    ) -> ContractMessage {
        let result = CommandResult(
            status: status,
            hostPosition: HostPosition(envelopePosition),
            acceptedMessageID: acceptedMessageID.map { id($0, as: MessageIDKind.self) },
            typedResult: .approvalDecision(.committed(commit))
        )
        return ContractMessage(
            envelope: hostEnvelope(
                causationID: causationID,
                position: envelopePosition
            ),
            payload: .response(.commandResult(result))
        )
    }

    // MARK: - Exact profile gating

    @Test("Relabeled 1.3 approval submission is rejected as 1.2")
    func relabeledSubmissionIsRejected() throws {
        let data = try relabeledAsBaseline("request-approval-decision")
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.decode(data)
        }
    }

    @Test("Relabeled 1.3 detail snapshot, delta, and event are rejected as 1.2")
    func relabeledDetailSurfacesAreRejected() throws {
        for fixture in ["sync-approval-details", "sync-delta", "event-approval-state"] {
            // Only sync-approval-details and event-approval-state carry typed 1.3 details.
            // sync-delta is a baseline 1.2 fixture and must remain valid after relabeling.
            if fixture == "sync-delta" {
                #expect(try JSONContractCoder.decode(fixtureData(fixture)).envelope.protocolVersion == .v1_2_0)
                continue
            }
            let data = try relabeledAsBaseline(fixture)
            #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
                _ = try JSONContractCoder.decode(data)
            }
        }
    }

    @Test("Relabeled 1.3 typed delta is rejected while a 1.2 delta remains valid")
    func relabeledTypedDeltaIsRejected() throws {
        let detail = try detail(position: 50, status: .pending)
        let delta = ProjectionDelta(
            projection: .approvalDetails,
            fromPosition: HostPosition(49),
            toPosition: HostPosition(50),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            changes: [.approvalDetailUpserted(detail)]
        )
        let message = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-1", as: MessageIDKind.self),
                correlationID: id("corr-1", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                hostIdentity: id("host-primary", as: HostIdentityKind.self),
                hostPosition: HostPosition(50),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .response,
                origin: .host
            ),
            payload: .response(.synchronization(.delta(delta)))
        )
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.encode(message)
        }
        #expect(try JSONContractCoder.decode(fixtureData("sync-delta")).envelope.protocolVersion == .v1_2_0)
    }

    @Test("Relabeled 1.3 approval query and result are rejected as 1.2")
    func relabeledHistoryIsRejected() throws {
        let query = QueryRequest(query: .approvalHistory(ApprovalHistoryRequest(limit: 10)))
        let request = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-q", as: MessageIDKind.self),
                correlationID: id("corr-q", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(.query(query))
        )
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.encode(request)
        }

        let data = try relabeledAsBaseline("response-approval-history")
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.decode(data)
        }
    }

    @Test("Relabeled 1.3 decision result is rejected as 1.2")
    func relabeledDecisionResultIsRejected() throws {
        let data = try relabeledAsBaseline("response-approval-decision")
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.decode(data)
        }
    }

    @Test("relabeled 1.3 approval-details projection query is rejected as 1.2")
    func relabeledApprovalDetailsProjectionQueryIsRejected() throws {
        let request = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-q-details", as: MessageIDKind.self),
                correlationID: id("corr-q-details", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(.query(QueryRequest(query: .projection(.approvalDetails))))
        )
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.encode(request)
        }
    }

    @Test("relabeled 1.3 approval-details synchronization open is rejected as 1.2")
    func relabeledApprovalDetailsSynchronizationOpenIsRejected() throws {
        let request = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-sync-open", as: MessageIDKind.self),
                correlationID: id("corr-sync-open", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(
                .synchronize(
                    SynchronizationRequest(
                        operation: .open(projection: .approvalDetails, cursor: nil)
                    )
                )
            )
        )
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.encode(request)
        }
    }

    @Test("relabeled 1.3 approval-details synchronization applied is rejected as 1.2")
    func relabeledApprovalDetailsSynchronizationAppliedIsRejected() throws {
        let request = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-sync-applied", as: MessageIDKind.self),
                correlationID: id("corr-sync-applied", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(
                .synchronize(
                    SynchronizationRequest(
                        operation: .applied(projection: .approvalDetails, position: HostPosition(49))
                    )
                )
            )
        )
        #expect(throws: ContractValidationError.approvalSurfaceRequiresProtocol(required: .v1_3_0)) {
            _ = try JSONContractCoder.encode(request)
        }
    }

    @Test("valid 1.3 approval request/response surfaces remain accepted and 1.2 request surfaces remain accepted")
    func approvalSurfaceProfileGatingPreservesValidSurfaces() throws {
        let approvalDetailsQuery = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-q-details-v13", as: MessageIDKind.self),
                correlationID: id("corr-q-details-v13", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_3_0,
                schemaVersion: .v1_3_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(.query(QueryRequest(query: .projection(.approvalDetails))))
        )
        #expect(try JSONContractCoder.encode(approvalDetailsQuery).isEmpty == false)

        let approvalDetailsSyncOpen = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-sync-open-v13", as: MessageIDKind.self),
                correlationID: id("corr-sync-open-v13", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_3_0,
                schemaVersion: .v1_3_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(
                .synchronize(
                    SynchronizationRequest(
                        operation: .open(projection: .approvalDetails, cursor: HostPosition(49))
                    )
                )
            )
        )
        #expect(try JSONContractCoder.encode(approvalDetailsSyncOpen).isEmpty == false)

        let valid13Request = try JSONContractCoder.decode(fixtureData("request-approval-decision"))
        #expect(valid13Request.envelope.protocolVersion == .v1_3_0)
        let valid13Response = try JSONContractCoder.decode(fixtureData("response-approval-decision"))
        #expect(valid13Response.envelope.protocolVersion == .v1_3_0)

        let approvalsProjectionQuery = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-q-approvals-v12", as: MessageIDKind.self),
                correlationID: id("corr-q-approvals-v12", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(.query(QueryRequest(query: .projection(.approvals))))
        )
        #expect(try JSONContractCoder.encode(approvalsProjectionQuery).isEmpty == false)

        let approvalsSyncOpen = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-sync-approvals-v12", as: MessageIDKind.self),
                correlationID: id("corr-sync-approvals-v12", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                origin: .client
            ),
            payload: .request(
                .synchronize(
                    SynchronizationRequest(
                        operation: .open(projection: .approvals, cursor: nil)
                    )
                )
            )
        )
        #expect(try JSONContractCoder.encode(approvalsSyncOpen).isEmpty == false)
    }

    @Test("original 1.2 fixtures and bare command surface remain valid")
    func baselineSurfaceIsPreserved() throws {
        #expect(try JSONContractCoder.decode(fixtureData("request-command")).envelope.protocolVersion == .v1_2_0)
        #expect(try JSONContractCoder.decode(fixtureData("response-command-result")).envelope.protocolVersion == .v1_2_0)

        let bare = CommandRequest(
            command: .submitApprovalDecision,
            target: .approval(id("approval-1", as: ApprovalRequestIDKind.self)),
            parameters: [:],
            payload: nil
        )
        let message = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-bare", as: MessageIDKind.self),
                correlationID: id("corr-bare", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                protocolVersion: .v1_2_0,
                schemaVersion: .v1_2_0,
                payloadKind: .request,
                idempotencyKey: id("idem-bare", as: IdempotencyKeyKind.self),
                origin: .client
            ),
            payload: .request(.command(bare))
        )
        // The surface gate permits the baseline command shape; the pre-existing typed-payload rule
        // still applies and reports its own error rather than a version-surface error.
        #expect(throws: ContractValidationError.missingCommandPayload(.submitApprovalDecision)) {
            _ = try JSONContractCoder.encode(message)
        }
    }

    // MARK: - Detail and binding consistency

    @Test("detail describing another operation than the digest covers is rejected")
    func detailOperationMustMatchBinding() throws {
        let otherBinding = try binding(operationID: "op-2")
        let detail = try detail(operationID: "op-1", position: 50, binding: otherBinding)
        let snapshot = ProjectionSnapshot(
            projection: .approvalDetails,
            hostPosition: HostPosition(50),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            payload: .approvalDetails([detail])
        )
        let message = ContractMessage(
            envelope: hostEnvelope(position: 50),
            payload: .response(.synchronization(.snapshot(snapshot)))
        )
        #expect(throws: ContractValidationError.invalidApprovalRequestDetail(
            "detail does not describe the bound operation"
        )) {
            _ = try JSONContractCoder.encode(message)
        }
    }

    @Test("objective identity must also match the binding payload")
    func detailObjectiveMustMatchBinding() throws {
        let otherBinding = try binding(objectiveID: "objective-2")
        let detail = try detail(position: 50, binding: otherBinding)
        #expect(throws: ContractValidationError.invalidApprovalRequestDetail(
            "detail does not describe the bound operation"
        )) {
            _ = try ContractValidator.validate(
                ContractMessage(
                    envelope: hostEnvelope(position: 50, payloadKind: .event),
                    payload: .event(
                        .approvalStateChanged(
                            ApprovalStateUpdate(
                                changeKind: .requestCreated,
                                hostPosition: HostPosition(50),
                                detail: detail
                            )
                        )
                    )
                )
            )
        }
    }

    // MARK: - Authoritative commit consistency

    @Test("approve commits only to approved and reject commits only to rejected")
    func commitDecisionMustMatchTerminalStatus() throws {
        let approveToRejected = try commit(decision: .approve, status: .rejected)
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "committed decision contradicts updated state"
        )) {
            _ = try JSONContractCoder.encode(decisionMessage(approveToRejected))
        }

        let rejectToApproved = try commit(decision: .reject, status: .approved)
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "committed decision contradicts updated state"
        )) {
            _ = try JSONContractCoder.encode(decisionMessage(rejectToApproved))
        }
    }

    @Test("a committed request may never remain pending, including on replay")
    func pendingCommitIsRejectedEvenAsDuplicate() throws {
        for wasDuplicate in [false, true] {
            let pendingCommit = try commit(status: .pending, wasDuplicate: wasDuplicate)
            #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
                "committed request remains pending"
            )) {
                _ = try JSONContractCoder.encode(decisionMessage(pendingCommit))
            }
        }
    }

    @Test("decision evidence may not postdate the commit")
    func decisionEvidenceMustNotPostdateCommit() throws {
        let commit = try commit(
            decidedAt: "2026-11-28T19:05:00Z",
            committedAt: "2026-11-28T19:04:00Z"
        )
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "decision evidence postdates the commit"
        )) {
            _ = try JSONContractCoder.encode(decisionMessage(commit))
        }
    }

    @Test("commit position must match the updated state position")
    func commitPositionMustMatchUpdatedState() throws {
        let detail = try detail(
            position: 49,
            status: .approved,
            decisionID: "decision-1",
            decidedAt: "2026-11-28T19:05:00Z"
        )
        let commit = ApprovalDecisionCommit(
            approvalRequestID: detail.approvalRequestID,
            decisionID: detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(50),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: detail
        )
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "commit position does not match updated state"
        )) {
            _ = try JSONContractCoder.encode(decisionMessage(commit, envelopePosition: 50))
        }
    }

    @Test("duplicate replay preserves the original decision semantics")
    func duplicateReplayPreservesDecision() throws {
        let original = try commit(wasDuplicate: false)
        #expect(try JSONContractCoder.encode(decisionMessage(original)).isEmpty == false)

        let replay = try commit(wasDuplicate: true)
        #expect(try JSONContractCoder.encode(decisionMessage(replay)).isEmpty == false)

        let contradictoryReplay = try commit(decision: .reject, status: .approved, wasDuplicate: true)
        #expect(throws: ContractValidationError.self) {
            _ = try JSONContractCoder.encode(decisionMessage(contradictoryReplay))
        }
    }

    // MARK: - Bounded history responses

    private func historyEntry(
        requestID: String,
        position: UInt64,
        binding: ApprovalActionBinding,
        status: ApprovalLifecycleStatus = .approved
    ) throws -> ApprovalHistoryEntry {
        let detail = try detail(
            requestID: requestID,
            position: position,
            status: status,
            decisionID: "decision-\(requestID)",
            decidedAt: "2026-11-28T19:05:00Z",
            binding: binding
        )
        let commit = ApprovalDecisionCommit(
            approvalRequestID: detail.approvalRequestID,
            decisionID: detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(position),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: detail
        )
        return ApprovalHistoryEntry(detail: detail, commit: commit)
    }

    private func historyMessage(_ history: ApprovalHistory) -> ContractMessage {
        ContractMessage(
            envelope: hostEnvelope(position: 1_000),
            payload: .response(.queryResult(.approvalHistory(history)))
        )
    }

    @Test("history at maximumPageSize entries is accepted")
    func historyAtMaximumIsAccepted() throws {
        let binding = try binding()
        let entries = try (0..<Int(ContractLimits.maximumPageSize)).map { index in
            try historyEntry(
                requestID: String(format: "approval-%04d", index),
                position: UInt64(index + 1),
                binding: binding
            )
        }
        let history = ApprovalHistory(
            hostPosition: HostPosition(1_000),
            generatedAt: date("2026-11-28T19:15:00Z"),
            entries: entries
        )
        #expect(history.entries.count == Int(ContractLimits.maximumPageSize))
        #expect(try JSONContractCoder.encode(historyMessage(history)).isEmpty == false)
    }

    @Test("history beyond maximumPageSize entries is rejected")
    func historyBeyondMaximumIsRejected() throws {
        let binding = try binding()
        let entries = try (0...Int(ContractLimits.maximumPageSize)).map { index in
            try historyEntry(
                requestID: String(format: "approval-%04d", index),
                position: UInt64(index + 1),
                binding: binding
            )
        }
        let history = ApprovalHistory(
            hostPosition: HostPosition(1_000),
            generatedAt: date("2026-11-28T19:15:00Z"),
            entries: entries
        )
        #expect(throws: ContractValidationError.approvalHistoryResultLimitExceeded(
            count: ContractLimits.maximumPageSize + 1,
            maximum: ContractLimits.maximumPageSize
        )) {
            _ = try JSONContractCoder.encode(historyMessage(history))
        }
    }

    @Test("history ordering is deterministic and request identities are unique")
    func historyOrderingIsChecked() throws {
        let binding = try binding()
        let first = try historyEntry(requestID: "approval-1", position: 10, binding: binding)
        let second = try historyEntry(requestID: "approval-2", position: 20, binding: binding)

        func message(_ entries: [ApprovalHistoryEntry]) -> ContractMessage {
            historyMessage(
                ApprovalHistory(
                    hostPosition: HostPosition(1_000),
                    generatedAt: date("2026-11-28T19:15:00Z"),
                    entries: entries
                )
            )
        }

        #expect(try JSONContractCoder.encode(message([first, second])).isEmpty == false)
        #expect(throws: ContractValidationError.invalidApprovalRequestDetail(
            "history is not deterministically ordered"
        )) {
            _ = try JSONContractCoder.encode(message([second, first]))
        }

        let repeated = ApprovalHistoryEntry(detail: first.detail, commit: first.commit)
        #expect(throws: ContractValidationError.invalidApprovalRequestDetail("history repeats a request")) {
            _ = try JSONContractCoder.encode(message([first, repeated]))
        }
    }

    @Test("history detail, commit, and host positions and correlations are checked")
    func historyCorrelationIsChecked() throws {
        let binding = try binding()
        let entry = try historyEntry(requestID: "approval-1", position: 10, binding: binding)

        func message(_ history: ApprovalHistory) -> ContractMessage { historyMessage(history) }
        func history(_ entries: [ApprovalHistoryEntry], position: UInt64 = 1_000) -> ApprovalHistory {
            ApprovalHistory(
                hostPosition: HostPosition(position),
                generatedAt: date("2026-11-28T19:15:00Z"),
                entries: entries
            )
        }

        #expect(try JSONContractCoder.encode(message(history([entry]))).isEmpty == false)

        let mismatchedCommit = ApprovalDecisionCommit(
            approvalRequestID: entry.detail.approvalRequestID,
            decisionID: entry.detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(10),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: try detail(
                requestID: "approval-1",
                position: 11,
                status: .approved,
                decisionID: "decision-approval-1",
                decidedAt: "2026-11-28T19:05:00Z",
                binding: binding
            )
        )
        let mismatchedEntry = ApprovalHistoryEntry(
            detail: entry.detail,
            commit: mismatchedCommit
        )
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "history commit is not correlated with its detail"
        )) {
            _ = try JSONContractCoder.encode(message(history([mismatchedEntry])))
        }

        let missingCommit = ApprovalHistoryEntry(detail: entry.detail, commit: nil)
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "decided history entry lacks a commit"
        )) {
            _ = try JSONContractCoder.encode(message(history([missingCommit])))
        }

        let futureCommit = ApprovalDecisionCommit(
            approvalRequestID: entry.detail.approvalRequestID,
            decisionID: entry.detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(1_001),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: entry.detail
        )
        let futureEntry = ApprovalHistoryEntry(detail: entry.detail, commit: futureCommit)
        #expect(throws: ContractValidationError.self) {
            _ = try JSONContractCoder.encode(message(history([futureEntry])))
        }
    }

    // MARK: - State-change kind consistency

    private func stateUpdate(
        changeKind: ApprovalStateChangeKind,
        detail: ApprovalRequestDetail
    ) -> ContractMessage {
        ContractMessage(
            envelope: hostEnvelope(position: 50, payloadKind: .event),
            payload: .event(
                .approvalStateChanged(
                    ApprovalStateUpdate(
                        changeKind: changeKind,
                        hostPosition: HostPosition(50),
                        detail: detail
                    )
                )
            )
        )
    }

    @Test("all four change kinds accept matching detail evidence")
    func matchingStateChangeKindsAreAccepted() throws {
        let pending = try detail(position: 50, status: .pending)
        let approved = try detail(
            position: 50,
            status: .approved,
            decisionID: "decision-1",
            decidedAt: "2026-11-28T19:05:00Z"
        )
        let invalidated = try detail(
            position: 50,
            status: .invalidated,
            invalidatedAt: "2026-11-28T19:10:00Z"
        )
        let expired = try detail(position: 50, status: .expired)

        let updates: [ApprovalStateUpdate] = [
            ApprovalStateUpdate(changeKind: .requestCreated, hostPosition: HostPosition(50), detail: pending),
            ApprovalStateUpdate(changeKind: .decisionCommitted, hostPosition: HostPosition(50), detail: approved),
            ApprovalStateUpdate(changeKind: .invalidated, hostPosition: HostPosition(50), detail: invalidated),
            ApprovalStateUpdate(changeKind: .expired, hostPosition: HostPosition(50), detail: expired)
        ]
        for update in updates {
            let message = ContractMessage(
                envelope: hostEnvelope(position: 50, payloadKind: .event),
                payload: .event(.approvalStateChanged(update))
            )
            #expect(try JSONContractCoder.encode(message).isEmpty == false)
        }
    }

    @Test("contradictory state-change kinds are rejected")
    func contradictoryStateChangeKindsAreRejected() throws {
        let approved = try detail(
            position: 50,
            status: .approved,
            decisionID: "decision-1",
            decidedAt: "2026-11-28T19:05:00Z"
        )
        let pending = try detail(position: 50, status: .pending)
        let invalidated = try detail(
            position: 50,
            status: .invalidated,
            invalidatedAt: "2026-11-28T19:10:00Z"
        )

        let contradictions: [ApprovalStateUpdate] = [
            ApprovalStateUpdate(changeKind: .requestCreated, hostPosition: HostPosition(50), detail: approved),
            ApprovalStateUpdate(changeKind: .decisionCommitted, hostPosition: HostPosition(50), detail: pending),
            ApprovalStateUpdate(changeKind: .invalidated, hostPosition: HostPosition(50), detail: approved),
            ApprovalStateUpdate(changeKind: .expired, hostPosition: HostPosition(50), detail: invalidated)
        ]
        for update in contradictions {
            let message = ContractMessage(
                envelope: hostEnvelope(position: 50, payloadKind: .event),
                payload: .event(.approvalStateChanged(update))
            )
            #expect(throws: ContractValidationError.self) {
                _ = try JSONContractCoder.encode(message)
            }
        }
    }

    // MARK: - Decision response correlation

    private func rejection(
        approvalRequestID: String? = "approval-1",
        status: ApprovalDecisionStatus = .bindingMismatch
    ) -> ApprovalDecisionRejection {
        ApprovalDecisionRejection(
            approvalRequestID: approvalRequestID.map { id($0, as: ApprovalRequestIDKind.self) },
            decisionID: id("decision-1", as: ApprovalDecisionIDKind.self),
            status: status,
            code: "binding_mismatch",
            message: "The observed binding did not match Host authority."
        )
    }

    private func rejectionMessage(
        _ rejection: ApprovalDecisionRejection,
        acceptedMessageID: String? = "msg-client",
        causationID: String? = nil
    ) -> ContractMessage {
        ContractMessage(
            envelope: hostEnvelope(causationID: causationID, position: 49),
            payload: .response(
                .commandResult(
                    CommandResult(
                        status: .rejected,
                        acceptedMessageID: acceptedMessageID.map { id($0, as: MessageIDKind.self) },
                        typedResult: .approvalDecision(.rejected(rejection))
                    )
                )
            )
        )
    }

    @Test("valid typed results with matching or absent causation anchors are accepted")
    func validDecisionCorrelationIsAccepted() throws {
        let commit = try commit()
        #expect(try JSONContractCoder.encode(decisionMessage(commit)).isEmpty == false)
        #expect(try JSONContractCoder.encode(
            decisionMessage(commit, acceptedMessageID: "msg-client", causationID: "msg-client")
        ).isEmpty == false)
        #expect(try JSONContractCoder.encode(rejectionMessage(rejection())).isEmpty == false)
    }

    @Test("accepted message and causation must not contradict each other")
    func acceptedMessageMustMatchCausation() throws {
        let commit = try commit()
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "accepted message does not match causation"
        )) {
            _ = try JSONContractCoder.encode(
                decisionMessage(commit, acceptedMessageID: "msg-client", causationID: "msg-other")
            )
        }
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "causation requires an accepted message identifier"
        )) {
            _ = try JSONContractCoder.encode(
                decisionMessage(commit, acceptedMessageID: nil, causationID: "msg-client")
            )
        }
    }

    @Test("typed result status must agree with the command result status")
    func typedResultMustAgreeWithCommandStatus() throws {
        let commit = try commit()
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "committed decision has a non-terminal command status"
        )) {
            _ = try JSONContractCoder.encode(decisionMessage(commit, status: .rejected))
        }
        let completedRejection = ContractMessage(
            envelope: hostEnvelope(position: 49),
            payload: .response(
                .commandResult(
                    CommandResult(
                        status: .completed,
                        hostPosition: HostPosition(49),
                        acceptedMessageID: id("msg-client", as: MessageIDKind.self),
                        typedResult: .approvalDecision(.rejected(rejection()))
                    )
                )
            )
        )
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "rejected decision has a non-rejection command status"
        )) {
            _ = try JSONContractCoder.encode(completedRejection)
        }
    }

    @Test("a typed rejection must identify the approval request")
    func rejectionMustIdentifyApprovalRequest() {
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "rejection does not identify an approval request"
        )) {
            _ = try JSONContractCoder.encode(rejectionMessage(rejection(approvalRequestID: nil)))
        }
    }

    @Test("generic completed results cannot carry approval authority")
    func genericCompletedResultCannotSmuggleApproval() throws {
        let envelope = hostEnvelope(position: 49)
        let approved = ContractMessage(
            envelope: envelope,
            payload: .response(
                .commandResult(
                    CommandResult(
                        status: .completed,
                        hostPosition: HostPosition(49),
                        acceptedMessageID: id("msg-client", as: MessageIDKind.self),
                        result: [
                            "approvalRequestID": .string("approval-1"),
                            "decision": .string("approve")
                        ]
                    )
                )
            )
        )
        #expect(throws: ContractValidationError.invalidApprovalDecisionResult(
            "generic command result cannot carry approval authority"
        )) {
            _ = try JSONContractCoder.encode(approved)
        }

        let benign = ContractMessage(
            envelope: envelope,
            payload: .response(
                .commandResult(CommandResult(status: .completed, result: ["legacy": .bool(true)]))
            )
        )
        #expect(try JSONContractCoder.encode(benign).isEmpty == false)
    }

    @Test("non-authoritative failure and unavailable responses remain valid")
    func nonAuthoritativeFailuresRemainValid() throws {
        let failure = ContractMessage(
            envelope: hostEnvelope(position: 49),
            payload: .response(
                .commandResult(
                    CommandResult(
                        status: .failed,
                        hostPosition: HostPosition(49),
                        result: ["approvalRequestID": .string("approval-1"), "reason": .string("busy")]
                    )
                )
            )
        )
        #expect(try JSONContractCoder.encode(failure).isEmpty == false)

        let unavailable = ContractMessage(
            envelope: MessageEnvelope(
                messageID: id("msg-u", as: MessageIDKind.self),
                correlationID: id("corr-u", as: CorrelationIDKind.self),
                sessionID: id("session-001", as: SessionIDKind.self),
                payloadKind: .response,
                origin: .host
            ),
            payload: .response(
                .synchronization(
                    .unavailable(
                        ErrorPayload(
                            classification: .hostCondition,
                            code: "unavailable",
                            message: "Approval authority is unavailable.",
                            retry: .afterResynchronization
                        )
                    )
                )
            )
        )
        #expect(try JSONContractCoder.encode(unavailable).isEmpty == false)
    }

    // MARK: - Legacy alias

    @Test("legacy v1 alias keeps its 1.2.0 meaning")
    func legacyAliasKeepsBaselineMeaning() {
        #expect(ContractProfiles.v1 == ContractProfiles.v1_2_0)
        #expect(ContractProfiles.v1.protocolVersion == .v1_2_0)
        #expect(ContractProfiles.v1.schemaVersion == .v1_2_0)
        #expect(ContractProfiles.v1.supportedProtocolRange.supports(.v1_2_0))
        #expect(!ContractProfiles.v1.supportedProtocolRange.supports(.v1_3_0))
        #expect(ContractProfiles.current == ContractProfiles.v2_0_0)
    }
}
