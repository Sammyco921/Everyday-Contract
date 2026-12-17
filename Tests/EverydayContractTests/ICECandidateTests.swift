import EverydayContract
import Foundation
import Testing

@Suite("ICE candidate contract types")
struct ICECandidateTests {
    @Test("Type preferences follow RFC 8445 (host 126, srflx 100, relay 0)")
    func typePreferences() {
        #expect(ICECandidateType.host.typePreference == 126)
        #expect(ICECandidateType.srflx.typePreference == 100)
        #expect(ICECandidateType.relay.typePreference == 0)
    }

    @Test("Priority formula is RFC 8445: (typePref<<24)|(localPref<<8)|(256-component)")
    func priorityFormula() {
        let host = ICECandidate.host(address: "192.168.1.10", port: 8443, tcpType: .passive)
        #expect(host.priority == (126 << 24 | 65_535 << 8 | 255))

        let srflx = ICECandidate.srflx(address: "203.0.113.5", port: 8443, relatedAddress: "192.168.1.10", relatedPort: 8443, tcpType: .passive)
        #expect(srflx.priority == (100 << 24 | 65_535 << 8 | 255))

        let relay = ICECandidate.relay(address: "198.51.100.9", port: 3478, tcpType: .passive)
        #expect(relay.priority == (0 << 24 | 65_535 << 8 | 255))

        #expect(host.priority > srflx.priority)
        #expect(srflx.priority > relay.priority)
    }

    @Test("Candidates sort by descending priority and deduplicate by foundation")
    func sortingAndDedup() {
        let relay = ICECandidate.relay(address: "198.51.100.9", port: 3478)
        let srflx = ICECandidate.srflx(address: "203.0.113.5", port: 8443)
        let host = ICECandidate.host(address: "192.168.1.10", port: 8443)
        let hostDup = ICECandidate.host(address: "192.168.1.10", port: 8443)

        let sorted = ICECandidate.deduplicatedSorted([relay, host, srflx, hostDup])
        #expect(sorted.map(\.type) == [.host, .srflx, .relay])
        #expect(ICECandidate.makeFoundation(type: .host, transport: .tcp, address: "192.168.1.10", port: 8443)
            == ICECandidate.makeFoundation(type: .host, transport: .tcp, address: "192.168.1.10", port: 8443))
    }

    @Test("Candidate Codable round-trips all fields")
    func codableRoundTrip() throws {
        let candidate = ICECandidate.srflx(
            address: "203.0.113.5", port: 8443,
            relatedAddress: "192.168.1.10", relatedPort: 8443, tcpType: .passive
        )
        let data = try JSONEncoder().encode(candidate)
        let decoded = try JSONDecoder().decode(ICECandidate.self, from: data)
        #expect(decoded == candidate)
        #expect(decoded.tcpType == .passive)
        #expect(decoded.relatedAddress == "192.168.1.10")
    }

    @Test("Candidate endpoint defaults: host->LAN, srflx/relay->Internet, carries ICE priority")
    func endpointDefaults() {
        let host = ICECandidate.host(address: "192.168.1.10", port: 8443, tcpType: .passive)
        let srflx = ICECandidate.srflx(address: "203.0.113.5", port: 8443, tcpType: .active)

        let hostEndpoint = host.candidateEndpoint()
        #expect(hostEndpoint.route == .directLAN)
        #expect(hostEndpoint.host == "192.168.1.10")
        #expect(hostEndpoint.priority == Int(host.priority))

        #expect(srflx.candidateEndpoint().route == .directInternet)
        #expect(srflx.candidateEndpoint(route: .directLAN).route == .directLAN)
    }
}

@Suite("STUN binding codec")
struct STUNBindingCodecTests {
    private let txn: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
    private let magic: [UInt8] = [0x21, 0x12, 0xA4, 0x42]

