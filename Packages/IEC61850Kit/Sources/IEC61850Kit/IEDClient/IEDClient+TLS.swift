// IEDClient+TLS.swift — apply a profile's TLS settings to the association
// before connect (FR-110 – FR-113, NFR-SEC-05). Key bytes and passphrases
// are read here and handed to libiec61850; they are not logged.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim
import Foundation

extension IEDClient {
    func applyTLSConfiguration(connection: OpaquePointer) throws {
        let settings = profile.tls
        guard settings.enabled else { return }

        guard let config = TLSConfiguration_create() else {
            throw IECError.tls(.configuration("Could not create a TLS configuration."))
        }
        // setTLSConfiguration claims a reference. This defer drops the one
        // TLSConfiguration_create gave us; the connection keeps its own.
        defer { TLSConfiguration_destroy(config) }

        TLSConfiguration_setChainValidation(config, settings.chainValidation)
        TLSConfiguration_setAllowOnlyKnownCertificates(config, settings.allowOnlyKnownCertificates)
        TLSConfiguration_setMinTlsVersion(config, settings.minimumVersion.cValue)
        TLSConfiguration_setMaxTlsVersion(config, settings.maximumVersion.cValue)

        let parameter = Unmanaged.passUnretained(tlsEventBox).toOpaque()
        TLSConfiguration_setEventHandler(config, kujangTLSEventHandler, parameter)

        if let certificate = settings.ownCertificatePath, !certificate.isEmpty {
            let loaded = certificate.withCString { TLSConfiguration_setOwnCertificateFromFile(config, $0) }
            if !loaded {
                throw IECError.tls(.configuration("Could not read the client certificate."))
            }
        }
        try installPrivateKey(config, settings: settings)

        for path in settings.caCertificatePaths where !path.isEmpty {
            let loaded = path.withCString { TLSConfiguration_addCACertificateFromFile(config, $0) }
            if !loaded {
                throw IECError.tls(.configuration("Could not read a CA certificate."))
            }
        }
        for path in settings.allowedCertificatePaths where !path.isEmpty {
            let loaded = path.withCString { TLSConfiguration_addAllowedCertificateFromFile(config, $0) }
            if !loaded {
                throw IECError.tls(.configuration("Could not read an allowed peer certificate."))
            }
        }
        for path in settings.crlPaths where !path.isEmpty {
            let loaded = path.withCString { TLSConfiguration_addCRLFromFile(config, $0) }
            if !loaded {
                throw IECError.tls(.configuration("Could not read a certificate revocation list."))
            }
        }

        IedConnection_setTLSConfiguration(connection, config)
    }

    private func installPrivateKey(_ config: TLSConfiguration, settings: TLSSettings) throws {
        let passphrase = profile.tlsPrivateKeyPassphrase
        if settings.privateKeyInKeychain {
            guard let data = profile.tlsPrivateKeyData, !data.isEmpty else {
                throw IECError.tls(.configuration("The private key is not in the Keychain."))
            }
            let loaded = data.withUnsafeBytes { raw -> Bool in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return false }
                return withKeyPassword(passphrase) { password in
                    TLSConfiguration_setOwnKey(
                        config,
                        UnsafeMutablePointer(mutating: base),
                        Int32(data.count),
                        password
                    )
                }
            }
            if !loaded {
                throw IECError.tls(.configuration("The Keychain private key could not be read. Check the passphrase."))
            }
            return
        }
        if let path = settings.privateKeyPath, !path.isEmpty {
            let loaded = path.withCString { pathPointer in
                withKeyPassword(passphrase) { password in
                    TLSConfiguration_setOwnKeyFromFile(config, pathPointer, password)
                }
            }
            if !loaded {
                throw IECError.tls(.configuration("Could not read the private key file. Check the file and the passphrase."))
            }
        }
    }
}

private func withKeyPassword<T>(_ passphrase: String?, _ body: (UnsafePointer<CChar>?) -> T) -> T {
    guard let passphrase, !passphrase.isEmpty else {
        return body(nil)
    }
    return passphrase.withCString { body($0) }
}

extension TLSProtocolVersion {
    var cValue: TLSConfigVersion {
        switch self {
        case .tls12: CIEC61850.TLS_VERSION_TLS_1_2
        case .tls13: CIEC61850.TLS_VERSION_TLS_1_3
        }
    }
}
