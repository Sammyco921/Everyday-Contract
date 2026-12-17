import CryptoKit
import EverydayContract
import Foundation
import Testing

@Suite("Remote device pairing contract types")
struct RemoteDevicePairingTests {
    @Test("ConnectionMode cases are local and remote")
    func connectionModeCases() {
        #expect(ConnectionMode.local.rawValue == "local")
        #expect(ConnectionMode.remote.rawValue == "remote")
    }

    @Test("RemoteDeviceID is created from non-empty string")
    func remoteDeviceIDCreation() {
        #expect(RemoteDeviceID(rawValue: "device-123") != nil)
        #expect(RemoteDeviceID(rawValue: "") == nil)
        #expect(RemoteDeviceID(rawValue: String(repeating: "x", count: 257)) == nil)
    }

    @Test("MessageEnvelope encodes and decodes connectionMode and remoteDeviceID")
    func messageEnvelopeRoundTrip() async throws {
        let envelope = MessageEnvelope(
            messageID: MessageID(rawValue: UUID().uuidString)!,
            correlationID: CorrelationID(rawValue: UUID().uuidString)!,
            sessionID: SessionID(rawValue: "session-1"),
            deviceID: DeviceID(rawValue: "device-1"),
            connectionMode: .remote,
            remoteDeviceID: RemoteDeviceID(rawValue: "remote-device-1"),
            payloadKind: .heartbeat,
            origin: .client
        )
        let encoded = try JSONContractCoder.encode(ContractMessage(envelope: envelope, payload: .heartbeat(.init(state: ConnectionState.live))))
        let decoded = try JSONContractCoder.decode(encoded)
        #expect(decoded.envelope.connectionMode == ConnectionMode.remote)
        #expect(decoded.envelope.remoteDeviceID?.rawValue == "remote-device-1")
        #expect(decoded.envelope.sessionID?.rawValue == "session-1")
        #expect(decoded.envelope.deviceID?.rawValue == "device-1")
        guard case let .heartbeat(decodedState) = decoded.payload else {
            Issue.record("Expected heartbeat payload, got \(decoded.payload)")
            return
        }
        #expect(decodedState.state == ConnectionState.live)
    }

    @Test("MessageEnvelope defaults connectionMode to .local when absent")
    func messageEnvelopeDefaultsLocalWhenMissing() throws {
        let messageID = MessageID(rawValue: UUID().uuidString)!
        let correlationID = CorrelationID(rawValue: UUID().uuidString)!
        let json = """
        {"envelope":{"messageID":"\(messageID.rawValue)","correlationID":"\(correlationID.rawValue)","payloadKind":"heartbeat","origin":"host","protocolVersion":"1.3.0","schemaVersion":"1.3.0"},"payload":{"kind":"heartbeat","value":{"state":"live"}}}
        """
        let data = Data(json.utf8)
        let decoded = try JSONContractCoder.decode(data)
        #expect(decoded.envelope.connectionMode == .local)
        #expect(decoded.envelope.remoteDeviceID == nil)
    }

    @Test("HostCertificatePin fingerprint is SHA-256 of DER (canonical, lowercase hex)")
    func pinFingerprintIsSHA256OfDER() {
        let der = Data([0x30, 0x03, 0x02, 0x01, 0x05])
        let expected = SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
        let pin = HostCertificatePin.fingerprint(ofCertificateDER: der)
        #expect(pin.sha256 == expected)
        #expect(pin.sha256.count == 64)
        #expect(pin.isValidSHA256Fingerprint)
    }

    @Test("HostCertificatePin validates format and renders display fingerprint")
    func pinValidationAndDisplay() {
        let pin = HostCertificatePin(sha256: "ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789")
        #expect(pin.sha256 == "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789")
        #expect(pin.isValidSHA256Fingerprint)
        #expect(pin.displayFingerprint.hasPrefix("AB:CD:EF:01:"))
        #expect(pin.displayFingerprint.components(separatedBy: ":").count == 32)

        #expect(!HostCertificatePin(sha256: "").isValidSHA256Fingerprint)
        #expect(!HostCertificatePin(sha256: String(repeating: "a", count: 63)).isValidSHA256Fingerprint)
        #expect(!HostCertificatePin(sha256: String(repeating: "g", count: 64)).isValidSHA256Fingerprint)
        #expect(!HostCertificatePin(sha256: String(repeating: "a", count: 65)).isValidSHA256Fingerprint)
    }

    @Test("CertificateBuilder validity parsing recovers notBefore/notAfter")
    func certificateValidityParsing() throws {
        let key = P256.Signing.PrivateKey()
        let before = Date()
        let der = try CertificateBuilder.createSelfSignedCertificate(
            publicKeyData: key.publicKey.x963Representation,
            privateKey: key
        )
        let times = try #require(CertificateBuilder.validityTimes(ofCertificateDER: der))
        #expect(times.count == 2)
        // UTCTime has one-second resolution; allow small slack.
        #expect(abs(times[0].timeIntervalSince(before)) < 5)
        #expect(abs(times[1].timeIntervalSince(times[0])) - 365 * 24 * 3600 < 2)
        #expect(CertificateBuilder.notAfter(ofCertificateDER: der) == times[1])
        #expect(CertificateBuilder.notAfter(ofCertificateDER: Data([0x30, 0x00])) == nil)
        #expect(CertificateBuilder.notAfter(ofCertificateDER: Data()) == nil)
    }
}
