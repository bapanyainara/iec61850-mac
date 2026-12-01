// TLSSettings.swift — non-secret TLS fields of a connection profile
// (FR-110, FR-112, FR-113, NFR-SEC-05). Private keys and passphrases are
// not members of this struct: the app keeps them in the Keychain (or reads
// a user-selected key file at connect time) and passes them as transient
// fields on ConnectionProfile.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

/// TLS protocol version offered to mbedTLS (FR-113). Release builds use
/// mbedTLS 3.6, which implements TLS 1.2 and TLS 1.3 only.
public enum TLSProtocolVersion: String, Sendable, Hashable, Codable, CaseIterable, Comparable {
    case tls12
    case tls13

    public var label: String {
        switch self {
        case .tls12: "TLS 1.2"
        case .tls13: "TLS 1.3"
        }
    }

    private var rank: Int {
        switch self {
        case .tls12: 12
        case .tls13: 13
        }
    }

    public static func < (lhs: TLSProtocolVersion, rhs: TLSProtocolVersion) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// One TLS security event from libiec61850 (FR-111). `message` is already
/// redacted: it never carries key material.
public struct TLSSecurityEvent: Sendable, Hashable, CustomStringConvertible {
    public enum Severity: String, Sendable, Hashable {
        case info
        case warning
        case alarm
    }

    public var severity: Severity
    public var code: Int
    public var message: String

    public init(severity: Severity, code: Int, message: String) {
        self.severity = severity
        self.code = code
        self.message = message
    }

    public var description: String { message }

    /// A configuration problem discovered before the handshake (bad path,
    /// unreadable certificate, missing Keychain key).
    public static func configuration(_ message: String) -> TLSSecurityEvent {
        TLSSecurityEvent(severity: .alarm, code: 0, message: message)
    }
}

/// TLS settings stored with a connection profile (FR-110). Secrets are absent
/// on purpose (FR-112, NFR-SEC-04).
public struct TLSSettings: Sendable, Hashable, Codable {
    public var enabled: Bool
    /// PEM or DER path of the client's own certificate. Public.
    public var ownCertificatePath: String?
    /// User-selected private-key file. The path is a reference; the bytes are
    /// never stored here. Ignored when `privateKeyInKeychain` is true.
    public var privateKeyPath: String?
    /// The key bytes live in the Keychain under this profile's id.
    public var privateKeyInKeychain: Bool
    public var caCertificatePaths: [String]
    /// Peer certificates accepted when `allowOnlyKnownCertificates` is on
    /// (pinning, FR-110).
    public var allowedCertificatePaths: [String]
    public var crlPaths: [String]
    public var allowOnlyKnownCertificates: Bool
    /// NFR-SEC-05: chain validation defaults to on.
    public var chainValidation: Bool
    /// NFR-SEC-05: TLS 1.2 minimum.
    public var minimumVersion: TLSProtocolVersion
    public var maximumVersion: TLSProtocolVersion

    public static let disabled = TLSSettings()

    public init(
        enabled: Bool = false,
        ownCertificatePath: String? = nil,
        privateKeyPath: String? = nil,
        privateKeyInKeychain: Bool = false,
        caCertificatePaths: [String] = [],
        allowedCertificatePaths: [String] = [],
        crlPaths: [String] = [],
        allowOnlyKnownCertificates: Bool = false,
        chainValidation: Bool = true,
        minimumVersion: TLSProtocolVersion = .tls12,
        maximumVersion: TLSProtocolVersion = .tls13
    ) {
        self.enabled = enabled
        self.ownCertificatePath = ownCertificatePath
        self.privateKeyPath = privateKeyPath
        self.privateKeyInKeychain = privateKeyInKeychain
        self.caCertificatePaths = caCertificatePaths
        self.allowedCertificatePaths = allowedCertificatePaths
        self.crlPaths = crlPaths
        self.allowOnlyKnownCertificates = allowOnlyKnownCertificates
        self.chainValidation = chainValidation
        self.minimumVersion = minimumVersion
        self.maximumVersion = maximumVersion
    }

    /// Non-secret validation (FR-110, NFR-SEC-05).
    public var validationError: String? {
        guard enabled else { return nil }
        if minimumVersion > maximumVersion {
            return "Minimum TLS version must not exceed the maximum."
        }
        return nil
    }
}
