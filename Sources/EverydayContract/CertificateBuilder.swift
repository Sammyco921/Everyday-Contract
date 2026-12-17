import CryptoKit
import Foundation
import Security

/// Builds DER-encoded self-signed X.509 v3 certificates for TLS identities.
///
/// Used by both the Host's `HostCertificateStore` (production) and integration tests
/// to guarantee that the same certificate structure is produced everywhere.
public enum CertificateBuilder {

    /// Creates a self-signed P-256 certificate DER signed with the given private key.
    /// - Parameters:
    ///   - publicKeyData: The DER-encoded SubjectPublicKeyInfo public key bytes (65-byte uncompressed P-256).
    ///   - privateKey: The `SecKey` used to sign the certificate.
    /// - Returns: DER-encoded X.509 v3 certificate data.
    /// - Throws: `TlsHandshakeError.tlsSetupFailed` if signing or encoding fails.
    public static func createSelfSignedCertificate(
        publicKeyData: Data,
        privateKey: SecKey
    ) throws -> Data {
        let serialNumber = Data([0x01])
        let subjectIssuer = try buildDistinguishedName(commonName: "everyday-host.local")
        let notBefore = Date()
        let notAfter = notBefore.addingTimeInterval(365 * 24 * 3600) // 1 year

        let tbsBytes = try buildTbsCertificate(
            serialNumber: serialNumber,
            issuer: subjectIssuer,
            subject: subjectIssuer,
            notBefore: notBefore,
            notAfter: notAfter,
            publicKeyData: publicKeyData
        )

        var signError: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            privateKey,
            .ecdsaSignatureMessageX962SHA256,
            tbsBytes as CFData,
            &signError
        ) as Data? else {
            throw TlsHandshakeError.tlsSetupFailed("Failed to sign certificate")
        }

