// BrowseIntegrationTests.swift — TC-BRW-01/02/03/05: lazy model discovery
// against IED-BASIC (TEST-PLAN §5.2). Tests serialize on basicServerLock:
// the example server accepts at most 5 concurrent associations.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("Browse (FR-010 – FR-014)")
struct BrowseIntegrationTests {
    private func connect() async throws -> IEDClient {
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "browse", host: endpoint.host, port: endpoint.port
        ))
        try await client.connect()
        return client
    }

    @Test("TC-BRW-01 list logical devices")
    func logicalDevices() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }
        let devices = try await client.logicalDevices()
        #expect(devices.contains("simpleIOGenericIO"), "LDs: \(devices)")
    }

    @Test("TC-BRW-02 lazy expansion: LD → LN → DO → DA")
    func lazyExpansion() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let lns = try await client.logicalNodes(of: "simpleIOGenericIO")
        #expect(lns.contains("GGIO1"), "LNs: \(lns)")
        #expect(lns.contains("LLN0"), "LNs: \(lns)")

        let dataObjects = try await client.dataObjects(of: "simpleIOGenericIO/GGIO1")
        #expect(dataObjects.contains("SPCSO1"), "DOs: \(dataObjects)")
        #expect(dataObjects.contains("AnIn1"), "DOs: \(dataObjects)")

        let attributes = try await client.dataAttributesWithFC(of: "simpleIOGenericIO/GGIO1.SPCSO1")
        let names = attributes.map(\.name)
        #expect(names.contains("stVal"), "DAs: \(names)")
        #expect(names.contains("q"), "DAs: \(names)")
        #expect(names.contains("t"), "DAs: \(names)")
        #expect(names.contains("ctlModel"), "DAs: \(names)")
    }

    @Test("TC-BRW-03 FC and MMS type: stVal FC=ST BOOLEAN, ctlModel FC=CF")
    func fcAndType() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let attributes = try await client.dataAttributesWithFC(of: "simpleIOGenericIO/GGIO1.SPCSO1")
        let byName = Dictionary(uniqueKeysWithValues: attributes.map { ($0.name, $0.fc) })
        #expect(byName["stVal"] == .st, "stVal FC: \(String(describing: byName["stVal"]))")
        #expect(byName["q"] == .st)
        #expect(byName["ctlModel"] == .cf, "ctlModel FC: \(String(describing: byName["ctlModel"]))")

        let stValType = try await client.mmsType(of: "simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st)
        #expect(stValType == .boolean, "stVal type: \(stValType)")

        let magType = try await client.mmsType(of: "simpleIOGenericIO/GGIO1.AnIn1.mag.f", fc: .mx)
        #expect(magType == .float32, "mag.f type: \(magType)")

        let ctlModelType = try await client.mmsType(of: "simpleIOGenericIO/GGIO1.SPCSO1.ctlModel", fc: .cf)
        #expect(ctlModelType == .int8, "ctlModel type: \(ctlModelType)")
    }

    @Test("TC-BRW-05 datasets and RCBs listed per LN")
    func dataSetsAndRCBs() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let dataSets = try await client.dataSets(of: "simpleIOGenericIO/LLN0")
        #expect(dataSets.contains("Events"), "datasets: \(dataSets)")
        #expect(dataSets.contains("Measurements"), "datasets: \(dataSets)")

        let urcbs = try await client.urcbs(of: "simpleIOGenericIO/LLN0")
        #expect(urcbs.contains("EventsRCB01"), "URCBs: \(urcbs)")

        let brcbs = try await client.brcbs(of: "simpleIOGenericIO/LLN0")
        #expect(brcbs.contains("EventsBRCB01"), "BRCBs: \(brcbs)")
    }
}
