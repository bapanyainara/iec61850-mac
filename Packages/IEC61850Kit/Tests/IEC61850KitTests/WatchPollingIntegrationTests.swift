// WatchPollingIntegrationTests.swift — TC-RW-07 (reduced CI variant):
// sustained batched polling must not miss cycles or values (FR-024,
// NFR-PERF-04). The full 50-attribute/2-minute soak remains a lab test
// (TEST-PLAN §5.3, L6).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("Watch polling (FR-024)")
struct WatchPollingIntegrationTests {
    @Test("TC-RW-07 reduced: 20 attributes, 10 cycles at 200 ms, no missed cycles")
    func sustainedPolling() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }

        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "poll", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 2_000
        ))
        try await client.connect()
        defer { Task { await client.release() } }

        // 20 attributes across the SPCSO/AnIn objects (the example server's
        // Events dataset members plus MX values).
        let entries: [ReadEntry] = (1...4).flatMap { index in
            [
                ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO\(index).stVal", fc: .st),
                ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO\(index).q", fc: .st),
                ReadEntry(reference: "simpleIOGenericIO/GGIO1.SPCSO\(index).t", fc: .st),
                ReadEntry(reference: "simpleIOGenericIO/GGIO1.AnIn\(index).mag.f", fc: .mx),
                ReadEntry(reference: "simpleIOGenericIO/GGIO1.AnIn\(index).q", fc: .mx),
            ]
        }
        #expect(entries.count == 20)

        let interval: Duration = .milliseconds(200)
        let cycleDeadline: Duration = .milliseconds(800) // generous on CI

        for cycle in 1...10 {
            let start = ContinuousClock.now
            let results = await client.readBatch(entries)
            let elapsed = ContinuousClock.now - start

            #expect(results.count == entries.count, "cycle \(cycle): result count")
            for (index, result) in results.enumerated() {
                #expect(result.error == nil,
                        "cycle \(cycle): \(entries[index].reference) failed: \(String(describing: result.error))")
                #expect(result.value != nil, "cycle \(cycle): \(entries[index].reference) has no value")
            }
            #expect(elapsed < cycleDeadline,
                    "cycle \(cycle) took \(elapsed) — would miss the \(interval) interval")
            if cycle < 10 {
                try await Task.sleep(for: interval)
            }
        }
    }
}
