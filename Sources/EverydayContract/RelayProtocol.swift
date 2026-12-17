import CryptoKit
import Foundation

/// Authoritative VPS relay wire protocol.

/// This file is the single shared definition consumed by the Host relay
/// client, the User relay transport, and (via the canonical specification in
/// `docs/RELAY_PROTOCOL.md` plus shared test vectors) the Go relay daemon.
/// No component may maintain a private copy of this framing.
///
/// Wire format (all multi-byte integers big-endian):
/// `[channel_id: UInt32][length: UInt32][payload: length bytes]`.
/// Channel 0 is the control channel and carries UTF-8 JSON control
/// messages. Channels >= 1 carry opaque application-stream bytes. Framing
/// is used in every phase on every leg: there is no unframed/raw mode.
public enum RelayProtocol {
    /// Current wire protocol version. Sent in `register` and `open`
    /// control messages and verified by the relay before any other
    /// processing, so incompatible peers fail closed explicitly instead of
    /// misinterpreting payload bytes.
    public static let currentVersion = 1

    /// Protocol versions this implementation can interoperate with.
    public static let supportedVersions: [Int] = [1]

    public static let controlChannel: UInt32 = 0
    public static let maximumPayloadLength = 4_194_304
    public static let frameHeaderLength = 8

    public static func isSupported(version: Int) -> Bool {
        supportedVersions.contains(version)
    }
}

public enum RelayProtocolError: Error, Equatable, Sendable {
    /// A frame declared a zero-length payload. Empty data frames are not a
    /// valid way to signal anything; producers must not send them.
    case zeroLengthPayload
    /// A frame declared a payload larger than `maximumPayloadLength`.
    case payloadTooLarge(declared: Int)
    /// Encoding was asked to emit a payload outside 1...maximum.
    case invalidPayloadLength(Int)
}

/// One framed relay message.
public struct RelayFrame: Equatable, Sendable {
    public let channel: UInt32
    public let payload: Data

    public init(channel: UInt32, payload: Data) {
        self.channel = channel
        self.payload = payload
    }
}

public enum RelayWire {
    public static func encode(channel: UInt32, payload: Data) throws -> Data {
        guard !payload.isEmpty else { throw RelayProtocolError.invalidPayloadLength(0) }
        guard payload.count <= RelayProtocol.maximumPayloadLength else {
            throw RelayProtocolError.invalidPayloadLength(payload.count)
        }
        var data = Data()
        data.reserveCapacity(RelayProtocol.frameHeaderLength + payload.count)
        var channelBE = channel.bigEndian
        var lengthBE = UInt32(payload.count).bigEndian
        data.append(Data(bytes: &channelBE, count: 4))
        data.append(Data(bytes: &lengthBE, count: 4))
        data.append(payload)
        return data
    }

    public static func encodeControl(_ control: RelayControl) throws -> Data {
        let payload = try RelayControlCoder.encode(control)
        return try encode(channel: RelayProtocol.controlChannel, payload: payload)
    }
}

/// Streaming frame parser. Feed arbitrary TCP chunks; complete frames are
/// returned in order. On a protocol violation it throws and the caller MUST
/// close the connection — the parser's buffered state is not resumable, by
/// design (fail closed instead of trying to resynchronise).
public struct RelayFrameParser: Sendable {
    private var buffer = Data()

    public init() {}

    public mutating func feed(_ chunk: Data) throws -> [RelayFrame] {
        buffer.append(chunk)
        var frames: [RelayFrame] = []
        while buffer.count >= RelayProtocol.frameHeaderLength {
            let header = [UInt8](buffer.prefix(RelayProtocol.frameHeaderLength))
            let channel = (UInt32(header[0]) << 24) | (UInt32(header[1]) << 16) | (UInt32(header[2]) << 8) | UInt32(header[3])
            let length = (UInt32(header[4]) << 24) | (UInt32(header[5]) << 16) | (UInt32(header[6]) << 8) | UInt32(header[7])
            if length == 0 { throw RelayProtocolError.zeroLengthPayload }
            if length > RelayProtocol.maximumPayloadLength {
                throw RelayProtocolError.payloadTooLarge(declared: Int(length))
            }
            guard buffer.count >= RelayProtocol.frameHeaderLength + Int(length) else { break }
            let payloadStart = RelayProtocol.frameHeaderLength
            let payloadEnd = payloadStart + Int(length)
            frames.append(RelayFrame(channel: channel, payload: buffer.subdata(in: payloadStart..<payloadEnd)))
            buffer.removeSubrange(0..<payloadEnd)
        }
        return frames
    }
}

public enum RelayControlKind: String, Codable, Sendable, Equatable {
    case register
    case registerOK = "register_ok"
    case heartbeat
    case open
    case openOK = "open_ok"
    case accept
    case close
    case error
}

