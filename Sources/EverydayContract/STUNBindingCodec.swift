import Foundation

/// A reflexive address extracted from a STUN Binding success response.
public struct STUNReflexiveAddress: Sendable, Equatable {
    public let host: String
    public let port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }
}

public enum STUNBindingError: Error, Equatable, Sendable {
    case messageTooShort
    case invalidMagicCookie
    case invalidMessageLength
    /// The response transaction ID does not match the expected request ID.
    case transactionIDMismatch
    /// Message type was not a Binding Success Response (0x0101).
    case unsupportedMessageType(UInt16)
    case missingMappedAddress
    case unsupportedAddressFamily(UInt16)
    case truncatedAttribute
}

/// Pure STUN Binding codec (RFC 5389 / RFC 8489): request construction and
/// success-response parsing with plain and XOR-mapped addresses for IPv4 and
/// IPv6, including transaction-ID validation and 4-byte attribute padding.
///
/// This codec is transport-agnostic: callers deliver/receive the message bytes
/// over UDP or TCP. Over TCP the STUN message is stream-framed by the caller;
/// the codec itself only handles a single complete message.
public enum STUNBindingCodec {
    public static let magicCookie: [UInt8] = [0x21, 0x12, 0xA4, 0x42]
    private static let magicCookieUInt32: UInt32 = 0x2112A442
    /// Binding Success Response message type.
    public static let successResponseType: UInt16 = 0x0101
    private static let mappedAddressType: UInt16 = 0x0001
    private static let xorMappedAddressType: UInt16 = 0x0020
    private static let headerLength = 20

    /// Generates a random 12-byte STUN transaction ID (system randomness).
    public static func generateTransactionID() -> [UInt8] {
        (0..<12).map { _ in UInt8.random(in: 0...255) }
    }

    /// Builds a Binding Request. Returns empty data if `transactionID` is not
    /// exactly 12 bytes (the RFC 5389 transaction-ID size).
    public static func makeBindingRequest(transactionID: [UInt8]) -> Data {
        guard transactionID.count == 12 else { return Data() }
        var data = Data()
        data.reserveCapacity(headerLength)
        // Message type: Binding Request (0x0001), big-endian.
        data.append(0x00)
        data.append(0x01)
        // Message length: 0 (no attributes).
        data.append(0x00)
        data.append(0x00)
        data.append(contentsOf: magicCookie)
        data.append(contentsOf: transactionID)
        return data
    }

