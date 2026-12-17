import EverydayContract
import Foundation
import Testing

@Suite("Contract 2.0.0 approval wire contract")
struct ApprovalContractTests {
    private static let digest = "5203894db77b42fe9fd1bd68db0a642beeef4c4f4a2cade76c8443d7b290396f"

    private func date(_ value: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)!
    }

    private func id<T: ContractIdentifierKind>(_ value: String, as type: T.Type = T.self) -> ContractIdentifier<T> {
        ContractIdentifier<T>(rawValue: value)!
    }

    private func binding() throws -> ApprovalActionBinding {
        let payload = ApprovalBindingPayload(
            objectiveID: id("objective-1", as: ObjectiveIDKind.self),
            operationID: id("op-1", as: ApprovalOperationIDKind.self),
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

    private func pendingDetail(position: UInt64 = 48) throws -> ApprovalRequestDetail {
        ApprovalRequestDetail(
            approvalRequestID: id("approval-1", as: ApprovalRequestIDKind.self),
            objectiveID: id("objective-1", as: ObjectiveIDKind.self),
            operationID: id("op-1", as: ApprovalOperationIDKind.self),
            hostPosition: HostPosition(position),
            isConsequential: true,
            status: .pending,
            createdAt: date("2026-11-28T19:00:00Z"),
            expiresAt: date("2026-11-28T19:30:00Z"),
            binding: try binding()
        )
    }

    private func decidedDetail(
        position: UInt64,
        status: ApprovalLifecycleStatus,
        decisionID: String,
        decidedAt: String
    ) throws -> ApprovalRequestDetail {
        ApprovalRequestDetail(
            approvalRequestID: id("approval-1", as: ApprovalRequestIDKind.self),
            objectiveID: id("objective-1", as: ObjectiveIDKind.self),
            operationID: id("op-1", as: ApprovalOperationIDKind.self),
            hostPosition: HostPosition(position),
            isConsequential: true,
            status: status,
            createdAt: date("2026-11-28T19:00:00Z"),
            expiresAt: date("2026-11-28T19:30:00Z"),
            decisionID: id(decisionID, as: ApprovalDecisionIDKind.self),
            decidedAt: date(decidedAt),
            binding: try binding()
        )
    }

    private func clientEnvelope(
        messageID: String,
        correlationID: String,
        idempotency: String? = "idem-001"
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
        messageID: String,
        correlationID: String,
        position: UInt64,
        payloadKind: PayloadKind
    ) -> MessageEnvelope {
        MessageEnvelope(
            messageID: id(messageID, as: MessageIDKind.self),
            correlationID: id(correlationID, as: CorrelationIDKind.self),
            sessionID: id("session-001", as: SessionIDKind.self),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            hostPosition: HostPosition(position),
            payloadKind: payloadKind,
            origin: .host
        )
    }

    private func modifiedFixture(_ name: String, _ replacements: [(String, String)]) throws -> Data {
        var text = String(decoding: try fixtureData(name), as: UTF8.self)
        for (needle, replacement) in replacements {
            guard text.contains(needle) else {
                Issue.record("Fixture \(name) did not contain \(needle)")
                return Data()
            }
            text = text.replacingOccurrences(of: needle, with: replacement)
        }
        return Data(text.utf8)
    }

    @Test("Binding digest is canonical and rejects tampering")
    func bindingDigest() throws {
        let binding = try binding()
        #expect(binding.canonicalDigest.rawValue == Self.digest)
        #expect(binding.hasValidDigest())
        #expect(try binding.payload.canonicalData() == binding.payload.canonicalData())

        var tampered = binding.payload
        tampered = ApprovalBindingPayload(
            bindingVersion: tampered.bindingVersion,
            objectiveID: tampered.objectiveID,
            operationID: tampered.operationID,
            action: ApprovalActionDescriptor(
                actionID: tampered.action.actionID,
                actionVersion: tampered.action.actionVersion,
                capability: tampered.action.capability,
                target: id("artifact:other", as: ApprovalTargetKind.self),
                normalizedParameters: tampered.action.normalizedParameters
            ),
            applicationID: tampered.applicationID,
            accountID: tampered.accountID,
            artifact: tampered.artifact
        )
        #expect(try tampered.sha256Digest() != binding.canonicalDigest)
        #expect(ApprovalDigest(Self.digest) != nil)
        #expect(ApprovalDigest(Self.digest.uppercased()) == nil)
        #expect(ApprovalDigest(String(repeating: "0", count: 63)) == nil)
    }

    @Test("Typed decision submission round-trips and requires an exact target")
    func decisionSubmission() throws {
        let submission = ApprovalDecisionSubmission(
            approvalRequestID: id("approval-1", as: ApprovalRequestIDKind.self),
            decisionID: id("decision-1", as: ApprovalDecisionIDKind.self),
            decision: .approve,
            observedBindingDigest: ApprovalDigest(Self.digest)!
        )
        let request = CommandRequest(
            command: .submitApprovalDecision,
            target: .approval(submission.approvalRequestID),
            parameters: [:],
            payload: .approvalDecisionSubmission(submission)
        )
        let message = ContractMessage(
            envelope: clientEnvelope(messageID: "msg-1", correlationID: "corr-1"),
            payload: .request(.command(request))
        )
        let data = try JSONContractCoder.encode(message)
        #expect(try JSONContractCoder.decode(data) == message)

        let mismatched = CommandRequest(
            command: .submitApprovalDecision,
            target: .approval(id("approval-2", as: ApprovalRequestIDKind.self)),
            parameters: [:],
            payload: .approvalDecisionSubmission(submission)
        )
        let badMessage = ContractMessage(
            envelope: clientEnvelope(messageID: "msg-2", correlationID: "corr-2", idempotency: "idem-2"),
            payload: .request(.command(mismatched))
        )
        #expect(throws: ContractValidationError.approvalTargetMismatch) {
            _ = try JSONContractCoder.encode(badMessage)
        }

        let untyped = CommandRequest(
            command: .submitApprovalDecision,
            target: .approval(submission.approvalRequestID),
            parameters: ["decision": .string("approve")],
            payload: nil
        )
        let untypedMessage = ContractMessage(
            envelope: clientEnvelope(messageID: "msg-3", correlationID: "corr-3", idempotency: "idem-3"),
            payload: .request(.command(untyped))
        )
        #expect(throws: ContractValidationError.self) {
            _ = try JSONContractCoder.encode(untypedMessage)
        }
    }

    @Test("Approval history query and result are bounded and positioned")
    func approvalHistory() throws {
        let query = QueryRequest(query: .approvalHistory(ApprovalHistoryRequest(limit: 25)))
        let request = ContractMessage(
            envelope: clientEnvelope(messageID: "msg-h1", correlationID: "corr-h1", idempotency: nil),
            payload: .request(.query(query))
        )
        #expect(try JSONContractCoder.decode(JSONContractCoder.encode(request)) == request)

        let excessive = QueryRequest(query: .approvalHistory(ApprovalHistoryRequest(limit: 501)))
        let badRequest = ContractMessage(
            envelope: clientEnvelope(messageID: "msg-h2", correlationID: "corr-h2", idempotency: nil),
            payload: .request(.query(excessive))
        )
        #expect(throws: ContractValidationError.approvalHistoryLimitExceeded(limit: 501, maximum: 500)) {
            _ = try JSONContractCoder.encode(badRequest)
        }

        let result = try fixtureMessage("response-approval-history")
        #expect(result.envelope.hostPosition == HostPosition(52))
        guard case let .response(.queryResult(.approvalHistory(history))) = result.payload else {
            Issue.record("Expected approval history result")
            return
        }
        #expect(history.hostPosition == result.envelope.hostPosition)
        #expect(history.entries.count == 1)
    }

    @Test("Committed decision results remain Host-positioned and authoritative")
    func committedDecisionResult() throws {
        let detail = try decidedDetail(
            position: 49,
            status: .approved,
            decisionID: "decision-1",
            decidedAt: "2026-11-28T19:05:00Z"
        )
        let commit = ApprovalDecisionCommit(
            approvalRequestID: detail.approvalRequestID,
            decisionID: detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(49),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: detail
        )
        let result = CommandResult(
            status: .completed,
            hostPosition: HostPosition(49),
            acceptedMessageID: id("msg-1", as: MessageIDKind.self),
            typedResult: .approvalDecision(.committed(commit))
        )
        let message = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-r1",
                correlationID: "corr-1",
                position: 49,
                payloadKind: .response
            ),
            payload: .response(.commandResult(result))
        )
        #expect(try JSONContractCoder.decode(JSONContractCoder.encode(message)) == message)

        let wrongPosition = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-r2",
                correlationID: "corr-1",
                position: 50,
                payloadKind: .response
            ),
            payload: .response(.commandResult(result))
        )
        #expect(throws: ContractValidationError.hostPositionMismatch) {
            _ = try JSONContractCoder.encode(wrongPosition)
        }

        let stillPending = ApprovalDecisionCommit(
            approvalRequestID: detail.approvalRequestID,
            decisionID: detail.decisionID!,
            decision: .approve,
            hostPosition: HostPosition(49),
            committedAt: date("2026-11-28T19:05:00Z"),
            wasDuplicate: false,
            updatedState: try pendingDetail(position: 49)
        )
        let falseCommit = CommandResult(
            status: .completed,
            hostPosition: HostPosition(49),
            typedResult: .approvalDecision(.committed(stillPending))
        )
        let falseMessage = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-r3",
                correlationID: "corr-1",
                position: 49,
                payloadKind: .response
            ),
            payload: .response(.commandResult(falseCommit))
        )
        #expect(throws: ContractValidationError.self) {
            _ = try JSONContractCoder.encode(falseMessage)
        }
    }

    @Test("Approval detail snapshots, deltas, and events enforce matching positions")
    func approvalStatePositions() throws {
        let detail = try pendingDetail(position: 50)
        let snapshot = ProjectionSnapshot(
            projection: .approvalDetails,
            hostPosition: HostPosition(50),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            payload: .approvalDetails([detail])
        )
        let snapshotMessage = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-s1",
                correlationID: "corr-s1",
                position: 50,
                payloadKind: .response
            ),
            payload: .response(.synchronization(.snapshot(snapshot)))
        )
        #expect(try JSONContractCoder.decode(JSONContractCoder.encode(snapshotMessage)) == snapshotMessage)

        let delta = ProjectionDelta(
            projection: .approvalDetails,
            fromPosition: HostPosition(49),
            toPosition: HostPosition(50),
            hostIdentity: id("host-primary", as: HostIdentityKind.self),
            changes: [.approvalDetailUpserted(detail)]
        )
        let deltaMessage = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-d1",
                correlationID: "corr-d1",
                position: 50,
                payloadKind: .response
            ),
            payload: .response(.synchronization(.delta(delta)))
        )
        #expect(try JSONContractCoder.decode(JSONContractCoder.encode(deltaMessage)) == deltaMessage)

        let update = ApprovalStateUpdate(
            changeKind: .requestCreated,
            hostPosition: HostPosition(50),
            detail: detail
        )
        let eventMessage = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-e1",
                correlationID: "corr-e1",
                position: 50,
                payloadKind: .event
            ),
            payload: .event(.approvalStateChanged(update))
        )
        #expect(try JSONContractCoder.decode(JSONContractCoder.encode(eventMessage)) == eventMessage)

        let wrongEvent = ContractMessage(
            envelope: hostEnvelope(
                messageID: "msg-e2",
                correlationID: "corr-e2",
                position: 51,
                payloadKind: .event
            ),
            payload: .event(.approvalStateChanged(update))
        )
        #expect(throws: ContractValidationError.approvalStatePositionMismatch) {
            _ = try JSONContractCoder.encode(wrongEvent)
        }
    }

    @Test("Approval payloads reject unknown nested fields")
    func rejectsUnknownApprovalFields() throws {
        let tampered = try modifiedFixture("request-approval-decision", [
            ("\"observedBindingDigest\":", "\"unexpected\": true,\n            \"observedBindingDigest\":")
        ])
        #expect(throws: ContractDecodingError.self) {
            _ = try JSONContractCoder.decode(tampered)
        }

        let tamperedDetail = try modifiedFixture("sync-approval-details", [
            ("\"bindingVersion\": \"v1\"", "\"bindingVersion\": \"v1\",\n                    \"unexpected\": true")
        ])
        #expect(throws: ContractDecodingError.self) {
            _ = try JSONContractCoder.decode(tamperedDetail)
        }
    }

    @Test("Version registration preserves the 1.2.0 baseline while accepting 1.3.0")
    func versionRegistration() throws {
        let baseline = try fixtureMessage("request-command")
        #expect(baseline.envelope.protocolVersion == .v1_2_0)
        let current = try fixtureMessage("request-approval-decision")
        #expect(current.envelope.protocolVersion == .v1_3_0)

        let oldVersion = try modifiedFixture("request-command", [
            ("\"protocolVersion\": \"1.2.0\"", "\"protocolVersion\": \"1.1.0\"")
        ])
        #expect(throws: ContractValidationError.unsupportedProtocolVersion(
            SemanticVersion(major: 1, minor: 1, patch: 0)
        )) {
            _ = try JSONContractCoder.decode(oldVersion)
        }
    }
}