/// Stable machine-readable error codes carried by `error` control messages.
/// Both Swift clients and the Go daemon must use exactly these strings.
public enum RelayErrorCode {
    public static let versionUnsupported = "version_unsupported"
    public static let unauthorized = "unauthorized"
    public static let hostAlreadyRegistered = "host_already_registered"
    public static let noTunnelRegistered = "no_tunnel_registered"
    public static let channelLimit = "channel_limit"
    public static let capabilityInvalid = "capability_invalid"
    public static let capabilityExpired = "capability_expired"
    public static let deviceRevoked = "device_revoked"
    public static let registrationRateLimited = "registration_rate_limited"
    public static let protocolError = "protocol_error"
}

/// JSON control message on channel 0. Optional fields are omitted when nil,
/// so each message type carries exactly the fields it needs. Unknown fields
/// are ignored by decoders (forward compatibility within a major version).
public struct RelayControl: Codable, Equatable, Sendable {
    public var type: RelayControlKind
    /// Wire protocol version; present on `register` and `open`, checked by
    /// the relay before authentication or routing.
    public var version: Int?
    /// Host routing identifier this message concerns.
    public var hostID: String?
    /// User device identifier requesting a channel (`open` only).
    public var deviceID: String?
    /// Per-Host registration secret (`register` only). Never log this.
    public var hostToken: String?
    /// Ed25519 capability token authorizing `deviceID` (`open` only).
    public var capability: String?
    /// Base64 (standard, padded) Ed25519 public key of the Host
    /// (`register` only), used by the relay to verify capabilities.
    public var publicKey: String?
    public var channel: UInt32?
    /// Machine-readable code (`error` only); see `RelayErrorCode`.
    public var code: String?
    public var message: String?

    public init(
        type: RelayControlKind,
        version: Int? = nil,
        hostID: String? = nil,
        deviceID: String? = nil,
        hostToken: String? = nil,
        capability: String? = nil,
        publicKey: String? = nil,
        channel: UInt32? = nil,
        code: String? = nil,
        message: String? = nil
    ) {
        self.type = type
        self.version = version
        self.hostID = hostID
        self.deviceID = deviceID
        self.hostToken = hostToken
        self.capability = capability
        self.publicKey = publicKey
        self.channel = channel
        self.code = code
        self.message = message
    }
}

public enum RelayControlCoder {
    public static func encode(_ control: RelayControl) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(control)
    }

    public static func decode(_ payload: Data) -> RelayControl? {
        try? JSONDecoder().decode(RelayControl.self, from: payload)
    }
}

/// Claims carried inside a relay capability token. The capability is issued
/// by the Host (which holds the Ed25519 signing key) for one paired device
/// and verified by the relay against the Host public key presented at
/// registration. The relay can verify but never mint or extend one.
public struct RelayCapabilityClaims: Codable, Equatable, Sendable {
    public var v: Int
    public var hostID: String
    public var deviceID: String
    public var iat: Int
    public var exp: Int

    public init(v: Int = 1, hostID: String, deviceID: String, iat: Int, exp: Int) {
        self.v = v
        self.hostID = hostID
        self.deviceID = deviceID
        self.iat = iat
        self.exp = exp
    }
}

public enum RelayCapabilityError: Error, Equatable, Sendable {
    case malformed
    case invalidSignature
    case expired
    case unsupportedVersion
}

/// Issues and verifies capability tokens of the form
/// `v1.<base64url(payloadJSON)>.<base64url(ed25519-signature)>` where the
/// payload JSON uses sorted keys. The canonical byte form is defined by
/// `RELAY_PROTOCOL.md` in this package and locked by shared test vectors.
public enum RelayCapability {
    public static let tokenPrefix = "v1"

    public static func issue(claims: RelayCapabilityClaims, privateKey: Curve25519.Signing.PrivateKey) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = (try? encoder.encode(claims)) ?? Data()
        let signature = (try? privateKey.signature(for: payload)) ?? Data()
        return [tokenPrefix, base64URL(payload), base64URL(signature)].joined(separator: ".")
    }

    public static func verify(
        token: String,
        publicKey: Curve25519.Signing.PublicKey,
        now: Date = Date()
    ) throws -> RelayCapabilityClaims {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == tokenPrefix,
              let payload = base64URLDecode(String(parts[1])),
              let signature = base64URLDecode(String(parts[2])),
              signature.count == 64
        else { throw RelayCapabilityError.malformed }

        guard publicKey.isValidSignature(signature, for: payload) else {
            throw RelayCapabilityError.invalidSignature
        }
        guard let claims = try? JSONDecoder().decode(RelayCapabilityClaims.self, from: payload) else {
            throw RelayCapabilityError.malformed
        }
        guard claims.v == 1 else { throw RelayCapabilityError.unsupportedVersion }
        guard Int(now.timeIntervalSince1970) < claims.exp else {
            throw RelayCapabilityError.expired
        }
        return claims
    }

    public static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func base64URLDecode(_ string: String) -> Data? {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 { base64 += String(repeating: "=", count: 4 - remainder) }
        return Data(base64Encoded: base64)
    }
}
