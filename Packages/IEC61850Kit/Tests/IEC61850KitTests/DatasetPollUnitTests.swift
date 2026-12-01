// DatasetPollUnitTests.swift — planner, reference rules, profile JSON and
// TLS log redaction. No IED required (FR-025, FR-053, FR-112).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("Dataset poll planner (FR-025)")
struct DatasetPollUnitTests {
    private let events = "simpleIOGenericIO/LLN0.Events"
    private let members = [
        "simpleIOGenericIO/GGIO1.SPCSO1.stVal[ST]",
        "simpleIOGenericIO/GGIO1.SPCSO1.q[ST]",
        "simpleIOGenericIO/GGIO1.AnIn1.mag.f[MX]",
    ]

    @Test("every member of one dataset is a single group")
    func oneDataset() {
        let entries = members.compactMap { member -> ReadEntry? in
            guard let parsed = FCDAReference.parse(member) else { return nil }
            return ReadEntry(reference: parsed.objectReference, fc: parsed.functionalConstraint)
        }
        let plan = DatasetPollPlanner.plan(
            entries: entries,
            memberships: [DataSetMembership(reference: events, members: members)]
        )
        #expect(plan.groups.count == 1)
        #expect(plan.groups.first?.entryIndexes == [0, 1, 2])
        #expect(plan.individualIndexes.isEmpty)
    }

    @Test("an attribute outside every dataset stays an individual read")
    func leftover() {
        let entries = [
            ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st),
            ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO2.stVal", fc: .st),
        ]
        let plan = DatasetPollPlanner.plan(
            entries: entries,
            memberships: [DataSetMembership(reference: events, members: [members[0]])]
        )
        #expect(plan.groups.first?.entryIndexes == [0])
        #expect(plan.individualIndexes == [1])
    }

    @Test("the dataset that covers more entries wins an overlap")
    func overlap() {
        let entries = [
            ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st),
            ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO1.q", fc: .st),
        ]
        let plan = DatasetPollPlanner.plan(
            entries: entries,
            memberships: [
                DataSetMembership(reference: "simpleIOGenericIO/LLN0.Small", members: [members[0]]),
                DataSetMembership(reference: events, members: [members[0], members[1]]),
            ]
        )
        #expect(plan.groups.count == 1)
        #expect(plan.groups.first?.dataSetReference == events)
        #expect(plan.individualIndexes.isEmpty)
    }

    @Test("persistent and association-specific references")
    func referenceRules() {
        #expect(DataSetReferenceRules.validate("simpleIOGenericIO/LLN0.DynSet") == nil)
        #expect(DataSetReferenceRules.validate("@DynSet") == nil)
        #expect(DataSetReferenceRules.validate("DynSet") != nil)
        #expect(DataSetReferenceRules.validate("@bad.name") != nil)
        #expect(FCDAReference.parse("simpleIOGenericIO/GGIO1.SPCSO1.stVal[ST]")?.functionalConstraint == .st)
        #expect(FCDAReference.parse("no-fc") == nil)
    }
}

@Suite("TLS profile secrets (FR-112)")
struct TLSProfileUnitTests {
    @Test("encoded profiles omit the password, passphrase and key bytes")
    func jsonOmitsSecrets() throws {
        var profile = ConnectionProfile(
            name: "TLS bay",
            host: "10.1.1.1",
            port: 3782,
            tls: TLSSettings(
                enabled: true,
                ownCertificatePath: "/certs/client.pem",
                privateKeyPath: "/certs/client.key",
                caCertificatePaths: ["/certs/ca.pem"],
                allowOnlyKnownCertificates: true,
                chainValidation: true
            )
        )
        profile.password = "s3cret-pass"
        profile.tlsPrivateKeyPassphrase = "phrase-marker-441"
        profile.tlsPrivateKeyData = Data("BEGIN PRIVATE KEY marker-441".utf8)

        let data = try JSONEncoder().encode(profile)
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("s3cret-pass"))
        #expect(!json.contains("phrase-marker-441"))
        #expect(!json.contains("marker-441"))
        #expect(!json.contains("PRIVATE KEY"))
        #expect(!json.lowercased().contains("password"))
        #expect(!json.lowercased().contains("passphrase"))
        #expect(json.contains("client.pem"))
        #expect(json.contains("chainValidation"))

        let decoded = try JSONDecoder().decode(ConnectionProfile.self, from: data)
        #expect(decoded.tls.enabled)
        #expect(decoded.tls.ownCertificatePath == "/certs/client.pem")
        #expect(decoded.tls.minimumVersion == .tls12)
        #expect(decoded.password == nil)
        #expect(decoded.tlsPrivateKeyData == nil)
        #expect(decoded.tlsPrivateKeyPassphrase == nil)
    }

    @Test("a v0.1 profile without a tls object still decodes")
    func legacyProfile() throws {
        let json = """
        {"id":"11111111-1111-1111-1111-111111111111","name":"Bay","host":"10.0.0.1","port":102,"connectTimeoutMs":5000,"requestTimeoutMs":5000,"notes":"","colorTag":0,"autoReconnect":false,"isProduction":false}
        """
        let profile = try JSONDecoder().decode(ConnectionProfile.self, from: Data(json.utf8))
        #expect(profile.tls.enabled == false)
        #expect(profile.tls.chainValidation)
        #expect(profile.tls.minimumVersion == .tls12)
    }

    @Test("redactor strips PEM blocks")
    func redactor() {
        let dirty = """
        handshake
        -----BEGIN PRIVATE KEY-----
        MIIE-marker-secret
        -----END PRIVATE KEY-----
        done
        """
        let clean = TLSLogRedactor.redact(dirty)
        #expect(!clean.contains("PRIVATE KEY"))
        #expect(!clean.contains("MIIE-marker-secret"))
        #expect(clean.contains("handshake"))
        #expect(clean.contains("[redacted]"))
    }

    @Test("minimum TLS version cannot exceed the maximum")
    func versionOrder() {
        var settings = TLSSettings(enabled: true, minimumVersion: .tls13, maximumVersion: .tls12)
        #expect(settings.validationError != nil)
        settings.maximumVersion = .tls13
        #expect(settings.validationError == nil)
        #expect(TLSSettings.disabled.validationError == nil)
    }
}
