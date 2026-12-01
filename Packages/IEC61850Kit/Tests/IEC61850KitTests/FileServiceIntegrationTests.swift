// FileServiceIntegrationTests.swift — TC-FILE-01…05 against server_example_files
// on loopback (TEST-PLAN §5.7). Each test starts its own server so uploads
// and deletes do not collide.
//
// The stock example denies every rename (fileAccessHandler) and the default
// libiec61850 build leaves MMS_RENAME_FILE_SERVICE off, so a rename either
// updates the store or is rejected. Both outcomes are checked.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CryptoKit
import Foundation
import Testing
import IEC61850Kit

@Suite("File services (FR-060 – FR-063)", .serialized)
struct FileServiceIntegrationTests {
    private func start(seed: @escaping (URL) throws -> Void = { _ in }) async throws -> (EphemeralServer, IEDClient) {
        let root = try TestIEDs.makeTemporaryDirectory("kujang-files")
        let store = root.appendingPathComponent("vmd-filestore", isDirectory: true)
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        try seed(store)
        let server = try await TestIEDs.startEphemeral(binary: "server_example_files", workingDirectory: root)
        let client = IEDClient(profile: .init(
            name: "files",
            host: server.endpoint.host,
            port: server.endpoint.port,
            requestTimeoutMs: 20_000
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

    @Test("TC-FILE-01 directory matches the store and pages when moreFollows is set")
    func directory() async throws {
        let (server, client) = try await start { store in
            try Data("kujang-file-service\n".utf8).write(to: store.appendingPathComponent("readme.txt"))
            for index in 0..<2_000 {
                let name = String(format: "continuation-entry-%04d.txt", index)
                try Data("x".utf8).write(to: store.appendingPathComponent(name))
            }
        }
        defer { Task { await stop(server, client) } }

        let first = try await client.fileDirectoryPage(path: nil, continueAfter: nil)
        #expect(first.moreFollows, "first page has \(first.entries.count) entries; expected another page")
        #expect(FileDirectoryCursor.continueAfter(first) == first.entries.last?.name)

        var manual: [FileEntry] = []
        var cursor: String?
        var pages = 0
        repeat {
            let page = try await client.fileDirectoryPage(path: nil, continueAfter: cursor)
            manual.append(contentsOf: page.entries)
            cursor = FileDirectoryCursor.continueAfter(page)
            pages += 1
        } while cursor != nil && pages < 20

        let auto = try await client.fileDirectory(path: nil)
        let manualNames = Set(manual.map(\.name))
        let autoNames = Set(auto.map(\.name))
        #expect(autoNames == manualNames)
        #expect(auto.count == manual.count)
        #expect(autoNames.contains { $0.contains("readme.txt") })
        #expect(autoNames.contains { $0.contains("continuation-entry-0000.txt") })
        #expect(autoNames.contains { $0.contains("continuation-entry-1999.txt") })
        let readme = auto.first { $0.name.contains("readme.txt") }
        #expect(readme?.size == UInt64("kujang-file-service\n".utf8.count))
    }

    @Test("TC-FILE-02 downloaded bytes match the server file")
    func download() async throws {
        let payload = Data("kujang-download-\(UUID().uuidString)".utf8)
        let (server, client) = try await start { store in
            try payload.write(to: store.appendingPathComponent("payload.txt"))
        }
        defer { Task { await stop(server, client) } }

        let destination = server.workingDirectory.appendingPathComponent("downloaded.txt")
        try await client.download("payload.txt", to: destination)
        let downloaded = try Data(contentsOf: destination)
        #expect(SHA256.hash(data: downloaded) == SHA256.hash(data: payload))
    }

    @Test("TC-FILE-03 upload appears in the server file store")
    func upload() async throws {
        let (server, client) = try await start()
        defer { Task { await stop(server, client) } }

        let payload = Data("uploaded-by-kujang".utf8)
        let filestore = try TestIEDs.makeTemporaryDirectory("kujang-client-store")
        defer { try? FileManager.default.removeItem(at: filestore) }
        try payload.write(to: filestore.appendingPathComponent("upload.bin"))
        try await client.setFilestoreBasepath(filestore.path)
        try await client.upload(localName: "upload.bin", remotePath: "uploaded.txt")

        let names = try await client.fileDirectory(path: nil).map(\.name)
        #expect(names.contains { $0.contains("uploaded.txt") }, "directory: \(names)")

        let destination = server.workingDirectory.appendingPathComponent("roundtrip.txt")
        try await client.download("uploaded.txt", to: destination)
        #expect(try Data(contentsOf: destination) == payload)
    }

    @Test("TC-FILE-04 delete updates the store; rename updates it or is rejected")
    func deleteAndRename() async throws {
        let (server, client) = try await start()
        defer { Task { await stop(server, client) } }

        let filestore = try TestIEDs.makeTemporaryDirectory("kujang-client-store")
        defer { try? FileManager.default.removeItem(at: filestore) }
        try Data("delete-me".utf8).write(to: filestore.appendingPathComponent("upload.bin"))
        try await client.setFilestoreBasepath(filestore.path)
        try await client.upload(localName: "upload.bin", remotePath: "to-delete.txt")
        try Data("rename-me".utf8).write(to: filestore.appendingPathComponent("upload.bin"))
        try await client.upload(localName: "upload.bin", remotePath: "to-rename.txt")

        try await client.deleteFile("to-delete.txt")
        let afterDelete = try await client.fileDirectory(path: nil).map(\.name)
        #expect(!afterDelete.contains { $0.contains("to-delete.txt") }, "still present: \(afterDelete)")
        #expect(afterDelete.contains { $0.contains("to-rename.txt") })

        do {
            try await client.renameFile(from: "to-rename.txt", to: "renamed.txt")
            let afterRename = try await client.fileDirectory(path: nil).map(\.name)
            #expect(afterRename.contains { $0.contains("renamed.txt") }, "directory: \(afterRename)")
            #expect(!afterRename.contains { $0.contains("to-rename.txt") })
        } catch let error as IECError {
            #expect(
                error == .serviceNotSupported || error == .accessDenied,
                "rename failed with \(error)"
            )
            let unchanged = try await client.fileDirectory(path: nil).map(\.name)
            #expect(unchanged.contains { $0.contains("to-rename.txt") })
            #expect(!unchanged.contains { $0.contains("renamed.txt") })
        }
    }

    @Test("TC-FILE-05 large-file progress is monotonic and cancel leaves no file")
    func cancelLargeDownload() async throws {
        let (server, client) = try await start { store in
            let url = store.appendingPathComponent("large.bin")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: 50 * 1024 * 1024)
            try handle.close()
        }
        defer { Task { await stop(server, client) } }

        let destination = server.workingDirectory.appendingPathComponent("large-copy.bin")
        let partial = destination.deletingLastPathComponent()
            .appendingPathComponent(".large-copy.bin.kujang-partial")
        let samples = SampleBox()
        do {
            try await client.download("large.bin", to: destination, expectedSize: 50 * 1024 * 1024) { progress in
                samples.append(progress.bytesTransferred)
                return progress.bytesTransferred >= 1_048_576 ? .cancel : .proceed
            }
            Issue.record("download should have been cancelled")
        } catch let error as IECError {
            #expect(error == .cancelled)
        }
        let recorded = samples.snapshot()
        #expect(!recorded.isEmpty, "progress callback did not run")
        #expect(recorded == recorded.sorted())
        for pair in zip(recorded, recorded.dropFirst()) {
            #expect(pair.1 >= pair.0)
        }
        #expect(FileManager.default.fileExists(atPath: destination.path) == false)
        #expect(FileManager.default.fileExists(atPath: partial.path) == false)
    }
}

private final class SampleBox: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int64] = []

    func append(_ value: Int64) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }

    func snapshot() -> [Int64] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}
