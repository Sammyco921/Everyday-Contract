import EverydayContract
import Foundation
import Testing

@Suite("Remote-session negotiation")
struct RemoteSessionNegotiationTests {
    @Test("selection matrix: strongest mutual version wins")
    func selectionMatrix() {
        #expect(RemoteSessionNegotiation.selectVersion(hostAdvertised: [.v1, .v2], clientAdvertised: [.v1, .v2]) == .v2)
        #expect(RemoteSessionNegotiation.selectVersion(hostAdvertised: [.v1, .v2], clientAdvertised: [.v1]) == .v1)
        #expect(RemoteSessionNegotiation.selectVersion(hostAdvertised: [.v1], clientAdvertised: [.v1, .v2]) == .v1)
        #expect(RemoteSessionNegotiation.selectVersion(hostAdvertised: [.v1], clientAdvertised: [.v1]) == .v1)
        #expect(RemoteSessionNegotiation.selectVersion(hostAdvertised: [.v2], clientAdvertised: [.v1]) == nil)
    }

    @Test("advertisement parsing: absent means legacy v1, unknown entries ignored")
    func advertisementParsing() {
        #expect(RemoteSessionProtocolVersion.parseAdvertised(nil) == [.v1])
        #expect(RemoteSessionProtocolVersion.parseAdvertised("") == [.v1])
        #expect(RemoteSessionProtocolVersion.parseAdvertised("1,2") == [.v1, .v2])
        #expect(RemoteSessionProtocolVersion.parseAdvertised("2") == [.v2])
        #expect(RemoteSessionProtocolVersion.parseAdvertised("1,9,x, 2") == [.v1, .v2])
        #expect(RemoteSessionProtocolVersion.supported.map(\.advertisedCSV).joined(separator: ",") == "1,2")
    }

    @Test("downgrade rule: selecting below v2 after a v2 advertisement is an attack signal")
    func downgradeRule() {
        #expect(RemoteSessionNegotiation.isDowngradeAfterV2Advertisement(hostAdvertised: [.v1, .v2], selected: .v1))
        #expect(!RemoteSessionNegotiation.isDowngradeAfterV2Advertisement(hostAdvertised: [.v1, .v2], selected: .v2))
        #expect(!RemoteSessionNegotiation.isDowngradeAfterV2Advertisement(hostAdvertised: [.v1], selected: .v1))
    }

    @Test("v2 proof-of-possession payload binds version, pin, device, nonce, and token")
    func payloadBinding() throws {
        let deviceID = try #require(RemoteDeviceID(rawValue: "device-1"))
        let nonce = Data(repeating: 7, count: 32)
        let payload = RemoteSessionNegotiation.proofOfPossessionPayload(
            selectedVersion: .v2,
            hostCertificatePin: "pin-a",
            deviceID: deviceID,
            nonce: nonce,
            pairingToken: "code-1"
        )
        #expect(payload != RemoteSessionNegotiation.proofOfPossessionPayload(
            selectedVersion: .v2, hostCertificatePin: "pin-b", deviceID: deviceID, nonce: nonce, pairingToken: "code-1"))
        #expect(payload != RemoteSessionNegotiation.proofOfPossessionPayload(
            selectedVersion: .v2, hostCertificatePin: "pin-a", deviceID: deviceID, nonce: Data(repeating: 8, count: 32), pairingToken: "code-1"))
        #expect(payload != RemoteSessionNegotiation.proofOfPossessionPayload(
            selectedVersion: .v2, hostCertificatePin: "pin-a", deviceID: deviceID, nonce: nonce, pairingToken: "code-2"))
        #expect(payload != Data("code-1".utf8))
    }
}
