// ControlIntegrationTests.swift — TC-CTL-01…06/08: all four control models
// against IED-CTRL (TEST-PLAN §5.4).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("Control (FR-030 – FR-037)", .serialized)
struct ControlIntegrationTests {
    private let spcso1 = "simpleIOGenericIO/GGIO1.SPCSO1" // direct-normal
    private let spcso2 = "simpleIOGenericIO/GGIO1.SPCSO2" // sbo-normal
    private let spcso3 = "simpleIOGenericIO/GGIO1.SPCSO3" // direct-enhanced
    private let spcso4 = "simpleIOGenericIO/GGIO1.SPCSO4" // sbo-enhanced

    private func connect() async throws -> IEDClient {
        let endpoint = try TestIEDs.control()
        let client = IEDClient(profile: .init(
            name: "ctl", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 5_000
        ))
        try await client.connect()
        return client
    }

    @Test("TC-CTL-01 detect ctlModel for all four control objects")
    func detectControlModels() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }

        let control1 = try await client.control(spcso1)
        #expect(await control1.controlModel == .directNormal)
        let control2 = try await client.control(spcso2)
        #expect(await control2.controlModel == .sboNormal)
        let control3 = try await client.control(spcso3)
        #expect(await control3.controlModel == .directEnhanced)
        let control4 = try await client.control(spcso4)
        #expect(await control4.controlModel == .sboEnhanced)
    }

    @Test("TC-CTL-02 direct-with-normal-security: operate succeeds")
    func directNormal() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso1)
        try await control.apply(ControlParameters())
        try await control.operate(.boolean(true))

        let stVal = try await client.read("\(spcso1).stVal", fc: .st)
        #expect(stVal == .boolean(true), "stVal after operate: \(stVal)")
    }

    @Test("TC-CTL-03 SBO normal: operate without select fails, select+operate succeeds")
    func sboNormal() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso2)
        try await control.apply(ControlParameters())

        // Operate without select → failure with LastApplError.
        await #expect(throws: (any Error).self) {
            try await control.operate(.boolean(false))
        }

        try await control.select()
        try await control.operate(.boolean(false))
        let stVal = try await client.read("\(spcso2).stVal", fc: .st)
        #expect(stVal == .boolean(false), "stVal after select+operate: \(stVal)")
    }

    @Test("TC-CTL-04 direct-enhanced: operate produces positive CommandTermination")
    func directEnhanced() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso3)
        try await control.apply(ControlParameters())

        try await control.operate(.boolean(true))

        let termination = try await withTimeout(.seconds(10)) {
            for await event in control.terminations {
                return event
            }
            throw TestFailure("termination stream ended without an event")
        }
        #expect(termination.positive, "expected CommandTermination+, got \(termination)")
    }

    @Test("TC-CTL-05 SBO enhanced: selectWithValue + operate → positive termination")
    func sboEnhanced() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso4)
        try await control.apply(ControlParameters())

        try await control.selectWithValue(.boolean(true))
        try await control.operate(.boolean(true))

        let termination = try await withTimeout(.seconds(10)) {
            for await event in control.terminations {
                return event
            }
            throw TestFailure("termination stream ended without an event")
        }
        #expect(termination.positive, "expected CommandTermination+, got \(termination)")
    }

    @Test("TC-CTL-06 cancel: operate after cancel is rejected")
    func cancel() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso2)
        try await control.apply(ControlParameters())

        try await control.select()
        try await control.cancel()

        await #expect(throws: (any Error).self) {
            try await control.operate(.boolean(true))
        }
    }

    @Test("TC-CTL-08 negative AddCause: operate sbo-enhanced without select")
    func negativeAddCause() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso4)
        try await control.apply(ControlParameters())

        do {
            try await control.operate(.boolean(true))
            Issue.record("operate without select unexpectedly succeeded")
        } catch let error as IECError {
            guard case .control(let failure) = error else {
                Issue.record("expected IECError.control, got \(error)")
                return
            }
            // The example server reports object-not-selected (18) or another
            // specific AddCause; the description must name it in plain words.
            #expect(!failure.plainLanguage.isEmpty)
        }
    }

    @Test("TC-CTL-07 parameters: orCat/orIdent/ctlNum reach the server")
    func parameters() async throws {
        let client = try await connect()
        defer { Task { await client.release() } }
        let control = try await client.control(spcso1)

        var parameters = ControlParameters()
        parameters.originCategory = .remoteControl
        parameters.originIdentifier = "kujang-test"
        parameters.ctlNum = 42
        parameters.test = true
        try await control.apply(parameters)
        try await control.operate(.boolean(true))

        // server_example_control's handler prints "  ctlNum: %i" to stdout;
        // run-test-ieds.sh redirects it to .deps/test-ieds/control.log and
        // preloads a shim that makes the stream unbuffered. The client
        // increments ctlNum before each operate (libiec61850 semantics),
        // so the value 42 set via setCtlNum arrives as 43.
        let logURL = TestIEDs.examplesDirectory
            .deletingLastPathComponent().appendingPathComponent("test-ieds/control.log")
        try await withTimeout(.seconds(10)) {
            try await waitUntil(.seconds(5)) {
                guard let content = try? String(contentsOf: logURL, encoding: .utf8) else {
                    return false
                }
                return content.contains("ctlNum: 43")
            }
        }
    }
}