        let signatureAlgorithm = buildSignatureAlgorithm()
        return try buildCertificateDer(
            tbsBytes: tbsBytes,
            signatureAlgorithm: signatureAlgorithm,
            signature: signature
        )
    }

    /// Creates a self-signed P-256 certificate DER signed with the given CryptoKit private key.
    public static func createSelfSignedCertificate(
        publicKeyData: Data,
        privateKey: P256.Signing.PrivateKey
    ) throws -> Data {
        let serialNumber = Data([0x01])
        let subjectIssuer = try buildDistinguishedName(commonName: "everyday-host.local")
        let notBefore = Date()
        let notAfter = notBefore.addingTimeInterval(365 * 24 * 3600)

        let tbsBytes = try buildTbsCertificate(
            serialNumber: serialNumber,
            issuer: subjectIssuer,
            subject: subjectIssuer,
            notBefore: notBefore,
            notAfter: notAfter,
            publicKeyData: publicKeyData
        )

        let signature = try privateKey.signature(for: tbsBytes)
        let rawSig = signature.rawRepresentation
        // DER-encode the ECDSA signature (r, s) as SEQUENCE of INTEGERs
        let derSig = Self.derEncodeECDSASignature(rawSig)

        let signatureAlgorithm = buildSignatureAlgorithm()
        return try buildCertificateDer(
            tbsBytes: tbsBytes,
            signatureAlgorithm: signatureAlgorithm,
            signature: derSig
        )
    }

    /// Extracts the `notAfter` validity time from a DER-encoded certificate produced
    /// by this builder (or any X.509 certificate with UTCTime/GeneralizedTime validity).
    /// Returns nil if the DER cannot be parsed.
    public static func notAfter(ofCertificateDER der: Data) -> Date? {
        guard let validity = validityTimes(ofCertificateDER: der), validity.count == 2 else { return nil }
        return validity[1]
    }

    /// Extracts both validity times (`notBefore`, `notAfter`) from DER certificate data.
    public static func validityTimes(ofCertificateDER der: Data) -> [Date]? {
        var outer = DERReader(data: der)
        guard let certificate = outer.readTLV(), certificate.tag == 0x30 else { return nil }
        var certContent = DERReader(data: certificate.content)
        guard let tbs = certContent.readTLV(), tbs.tag == 0x30 else { return nil }
        var tbsContent = DERReader(data: tbs.content)
        var elements: [DERReader.TLV] = []
        while let element = tbsContent.readTLV() {
            elements.append(element)
            if elements.count > 6 { break }
        }
        // TBSCertificate: [0] version (optional), serial, signature, issuer, validity, ...
        let validityIndex = elements.first?.tag == 0xA0 ? 4 : 3
        guard elements.count > validityIndex, elements[validityIndex].tag == 0x30 else { return nil }
        var validityReader = DERReader(data: elements[validityIndex].content)
        var times: [Date] = []
        while let timeElement = validityReader.readTLV() {
            guard let date = parseDERTime(tag: timeElement.tag, content: timeElement.content) else { return nil }
            times.append(date)
        }
        return times.count == 2 ? times : nil
    }

    private static func parseDERTime(tag: UInt8, content: Data) -> Date? {
        guard let text = String(data: content, encoding: .ascii) else { return nil }
        let digits: String
        let yearLength: Int
        switch tag {
        case 0x17: // UTCTime: yyMMddHHmmssZ
            yearLength = 2
            digits = text.hasSuffix("Z") ? String(text.dropLast()) : text
        case 0x18: // GeneralizedTime: yyyyMMddHHmmssZ
            yearLength = 4
            digits = text.hasSuffix("Z") ? String(text.dropLast()) : text
        default:
            return nil
        }
        guard digits.count == yearLength + 10, digits.allSatisfy({ $0.isNumber }) else { return nil }
        func component(_ start: Int, _ length: Int) -> Int? {
            let s = digits.index(digits.startIndex, offsetBy: start)
            let e = digits.index(s, offsetBy: length)
            return Int(digits[s..<e])
        }
        guard let yearPart = component(0, yearLength),
              let month = component(yearLength, 2),
              let day = component(yearLength + 2, 2),
              let hour = component(yearLength + 4, 2),
              let minute = component(yearLength + 6, 2),
              let second = component(yearLength + 8, 2) else { return nil }
        let year = yearLength == 2 ? (yearPart < 50 ? 2000 + yearPart : 1900 + yearPart) : yearPart
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        return components.date
    }

    private struct DERReader {
        let data: Data
        var offset = 0

        struct TLV {
            let tag: UInt8
            let content: Data
        }

        mutating func readTLV() -> TLV? {
            guard offset + 2 <= data.count else { return nil }
            let tag = data[offset]
            var length = Int(data[offset + 1])
            var headerLength = 2
            if length & 0x80 != 0 {
                let lengthBytes = length & 0x7F
                guard lengthBytes > 0, lengthBytes <= 4,
                      offset + 2 + lengthBytes <= data.count else { return nil }
                length = 0
                for i in 0..<lengthBytes {
                    length = (length << 8) | Int(data[offset + 2 + i])
                }
                headerLength += lengthBytes
            }
            let contentStart = offset + headerLength
            guard contentStart + length <= data.count else { return nil }
            let content = data.subdata(in: contentStart..<(contentStart + length))
            offset = contentStart + length
            return TLV(tag: tag, content: content)
        }
    }

    /// Convert raw ECDSA signature (r||s, 64 bytes) to DER SEQUENCE{INTEGER r, INTEGER s}
    private static func derEncodeECDSASignature(_ raw: Data) -> Data {
        let half = raw.count / 2
        let r = raw.prefix(half)
        let s = raw.suffix(half)
        func encodeInt(_ data: Data) -> Data {
            var d = data
            // Strip leading zeros but keep at least one byte
            while d.count > 1 && d.first == 0 { d = d.dropFirst() }
            // Add leading zero if high bit set
            if let first = d.first, first & 0x80 != 0 {
                d = Data([0x00]) + d
            }
            return Data([0x02]) + derLength(d.count) + d
        }
        let rEnc = encodeInt(r)
        let sEnc = encodeInt(s)
        let seq = rEnc + sEnc
        return Data([0x30]) + derLength(seq.count) + seq
    }

    private static func derLength(_ len: Int) -> Data {
        if len < 0x80 { return Data([UInt8(len)]) }
        if len < 0x100 { return Data([0x81, UInt8(len)]) }
        return Data([0x82, UInt8(len >> 8), UInt8(len & 0xFF)])
    }

    // MARK: - Private DER builders

    private static func buildDistinguishedName(commonName: String) throws -> Data {
        let cnOid = Data([0x06, 0x03, 0x55, 0x04, 0x03]) // id-at-commonName with DER OBJECT IDENTIFIER tag
        let cnValue = Data(commonName.utf8)
        let cnSeq = buildSequence(contents: cnOid + buildPrintableString(cnValue))
        let cnSet = buildSet(contents: cnSeq)
        return buildSequence(contents: cnSet)
    }

    private static func buildPrintableString(_ value: Data) -> Data {
        var result = Data([0x13])
        result.append(encodeLength(value.count))
        result.append(value)
        return result
    }

    private static func buildSequence(contents: Data) -> Data {
        var result = Data([0x30])
        result.append(encodeLength(contents.count))
        result.append(contents)
        return result
    }

    private static func buildSet(contents: Data) -> Data {
        var result = Data([0x31])
        result.append(encodeLength(contents.count))
        result.append(contents)
        return result
    }

    private static func encodeLength(_ length: Int) -> Data {
        if length < 128 {
            return Data([UInt8(length)])
        } else {
            var lengthBytes = Data()
            var temp = length
            while temp > 0 {
                lengthBytes.insert(UInt8(temp & 0xFF), at: 0)
                temp >>= 8
            }
            var result = Data([0x80 | UInt8(lengthBytes.count)])
            result.append(lengthBytes)
            return result
        }
    }

    private static func buildTbsCertificate(
        serialNumber: Data,
        issuer: Data,
        subject: Data,
        notBefore: Date,
        notAfter: Date,
        publicKeyData: Data
    ) throws -> Data {
        let version = Data([0xA0, 0x03, 0x02, 0x01, 0x02])

        var serialDer = Data([0x02])
        serialDer.append(encodeLength(serialNumber.count))
        serialDer.append(serialNumber)

        let sigAlgOid = Data([0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x02])
        let sigAlg = buildSequence(contents: sigAlgOid)

        let issuerDer = issuer

        let notBeforeDer = buildTime(notBefore)
        let notAfterDer = buildTime(notAfter)
        let validity = buildSequence(contents: notBeforeDer + notAfterDer)

        let subjectDer = subject

        let spki = buildSubjectPublicKeyInfo(publicKeyData: publicKeyData)

        let extDer = try buildExtensions()
        // Extensions are [3] EXPLICIT in TBSCertificate — wrap in context-specific tag.
        let extDerTagged = Data([0xA3]) + encodeLength(extDer.count) + extDer

        let tbsContent = version + serialDer + sigAlg + issuerDer + validity + subjectDer + spki + extDerTagged
        return buildSequence(contents: tbsContent)
    }

    private static func buildTime(_ date: Date) -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyMMddHHmmss"
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        let timeString = formatter.string(from: date) + "Z"
        let timeData = Data(timeString.utf8)
        var result = Data([0x17])
        result.append(encodeLength(timeData.count))
        result.append(timeData)
        return result
    }

    private static func buildSubjectPublicKeyInfo(publicKeyData: Data) -> Data {
        let ecOid = Data([0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01])
        let ecParam = buildNamedCurveOid()
        let algId = buildSequence(contents: ecOid + ecParam)

        var bitString = Data([0x00])
        bitString.append(publicKeyData)
        let bitStringDer = Data([0x03]) + encodeLength(bitString.count) + bitString

        return buildSequence(contents: algId + bitStringDer)
    }

    private static func buildNamedCurveOid() -> Data {
        // ECParameters as namedCurve: OBJECT IDENTIFIER tag + prime256v1 OID bytes.
        return Data([0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07])
    }

    private static func buildExtensions() throws -> Data {
        let extOid = Data([0x06, 0x03, 0x55, 0x1D, 0x13])
        // BasicConstraints: SEQUENCE empty = cA=FALSE (leaf certificate, not a CA)
        let bcValue = Data([0x30, 0x00])
        let extValue = Data([0x04]) + encodeLength(bcValue.count) + bcValue
        let ext = buildSequence(contents: extOid + extValue)
        return buildSequence(contents: ext)
    }

    private static func buildSignatureAlgorithm() -> Data {
        let oid = Data([0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x02])
        return buildSequence(contents: oid)
    }

    private static func buildCertificateDer(tbsBytes: Data, signatureAlgorithm: Data, signature: Data) throws -> Data {
        var sigBitString = Data([0x00])
        sigBitString.append(signature)
        let sigBitStringDer = Data([0x03]) + encodeLength(sigBitString.count) + sigBitString
        return buildSequence(contents: tbsBytes + signatureAlgorithm + sigBitStringDer)
    }
}
