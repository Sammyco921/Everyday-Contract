import Foundation

/// A connection route available to the User App for reaching the Host.
public enum ConnectionRoute: String, Sendable, Codable, CaseIterable {
    case directLAN
    case directInternet
    case tailscale
    case vpsRelay
    case offline

    public var priority: Int {
        switch self {
        case .directLAN: return 0
        case .directInternet: return 1
        case .tailscale: return 2
        case .vpsRelay: return 3
        case .offline: return 4
        }
    }
}

/// Health status of a connection route.
///
/// Driven by a per-route state machine:
/// .unknown → (first check) → .checking → success → .healthy |
/// failure → `.degraded`; `.healthy` → 1st failure → `.degraded` → 2nd
/// consecutive failure → `.unavailable`. Terminal failures (TLS alert /
/// certificate-pin mismatch) go straight to `.unavailable`. Recovery from
/// `.unavailable` happens only on network-path change or explicit retry,
/// which move the route back to `.checking`.
public enum RouteHealth: Sendable, Equatable {
    case healthy
    case degraded
    case unavailable
    case unknown
    case checking
}

/// Authority-decided outcome of the session-resume negotiation in the
/// pairing handshake (F4). The Host is the sole authority: the device
/// never assumes a resume succeeded.
///
/// - .resumed: the Host validated the presented single-use session
///   token (and the device proof-of-possession) and resumed the session
///   without consuming a pairing code.
/// - .fullHandshakeRequired: no valid token was presented (absent,
///   expired, consumed, revoked, or bound to another device/Host), so
///   the Host completed the full authenticated handshake instead and
///   issued a fresh session token. The connection still succeeds; this
///   is the normal resume→fresh fallback, not a pairing event.
/// - .rejected: authentication failed outright (no session issued).
///   Never carried in a successful session binding; it exists so callers
///   can name the Host-decided rejection outcome explicitly.
public enum SessionResumeOutcome: String, Sendable, Codable, Equatable, CaseIterable {
    case resumed
    case fullHandshakeRequired
    case rejected
}

/// A candidate endpoint for connection.
public struct CandidateEndpoint: Sendable, Codable, Equatable {
    public let host: String
    public let port: UInt16
    public let route: ConnectionRoute
    public let priority: Int

    public init(host: String, port: UInt16, route: ConnectionRoute, priority: Int = 0) {
        self.host = host
        self.port = port
        self.route = route
        self.priority = priority
    }
}

/// Stable Host identity public key hash used for pairing trust.
/// Unlike certificate fingerprints, this survives certificate renewal.
public struct HostIdentityPublicKey: Sendable, Equatable, Codable {
    public let sha256: String

    public init(sha256: String) {
        self.sha256 = sha256
    }
}
