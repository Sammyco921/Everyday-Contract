import CryptoKit
import Foundation

/// A P-256 public key for device identity proof-of-possession.
///
/// The raw representation is the uncompressed SEC-1 encoding (65 bytes, 0x04 prefix).
public struct DevicePublicKey: Sendable, Equatable, Codable {
    public let rawRepresentation: Data

    public init(rawRepresentation: Data) throws {
        guard rawRepresentation.count == 65, rawRepresentation.first == 0x04 else {
            throw DeviceSecurityError.invalidPublicKey
        }
        self.rawRepresentation = rawRepresentation
    }

    /// Creates a `DevicePublicKey` from a `P256.Signing.PublicKey`.
    public init(_ key: P256.Signing.PublicKey) {
        self.rawRepresentation = key.x963Representation
    }

    /// Returns the underlying `P256.Signing.PublicKey`, or nil if the data is malformed.
    /// Accepts the canonical 65-byte SEC1 form and the legacy 64-byte
    /// CryptoKit raw form found in older enrollments.
    public var p256PublicKey: P256.Signing.PublicKey? {
        (try? P256.Signing.PublicKey(x963Representation: rawRepresentation))
            ?? (try? P256.Signing.PublicKey(rawRepresentation: rawRepresentation))
    }
}

/// A pinned Host certificate fingerprint (SHA-256 hex of the DER-encoded certificate).
///
/// The User Application pins this value during pairing and verifies it on every subsequent
/// connection to prevent impersonation and man-in-the-middle attacks.
public struct HostCertificatePin: Sendable, Equatable, Codable, Hashable {
    /// Canonical fingerprint: lowercase hex SHA-256 of the DER-encoded certificate.
    /// This is the only fingerprint algorithm used for Host identity pinning.
    /// SHA-1 and other digests must never be used for manual verification either.
    public let sha256: String

    public init(sha256: String) {
        self.sha256 = sha256.lowercased()
    }

    /// True only for a well-formed SHA-256 fingerprint: 64 lowercase/uppercase hex characters.
    public var isValidSHA256Fingerprint: Bool {
        guard sha256.count == 64 else { return false }
        return sha256.allSatisfy { $0.isHexDigit }
    }

    /// Uppercase colon-separated fingerprint for out-of-band manual comparison,
    /// matching `openssl x509 -fingerprint -sha256` output format.
    public var displayFingerprint: String {
        let upper = sha256.uppercased()
        var pairs: [String] = []
        pairs.reserveCapacity(upper.count / 2)
        var index = upper.startIndex
        while index < upper.endIndex {
            let next = upper.index(index, offsetBy: 2, limitedBy: upper.endIndex) ?? upper.endIndex
            pairs.append(String(upper[index..<next]))
            index = next
        }
        return pairs.joined(separator: ":")
    }

    /// Computes the canonical pin for DER-encoded certificate data.
    public static func fingerprint(ofCertificateDER der: Data) -> HostCertificatePin {
        let digest = SHA256.hash(data: der)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return HostCertificatePin(sha256: hex)
    }
}

/// A server-generated nonce for device proof-of-possession.
///
/// The Host sends this challenge during connection setup; the device must sign it with its
/// enrolled private key to prove possession.
public struct ProofOfPossessionChallenge: Sendable, Equatable, Codable {
    public let nonce: Data

    public init(nonce: Data) {
        self.nonce = nonce
    }
}

/// A device signature over a proof-of-possession challenge.
///
/// Created by signing `challenge.nonce` with the device's P-256 private key.
public struct ProofOfPossessionSignature: Sendable, Equatable, Codable {
    public let rawRepresentation: Data

    public init(rawRepresentation: Data) {
        self.rawRepresentation = rawRepresentation
    }
}

/// Version of the remote-session wire protocol negotiated before authentication (F5).
///
/// v1 is the legacy handshake: the client presents its pairing token directly
/// after the Host greeting and signs the token bytes. v2 adds explicit
/// capability negotiation, a single-use Host nonce challenge, and a
/// proof-of-possession signature bound to the negotiated version. Enrolled
/// device identities and keys are identical across versions; upgrading never
/// requires re-pairing.
public enum RemoteSessionProtocolVersion: Int, Sendable, Equatable, Codable, CaseIterable {
    case v1 = 1
    case v2 = 2

    /// The version this build prefers when the peer supports it.
    public static let current: RemoteSessionProtocolVersion = .v2

    /// Every version this build can speak.
    public static let supported: [RemoteSessionProtocolVersion] = [.v1, .v2]