    /// Builds a Binding Success Response from raw attribute TLVs (already padded by caller helper).
    private func response(attrs: [(UInt16, [UInt8])], txn: [UInt8]? = nil, type: UInt16 = 0x0101, magicOverride: [UInt8]? = nil) -> Data {
        let useTxn = txn ?? self.txn
        var body = Data()
        for (attrType, value) in attrs {
            body.append(UInt8(attrType >> 8)); body.append(UInt8(attrType & 0xFF))
            body.append(UInt8(value.count >> 8)); body.append(UInt8(value.count & 0xFF))
            body.append(contentsOf: value)
            let padding = (4 - value.count % 4) % 4
            body.append(contentsOf: repeatElement(0, count: padding))
        }
        var data = Data()
        data.append(UInt8(type >> 8)); data.append(UInt8(type & 0xFF))
        data.append(UInt8(body.count >> 8)); data.append(UInt8(body.count & 0xFF))
        data.append(contentsOf: magicOverride ?? magic)
        data.append(contentsOf: useTxn)
        data.append(body)
        return data
    }

    private func xorIPv4Value(addr: [UInt8], port: UInt16) -> [UInt8] {
        let xport = port ^ 0x2112
        return [0x00, 0x01, UInt8(xport >> 8), UInt8(xport & 0xFF)] + addr.enumerated().map { $0.element ^ magic[$0.offset] }
    }

    private func plainIPv4Value(addr: [UInt8], port: UInt16) -> [UInt8] {
        [0x00, 0x01, UInt8(port >> 8), UInt8(port & 0xFF)] + addr
    }

    private func xorIPv6Value(addr: [UInt8], port: UInt16, txn: [UInt8]) -> [UInt8] {
        let xport = port ^ 0x2112
        let mask = magic + txn
        return [0x00, 0x02, UInt8(xport >> 8), UInt8(xport & 0xFF)] + addr.enumerated().map { $0.element ^ mask[$0.offset] }
    }

    @Test("Binding request has type 0x0001, zero length, magic cookie, and transaction ID")
    func requestShape() {
        let request = STUNBindingCodec.makeBindingRequest(transactionID: txn)
        #expect(request.count == 20)
        #expect([UInt8](request) == [0x00, 0x01, 0x00, 0x00] + magic + txn)
        #expect(STUNBindingCodec.makeBindingRequest(transactionID: [1, 2]).isEmpty)
        #expect(STUNBindingCodec.generateTransactionID().count == 12)
    }

    @Test("XOR-mapped IPv4 is decoded using the magic cookie")
    func xorIPv4() throws {
        let data = response(attrs: [(0x0020, xorIPv4Value(addr: [93, 184, 216, 34], port: 3478))])
        let addr = try STUNBindingCodec.parseBindingResponse(data, expectedTransactionID: txn)
        #expect(addr.host == "93.184.216.34")
        #expect(addr.port == 3478)
    }

    @Test("Plain MAPPED-ADDRESS is decoded without XOR when no XOR attribute exists")
    func plainMapped() throws {
        let data = response(attrs: [(0x0001, plainIPv4Value(addr: [192, 0, 2, 7], port: 9999))])
        let addr = try STUNBindingCodec.parseBindingResponse(data, expectedTransactionID: txn)
        #expect(addr.host == "192.0.2.7")
        #expect(addr.port == 9999)
    }

    @Test("XOR attribute is preferred over plain mapped when both are present")
    func xorPreferred() throws {
        let data = response(attrs: [
            (0x0001, plainIPv4Value(addr: [192, 0, 2, 7], port: 1111)),
            (0x0020, xorIPv4Value(addr: [203, 0, 113, 9], port: 2222)),
        ])
        let addr = try STUNBindingCodec.parseBindingResponse(data, expectedTransactionID: txn)
        #expect(addr.host == "203.0.113.9")
        #expect(addr.port == 2222)
    }

