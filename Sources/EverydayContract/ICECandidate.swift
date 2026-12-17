import Foundation

/// Type of an ICE candidate (RFC 8445 §5.1.2 type preferences).
public enum ICECandidateType: String, Sendable, Codable, Equatable, CaseIterable {
    case host
    case srflx
    case relay

    /// RFC 8445 recommended type preference: host 126, server-reflexive 100, relay 0.
    public var typePreference: UInt32 {
        switch self {
        case .host: return 126
        case .srflx: return 100
        case .relay: return 0
        }
    }

    public var isRelayed: Bool { self == .relay }
}

/// Transport protocol of an ICE candidate (TCP or UDP).
public enum ICETransportProtocol: String, Sendable, Codable, Equatable, CaseIterable {
    case tcp
    case udp
}

/// TCP type of an ICE candidate (RFC 8445 §5.1.1 / RFC 6544).
/// - `active`: the allocating agent connects (the connecting side)
/// - `passive`: the allocating agent listens (the listening side)
/// - `so`: simultaneous-open (unsupported by Network.framework; see callers)
public enum ICETCPType: String, Sendable, Codable, Equatable, CaseIterable {
    case active
    case passive
    case so
}

/// An ICE candidate exchanged between the User Application (controller / connector)
/// and the Host (ICE-lite / listening side) during pairing.
///
/// Priority follows RFC 8445 §5.1.2:
/// `priority = (2^24) * typePreference + (2^8) * localPreference + (256 - componentID)`.
/// Higher priority candidates are attempted first.
public struct ICECandidate: Sendable, Codable, Equatable, Hashable {
    /// Stable identifier for candidates gathered from the same base. Generated
    /// deterministically from type/transport/address/port/related fields so that
    /// re-gathering the same candidate yields the same foundation (deduplication).
    public let foundation: String
    public let componentID: UInt16
    public let transport: ICETransportProtocol
    public let type: ICECandidateType
    public let address: String
    public let port: UInt16
    /// For srflx candidates: the local (base) address. For relay: the relayed base.
    public let relatedAddress: String?
    public let relatedPort: UInt16?
    /// Set for TCP candidates; nil for UDP.
    public let tcpType: ICETCPType?
    public let localPreference: UInt32

    public init(
        foundation: String,
        componentID: UInt16 = 1,
        transport: ICETransportProtocol = .tcp,
        type: ICECandidateType,
        address: String,
        port: UInt16,
        relatedAddress: String? = nil,
        relatedPort: UInt16? = nil,
        tcpType: ICETCPType? = nil,
        localPreference: UInt32 = 65_535
    ) {
        self.foundation = foundation
        self.componentID = componentID
        self.transport = transport
        self.type = type
        self.address = address
        self.port = port
        self.relatedAddress = relatedAddress
        self.relatedPort = relatedPort
        self.tcpType = tcpType
        self.localPreference = localPreference
    }

    /// RFC 8445 §5.1.2 priority. Component IDs are clamped to 1...255 so the
    /// low byte contribution stays within 1...255.
    public var priority: UInt32 {
        let component = min(max(UInt32(componentID), 1), 255)
        return (type.typePreference << 24) | (localPreference << 8) | (256 - component)
    }

    /// Default transport route for this candidate when used to reach the Host.
    public var defaultRoute: ConnectionRoute {
        switch type {
        case .host: return .directLAN
        case .srflx, .relay: return .directInternet
        }
    }

    /// Converts this candidate to a `CandidateEndpoint` for route selection.
    /// The endpoint priority carries the full ICE priority so candidates can be
    /// ordered across routes without losing RFC 8445 ordering within a route.
    public func candidateEndpoint(route: ConnectionRoute? = nil) -> CandidateEndpoint {
        CandidateEndpoint(
            host: address,
            port: port,
            route: route ?? defaultRoute,
            priority: Int(priority)
        )
    }

    // MARK: - Foundation

    /// Deterministic foundation from the identifying fields of a candidate.
    public static func makeFoundation(
        type: ICECandidateType,
        transport: ICETransportProtocol,
        address: String,
        port: UInt16,
        relatedAddress: String? = nil,
        relatedPort: UInt16? = nil,
        tcpType: ICETCPType? = nil
    ) -> String {
        [
            type.rawValue,
            transport.rawValue,
            address,
            String(port),
            relatedAddress ?? "-",
            relatedPort.map(String.init) ?? "-",
            tcpType?.rawValue ?? "-",
        ].joined(separator: ":")
    }

    // MARK: - Factories

    /// Host candidate: a local interface address of the allocating agent.
    /// For the listening Host `port` is the listen port and `tcpType` is `.passive`;
    /// for the connecting User App the local port is ephemeral/unknown before
    /// connecting, so callers pass `port: 0` with `tcpType: .active`.
    public static func host(
        address: String,
        port: UInt16,
        transport: ICETransportProtocol = .tcp,
        tcpType: ICETCPType? = nil,
        localPreference: UInt32 = 65_535
    ) -> ICECandidate {
        ICECandidate(
            foundation: makeFoundation(type: .host, transport: transport, address: address, port: port, tcpType: tcpType),
            transport: transport,
            type: .host,
            address: address,
            port: port,
            tcpType: tcpType,
            localPreference: localPreference
        )
    }

    /// Server-reflexive candidate: public address observed via STUN.
    public static func srflx(
        address: String,
        port: UInt16,
        relatedAddress: String? = nil,
        relatedPort: UInt16? = nil,
        transport: ICETransportProtocol = .tcp,
        tcpType: ICETCPType? = nil,
        localPreference: UInt32 = 65_535
    ) -> ICECandidate {
        ICECandidate(
            foundation: makeFoundation(type: .srflx, transport: transport, address: address, port: port, relatedAddress: relatedAddress, relatedPort: relatedPort, tcpType: tcpType),
            transport: transport,
            type: .srflx,
            address: address,
            port: port,
            relatedAddress: relatedAddress,
            relatedPort: relatedPort,
            tcpType: tcpType,
            localPreference: localPreference
        )
    }

    /// Relay candidate: address allocated on a relay (TURN/VPS). Reserved for
    /// later phases; included so the type is representable end-to-end.
    public static func relay(
        address: String,
        port: UInt16,
        relatedAddress: String? = nil,
        relatedPort: UInt16? = nil,
        transport: ICETransportProtocol = .tcp,
        tcpType: ICETCPType? = nil,
        localPreference: UInt32 = 65_535
    ) -> ICECandidate {
        ICECandidate(
            foundation: makeFoundation(type: .relay, transport: transport, address: address, port: port, relatedAddress: relatedAddress, relatedPort: relatedPort, tcpType: tcpType),
            transport: transport,
            type: .relay,
            address: address,
            port: port,
            relatedAddress: relatedAddress,
            relatedPort: relatedPort,
            tcpType: tcpType,
            localPreference: localPreference
        )
    }

    // MARK: - Ordering / dedup

    /// Sorts by descending ICE priority (highest attempted first).
    public static func sortedByPriority(_ candidates: [ICECandidate]) -> [ICECandidate] {
        candidates.sorted { $0.priority > $1.priority }
    }

    /// Priority-sorted with duplicates (same foundation) removed, first wins.
    public static func deduplicatedSorted(_ candidates: [ICECandidate]) -> [ICECandidate] {
        var seen = Set<String>()
        return sortedByPriority(candidates).filter { seen.insert($0.foundation).inserted }
    }
}
