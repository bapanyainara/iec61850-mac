// ReportIntegrationTests.swift — TC-RPT-01/03/04/07: RCB attributes, enable,
// dchg reports, GI, cleanup on disconnect (TEST-PLAN §5.5).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("Reports (FR-040 – FR-045)", .serialized)
struct ReportIntegrationTests {
    private let eventsRCB = "simpleIOGenericIO/LLN0.RP.EventsRCB01"
    private let eventsBRCB = "simpleIOGenericIO/LLN0.BR.EventsBRCB01"

    private func connectBasic() async throws -> IEDClient {
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "rpt", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 5_000
        ))
        try await client.connect()
        return client
    }

    private func connectControl() async throws -> IEDClient {
        let endpoint = try TestIEDs.control()
        let client = IEDClient(profile: .init(
            name: "rpt-ctl", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 5_000
        ))
        try await client.connect()
        return client
    }

    @Test("TC-RPT-01 list RCB attributes: URCB vs BRCB")
    func rcbValues() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connectBasic()
        defer { Task { await client.release() } }

        let urcb = try await client.rcbValues(eventsRCB)
        #expect(!urcb.isBuffered, "EventsRCB01 must be a URCB")
        #expect(urcb.dataSetReference?.contains("Events") == true, "DatSet: \(String(describing: urcb.dataSetReference))")
        #expect(urcb.confRev != nil, "ConfRev must be present")
        #expect(urcb.trgOps != nil, "TrgOps must be present")

        let brcb = try await client.rcbValues(eventsBRCB)
        #expect(brcb.isBuffered, "EventsBRCB01 must be a BRCB")
    }

    @Test("TC-RPT-03 enable + dchg: control operate produces a data-change report")
    func enableAndDchg() async throws {
        let client = try await connectControl()
        defer { Task { await client.release() } }

        let controlRCB = "simpleIOGenericIO/LLN0.RP.ControlEventsRCB01"
        let settings = try await client.rcbValues(controlRCB)
        var updated = settings
        updated.rptEna = true
        updated.optFlds = [.sequenceNumber, .reportTimestamp, .reasonForInclusion]
        try await client.apply(updated, mask: [.rptEna, .optFlds])

        let events = try await client.subscribeReports(rcbReference: controlRCB)

        // Operate SPCSO1 with the opposite of its current value so that
        // stVal actually changes → dchg report (shared test server state).
        let current = try await client.read("simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st)
        let target: IECValue = current == .boolean(true) ? .boolean(false) : .boolean(true)
        let control = try await client.control("simpleIOGenericIO/GGIO1.SPCSO1")
        try await control.apply(ControlParameters())
        try await control.operate(target)

        let report = try await withTimeout(.seconds(10)) {
            for await event in events {
                return event
            }
            throw TestFailure("no report received")
        }
        #expect(report.rcbReference == controlRCB)
        #expect(report.members.contains { $0.reasonForInclusion == .dataChange },
                "expected a dchg member, got \(report.members.map(\.reasonForInclusion))")
    }

    @Test("TC-RPT-04 General Interrogation returns all members with reason GI")
    func generalInterrogation() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connectBasic()
        defer { Task { await client.release() } }

        let settings = try await client.rcbValues(eventsRCB)
        var updated = settings
        updated.rptEna = true
        try await client.apply(updated, mask: [.rptEna])

        let events = try await client.subscribeReports(rcbReference: eventsRCB)
        try await client.triggerGI(eventsRCB)

        let report = try await withTimeout(.seconds(10)) {
            for await event in events {
                return event
            }
            throw TestFailure("no report received")
        }
        #expect(!report.members.isEmpty, "GI report must include dataset members")
        #expect(report.members.allSatisfy { $0.reasonForInclusion == .generalInterrogation },
                "all members should carry reason GI, got \(report.members.map(\.reasonForInclusion))")
    }

    @Test("TC-RPT-07 cleanup on disconnect disables the RCB")
    func cleanupOnDisconnect() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connectBasic()

        let settings = try await client.rcbValues(eventsRCB)
        var updated = settings
        updated.rptEna = true
        try await client.apply(updated, mask: [.rptEna])
        let enabled = try await client.rcbValues(eventsRCB)
        #expect(enabled.rptEna == true)

        await client.release()

        // Reconnect with a second client: the RCB must be disabled again.
        let second = try await connectBasic()
        defer { Task { await second.release() } }
        let after = try await second.rcbValues(eventsRCB)
        #expect(after.rptEna == false, "RCB should be disabled after disconnect cleanup")
    }
}
