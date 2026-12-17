import EverydayContract
import Foundation
import Testing

/// Management Contract surface: typed device/model queries,
/// typed device-revocation command/result, validator wiring, and the
/// backward-decodable relay fields on `HostManagementStatus`.
@Suite("Management contracts")
struct ManagementContractTests {

    private func makeRequestEnvelope(idempotencyKey: String? = nil) throws -> MessageEnvelope {
        guard let messageID = MessageID(rawValue: UUID().uuidString),
              let correlationID = CorrelationID(rawValue: UUID().uuidString),
              let deviceID = DeviceID(rawValue: "device-1"),
              let sessionID = SessionID(rawValue: "session-1")
        else { throw TestFailure.invalidID }
        return MessageEnvelope(
            messageID: messageID,
            correlationID: correlationID,
            causationID: nil,
            sessionID: sessionID,
            deviceID: deviceID,
            hostIdentity: nil,
            hostPosition: nil,
            protocolVersion: ContractProfiles.current.protocolVersion,
            schemaVersion: ContractProfiles.current.schemaVersion,
            payloadKind: .request,
            idempotencyKey: idempotencyKey.flatMap { IdempotencyKey(rawValue: $0) },
            origin: .client
        )
    }

    private enum TestFailure: Error { case invalidID }

    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(T.self, from: data)
    }

    @Test("management query kinds round-trip")
    func managementQueryKindsRoundTrip() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        #expect(try roundTrip(QueryKind.deviceList) == .deviceList)
        #expect(try roundTrip(QueryKind.modelInventory) == .modelInventory)
        #expect(try roundTrip(QueryKind.deviceDetail(DeviceDetailRequest(deviceID: deviceID)))
            == .deviceDetail(DeviceDetailRequest(deviceID: deviceID)))
    }

    @Test("management query results round-trip")
    func managementQueryResultsRoundTrip() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        let summary = DeviceManagementSummary(
            deviceID: deviceID,
            displayName: "Desk Mac",
            pairedAt: Date(timeIntervalSince1970: 1_700_000_000),
            isRevoked: false
        )
        #expect(try roundTrip(QueryResult.deviceList(DeviceList(devices: [summary])))
            == .deviceList(DeviceList(devices: [summary])))
        #expect(try roundTrip(QueryResult.deviceDetail(DeviceDetail(summary: summary, hasActiveSession: true)))
            == .deviceDetail(DeviceDetail(summary: summary, hasActiveSession: true)))
        let inventory = ModelInventory(
            models: [
                ModelInventoryEntry(
                    modelID: "llama-test",
                    digest: "abc",
                    supportsToolCalling: true,
                    isLoaded: true,
                    isActive: true
                )
            ],
            activeModelID: "llama-test"
        )
        #expect(try roundTrip(QueryResult.modelInventory(inventory)) == .modelInventory(inventory))
    }

    @Test("device revocation payloads round-trip")
    func deviceRevocationPayloadsRoundTrip() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        #expect(try roundTrip(CommandPayload.deviceRevocation(DeviceRevocationRequest(deviceID: deviceID)))
            == .deviceRevocation(DeviceRevocationRequest(deviceID: deviceID)))
        let result = DeviceRevocationResult(deviceID: deviceID, wasRevoked: true, isRevoked: true)
        #expect(try roundTrip(CommandResultPayload.deviceRevocation(result)) == .deviceRevocation(result))
    }

    @Test("validator accepts revokeDevice with matching device target")
    func validatorAcceptsRevokeDevice() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        let targetID = DeviceID(rawValue: "device-1")!
        let command = CommandRequest(
            command: .revokeDevice,
            target: .device(targetID),
            parameters: [:],
            payload: .deviceRevocation(DeviceRevocationRequest(deviceID: deviceID))
        )
        let message = ContractMessage(
            envelope: try makeRequestEnvelope(idempotencyKey: "revoke-1"),
            payload: .request(.command(command))
        )
        try ContractValidator.validate(message)
    }

    @Test("validator rejects revokeDevice with mismatched target")
    func validatorRejectsMismatchedRevokeTarget() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        let otherID = DeviceID(rawValue: "device-2")!
        let command = CommandRequest(
            command: .revokeDevice,
            target: .device(otherID),
            parameters: [:],
            payload: .deviceRevocation(DeviceRevocationRequest(deviceID: deviceID))
        )
        let message = ContractMessage(
            envelope: try makeRequestEnvelope(idempotencyKey: "revoke-2"),
            payload: .request(.command(command))
        )
        #expect(throws: ContractValidationError.deviceTargetMismatch) {
            try ContractValidator.validate(message)
        }
    }

    @Test("validator rejects revokeDevice carrying a different payload kind")
    func validatorRejectsWrongRevokePayload() throws {
        let targetID = DeviceID(rawValue: "device-1")!
        let command = CommandRequest(
            command: .revokeDevice,
            target: .device(targetID),
            parameters: [:],
            payload: .objectiveCreation(ObjectiveCreation(statement: ObjectiveStatement("x")!))
        )
        let message = ContractMessage(
            envelope: try makeRequestEnvelope(idempotencyKey: "revoke-3"),
            payload: .request(.command(command))
        )
        #expect(throws: ContractValidationError.unexpectedCommandPayload(.revokeDevice)) {
            try ContractValidator.validate(message)
        }
    }

    private func makeStatus(relayEnabled: Bool = false) -> HostManagementStatus {
        HostManagementStatus(
            lifecycleMode: "supervised",
            controlGeneration: 1,
            interactionYielded: false,
            hostState: "running",
            readiness: "ready",
            serviceCount: 3,
            healthyServiceCount: 3,
            persistenceHealthy: true,
            auditIntegrityHealthy: true,
            auditEntryCount: 10,
            schemaVersion: 1,
            logLevel: "info",
            inferenceProvider: "mock",
            inferenceModel: "llama-test",
            inferenceEndpoint: "http://127.0.0.1:11434",
            modelAvailability: "ready",
            modelProbed: true,
            networkingManagedInterfaces: false,
            networkingConfiguredEndpoint: nil,
            communicationMailValidationComplete: false,
            communicationInboundMessagesSupported: false,
            storageDatabasePresent: true,
            storageDatabaseBytes: 1234,
            storageFreeBytes: nil,
            storageTotalBytes: nil,
            maintenanceCanRestoreExecution: false,
            maintenanceUpdateBoundary: "host-owned explicit authorization only",
            relayEnabled: relayEnabled,
            relayHost: relayEnabled ? "relay.example.com" : nil,
            relayPublicPort: relayEnabled ? 9444 : nil,
            relayRegistrationPort: relayEnabled ? 9443 : nil,
            relayUseTLS: relayEnabled,
            relayRegistrationState: relayEnabled ? "configured" : "notConfigured"
        )
    }

    @Test("HostManagementStatus relay fields round-trip")
    func relayFieldsRoundTrip() throws {
        let status = makeStatus(relayEnabled: true)
        let decoded = try roundTrip(status)
        #expect(decoded == status)
        #expect(decoded.relayRegistrationState == "configured")
    }

    @Test("HostManagementStatus without relay keys decodes with defaults (legacy payload)")
    func relayFieldsLegacyDecode() throws {
        let status = makeStatus()
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(status)) as! [String: Any]
        for key in ["relayEnabled", "relayHost", "relayPublicPort", "relayRegistrationPort", "relayUseTLS", "relayRegistrationState"] {
            object.removeValue(forKey: key)
        }
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(HostManagementStatus.self, from: legacyData)
        #expect(decoded.relayEnabled == false)
        #expect(decoded.relayHost == nil)
        #expect(decoded.relayPublicPort == nil)
        #expect(decoded.relayRegistrationPort == nil)
        #expect(decoded.relayUseTLS == false)
        #expect(decoded.relayRegistrationState == nil)
        #expect(decoded.hostState == "running")
    }

    @Test("management payloads carry no credential-shaped fields")
    func managementPayloadsCarryNoSecrets() throws {
        let deviceID = RemoteDeviceID(rawValue: "device-1")!
        let summary = DeviceManagementSummary(
            deviceID: deviceID,
            displayName: "Desk Mac",
            pairedAt: Date(timeIntervalSince1970: 1_700_000_000),
            isRevoked: false
        )
        let encoded = String(decoding: try JSONEncoder().encode(summary), as: UTF8.self).lowercased()
        for forbidden in ["token", "secret", "privatekey", "publickey", "password"] {
            #expect(!encoded.contains(forbidden))
        }
    }
}
