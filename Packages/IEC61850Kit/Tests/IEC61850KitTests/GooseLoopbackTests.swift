// GooseLoopbackTests.swift — optional virtual-Ethernet check (TC-GOOSE-02).
// Enabled only when KUJANG_RAW_ETHERNET=1. Uses an feth pair on the test
// machine, never a plant interface. Skips when the pair cannot be created.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("GOOSE feth loopback")
struct GooseLoopbackTests {
    private let enabled = ProcessInfo.processInfo.environment["KUJANG_RAW_ETHERNET"] == "1"

    @Test(
        "TC-GOOSE-02 observe goose_publisher_example on an feth pair",
        .enabled(if: ProcessInfo.processInfo.environment["KUJANG_RAW_ETHERNET"] == "1")
    )
    func publisherOnFeth() async throws {
        guard enabled else { return }
        guard sudoAvailable() else {
            throw TestFailure("sudo -n is required to create feth and open BPF")
        }
        let publisher = TestIEDs.exampleBinaryURL("goose_publisher_example")
        guard FileManager.default.isExecutableFile(atPath: publisher.path) else {
            throw TestFailure("goose_publisher_example is not built")
        }
        guard run(["/sbin/ifconfig", "feth0", "create"]) == 0,
              run(["/sbin/ifconfig", "feth1", "create"]) == 0,
              run(["/sbin/ifconfig", "feth0", "peer", "feth1"]) == 0,
              run(["/sbin/ifconfig", "feth0", "up"]) == 0,
              run(["/sbin/ifconfig", "feth1", "up"]) == 0
        else {
            _ = run(["/sbin/ifconfig", "feth0", "destroy"])
            _ = run(["/sbin/ifconfig", "feth1", "destroy"])
            throw TestFailure("this Mac could not create an feth pair")
        }
        defer {
            _ = run(["/sbin/ifconfig", "feth0", "destroy"])
            _ = run(["/sbin/ifconfig", "feth1", "destroy"])
        }
        _ = run(["/bin/chmod", "a+rw", "/dev/bpf0", "/dev/bpf1", "/dev/bpf2", "/dev/bpf3"])

        let monitor = GooseMonitor()
        try await monitor.arm(mode: .observeAll, subscriptions: [])
        do {
            try await monitor.startCapture(on: "feth1")
        } catch {
            throw TestFailure("BPF capture did not start on feth1: \(error)")
        }
        defer { Task { await monitor.stopCapture() } }

        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("kujang-goose-pub-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: logURL)
        let process = Process()
        process.executableURL = publisher
        process.arguments = ["feth0"]
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            try? handle.close()
        }

        let deadline = ContinuousClock.now + .seconds(8)
        var matched = false
        while ContinuousClock.now < deadline {
            let streams = await monitor.streams()
            if streams.contains(where: { $0.latest.goCbRef == "simpleIOGenericIO/LLN0$GO$gcbAnalogValues" && $0.latest.appID == 1000 }) {
                matched = true
                break
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        if !matched {
            let text = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
            if text.contains("Failed to create") {
                throw TestFailure("goose_publisher_example could not open feth0. \(text.suffix(400))")
            }
        }
        #expect(matched)
    }

    private func sudoAvailable() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", "true"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    @discardableResult
    private func run(_ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n"] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return 1 }
        process.waitUntilExit()
        return process.terminationStatus
    }
}
