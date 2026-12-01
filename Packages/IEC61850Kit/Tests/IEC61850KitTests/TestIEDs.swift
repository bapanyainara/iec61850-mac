// TestIEDs.swift — helpers to reach the libiec61850 example servers used as
// deterministic test IEDs (TEST-PLAN §3.1). Endpoints come from the
// environment (set by scripts/run-test-ieds.sh) with documented defaults.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Darwin
import Foundation
import IEC61850Kit

public struct TLSMaterial: Sendable {
    public var directory: URL
    public var ca: URL
    public var clientCertificate: URL
    public var clientKey: URL
    public var serverCertificate: URL
    public var otherCertificate: URL
}

public struct Endpoint: Sendable {
    public var host: String
    public var port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }
}

public enum TestIEDs {
    /// IED-BASIC (server_example_basic_io) endpoint.
    public static func basic() throws -> Endpoint {
        try endpoint(env: "KUJANG_IED_BASIC", default: "127.0.0.1:10102")
    }

    /// IED-CTRL (server_example_control) endpoint.
    public static func control() throws -> Endpoint {
        try endpoint(env: "KUJANG_IED_CTRL", default: "127.0.0.1:10103")
    }

    /// IED-AUTH (server_example_password_auth) endpoint.
    public static func auth() throws -> Endpoint {
        try endpoint(env: "KUJANG_IED_AUTH", default: "127.0.0.1:10104")
    }

    /// IED-TLS (tls_server_example). The example binds the default TLS port.
    public static func tls() throws -> Endpoint {
        try endpoint(env: "KUJANG_IED_TLS", default: "127.0.0.1:3782")
    }

    /// IED-TLS12 (kujang_tls_fixture_server), TLS 1.2 maximum.
    public static func tls12() throws -> Endpoint {
        try endpoint(env: "KUJANG_IED_TLS12", default: "127.0.0.1:13783")
    }

    /// Example certificates copied by run-test-ieds.sh into .deps/test-ieds/tls.
    public static func tlsMaterial() -> TLSMaterial {
        let directory: URL
        if let override = ProcessInfo.processInfo.environment["KUJANG_TLS_DIR"] {
            directory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            directory = examplesDirectory
                .deletingLastPathComponent()
                .appendingPathComponent("test-ieds/tls", isDirectory: true)
        }
        return TLSMaterial(
            directory: directory,
            ca: directory.appendingPathComponent("root_CA1.pem"),
            clientCertificate: directory.appendingPathComponent("client_CA1_1.pem"),
            clientKey: directory.appendingPathComponent("client_CA1_1.key"),
            serverCertificate: directory.appendingPathComponent("server_CA1_1.pem"),
            otherCertificate: directory.appendingPathComponent("client_CA1_2.pem")
        )
    }

    /// Known passwords of the password-auth example (TC-CON-04).
    public static var authPasswordUser1: String {
        ProcessInfo.processInfo.environment["KUJANG_IED_AUTH_USER1"] ?? "user1@testpw"
    }

    public static var authPasswordUser2: String {
        ProcessInfo.processInfo.environment["KUJANG_IED_AUTH_USER2"] ?? "user2@testpw"
    }

    private static func endpoint(env: String, default fallback: String) throws -> Endpoint {
        let text = ProcessInfo.processInfo.environment[env] ?? fallback
        let parts = text.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let port = UInt16(parts[1]) else {
            throw TestFailure("malformed endpoint \(text)")
        }
        return Endpoint(host: String(parts[0]), port: port)
    }

    /// Directory containing the built example server binaries.
    public static var examplesDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["KUJANG_EXAMPLES_DIR"] {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        // Package tests run with the package as working dir:
        // ../../ = repository root, .deps/examples = build output.
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent("../../.deps/examples")
    }

    public static func exampleBinaryURL(_ name: String) -> URL {
        examplesDirectory.appendingPathComponent(name)
    }

    /// Starts server_example_basic_io on a free loopback port and returns the
    /// running process (for connection-loss tests, TC-CON-07).
    public static func startEphemeralBasicServer() throws -> (process: Process, endpoint: Endpoint) {
        let port = try freePort()
        let binary = exampleBinaryURL("server_example_basic_io")
        guard FileManager.default.isExecutableFile(atPath: binary.path) else {
            throw TestFailure(
                "example server not built: \(binary.path) — run ./scripts/bootstrap.sh"
            )
        }
        let process = Process()
        process.executableURL = binary
        process.arguments = [String(port)]
        let log = FileHandle.nullDevice
        process.standardOutput = log
        process.standardError = log
        try process.run()
        return (process, Endpoint(host: "127.0.0.1", port: port))
    }

