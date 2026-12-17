import EverydayContract
import Foundation
import Testing

@Suite("Contract fixture compatibility")
struct FixtureTests {
    @Test("All shipped fixtures decode and re-encode without field loss")
    func allFixturesRoundTrip() throws {
        let names = [
            "request-command",
            "response-snapshot",
            "response-command-result",
            "event-projection",
            "error-stale",
            "sync-delta",
            "heartbeat",
            "acknowledgement",
            "request-approval-decision",
            "response-approval-decision",
            "sync-approval-details",
            "event-approval-state",
            "response-approval-history"
        ]

        for name in names {
            let original = try fixtureData(name)
            let message = try JSONContractCoder.decode(original)
            let encoded = try JSONContractCoder.encode(message)
            #expect(try jsonObjectsEqual(original, encoded), "Fixture \(name) changed on re-encode")
        }
    }

    @Test("Command fixture carries typed createObjective intent")
    func commandFixture() throws {
        let message = try fixtureMessage("request-command")
        #expect(message.envelope.payloadKind == .request)
        #expect(message.envelope.idempotencyKey?.rawValue == "idem-001")
        #expect(message.envelope.origin == .client)

        guard case let .request(.command(command)) = message.payload else {
            Issue.record("Expected a command request")
            return
        }
        #expect(command.command == .createObjective)
        #expect(command.target == ContractTarget.none)
        #expect(command.parameters.isEmpty)
        guard case let .objectiveCreation(creation)? = command.payload else {
            Issue.record("Expected a typed objective creation payload")
            return
        }
        #expect(creation.statement.rawValue == "Prepare a summary")
    }

    @Test("Typed command result fixture carries the Host-generated objective identifier")
    func typedCommandResultFixture() throws {
        let message = try fixtureMessage("response-command-result")
        #expect(message.envelope.hostPosition == HostPosition(47))

        guard case let .response(.commandResult(result)) = message.payload else {
            Issue.record("Expected a command result")
            return
        }
        #expect(result.status == .completed)
        #expect(result.result == nil)
        guard case let .objectiveCreation(creation)? = result.typedResult else {
            Issue.record("Expected a typed objective creation result")
            return
        }
        #expect(creation.createdObjectiveID.rawValue == "objective-001")
    }

    @Test("Snapshot fixture is Host-authored and positioned")
    func snapshotFixture() throws {
        let message = try fixtureMessage("response-snapshot")
        #expect(message.envelope.origin == .host)
        #expect(message.envelope.hostPosition == HostPosition(42))
        #expect(message.envelope.hostIdentity?.rawValue == "host-primary")

        guard case let .response(.synchronization(.snapshot(snapshot))) = message.payload else {
            Issue.record("Expected a synchronization snapshot")
            return
        }
        #expect(snapshot.projection == .tasks)
        #expect(snapshot.hostPosition == message.envelope.hostPosition)
        #expect(snapshot.hostIdentity == message.envelope.hostIdentity)
        guard case let .tasks(tasks) = snapshot.payload else {
            Issue.record("Expected a task snapshot")
            return
        }
        #expect(tasks.count == 1)
        #expect(tasks.first?.status == .active)
        #expect(tasks.first?.statement.rawValue == "Prepare a summary")
        #expect(tasks.first?.verificationState == .pending)
    }

    @Test("Projection event references content instead of embedding a body")
    func projectionEventFixture() throws {
        let message = try fixtureMessage("event-projection")
        #expect(message.envelope.payloadKind == .event)
        #expect(message.envelope.hostPosition == HostPosition(43))

        guard case let .event(.projectionChanged(.conversationMessageAppended(reference))) = message.payload else {
            Issue.record("Expected a conversation message projection event")
            return
        }
        #expect(reference.contentReferenceID.rawValue == "content-007")
        #expect(reference.channel == .messages)
        #expect(reference.senderHandle == "owner-handle")
    }

    @Test("Error fixture uses the stale-consistency classification")
    func errorFixture() throws {
        let message = try fixtureMessage("error-stale")
        guard case let .error(error) = message.payload else {
            Issue.record("Expected an error payload")
            return
        }
        #expect(error.classification == .staleConsistency)
        #expect(error.retry == .afterResynchronization)
        #expect(error.nextStep?.isEmpty == false)
    }

    @Test("Heartbeat fixture needs no session or device binding")
    func heartbeatFixture() throws {
        let message = try fixtureMessage("heartbeat")
        #expect(message.envelope.sessionID == nil)
        #expect(message.envelope.deviceID == nil)
        guard case let .heartbeat(heartbeat) = message.payload else {
            Issue.record("Expected a heartbeat payload")
            return
        }
        #expect(heartbeat.state == .live)
    }

    @Test("Acknowledgement meanings remain distinct")
    func acknowledgementFixture() throws {
        let message = try fixtureMessage("acknowledgement")
        guard case let .acknowledgement(acknowledgement) = message.payload else {
            Issue.record("Expected an acknowledgement payload")
            return
        }
        #expect(acknowledgement.meaning == .transportReceipt)
        #expect(acknowledgement.meaning != .hostAcceptance)
        #expect(acknowledgement.meaning != .completionOutcome)
    }

    @Test("Approval fixtures carry typed decision, detail, state, and history values")
    func approvalFixtures() throws {
        let submission = try fixtureMessage("request-approval-decision")
        #expect(submission.envelope.protocolVersion == .v1_3_0)
        guard case let .request(.command(command)) = submission.payload,
              case let .approvalDecisionSubmission(decision) = command.payload else {
            Issue.record("Expected a typed approval decision submission")
            return
        }
        #expect(command.target == ContractTarget.approval(decision.approvalRequestID))
        #expect(decision.decision == .approve)

        let commitMessage = try fixtureMessage("response-approval-decision")
        guard case let .response(.commandResult(result)) = commitMessage.payload else {
            Issue.record("Expected a command result")
            return
        }
        guard case let .approvalDecision(.committed(commit))? = result.typedResult else {
            Issue.record("Expected a committed approval decision result")
            return
        }
        #expect(commit.wasDuplicate == false)
        #expect(commit.updatedState.status == .approved)

        let snapshotMessage = try fixtureMessage("sync-approval-details")
        guard case let .response(.synchronization(.snapshot(snapshot))) = snapshotMessage.payload else {
            Issue.record("Expected a synchronization snapshot")
            return
        }
        guard case let .approvalDetails(details) = snapshot.payload else {
            Issue.record("Expected an approval detail snapshot")
            return
        }
        #expect(details.count == 1)
        #expect(details.first?.binding.hasValidDigest() == true)

        let eventMessage = try fixtureMessage("event-approval-state")
        guard case let .event(.approvalStateChanged(update)) = eventMessage.payload else {
            Issue.record("Expected an approval state event")
            return
        }
        #expect(update.changeKind == .decisionCommitted)
        #expect(update.detail.status == .rejected)

        let historyMessage = try fixtureMessage("response-approval-history")
        guard case let .response(.queryResult(.approvalHistory(history))) = historyMessage.payload else {
            Issue.record("Expected an approval history result")
            return
        }
        #expect(history.entries.count == 1)
        #expect(history.entries.first?.commit?.decision == .approve)
    }
}
