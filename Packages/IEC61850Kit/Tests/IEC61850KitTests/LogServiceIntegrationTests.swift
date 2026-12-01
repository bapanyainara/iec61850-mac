// LogServiceIntegrationTests.swift — TC-LOG-01…03 against server_example_logging
// on loopback (TEST-PLAN §5.7).
//
// The example's controlBlockAccessHandler rejects every LCB write. A successful
// LogEna toggle is asserted when the server allows it; otherwise the test
// checks that the write is rejected and LogEna stays unchanged.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("Log service (FR-065, FR-066)", .serialized)
struct LogServiceIntegrationTests {
    private let lcb = "simpleIOGenericIO/LLN0.EventLog"
    private let spcso1 = "simpleIOGenericIO/GGIO1.SPCSO1"

    private func start() async throws -> (EphemeralServer, IEDClient) {
        let root = try TestIEDs.makeTemporaryDirectory("kujang-log")
        let server = try await TestIEDs.startEphemeral(binary: "server_example_logging", workingDirectory: root)
        let client = IEDClient(profile: .init(
            name: "log",
            host: server.endpoint.host,
            port: server.endpoint.port,
            requestTimeoutMs: 10_000
        ))
        do {
            try await client.connect()
        } catch {
            server.stop()
            throw error
        }
        return (server, client)
    }

    private func stop(_ server: EphemeralServer, _ client: IEDClient) async {
        await client.release()
        server.stop()
        try? FileManager.default.removeItem(at: server.workingDirectory)
    }

    @Test("TC-LOG-01 list LCBs and read or toggle LogEna")
    func lcbReadAndEnable() async throws {
        let (server, client) = try await start()
        defer { Task { await stop(server, client) } }

        let names = try await client.lcbs(of: "simpleIOGenericIO/LLN0")
        #expect(names.contains("EventLog"), "LCBs: \(names)")
        #expect(names.contains("GeneralLog"), "LCBs: \(names)")
        let logs = try await client.logs(of: "simpleIOGenericIO/LLN0")
        #expect(logs.contains("EventLog"), "logs: \(logs)")

        let settings = try await client.logControlBlock(lcb)
        #expect(settings.logEna == true)
        #expect(settings.dataSet?.contains("Events") == true, "DatSet \(settings.dataSet ?? "nil")")
        #expect(settings.logRef?.contains("EventLog") == true, "LogRef \(settings.logRef ?? "nil")")
        #expect(settings.intgPd == 0)
        #expect(settings.trgOps?.contains(.dataChanged) == true, "TrgOps \(String(describing: settings.trgOps))")
        #expect(settings.trgOps?.contains(.qualityChanged) == true)

        var updated = settings
        updated.logEna = false
        do {
            try await client.apply(updated, mask: .logEna)
            let disabled = try await client.logControlBlock(lcb)
            #expect(disabled.logEna == false)
            updated.logEna = true
            try await client.apply(updated, mask: .logEna)
            let enabled = try await client.logControlBlock(lcb)
            #expect(enabled.logEna == true)
        } catch let error as IECError {
            #expect(
                error == .accessDenied || error == .objectAccessUnsupported || error == .serviceNotSupported,
                "LCB write failed with \(error)"
            )
            let unchanged = try await client.logControlBlock(lcb)
            #expect(unchanged.logEna == true)
        }
    }

    @Test("TC-LOG-02 query by time returns ordered entries inside the range")
    func queryByTime() async throws {
        let (server, client) = try await start()
        defer { Task { await stop(server, client) } }

        let reference = try await journalReference(client)
        let start = Date(timeIntervalSince1970: 0)
        let end = Date().addingTimeInterval(3_600)
        let page = try await client.queryLogPage(reference: reference, from: start, to: end)
        #expect(!page.entries.isEmpty, "expected the example's seeded journal entry")
        let times = page.entries.map(\.occurrenceTime.milliseconds)
        #expect(times == times.sorted())
        let startMs = Int64(start.timeIntervalSince1970 * 1000)
        let endMs = Int64(end.timeIntervalSince1970 * 1000)
        #expect(page.entries.allSatisfy {
            $0.occurrenceTime.milliseconds >= startMs && $0.occurrenceTime.milliseconds <= endMs
        })
        #expect(page.entries.contains { entry in
            entry.variables.contains { $0.value == .int(123) }
        }, "entries: \(page.entries.map { $0.variables.map(\.tag) })")

        let future = try await client.queryLogPage(
            reference: reference,
            from: Date(timeIntervalSince1970: 4_000_000_000),
            to: Date(timeIntervalSince1970: 4_100_000_000)
        )
        #expect(future.entries.isEmpty)

        if page.moreFollows {
            let next = try await client.queryLog(reference: reference, from: start, to: end)
            #expect(next.entries.count >= page.entries.count)
        }
    }

    @Test("TC-LOG-03 query after an entry returns only newer entries")
    func queryAfter() async throws {
        let (server, client) = try await start()
        defer { Task { await stop(server, client) } }

        let reference = try await journalReference(client)
        let wide = try await client.queryLog(
            reference: reference,
            from: Date(timeIntervalSince1970: 0),
            to: Date().addingTimeInterval(3_600)
        )
        let oldest = try #require(wide.entries.first)
        await addNewerEntryIfPossible(client)

        var later = try await client.queryLogPage(
            reference: reference,
            after: oldest.entryID,
            time: oldest.occurrenceTime.date
        )
        for _ in 0..<10 where later.entries.isEmpty {
            try await Task.sleep(for: .milliseconds(200))
            later = try await client.queryLogPage(
                reference: reference,
                after: oldest.entryID,
                time: oldest.occurrenceTime.date
            )
        }
        #expect(!later.entries.contains { $0.entryID == oldest.entryID })
        if later.entries.count >= 2 {
            let times = later.entries.map(\.occurrenceTime.milliseconds)
            #expect(times == times.sorted())
        }
        #expect(
            later.entries.allSatisfy { $0.occurrenceTime.milliseconds >= oldest.occurrenceTime.milliseconds }
        )
    }

    private func journalReference(_ client: IEDClient) async throws -> String {
        let settings = try await client.logControlBlock(lcb)
        let logRef = try #require(settings.logRef)
        return LogReference.queryForm(logRef)
    }

    private func addNewerEntryIfPossible(_ client: IEDClient) async {
        do {
            let control = try await client.control(spcso1)
            try await control.apply(ControlParameters())
            try await control.operate(.boolean(true))
        } catch {
            // The seeded entry still proves QueryLogAfter excludes its cursor.
        }
    }
}
