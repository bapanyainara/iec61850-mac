// ConnectionProfile.swift — everything needed to open one MMS association.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Connection profile (FR-001). Persisted as JSON *without* secrets by the
/// app layer; the optional password is supplied from the Keychain at connect
/// time and never encoded.
public struct ConnectionProfile: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    public var host: String
    /// Default 102 (MMS); 3782 suggested for TLS.
    public var port: UInt16
    public var connectTimeoutMs: UInt32
    public var requestTimeoutMs: UInt32
    /// Optional local bind address (IP or hostname).
    public var localAddress: String?
    /// ACSE parameters (optional).
    public var acse: ACSEParameters?
    /// Notes shown in the profile list.
    public var notes: String
    /// Color tag index into the six brand accents (0…5).
    public var colorTag: Int
    /// Auto-reconnect with exponential back-off (FR-006).
    public var autoReconnect: Bool
    /// Production-tagged profiles require extra confirmation for operates
    /// (NFR-SEC-01).
    public var isProduction: Bool
    /// TLS settings without secrets (FR-110). Disabled profiles omit the
    /// handshake entirely.
    public var tls: TLSSettings

    /// Transient: ACSE password from the Keychain; never persisted.
    public var password: String?
    /// Transient: private-key passphrase from the Keychain (FR-112).
    public var tlsPrivateKeyPassphrase: String?
    /// Transient: private-key bytes from the Keychain when
    /// `tls.privateKeyInKeychain` is set (FR-112). Never encoded.
    public var tlsPrivateKeyData: Data?

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: UInt16 = 102,
        connectTimeoutMs: UInt32 = 5_000,
        requestTimeoutMs: UInt32 = 5_000,
        localAddress: String? = nil,
        acse: ACSEParameters? = nil,
        notes: String = "",
        colorTag: Int = 0,
        autoReconnect: Bool = false,
        isProduction: Bool = false,
        tls: TLSSettings = .disabled,
        password: String? = nil,
        tlsPrivateKeyPassphrase: String? = nil,
        tlsPrivateKeyData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.connectTimeoutMs = connectTimeoutMs
        self.requestTimeoutMs = requestTimeoutMs
        self.localAddress = localAddress
        self.acse = acse
        self.notes = notes
        self.colorTag = colorTag
        self.autoReconnect = autoReconnect
        self.isProduction = isProduction
        self.tls = tls
        self.password = password
        self.tlsPrivateKeyPassphrase = tlsPrivateKeyPassphrase
        self.tlsPrivateKeyData = tlsPrivateKeyData
    }

    public var endpointDescription: String {
        "\(host):\(port)"
    }

    /// Validation of non-secret fields (FR-001).
    public var validationError: String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Name is required." }
        if host.trimmingCharacters(in: .whitespaces).isEmpty { return "Host is required." }
        if port == 0 { return "Port must be between 1 and 65535." }
        if connectTimeoutMs < 100 { return "Connect timeout must be ≥ 100 ms." }
        if requestTimeoutMs < 100 { return "Request timeout must be ≥ 100 ms." }
        if let tlsError = tls.validationError { return tlsError }
        return nil
    }

    // Password, key passphrase and key bytes are excluded from the persisted
    // JSON (FR-002, FR-112, NFR-SEC-04). `tls` is present and contains only
    // paths and flags.
    private enum CodingKeys: String, CodingKey {
        case id, name, host, port, connectTimeoutMs, requestTimeoutMs
        case localAddress, acse, notes, colorTag, autoReconnect, isProduction, tls
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        host = try container.decode(String.self, forKey: .host)
        port = try container.decode(UInt16.self, forKey: .port)
        connectTimeoutMs = try container.decode(UInt32.self, forKey: .connectTimeoutMs)
        requestTimeoutMs = try container.decode(UInt32.self, forKey: .requestTimeoutMs)
        localAddress = try container.decodeIfPresent(String.self, forKey: .localAddress)
        acse = try container.decodeIfPresent(ACSEParameters.self, forKey: .acse)
        notes = try container.decode(String.self, forKey: .notes)
        colorTag = try container.decode(Int.self, forKey: .colorTag)
        autoReconnect = try container.decode(Bool.self, forKey: .autoReconnect)
        isProduction = try container.decode(Bool.self, forKey: .isProduction)
        // Profiles written by v0.1 have no TLS object.
        tls = try container.decodeIfPresent(TLSSettings.self, forKey: .tls) ?? .disabled
        password = nil
        tlsPrivateKeyPassphrase = nil
        tlsPrivateKeyData = nil
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(host, forKey: .host)
        try container.encode(port, forKey: .port)
        try container.encode(connectTimeoutMs, forKey: .connectTimeoutMs)
        try container.encode(requestTimeoutMs, forKey: .requestTimeoutMs)
        try container.encodeIfPresent(localAddress, forKey: .localAddress)
        try container.encodeIfPresent(acse, forKey: .acse)
        try container.encode(notes, forKey: .notes)
        try container.encode(colorTag, forKey: .colorTag)
        try container.encode(autoReconnect, forKey: .autoReconnect)
        try container.encode(isProduction, forKey: .isProduction)
        try container.encode(tls, forKey: .tls)
    }
}

/// ACSE parameters of a profile (FR-001).
public struct ACSEParameters: Sendable, Hashable, Codable {
    /// Remote (server) AP-title; nil = don't send.
    public var remoteAPTitle: String?
    /// Local AP-title; nil = default.
    public var localAPTitle: String?
    /// AE-qualifier byte of the AP-title (0…255).
    public var aeQualifier: UInt8?
    /// Presentation selector as hex string (e.g. "01 00 00 01"), ≤ 4 bytes.
    public var presentationSelectorHex: String?
    /// Session selector as hex string, ≤ 4 bytes.
    public var sessionSelectorHex: String?
    /// Transport selector as hex string, ≤ 3 bytes.
    public var transportSelectorHex: String?

    public init(
        remoteAPTitle: String? = nil,
        localAPTitle: String? = nil,
        aeQualifier: UInt8? = nil,
        presentationSelectorHex: String? = nil,
        sessionSelectorHex: String? = nil,
        transportSelectorHex: String? = nil
    ) {
        self.remoteAPTitle = remoteAPTitle
        self.localAPTitle = localAPTitle
        self.aeQualifier = aeQualifier
        self.presentationSelectorHex = presentationSelectorHex
        self.sessionSelectorHex = sessionSelectorHex
        self.transportSelectorHex = transportSelectorHex
    }

    public var isEmpty: Bool {
        remoteAPTitle == nil && localAPTitle == nil && aeQualifier == nil
            && presentationSelectorHex == nil && sessionSelectorHex == nil
            && transportSelectorHex == nil
    }

    /// Parses a selector hex string ("00 01" or "0001") into bytes.
    public static func parseHexSelector(_ text: String?) -> [UInt8]? {
        guard let text, !text.isEmpty else { return nil }
        let cleaned = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
        guard cleaned.count % 2 == 0, cleaned.allSatisfy(\.isHexDigit) else { return nil }
        var bytes: [UInt8] = []
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            bytes.append(UInt8(cleaned[index..<next], radix: 16) ?? 0)
            index = next
        }
        return bytes
    }
}

/// Connection lifecycle state (FR-004).
public enum ConnectionState: String, Sendable, Hashable, Codable, CaseIterable {
    case closed
    case connecting
    case connected
    /// Connection was lost unexpectedly (server closed, network failure).
    case lost
    case closing

    public var isOnline: Bool { self == .connected }
}
