// TLSIntegrationTests.swift — TC-TLS-01 … TC-TLS-05 against tls_server_example
// and the TLS 1.2 fixture (FR-110 – FR-113, NFR-SEC-05).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("TLS (FR-110 – FR-113)", .serialized)
struct TLSIntegrationTests {
    private func material() throws -> TLSMaterial {
        let material = TestIEDs.tlsMaterial()
        for url in [material.ca, material.clientCertificate, material.clientKey, material.serverCertificate, material.otherCertificate] {
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw TestFailure("missing TLS material at \(url.path)")
            }
        }
        return material
    }

    private func profile(
        endpoint: Endpoint,
        material: TLSMaterial,
        ca: URL? = nil,
        allowed: [URL] = [],
        allowOnlyKnown: Bool = false,
        chainValidation: Bool = true,
        minimum: TLSProtocolVersion = .tls12,
        maximum: TLSProtocolVersion = .tls13,
        crl: [URL] = []
    ) -> ConnectionProfile {
        ConnectionProfile(
            name: "tls",
            host: endpoint.host,
            port: endpoint.port,
            connectTimeoutMs: 8_000,
            requestTimeoutMs: 8_000,
            tls: TLSSettings(
                enabled: true,
                ownCertificatePath: material.clientCertificate.path,
                privateKeyPath: material.clientKey.path,
                caCertificatePaths: [(ca ?? material.ca).path],
                allowedCertificatePaths: allowed.map(\.path),
                crlPaths: crl.map(\.path),
                allowOnlyKnownCertificates: allowOnlyKnown,
                chainValidation: chainValidation,
                minimumVersion: minimum,
                maximumVersion: maximum
            )
        )
    }

    private func fixtureURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name)")
    }

    @Test("TC-TLS-01 connect to the example TLS server and read the directory")
    func connect() async throws {
        let endpoint = try TestIEDs.tls()
        let files = try material()
        let client = IEDClient(profile: profile(endpoint: endpoint, material: files))
        try await client.connect()
        let devices = try await client.logicalDevices()
        #expect(!devices.isEmpty)
        await client.release()
    }

    @Test("TC-TLS-02 a wrong CA fails chain validation with a clear message and no key material")
    func wrongCA() async throws {
        let endpoint = try TestIEDs.tls()
        let files = try material()
        let client = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            ca: fixtureURL("wrong-ca.pem")
        ))
        let keySnippet = try keyBody(files.clientKey)
        do {
            try await client.connect()
            await client.release()
            Issue.record("connection with the wrong CA must fail")
        } catch let error as IECError {
            #expect(!error.description.isEmpty)
            #expect(!error.description.contains(keySnippet))
            #expect(!error.description.contains("PRIVATE KEY"))
            await client.release()
        }
    }

    @Test("TC-TLS-03 pinning accepts the server certificate and rejects a different one")
    func pinning() async throws {
        let endpoint = try TestIEDs.tls()
        let files = try material()
        let accepted = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            allowed: [files.serverCertificate],
            allowOnlyKnown: true
        ))
        try await accepted.connect()
        await accepted.release()

        let rejected = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            allowed: [files.otherCertificate],
            allowOnlyKnown: true
        ))
        await #expect(throws: IECError.self) {
            try await rejected.connect()
        }
        await rejected.release()
    }

    @Test("TC-TLS-04 handshake events are delivered and contain no key material")
    func events() async throws {
        let endpoint = try TestIEDs.tls()
        let files = try material()
        let client = IEDClient(profile: profile(endpoint: endpoint, material: files))
        let keySnippet = try keyBody(files.clientKey)
        let collector = Task {
            var received: [TLSSecurityEvent] = []
            for await event in client.tlsEvents {
                received.append(event)
            }
            return received
        }
        try await client.connect()
        try await Task.sleep(for: .milliseconds(200))
        await client.release()
        let events = await collector.value
        #expect(!events.isEmpty, "a successful TLS connect must yield at least one event")
        for event in events {
            #expect(!event.message.contains(keySnippet))
            #expect(!event.message.contains("PRIVATE KEY"))
            #expect(!event.message.contains("BEGIN "))
        }
    }

    @Test("TC-TLS-05 TLS 1.3 minimum fails against the TLS 1.2 fixture; TLS 1.2 succeeds")
    func versionBounds() async throws {
        let endpoint = try TestIEDs.tls12()
        let files = try material()
        // The fixture caps the server at TLS 1.2. A client that still allows
        // 1.2 (max 1.3) must negotiate. Forcing the client maximum to 1.2
        // through the deprecated mbedtls version API is what we are not
        // asserting here: the requirement is that a TLS 1.3-only client
        // fails against this 1.2-only server.
        let compatible = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            minimum: .tls12,
            maximum: .tls13
        ))
        try await compatible.connect()
        let devices = try await compatible.logicalDevices()
        #expect(!devices.isEmpty)
        await compatible.release()

        let tooNew = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            minimum: .tls13,
            maximum: .tls13
        ))
        await #expect(throws: IECError.self) {
            try await tooNew.connect()
        }
        await tooNew.release()
    }

    @Test("a CRL file is loaded, and a file that is not a CRL is reported before connect")
    func crl() async throws {
        let endpoint = try TestIEDs.tls()
        let files = try material()
        let withCRL = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            crl: [fixtureURL("unrelated.crl")]
        ))
        try await withCRL.connect()
        await withCRL.release()

        let garbage = FileManager.default.temporaryDirectory.appendingPathComponent("not-a-crl-\(UUID().uuidString).crl")
        try Data("this is not a certificate revocation list".utf8).write(to: garbage)
        defer { try? FileManager.default.removeItem(at: garbage) }
        let rejected = IEDClient(profile: profile(
            endpoint: endpoint,
            material: files,
            crl: [garbage]
        ))
        do {
            try await rejected.connect()
            await rejected.release()
            Issue.record("a garbage CRL must be rejected")
        } catch let error as IECError {
            #expect(error.description.localizedCaseInsensitiveContains("revocation"))
            await rejected.release()
        }
    }

    private func keyBody(_ url: URL) throws -> String {
        let text = try String(contentsOf: url, encoding: .utf8)
        guard let line = text.split(separator: "\n").first(where: { line in
            let value = String(line)
            return value.count > 20 && !value.contains("BEGIN") && !value.contains("END")
        }) else {
            throw TestFailure("example key has no body to check for leaks")
        }
        return String(line)
    }
}
