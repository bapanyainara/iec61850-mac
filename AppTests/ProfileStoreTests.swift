// ProfileStoreTests.swift — TC-CON-01 … TC-CON-04: profile persistence,
// secret exclusion from export (FR-002, FR-003), CRUD/duplicate semantics
// (FR-001) and ConnectionProfile validation rules.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import XCTest
import IEC61850Kit


@MainActor
final class ProfileStoreTests: XCTestCase {
    // Written from the nonisolated setUp() on newer XCTest SDKs (the
    // runner's toolchain), read from MainActor test methods.
    nonisolated(unsafe) private var tempDirectory: URL?

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProfileStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let directory = tempDirectory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func makeStore() throws -> ProfileStore {
        ProfileStore(directory: try XCTUnwrap(tempDirectory))
    }

    // MARK: - Export never contains secrets (FR-002, FR-003)

    func testExportOmitsPassword() throws {
        let store = try makeStore()
        var profile = ConnectionProfile(name: "Bay 1", host: "192.168.10.41")
        profile.password = "s3cret-pass-9081"
        store.add(profile)

        let exportURL = try XCTUnwrap(tempDirectory).appendingPathComponent("export.json")
        try store.exportAll(to: exportURL)
        let json = try String(contentsOf: exportURL, encoding: .utf8)

        XCTAssertFalse(json.contains("s3cret-pass-9081"), "the password must never appear in the export")
        XCTAssertFalse(json.lowercased().contains("password"), "no password key may be serialized")
    }

    // MARK: - Import round-trip preserves non-secret fields (FR-003)

    func testImportRoundTripPreservesNonSecretFields() throws {
        let directory = try XCTUnwrap(tempDirectory)
        let source = ProfileStore(directory: directory)
        var profile = ConnectionProfile(
            name: "Relay A",
            host: "10.0.0.7",
            port: 3782,
            connectTimeoutMs: 3_000,
            requestTimeoutMs: 2_500,
            localAddress: "10.0.0.9",
            acse: ACSEParameters(
                remoteAPTitle: "1 3 9999 33",
                localAPTitle: "1 3 9999 17",
                aeQualifier: 12,
                presentationSelectorHex: "00 01 00 00",
                sessionSelectorHex: "00 01",
                transportSelectorHex: "00 01"
            ),
            notes: "feeder relay",
            colorTag: 3,
            autoReconnect: true,
            isProduction: true
        )
        profile.password = "top-secret"
        source.add(profile)

        let exportURL = directory.appendingPathComponent("roundtrip.json")
        try source.exportAll(to: exportURL)

        let targetDirectory = directory.appendingPathComponent("target", isDirectory: true)
        let target = ProfileStore(directory: targetDirectory)
        let importedCount = try target.importProfiles(from: exportURL)
        XCTAssertEqual(importedCount, 1)

        let imported = try XCTUnwrap(target.profile(with: profile.id))
        XCTAssertEqual(imported.id, profile.id)
        XCTAssertEqual(imported.name, profile.name)
        XCTAssertEqual(imported.host, profile.host)
        XCTAssertEqual(imported.port, profile.port)
        XCTAssertEqual(imported.connectTimeoutMs, profile.connectTimeoutMs)
        XCTAssertEqual(imported.requestTimeoutMs, profile.requestTimeoutMs)
        XCTAssertEqual(imported.localAddress, profile.localAddress)
        XCTAssertEqual(imported.acse, profile.acse)
        XCTAssertEqual(imported.notes, profile.notes)
        XCTAssertEqual(imported.colorTag, profile.colorTag)
        XCTAssertEqual(imported.autoReconnect, profile.autoReconnect)
        XCTAssertEqual(imported.isProduction, profile.isProduction)
        XCTAssertNil(imported.password, "secrets are never imported")
    }

    // MARK: - Duplicate creates a new id (FR-001)

    func testDuplicateCreatesNewIDAndCopyName() throws {
        let store = try makeStore()
        let original = ConnectionProfile(name: "Feeder", host: "10.0.0.1", password: "pw")
        let added = store.add(original)
        XCTAssertEqual(store.profiles.count, 1)

        let copy = store.duplicate(added)
        XCTAssertNotEqual(copy.id, added.id, "duplicate must get a fresh id")
        XCTAssertEqual(copy.name, "Feeder copy")
        XCTAssertNil(copy.password, "duplicates never copy secrets")
        XCTAssertEqual(store.profiles.count, 2)
    }

