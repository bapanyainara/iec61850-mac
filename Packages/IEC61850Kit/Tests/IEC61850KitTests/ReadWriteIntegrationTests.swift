// ReadWriteIntegrationTests.swift — TC-RW-01/05/06: reads of all basic types,
// validated writes, write-error mapping (TEST-PLAN §5.3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("Read / write (FR-020 – FR-023)")
struct ReadWriteIntegrationTests {
    private func connect() async throws -> IEDClient {
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "rw", host: endpoint.host, port: endpoint.port
        ))
        try await client.connect()
        return client
    }

    @Test("TC-RW-01 read basic types: BOOLEAN, FLOAT32, VisString, Quality, Timestamp")
    func readBasicTypes() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let stVal = try await client.read("simpleIOGenericIO/GGIO1.SPCSO1.stVal", fc: .st)
        guard case .boolean = stVal else {
            Issue.record("expected BOOLEAN stVal, got \(stVal)")
            return
        }

        let mag = try await client.read("simpleIOGenericIO/GGIO1.AnIn1.mag.f", fc: .mx)
        guard case .float = mag else {
            Issue.record("expected FLOAT mag.f, got \(mag)")
            return
        }

        let quality = try await client.read("simpleIOGenericIO/GGIO1.SPCSO1.q", fc: .st)
        guard case .quality(let q) = quality else {
            Issue.record("expected QUALITY q, got \(quality)")
            return
        }
        #expect(q.isGood, "quality should be good, got \(q.summary)")

        let timestamp = try await client.read("simpleIOGenericIO/GGIO1.SPCSO1.t", fc: .st)
        guard case .utcTime(let time) = timestamp else {
            Issue.record("expected TIMESTAMP t, got \(timestamp)")
            return
        }
        #expect(time.isValid)
        // The server timestamps stVal.t only when the value changes; an
        // untouched value may still be at the epoch.
        #expect(time.milliseconds == 0 || abs(time.date.timeIntervalSinceNow) < 120,
                "timestamp \(time) should be epoch or close to now")

        let vendor = try await client.read("simpleIOGenericIO/LLN0.NamPlt.vendor", fc: .dc)
        guard case .visibleString(let text) = vendor else {
            Issue.record("expected VISIBLE-STRING vendor, got \(vendor)")
            return
        }
        #expect(!text.isEmpty)
    }

    @Test("TC-RW-02 reading a DO returns a structure tree in model order")
    func readStructure() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        // AnIn1.mag (FC=MX) is an AnalogueValue; on the example server it
        // carries f (q is a sibling MX attribute).
        let structure = try await client.read("simpleIOGenericIO/GGIO1.AnIn1.mag", fc: .mx)
        guard case .structure(let elements) = structure else {
            Issue.record("expected STRUCTURE, got \(structure)")
            return
        }
        guard let first = elements.first else {
            Issue.record("mag structure is empty")
            return
        }
        guard case .float = first else {
            Issue.record("first element should be FLOAT f, got \(first)")
            return
        }
    }

    @Test("TC-RW-05 validated write succeeds and reads back (VisString, FC=DC)")
    func validatedWrite() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        let reference = "simpleIOGenericIO/GGIO1.NamPlt.d"
        try await client.write(reference, fc: .dc, value: .visibleString("Kujang test \(Int.random(in: 0..<1000))"))

        let readBack = try await client.read(reference, fc: .dc)
        guard case .visibleString(let text) = readBack else {
            Issue.record("expected string after write, got \(readBack)")
            return
        }
        #expect(text.hasPrefix("Kujang test "))
    }

    @Test("TC-RW-06 writing a read-only attribute maps to a clear error")
    func writeDenied() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let client = try await connect()
        defer { Task { await client.release() } }

        do {
            try await client.write("simpleIOGenericIO/GGIO1.AnIn1.mag.f", fc: .mx, value: .float(1.0))
            Issue.record("write to MX attribute unexpectedly succeeded")
        } catch let error as IECError {
            // The server must refuse; any typed IECError is acceptable, and
            // the description must be human-readable (FR-023).
            #expect(!error.description.isEmpty)
        }
    }
}
