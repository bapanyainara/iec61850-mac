// IEDClient+Files.swift — MMS file directory, get, set, delete and rename
// (F-10, FR-060 – FR-063). Calls stay on the connection executor. The get-file
// handler copies each block and returns; it never hops back onto this actor.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Foundation

public extension IEDClient {
    /// Lists one page of a file directory (FR-060).
    /// `path` nil or empty is the server root. `continueAfter` is the last
    /// name of the previous page.
    func fileDirectoryPage(path: String?, continueAfter: String?) throws -> FileDirectoryPage {
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        var moreFollows = false
        let list = withOptionalCString(emptyAsNil(path)) { directory in
            withOptionalCString(emptyAsNil(continueAfter)) { cursor in
                IedConnection_getFileDirectoryEx(connection, &error, directory, cursor, &moreFollows)
            }
        }
        if error != CIEC61850.IED_ERROR_OK {
            destroyFileDirectory(list)
            throw IECError.from(error)
        }
        return FileDirectoryPage(entries: parseFileDirectory(list), moreFollows: moreFollows)
    }

    /// Lists a whole directory, following `moreFollows` (FR-060, TC-FILE-01).
    func fileDirectory(path: String?, maximumPages: Int = 1_000) throws -> [FileEntry] {
        var collected: [FileEntry] = []
        var cursor: String?
        for _ in 0..<max(maximumPages, 1) {
            let page = try fileDirectoryPage(path: path, continueAfter: cursor)
            collected.append(contentsOf: page.entries)
            guard let next = FileDirectoryCursor.continueAfter(page) else { break }
            if next == cursor { break }
            cursor = next
        }
        return collected
    }

    /// Downloads a server file (FR-061).
    ///
    /// Progress runs on the connection thread, inside the blocking get-file
    /// call. The closure must not call back into this actor (that deadlocks).
    /// Return `.cancel`, or cancel the calling task, to abort. A cancelled
    /// download deletes its temporary file and does not create `destination`.
    func download(
        _ remotePath: String,
        to destination: URL,
        expectedSize: Int64? = nil,
        progress: @escaping @Sendable (FileTransferProgress) -> FileTransferDirective = { _ in .proceed }
    ) async throws {
        guard !remotePath.isEmpty else { throw IECError.invalidArgument }
        try requireConnected()
        let connection = try requireConnection()

        let partial = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).kujang-partial")
        let box = FileReceiveBox(partialURL: partial, totalBytes: expectedSize, progress: progress)
        try box.prepare()
        let unmanaged = Unmanaged.passRetained(box)
        defer { unmanaged.release() }