    /// Parses a Binding Success Response and returns the reflexive address.
    ///
    /// Prefers XOR-MAPPED-ADDRESS over MAPPED-ADDRESS when both are present.
    /// XOR decoding uses the magic cookie (IPv4) and magic cookie concatenated
    /// with the message's own transaction ID (IPv6), per RFC 5389 §15.2.
    ///
    /// - Parameter expectedTransactionID: when non-nil, the response transaction
    ///   ID must equal it exactly, otherwise `transactionIDMismatch` is thrown.
    public static func parseBindingResponse(
        _ data: Data,
        expectedTransactionID: [UInt8]? = nil
    ) throws -> STUNReflexiveAddress {
        let bytes = [UInt8](data)
        guard bytes.count >= headerLength else { throw STUNBindingError.messageTooShort }

        let messageType = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
        guard messageType == successResponseType else {
            throw STUNBindingError.unsupportedMessageType(messageType)
        }

        let messageLength = Int((UInt16(bytes[2]) << 8) | UInt16(bytes[3]))
        guard messageLength % 4 == 0, headerLength + messageLength <= bytes.count else {
            throw STUNBindingError.invalidMessageLength
        }

        guard Array(bytes[4..<8]) == magicCookie else {
            throw STUNBindingError.invalidMagicCookie
        }

        let transactionID = Array(bytes[8..<20])
        if let expectedTransactionID {
            guard expectedTransactionID.count == 12, transactionID == expectedTransactionID else {
                throw STUNBindingError.transactionIDMismatch
            }
        }

        var plainMapped: STUNReflexiveAddress?
        var offset = headerLength
        let end = headerLength + messageLength
        while offset + 4 <= end {
            let attrType = (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
            let attrLength = Int((UInt16(bytes[offset + 2]) << 8) | UInt16(bytes[offset + 3]))
            let valueStart = offset + 4
            guard valueStart + attrLength <= end else {
                throw STUNBindingError.truncatedAttribute
            }
            let value = Array(bytes[valueStart..<(valueStart + attrLength)])

            if attrType == xorMappedAddressType {
                return try parseMappedAddress(value, xor: true, transactionID: transactionID)
            } else if attrType == mappedAddressType, plainMapped == nil {
                plainMapped = try parseMappedAddress(value, xor: false, transactionID: transactionID)
            }

            // Attributes are padded to a multiple of 4 bytes (padding is not
            // counted in the attribute length).
            offset = valueStart + ((attrLength + 3) / 4) * 4
        }

        if let plainMapped { return plainMapped }
        throw STUNBindingError.missingMappedAddress
    }

    /// Parses one MAPPED/XOR-MAPPED address value:
    /// 2 reserved bytes here are actually family(2) — layout is
    /// family(2), port(2), address(4 or 16).
    private static func parseMappedAddress(
        _ value: [UInt8],
        xor: Bool,
        transactionID: [UInt8]
    ) throws -> STUNReflexiveAddress {
        guard value.count >= 4 else { throw STUNBindingError.truncatedAttribute }
        let family = (UInt16(value[0]) << 8) | UInt16(value[1])
        var port = (UInt16(value[2]) << 8) | UInt16(value[3])
        if xor { port ^= UInt16(magicCookieUInt32 >> 16) }

        switch family {
        case 0x0001: // IPv4
            guard value.count >= 8 else { throw STUNBindingError.truncatedAttribute }
            var addr = Array(value[4..<8])
            if xor {
                for i in 0..<4 { addr[i] ^= magicCookie[i] }
            }
            return STUNReflexiveAddress(host: addr.map(String.init).joined(separator: "."), port: port)

        case 0x0002: // IPv6
            guard value.count >= 20 else { throw STUNBindingError.truncatedAttribute }
            var addr = Array(value[4..<20])
            if xor {
                let mask = magicCookie + transactionID // 16 bytes
                for i in 0..<16 { addr[i] ^= mask[i] }
            }
            return STUNReflexiveAddress(host: formatIPv6(addr), port: port)

        default:
            throw STUNBindingError.unsupportedAddressFamily(family)
        }
    }

    /// Canonical IPv6 text formatting (RFC 5952): lowercase hex, longest run
    /// of two or more zero groups compressed with `::` (first such run on ties).
    public static func formatIPv6(_ bytes: [UInt8]) -> String {
        precondition(bytes.count == 16)
        let groups: [UInt16] = (0..<8).map { i in
            (UInt16(bytes[2 * i]) << 8) | UInt16(bytes[2 * i + 1])
        }

        // Find longest zero run of length >= 2.
        var bestStart = -1
        var bestLength = 0
        var currentStart = -1
        var currentLength = 0
        for i in 0..<8 {
            if groups[i] == 0 {
                if currentStart < 0 { currentStart = i; currentLength = 1 }
                else { currentLength += 1 }
                if currentLength > bestLength {
                    bestStart = currentStart
                    bestLength = currentLength
                }
            } else {
                currentStart = -1
                currentLength = 0
            }
        }
        guard bestLength >= 2 else {
            return groups.map { String($0, radix: 16) }.joined(separator: ":")
        }

        let left = groups[..<bestStart].map { String($0, radix: 16) }.joined(separator: ":")
        let rightStart = bestStart + bestLength
        let right = groups[rightStart...].map { String($0, radix: 16) }.joined(separator: ":")
        if left.isEmpty && right.isEmpty { return "::" }
        if left.isEmpty { return "::" + right }
        if right.isEmpty { return left + "::" }
        return left + "::" + right
    }
}