    @Test("XOR-mapped IPv6 is decoded using magic cookie + transaction ID")
    func xorIPv6() throws {
        // 2001:db8::1
        let addr6: [UInt8] = [0x20, 0x01, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
        let data = response(attrs: [(0x0020, xorIPv6Value(addr: addr6, port: 3478, txn: txn))])
        let addr = try STUNBindingCodec.parseBindingResponse(data, expectedTransactionID: txn)
        #expect(addr.host == "2001:db8::1")
        #expect(addr.port == 3478)
    }

    @Test("Attribute padding is skipped so later attributes are still found")
    func paddingSkipped() throws {
        // Unknown attribute with 3-byte value (padded to 4), then XOR-mapped.
        let data = response(attrs: [
            (0x8000, [0xAA, 0xBB, 0xCC]),
            (0x0020, xorIPv4Value(addr: [203, 0, 113, 9], port: 2222)),
        ])
        let addr = try STUNBindingCodec.parseBindingResponse(data, expectedTransactionID: txn)
        #expect(addr.host == "203.0.113.9")
    }

    @Test("Transaction ID mismatch, bad magic, wrong type, and truncated data are rejected")
    func malformedRejected() {
        let good = response(attrs: [(0x0020, xorIPv4Value(addr: [93, 184, 216, 34], port: 3478))])

        #expect(throws: STUNBindingError.transactionIDMismatch) {
            try STUNBindingCodec.parseBindingResponse(good, expectedTransactionID: [9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9])
        }
        #expect(throws: STUNBindingError.transactionIDMismatch) {
            try STUNBindingCodec.parseBindingResponse(response(attrs: [(0x0020, xorIPv4Value(addr: [93, 184, 216, 34], port: 3478))], txn: [0,0,0,0,0,0,0,0,0,0,0,0]), expectedTransactionID: txn)
        }
        #expect(throws: STUNBindingError.invalidMagicCookie) {
            try STUNBindingCodec.parseBindingResponse(response(attrs: [(0x0020, xorIPv4Value(addr: [93, 184, 216, 34], port: 3478))], magicOverride: [0, 0, 0, 0]), expectedTransactionID: txn)
        }
        #expect(throws: STUNBindingError.unsupportedMessageType(0x0001)) {
            try STUNBindingCodec.parseBindingResponse(response(attrs: [], type: 0x0001), expectedTransactionID: txn)
        }
        #expect(throws: STUNBindingError.messageTooShort) {
            try STUNBindingCodec.parseBindingResponse(Data([0x00, 0x01]), expectedTransactionID: txn)
        }
        #expect(throws: STUNBindingError.missingMappedAddress) {
            try STUNBindingCodec.parseBindingResponse(response(attrs: []), expectedTransactionID: txn)
        }
        // Truncated attribute value: message length covers only the attribute
        // header, but the attribute claims an 8-byte value.
        var truncated = Data()
        truncated.append(contentsOf: [0x01, 0x01, 0x00, 0x04])
        truncated.append(contentsOf: magic)
        truncated.append(contentsOf: txn)
        truncated.append(contentsOf: [0x00, 0x20, 0x00, 0x08])
        #expect(throws: STUNBindingError.truncatedAttribute) {
            try STUNBindingCodec.parseBindingResponse(truncated, expectedTransactionID: txn)
        }
    }

    @Test("IPv6 formatting compresses the longest zero run")
    func ipv6Formatting() {
        func bytes(_ groups: [UInt16]) -> [UInt8] {
            groups.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] }
        }
        #expect(STUNBindingCodec.formatIPv6(bytes([0, 0, 0, 0, 0, 0, 0, 0])) == "::")
        #expect(STUNBindingCodec.formatIPv6(bytes([0, 0, 0, 0, 0, 0, 0, 1])) == "::1")
        #expect(STUNBindingCodec.formatIPv6(bytes([0x2001, 0xdb8, 0, 0, 0, 0, 0, 1])) == "2001:db8::1")
        #expect(STUNBindingCodec.formatIPv6(bytes([0x2001, 0xdb8, 0, 1, 0, 0, 0, 1])) == "2001:db8:0:1::1")
        // A single zero group is not compressed (RFC 5952 §4.2.2).
        #expect(STUNBindingCodec.formatIPv6(bytes([0x2001, 0xdb8, 0, 1, 1, 1, 1, 1])) == "2001:db8:0:1:1:1:1:1")
        #expect(STUNBindingCodec.formatIPv6(bytes([0x2001, 0xdb8, 1, 1, 1, 1, 1, 1])) == "2001:db8:1:1:1:1:1:1")
    }
}
