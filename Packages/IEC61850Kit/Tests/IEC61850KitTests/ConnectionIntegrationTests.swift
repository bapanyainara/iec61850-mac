// ConnectionIntegrationTests.swift — TC-CON-04/05/06/07/08 against the
// libiec61850 example servers (TEST-PLAN §5.1).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("Connection (FR-001, FR-004 – FR-007)", .serialized)
struct ConnectionIntegrationTests {
    @Test("TC-CON-05 connect emits connecting → connected and reads state")
    func connectAndState() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "test", host: endpoint.host, port: endpoint.port,
            connectTimeoutMs: 4_000, requestTimeoutMs: 4_000
        ))

        let collectorBox = StateCollector()
        let collector = Task {
            for await state in client.stateUpdates {
                collectorBox.append(state)
            }
        }

        try await withTimeout(.seconds(10)) {
            try await client.connect()
        }
        #expect(await client.state == .connected)
        #expect(collectorBox.states.contains(.connecting), "expected a connecting state, saw \(collectorBox.states)")
        #expect(collectorBox.states.contains(.connected), "expected a connected state, saw \(collectorBox.states)")

        await client.release()
        #expect(await client.state == .closed)
        collector.cancel()
    }

    @Test("TC-CON-06 release closes the association gracefully")
    func release() async throws {
        await basicServerLock.acquire()
        defer { Task { await basicServerLock.release() } }
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "test", host: endpoint.host, port: endpoint.port
        ))
        try await client.connect()
        await client.release()
        #expect(await client.state == .closed)
        // A second release must be harmless.
        await client.release()
    }

    @Test("TC-CON-04 ACSE password authentication: right password connects, wrong one fails")
    func passwordAuthentication() async throws {
        let endpoint = try TestIEDs.auth()

        let good = IEDClient(profile: .init(
            name: "good", host: endpoint.host, port: endpoint.port,
            password: TestIEDs.authPasswordUser1
        ))
        try await withTimeout(.seconds(10)) {
            try await good.connect()
        }
        #expect(await good.state == .connected)
        await good.release()

        let bad = IEDClient(profile: .init(
            name: "bad", host: endpoint.host, port: endpoint.port,
            password: "definitely-wrong-password"
        ))
        await #expect(throws: (any Error).self) {
            try await withTimeout(.seconds(10)) {
                try await bad.connect()
            }
        }
        #expect(await bad.state != .connected)
    }

    @Test("TC-CON-07 unexpected connection loss emits .lost")
    func connectionLoss() async throws {
        let server = try TestIEDs.startEphemeralBasicServer()
        let endpoint = server.endpoint
        defer { server.process.terminate() }

        // Wait for the server to accept connections.
        var ready = false
        for _ in 0..<50 where !ready {
            do {
                let probe = IEDClient(profile: .init(
                    name: "probe", host: endpoint.host, port: endpoint.port,
                    connectTimeoutMs: 500, requestTimeoutMs: 500
                ))
                try await probe.connect()
                ready = true
                await probe.release()
            } catch {
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        #expect(ready, "ephemeral server did not come up")

        let client = IEDClient(profile: .init(
            name: "test", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 1_000
        ))
        try await client.connect()
        #expect(await client.state == .connected)

        let lostFlag = LostFlag()
        let collector = Task {
            for await state in client.stateUpdates {
                if state == .lost { lostFlag.sawLost = true }
            }
        }

        // Kill the server: the closed handler must fire with .lost.
        server.process.terminate()
        server.process.waitUntilExit()

        try await withTimeout(.seconds(10)) {
            try await waitUntil(.seconds(8)) { lostFlag.sawLost }
        }
        collector.cancel()
    }

    @Test("TC-CON-08 connect to a blackhole fails within the connect timeout")
    func connectTimeout() async throws {
        // 203.0.113.1 is TEST-NET-3 (RFC 5737) — not routable.
        let client = IEDClient(profile: .init(
            name: "blackhole", host: "203.0.113.1", port: 102,
            connectTimeoutMs: 1_500, requestTimeoutMs: 1_500
        ))
        let clock = ContinuousClock.now
        await #expect(throws: (any Error).self) {
            try await client.connect()
        }
        let elapsed = ContinuousClock.now - clock
        #expect(elapsed < .seconds(6), "connect took \(elapsed), expected ~1.5 s")
        #expect(await client.state != .connected)
    }
}


/// Thread-safe flag for the connection-loss test (TC-CON-07).
final class LostFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var lost = false
    var sawLost: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return lost
        }
        set {
            lock.lock()
            lost = newValue
            lock.unlock()
        }
    }
}


/// Thread-safe collector of connection states for tests.
final class StateCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var collected: [ConnectionState] = []
    var states: [ConnectionState] {
        lock.lock()
        defer { lock.unlock() }
        return collected
    }
    func append(_ state: ConnectionState) {
        lock.lock()
        collected.append(state)
        lock.unlock()
    }
}
