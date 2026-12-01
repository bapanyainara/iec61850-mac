// DatasetIntegrationTests.swift — TC-DS-01/02: dataset directory and
// single-request reads (TEST-PLAN §5.6).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("Datasets (FR-050, FR-051)")
struct DatasetIntegrationTests {
    private let events = "simpleIOGenericIO/LLN0.Events"

    private func connect() async throws -> IEDClient {
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "ds", host: endpoint.host, port: endpoint.port
        ))
        try await client.connect()
        return client
    }

    @Test("TC-DS-01 dataset directory lists the FCDA members")
    func directory() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let (members, deletable) = try await client.dataSetDirectory(events)
        #expect(!deletable, "static Events dataset must not be deletable")
        #expect(members.count >= 4, "Events members: \(members)")
        #expect(members.contains { $0.hasSuffix("GGIO1.SPCSO1.stVal[ST]") },
                "expected SPCSO1.stVal in members: \(members)")
        #expect(members.allSatisfy { $0.contains("[") && $0.hasSuffix("]") },
                "members must carry FC tags: \(members)")
    }

    @Test("TC-DS-02 read dataset values equals individual reads")
    func readValues() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let dataSet = try await client.dataSetValues(events)
        #expect(dataSet.values.count == dataSet.memberReferences.count,
                "value count \(dataSet.values.count) != member count \(dataSet.memberReferences.count)")

        // Cross-check one member against a direct read (same session state).
        let direct = try await client.read("simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st)
        #expect(dataSet.values.contains(direct),
                "dataset values \(dataSet.values) should contain direct read \(direct)")
    }
}