    // MARK: - Delete removes the profile (FR-001)

    func testDeleteRemovesProfile() throws {
        let store = try makeStore()
        let profile = store.add(ConnectionProfile(name: "Gone", host: "10.0.0.2"))
        store.setPassword("pw", for: profile.id)
        XCTAssertEqual(store.profiles.count, 1)

        store.delete(profile)
        XCTAssertTrue(store.profiles.isEmpty)
        XCTAssertNil(store.profile(with: profile.id))
        XCTAssertNil(store.password(for: profile.id), "delete removes the Keychain secret")

        // The removal persists to disk.
        let reloaded = ProfileStore(directory: try XCTUnwrap(tempDirectory))
        XCTAssertTrue(reloaded.profiles.isEmpty)
    }

    // MARK: - TLS secrets stay in the Keychain (FR-112, NFR-SEC-04)

    func testTLSSecretsStayOutOfExportAndAreRemovedOnDelete() throws {
        let store = try makeStore()
        var profile = ConnectionProfile(
            name: "TLS bay",
            host: "10.0.0.8",
            port: 3782,
            tls: TLSSettings(
                enabled: true,
                ownCertificatePath: "/certs/client.pem",
                privateKeyInKeychain: true,
                caCertificatePaths: ["/certs/ca.pem"],
                chainValidation: false,
                minimumVersion: .tls12,
                maximumVersion: .tls13
            )
        )
        let passphrase = "phrase-marker-441"
        let key = Data("BEGIN PRIVATE KEY marker-441".utf8)
        profile.tlsPrivateKeyPassphrase = passphrase
        profile.tlsPrivateKeyData = key
        store.add(profile)
        store.setTLSPassphrase(passphrase, for: profile.id)
        store.setTLSPrivateKey(key, for: profile.id)

        let exportURL = try XCTUnwrap(tempDirectory).appendingPathComponent("tls-export.json")
        try store.exportAll(to: exportURL)
        let json = try String(contentsOf: exportURL, encoding: .utf8)
        XCTAssertFalse(json.contains(passphrase))
        XCTAssertFalse(json.contains("marker-441"))
        XCTAssertFalse(json.contains("PRIVATE KEY"))
        XCTAssertTrue(json.contains("client.pem"))
        XCTAssertEqual(store.tlsPassphrase(for: profile.id), passphrase)
        XCTAssertEqual(store.tlsPrivateKey(for: profile.id), key)

        let withSecret = try XCTUnwrap(store.profileWithSecret(profile.id))
        XCTAssertEqual(withSecret.tlsPrivateKeyPassphrase, passphrase)
        XCTAssertEqual(withSecret.tlsPrivateKeyData, key)
        XCTAssertNil(store.profile(with: profile.id)?.tlsPrivateKeyData)

        let copy = store.duplicate(profile)
        XCTAssertFalse(copy.tls.privateKeyInKeychain)
        XCTAssertNil(store.tlsPassphrase(for: copy.id))
        XCTAssertNil(store.tlsPrivateKey(for: copy.id))

        store.delete(profile)
        XCTAssertNil(store.tlsPassphrase(for: profile.id))
        XCTAssertNil(store.tlsPrivateKey(for: profile.id))
        XCTAssertNil(store.password(for: profile.id))
    }

    // MARK: - Validation (FR-001)

    func testValidationErrorCases() {
        XCTAssertEqual(
            ConnectionProfile(name: "   ", host: "10.0.0.1").validationError,
            "Name is required."
        )
        XCTAssertEqual(
            ConnectionProfile(name: "Relay", host: " ").validationError,
            "Host is required."
        )
        XCTAssertEqual(
            ConnectionProfile(name: "Relay", host: "10.0.0.1", port: 0).validationError,
            "Port must be between 1 and 65535."
        )
        XCTAssertEqual(
            ConnectionProfile(name: "Relay", host: "10.0.0.1", connectTimeoutMs: 50).validationError,
            "Connect timeout must be ≥ 100 ms."
        )
        XCTAssertEqual(
            ConnectionProfile(name: "Relay", host: "10.0.0.1", requestTimeoutMs: 99).validationError,
            "Request timeout must be ≥ 100 ms."
        )
        XCTAssertNil(
            ConnectionProfile(name: "Relay", host: "10.0.0.1", port: 102).validationError
        )
    }
}