    /// Comma-separated advertisement carried in the string-valued greeting
    /// dictionary (older clients parse that dictionary as `[String: String]`
    /// and ignore unknown keys, so the advertisement must stay string-valued).
    public var advertisedCSV: String { "\(rawValue)" }

    /// Parses a comma-separated advertisement such as `"1,2"`. Unknown or
    /// malformed entries are ignored; an absent/empty value means the peer
    /// is a legacy v1-only implementation.
    public static func parseAdvertised(_ csv: String?) -> [RemoteSessionProtocolVersion] {
        guard let csv, !csv.isEmpty else { return [.v1] }
        let parsed = csv.split(separator: ",").compactMap { segment -> RemoteSessionProtocolVersion? in
            guard let value = Int(segment.trimmingCharacters(in: .whitespaces)) else { return nil }
            return RemoteSessionProtocolVersion(rawValue: value)
        }
        return parsed.isEmpty ? [.v1] : parsed
    }
}

/// Pure negotiation rules for the remote-session handshake (F5), shared by
/// the User Application and the Host so both sides select identically.
public enum RemoteSessionNegotiation {
    /// Host challenge lifetime for v2 nonces.
    public static let challengeTTLSeconds: TimeInterval = 120

    /// Selects the strongest mutually supported version, or nil when the
    /// peers share none. The Host must never select below this result.
    public static func selectVersion(
        hostAdvertised: [RemoteSessionProtocolVersion],
        clientAdvertised: [RemoteSessionProtocolVersion]
    ) -> RemoteSessionProtocolVersion? {
        let mutual = hostAdvertised.filter { clientAdvertised.contains($0) }
        return mutual.max(by: { $0.rawValue < $1.rawValue })
    }

    /// Downgrade detection for a v2-capable client: when the Host greeting
    /// advertised v2 but the challenge selects anything lower, the selection
    /// was tampered with or the Host is buggy — fail closed rather than
    /// silently authenticating over the legacy exchange.
    public static func isDowngradeAfterV2Advertisement(
        hostAdvertised: [RemoteSessionProtocolVersion],
        selected: RemoteSessionProtocolVersion
    ) -> Bool {
        hostAdvertised.contains(.v2) && selected.rawValue < RemoteSessionProtocolVersion.v2.rawValue
    }

    /// Canonical v2 proof-of-possession payload. Every field is
    /// length-prefixed (4-byte big-endian count) so concatenation is
    /// unambiguous: domain separator, selected version, pinned Host
    /// certificate fingerprint, device ID, nonce, pairing token. Binding
    /// the pin (known to both sides before any credential is sent) ties the
    /// signature to this Host; binding the version and nonce prevents
    /// cross-version and cross-connection replay. The legacy v1 payload
    /// remains the pairing-token bytes alone and is never constructed here.
    public static func proofOfPossessionPayload(
        selectedVersion: RemoteSessionProtocolVersion,
        hostCertificatePin: String,
        deviceID: RemoteDeviceID,
        nonce: Data,
        pairingToken: String
    ) -> Data {
        var payload = Data()
        func appendField(_ bytes: Data) {
            var length = UInt32(bytes.count).bigEndian
            payload.append(Data(bytes: &length, count: 4))
            payload.append(bytes)
        }
        appendField(Data("everyday.remote-session.pop.v2".utf8))
        appendField(Data("\(selectedVersion.rawValue)".utf8))
        appendField(Data(hostCertificatePin.utf8))
        appendField(Data(deviceID.rawValue.utf8))
        appendField(nonce)
        appendField(Data(pairingToken.utf8))
        return payload
    }
}

/// Errors raised by device security operations.
public enum DeviceSecurityError: Error, Sendable, Equatable {
    case invalidPublicKey
    case invalidSignature
    case keyGenerationFailed
    case keyNotFound
    case unsupportedAlgorithm
    /// A Keychain operation did not finish within its bounded wait.
    /// Distinct from cancellation: the synchronous Keychain work may
    /// still complete later in the background (serial queue ordering
    /// preserves final state), but the caller must not wait on it.
    case keychainTimeout
}

/// Errors raised during TLS handshake and certificate validation.
public enum TlsHandshakeError: Error, Sendable, Equatable {
    case certificateValidationFailed
    case hostIdentityMismatch(expected: HostCertificatePin, actual: HostCertificatePin)
    case tlsSetupFailed(String)
    case handshakeCancelled
}

/// Errors raised during proof-of-possession verification.
public enum ProofOfPossessionError: Error, Sendable, Equatable {
    case missingSignature
    case invalidSignature
    case deviceNotEnrolled(RemoteDeviceID)
    case deviceRevoked(RemoteDeviceID)
    case challengeMismatch
}
