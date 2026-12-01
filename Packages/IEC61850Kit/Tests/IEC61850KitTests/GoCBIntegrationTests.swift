// GoCBIntegrationTests.swift — TC-GOOSE-08. server_example_goose listens on
// TCP 102, so it is started with sudo -n on loopback. No GOOSE frames are
// sent to a plant interface; publishing may fail to open eth0 and that is fine.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("GoCB via MMS (TC-GOOSE-08)", .serialized)
struct GoCBIntegrationTests {
    private let events = "simpleIOGenericIO/LLN0.gcbEvents"

    @Test("TC-GOOSE-08 read GoCB attributes from server_example_goose")
    func readGoCB() async throws {
        try await withGooseServer {
            let endpoint = Endpoint(host: "127.0.0.1", port: 102)
            let client = IEDClient(profile: .init(
                name: "goose", host: endpoint.host, port: endpoint.port, requestTimeoutMs: 5_000
            ))
            try await client.connect()
            defer { Task { await client.release() } }

            let found = try await client.discoverGooseControlBlocks()
            #expect(found.contains(events))
            #expect(found.contains("simpleIOGenericIO/LLN0.gcbAnalogValues"))

            let block = try await client.readGoCB(events)
            #expect(block.goID == "events")
            #expect(block.datSet.contains("Events"))
            #expect(block.confRev == 2)
            // The example model stores the SCL APPID "1000" as hexadecimal (4096).
            #expect(block.destination.appID == 4096)
            #expect(block.destination.vlanID == 1)
            #expect(block.destination.vlanPriority == 4)
            #expect(block.destination.destinationMAC.description == "01-0C-CD-01-00-01")
            #expect(block.minTimeMs == 1000)
            #expect(block.maxTimeMs == 3000)
        }
    }

    @Test("TC-GOOSE-08 disable GoEna, write GoID, restore")
    func writeGoCB() async throws {
        try await withGooseServer {
            let client = IEDClient(profile: .init(
                name: "goose-w", host: "127.0.0.1", port: 102, requestTimeoutMs: 5_000
            ))
            try await client.connect()
            defer { Task { await client.release() } }

            var block = try await client.readGoCB(events)
            let originallyEnabled = block.goEna
            block.goEna = false
            try await client.writeGoCB(block, mask: .goEna)
            let disabled = try await client.readGoCB(events)
            #expect(disabled.goEna == false)

            // CONFIG_GOOSE_GOID_WRITABLE is 0 in this libiec61850 build, so the
            // example server rejects GoID. A successful write is also valid if
            // a later build turns that flag on.
            var renamed = disabled
            renamed.goID = "kujang"
            do {
                try await client.writeGoCB(renamed, mask: .goID)
                let updated = try await client.readGoCB(events)
                #expect(updated.goID == "kujang")
                var restore = updated
                restore.goID = "events"
                try await client.writeGoCB(restore, mask: .goID)
            } catch let error as IECError {
                #expect(error == .accessDenied)
            }

            if originallyEnabled {
                var enabled = disabled
                enabled.goEna = true
                do {
                    try await client.writeGoCB(enabled, mask: .goEna)
                    #expect(try await client.readGoCB(events).goEna)
                } catch let error as IECError {
                    // No usable Ethernet device: the server refuses to enable publishing.
                    #expect(error == .invalidValue("server rejected the value"))
                }
            }
        }
    }
}

private func withGooseServer(_ body: () async throws -> Void) async throws {
    let binary = TestIEDs.exampleBinaryURL("server_example_goose")
    guard FileManager.default.isExecutableFile(atPath: binary.path) else {
        throw TestFailure("server_example_goose is not built")
    }
    guard sudoAvailable() else {
        throw TestFailure("sudo -n is required to bind TCP 102 for server_example_goose")
    }
    let logURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("kujang-goose-server-\(UUID().uuidString).log")
    FileManager.default.createFile(atPath: logURL.path, contents: nil)
    let handle = try FileHandle(forWritingTo: logURL)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
    process.arguments = ["-n", binary.path]
    process.standardOutput = handle
    process.standardError = handle
    try process.run()
    defer {
        if process.isRunning { process.terminate() }
        process.waitUntilExit()
        try? handle.close()
    }
    guard await portAccepts(102) else {
        let text = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        throw TestFailure("server_example_goose did not listen on 127.0.0.1:102\n\(text.suffix(800))")
    }
    try await body()
}

private func sudoAvailable() -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
    process.arguments = ["-n", "true"]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
    } catch {
        return false
    }
    process.waitUntilExit()
    return process.terminationStatus == 0
}

private func portAccepts(_ port: UInt16) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(8)
    while ContinuousClock.now < deadline {
        if tcpOpen(port) { return true }
        try? await Task.sleep(for: .milliseconds(200))
    }
    return false
}

private func tcpOpen(_ port: UInt16) -> Bool {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    let result = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    return result == 0
}