    /// Returns an unused TCP port on loopback.
    public static func freePort() throws -> UInt16 {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { throw TestFailure("socket() failed") }
        defer { close(socketFD) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { throw TestFailure("bind() failed") }
        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard withUnsafeMutablePointer(to: &bound, { pointer -> Bool in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(socketFD, $0, &length) == 0
            }
        }) else { throw TestFailure("getsockname() failed") }
        return UInt16(bigEndian: bound.sin_port)
    }
}

public struct TestFailure: Error, CustomStringConvertible {
    public var message: String
    public init(_ message: String) {
        self.message = message
    }
    public var description: String { message }
}

/// Waits for `body` to complete, or throws if `timeout` elapses first.
public func withTimeout<T: Sendable>(
    _ timeout: Duration = .seconds(10),
    _ body: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await body()
        }
        group.addTask {
            try await Task.sleep(for: timeout)
            throw TestFailure("timed out after \(timeout)")
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}

/// Waits until `condition` is true, polling every 100 ms.
public func waitUntil(
    _ timeout: Duration = .seconds(10),
    _ condition: @escaping @Sendable () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(100))
    }
    throw TestFailure("condition not met within \(timeout)")
}

// MARK: - Server slot guard

/// IED-BASIC (server_example_basic_io) accepts at most
/// CONFIG_MAXIMUM_TCP_CLIENT_CONNECTIONS (5) simultaneous associations.
/// Swift Testing runs suites in parallel, so all tests that talk to
/// IED-BASIC serialize on this lock.
public actor ServerLock {
    private var locked = false

    public func acquire() async {
        while locked {
            try? await Task.sleep(for: .milliseconds(25))
        }
        locked = true
    }

    public func release() {
        locked = false
    }
}

public let basicServerLock = ServerLock()

/// Runs `body` while holding the IED-BASIC server lock.
public func withBasicServer<T>(_ body: () async throws -> T) async throws -> T {
    await basicServerLock.acquire()
    defer { Task { await basicServerLock.release() } }
    return try await body()
}

/// A libiec61850 example server started for one test, on its own loopback port.
public final class EphemeralServer: @unchecked Sendable {
    public let process: Process
    public let endpoint: Endpoint
    public let workingDirectory: URL
    public let logFile: URL
    /// Kept open so closing our side does not deliver SIGHUP/SIGPIPE to the server.
    let output: FileHandle

    init(process: Process, endpoint: Endpoint, workingDirectory: URL, logFile: URL, output: FileHandle) {
        self.process = process
        self.endpoint = endpoint
        self.workingDirectory = workingDirectory
        self.logFile = logFile
        self.output = output
    }

    public func stop() {
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        try? output.close()
    }

    public var logText: String {
        (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
    }
}

public extension TestIEDs {
    /// Starts one example server with `workingDirectory` as its current directory.
    /// `server_example_files` reads `./vmd-filestore/`; `server_example_logging`
    /// creates `log_status.db` in that directory.
    static func startEphemeral(binary: String, workingDirectory: URL) async throws -> EphemeralServer {
        let port = try freePort()
        let binaryURL = exampleBinaryURL(binary)
        guard FileManager.default.isExecutableFile(atPath: binaryURL.path) else {
            throw TestFailure("example server not built: \(binaryURL.path) — run ./scripts/bootstrap.sh")
        }
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        let logFile = workingDirectory.appendingPathComponent("server.log")
        FileManager.default.createFile(atPath: logFile.path, contents: nil)
        let handle = try FileHandle(forWritingTo: logFile)
        let process = Process()
        process.executableURL = binaryURL
        process.arguments = [String(port)]
        process.currentDirectoryURL = workingDirectory
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let server = EphemeralServer(
            process: process,
            endpoint: Endpoint(host: "127.0.0.1", port: port),
            workingDirectory: workingDirectory,
            logFile: logFile,
            output: handle
        )
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            if !process.isRunning {
                throw TestFailure("\(binary) exited early:\n\(server.logText)")
            }
            if isAccepting(server.endpoint) { return server }
            try await Task.sleep(for: .milliseconds(100))
        }
        server.stop()
        throw TestFailure("\(binary) did not accept connections:\n\(server.logText)")
    }

    static func makeTemporaryDirectory(_ prefix: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func isAccepting(_ endpoint: Endpoint) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = endpoint.port.bigEndian
        address.sin_addr.s_addr = inet_addr(endpoint.host)
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }
}
