import CryptoKit
import Foundation
import Testing
@testable import EverydayContract

@Suite("Authoritative relay protocol (Contract)")
struct RelayProtocolTests {
    private func hexData(_ hex: String) -> Data {
        var result = Data()
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            result.append(UInt8(hex[index..<next], radix: 16)!)
            index = next
        }
        return result
    }

    private func loadVectors() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("relay-test-vectors.json")
        let data = try Data(contentsOf: url)
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    @Test("Frame encoding matches shared test vectors byte-for-byte")
    func frameEncodingVectors() throws {
        let vectors = try loadVectors()
        let cases = vectors["frameEncoding"] as! [[String: Any]]
        #expect(cases.count == 2)
        for entry in cases {
            let channel = UInt32(entry["channel"] as! Int)
            let payload = hexData(entry["payloadHex"] as! String)
            let expected = hexData(entry["frameHex"] as! String)
            let encoded = try RelayWire.encode(channel: channel, payload: payload)
            #expect(encoded == expected)
        }
    }

    @Test("Parser reassembles split and coalesced frames")
    func parserChunking() throws {
        var stream = Data()
        stream += try RelayWire.encode(channel: 0, payload: Data(#"{"type":"heartbeat"}"#.utf8))
        stream += try RelayWire.encode(channel: 3, payload: Data("abc".utf8))
        stream += try RelayWire.encode(channel: 4, payload: Data("defgh".utf8))

        var parser = RelayFrameParser()
        var frames: [RelayFrame] = []
        // Feed one byte at a time (worst-case splits).
        for byte in stream {
            frames += try parser.feed(Data([byte]))
        }
        #expect(frames.map(\.channel) == [0, 3, 4])
        #expect(frames.map { String(decoding: $0.payload, as: UTF8.self) } == [#"{"type":"heartbeat"}"#, "abc", "defgh"])

        // Whole stream in one chunk parses identically.
        var whole = RelayFrameParser()
        #expect(try whole.feed(stream) == frames)
    }

    @Test("Parser fails closed on zero-length and oversized frames")
    func parserRejectsInvalidLengths() throws {
        func header(length: UInt32) -> Data {
            var data = Data()
            var channel = UInt32(1).bigEndian
            var len = length.bigEndian
            data.append(Data(bytes: &channel, count: 4))
            data.append(Data(bytes: &len, count: 4))
            return data
        }
        var zero = RelayFrameParser()
        #expect(throws: RelayProtocolError.zeroLengthPayload) { try zero.feed(header(length: 0)) }

        var oversized = RelayFrameParser()
        #expect(throws: RelayProtocolError.payloadTooLarge(declared: Int(RelayProtocol.maximumPayloadLength) + 1)) {
            try oversized.feed(header(length: UInt32(RelayProtocol.maximumPayloadLength) + 1))
        }
    }

    @Test("Encoding rejects empty and oversized payloads")
    func encodeRejectsInvalidPayloads() {
        #expect(throws: RelayProtocolError.invalidPayloadLength(0)) {
            try RelayWire.encode(channel: 1, payload: Data())
        }
        #expect(throws: RelayProtocolError.invalidPayloadLength(RelayProtocol.maximumPayloadLength + 1)) {
            try RelayWire.encode(channel: 1, payload: Data(repeating: 0x41, count: RelayProtocol.maximumPayloadLength + 1))
        }
    }

    @Test("Control JSON matches shared test vectors byte-for-byte (sorted keys)")
    func controlJSONVectors() throws {
        let vectors = try loadVectors()
        let cases = vectors["controlJSON"] as! [[String: Any]]
        for entry in cases {
            let json = entry["json"] as! String
            let decoded = try #require(RelayControlCoder.decode(Data(json.utf8)))
            let reencoded = try RelayControlCoder.encode(decoded)
            #expect(String(decoding: reencoded, as: UTF8.self) == json, "vector \(entry["name"] as! String)")
        }
        #expect(RelayControlCoder.decode(Data("not json".utf8)) == nil)
    }

    @Test("Capability known-answer vector (seed, token, verify, expiry)")
    func capabilityVector() throws {
        let vectors = try loadVectors()
        let cap = vectors["capability"] as! [String: Any]
        let seed = hexData(cap["seedHex"] as! String)
        let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
        #expect(privateKey.publicKey.rawRepresentation == hexData(cap["publicKeyHex"] as! String))

        let claimsObj = cap["claims"] as! [String: Any]
        let claims = RelayCapabilityClaims(
            v: claimsObj["v"] as! Int,
            hostID: claimsObj["hostID"] as! String,
            deviceID: claimsObj["deviceID"] as! String,
            iat: claimsObj["iat"] as! Int,
            exp: claimsObj["exp"] as! Int
        )
        // CryptoKit Ed25519 signing is randomized, so a Swift-issued token
        // need not byte-match the Go-issued vector; what must hold is that
        // each side verifies the other's tokens. The vector token below was
        // produced by Go stdlib Ed25519 (deterministic RFC 8032).
        let token = cap["token"] as! String
        let validNow = Date(timeIntervalSince1970: TimeInterval(cap["validNowUnix"] as! Int))
        let verified = try RelayCapability.verify(token: token, publicKey: privateKey.publicKey, now: validNow)
        #expect(verified == claims)

        let issued = RelayCapability.issue(claims: claims, privateKey: privateKey)
        let issuedParts = issued.split(separator: ".")
        #expect(issuedParts[1] == token.split(separator: ".")[1], "Payload segment must be identical: \(issued) vs \(token)")
        #expect(try RelayCapability.verify(token: issued, publicKey: privateKey.publicKey, now: validNow) == claims)

        let expiredNow = Date(timeIntervalSince1970: TimeInterval(cap["expiredNowUnix"] as! Int))
        #expect(throws: RelayCapabilityError.expired) {
            try RelayCapability.verify(token: token, publicKey: privateKey.publicKey, now: expiredNow)
        }

        // Tampered signature fails closed.
        let tampered = token.replacingOccurrences(of: "CWUE", with: "AAAA")
        #expect(throws: RelayCapabilityError.invalidSignature) {
            _ = try RelayCapability.verify(token: tampered, publicKey: privateKey.publicKey, now: validNow)
        }
        #expect(throws: RelayCapabilityError.malformed) {
            _ = try RelayCapability.verify(token: "garbage", publicKey: privateKey.publicKey, now: validNow)
        }
    }

    @Test("Version negotiation surface")
    func versionNegotiation() {
        #expect(RelayProtocol.currentVersion == 1)
        #expect(RelayProtocol.isSupported(version: 1))
        #expect(!RelayProtocol.isSupported(version: 0))
        #expect(!RelayProtocol.isSupported(version: 2))
    }
}