        try await withTaskCancellationHandler {
            var error = CIEC61850.IED_ERROR_OK
            _ = remotePath.withCString { name in
                IedConnection_getFile(connection, &error, name, kujangGetFileHandler, unmanaged.toOpaque())
            }
            if box.wasCancelled || Task.isCancelled {
                box.discard()
                throw IECError.cancelled
            }
            if let writeError = box.writeError {
                box.discard()
                throw IECError.fileIO(writeError)
            }
            if error != CIEC61850.IED_ERROR_OK {
                box.discard()
                throw IECError.from(error)
            }
            do {
                try box.finish(movingTo: destination)
            } catch {
                box.discard()
                throw IECError.fileIO(error.localizedDescription)
            }
        } onCancel: {
            box.cancel()
        }
    }

    /// Sets the client filestore used by upload (MMS obtainFile, FR-062).
    /// The path is copied by libiec61850. A trailing slash is added when missing.
    func setFilestoreBasepath(_ path: String) throws {
        guard !path.isEmpty else { throw IECError.invalidArgument }
        let connection = try requireConnection()
        var base = path
        if !base.hasSuffix("/") { base.append("/") }
        base.withCString { IedConnection_setFilestoreBasepath(connection, $0) }
    }

    /// Uploads a file that already sits in the client filestore (FR-062).
    /// `localName` is the name relative to `setFilestoreBasepath`, not a path
    /// outside that directory. The server reads it back with obtainFile.
    func upload(localName: String, remotePath: String) throws {
        guard !localName.isEmpty, !remotePath.isEmpty else { throw IECError.invalidArgument }
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        localName.withCString { source in
            remotePath.withCString { destination in
                IedConnection_setFile(connection, &error, source, destination)
            }
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
    }

    /// Deletes a server file (FR-063). Confirmation belongs to the UI.
    func deleteFile(_ path: String) throws {
        guard !path.isEmpty else { throw IECError.invalidArgument }
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        path.withCString { name in
            IedConnection_deleteFile(connection, &error, name)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
    }

    /// Renames a server file via `MmsConnection_fileRename` (FR-063).
    /// The stock libiec61850 build leaves `MMS_RENAME_FILE_SERVICE` off, so
    /// example servers reject the request. Confirmation belongs to the UI.
    func renameFile(from currentPath: String, to newPath: String) throws {
        guard !currentPath.isEmpty, !newPath.isEmpty else { throw IECError.invalidArgument }
        try requireConnected()
        let connection = try requireConnection()
        guard let mms = IedConnection_getMmsConnection(connection) else {
            throw IECError.notConnected
        }
        var mmsError = CIEC61850.MMS_ERROR_NONE
        currentPath.withCString { current in
            newPath.withCString { newName in
                MmsConnection_fileRename(mms, &mmsError, current, newName)
            }
        }
        if mmsError != CIEC61850.MMS_ERROR_NONE {
            throw IECError.from(mmsError: mmsError)
        }
    }
}

// MARK: - Directory parsing

private func emptyAsNil(_ value: String?) -> String? {
    guard let value, !value.isEmpty else { return nil }
    return value
}

private func withOptionalCString<T>(
    _ value: String?,
    _ body: (UnsafePointer<CChar>?) -> T
) -> T {
    if let value {
        return value.withCString { body($0) }
    }
    return body(nil)
}

private let fileDirectoryEntryDestroyer: LinkedListValueDeleteFunction = kujangDestroyFileDirectoryEntry

private func destroyFileDirectory(_ list: LinkedList?) {
    guard let list else { return }
    LinkedList_destroyDeep(list, fileDirectoryEntryDestroyer)
}

private func parseFileDirectory(_ list: LinkedList?) -> [FileEntry] {
    guard let list else { return [] }
    defer { destroyFileDirectory(list) }
    var entries: [FileEntry] = []
    var element = LinkedList_getNext(list)
    while let current = element {
        if let data = current.pointee.data {
            let entry = OpaquePointer(data)
            let name = FileDirectoryEntry_getFileName(entry).map { String(cString: $0) } ?? ""
            let size = UInt64(FileDirectoryEntry_getFileSize(entry))
            let modified = Int64(bitPattern: FileDirectoryEntry_getLastModified(entry))
            entries.append(FileEntry(
                name: name,
                size: size,
                lastModified: IECTimestamp(milliseconds: modified)
            ))
        }
        element = LinkedList_getNext(current)
    }
    return entries
}

@_cdecl("kujang_destroy_file_directory_entry")
func kujangDestroyFileDirectoryEntry(_ value: UnsafeMutableRawPointer?) {
    guard let value else { return }
    FileDirectoryEntry_destroy(OpaquePointer(value))
}

// MARK: - Get-file handler

/// Receives file blocks on the connection thread. Not actor-isolated.
final class FileReceiveBox: @unchecked Sendable {
    let partialURL: URL
    let totalBytes: Int64?
    let progress: @Sendable (FileTransferProgress) -> FileTransferDirective

    private let lock = NSLock()
    private var handle: Foundation.FileHandle?
    private var bytes: Int64 = 0
    private var cancelled = false
    private(set) var writeError: String?

    init(
        partialURL: URL,
        totalBytes: Int64?,
        progress: @escaping @Sendable (FileTransferProgress) -> FileTransferDirective
    ) {
        self.partialURL = partialURL
        self.totalBytes = totalBytes
        self.progress = progress
    }

    func prepare() throws {
        let directory = partialURL.deletingLastPathComponent()
        guard directory.path.isEmpty || FileManager.default.fileExists(atPath: directory.path) else {
            throw IECError.fileIO("Destination folder does not exist.")
        }
        if FileManager.default.fileExists(atPath: partialURL.path) {
            try FileManager.default.removeItem(at: partialURL)
        }
        guard FileManager.default.createFile(atPath: partialURL.path, contents: nil) else {
            throw IECError.fileIO("Could not create a temporary file for the download.")
        }
        handle = try Foundation.FileHandle(forWritingTo: partialURL)
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var wasCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func receive(buffer: UnsafePointer<UInt8>?, count: Int) -> Bool {
        if wasCancelled { return false }
        if count > 0, let buffer {
            let data = Data(UnsafeBufferPointer(start: buffer, count: count))
            do {
                try handle?.write(contentsOf: data)
            } catch {
                lock.lock()
                writeError = error.localizedDescription
                lock.unlock()
                return false
            }
            lock.lock()
            bytes += Int64(count)
            let transferred = bytes
            lock.unlock()
            let directive = progress(FileTransferProgress(
                bytesTransferred: transferred,
                totalBytes: totalBytes
            ))
            if directive == .cancel {
                cancel()
                return false
            }
        }
        return !wasCancelled
    }

    func finish(movingTo destination: URL) throws {
        try closeHandle()
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: partialURL)
        } else {
            try FileManager.default.moveItem(at: partialURL, to: destination)
        }
    }

    func discard() {
        try? closeHandle()
        try? FileManager.default.removeItem(at: partialURL)
    }

    private func closeHandle() throws {
        lock.lock()
        let current = handle
        handle = nil
        lock.unlock()
        try current?.close()
    }
}

@_cdecl("kujang_get_file")
func kujangGetFile(
    _ parameter: UnsafeMutableRawPointer?,
    _ buffer: UnsafeMutablePointer<UInt8>?,
    _ bytesRead: UInt32
) -> Bool {
    guard let parameter else { return false }
    return Unmanaged<FileReceiveBox>.fromOpaque(parameter).takeUnretainedValue()
        .receive(buffer: buffer, count: Int(bytesRead))
}

let kujangGetFileHandler: IedClientGetFileHandler = kujangGetFile
