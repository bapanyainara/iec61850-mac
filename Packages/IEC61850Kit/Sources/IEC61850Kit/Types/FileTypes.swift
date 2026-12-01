// FileTypes.swift — MMS file directory entries and transfer progress
// (F-10, FR-060 – FR-063).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// One file in an IED file directory (FR-060).
public struct FileEntry: Sendable, Hashable, Identifiable {
    /// Server file name, as returned (may include a path).
    public var name: String
    /// Size in bytes. Zero means the server did not report a size.
    public var size: UInt64
    /// Last modification time (UTC milliseconds from the server).
    public var lastModified: IECTimestamp

    public var id: String { name }

    public init(name: String, size: UInt64, lastModified: IECTimestamp) {
        self.name = name
        self.size = size
        self.lastModified = lastModified
    }
}

/// One page of a file directory (FR-060). `moreFollows` means the caller
/// should request another page with `continueAfter` set to the last name.
public struct FileDirectoryPage: Sendable, Hashable {
    public var entries: [FileEntry]
    public var moreFollows: Bool

    public init(entries: [FileEntry], moreFollows: Bool) {
        self.entries = entries
        self.moreFollows = moreFollows
    }
}

/// Continuation point for `IedConnection_getFileDirectoryEx`.
public enum FileDirectoryCursor {
    /// The filename to pass as `continueAfter`, or nil when the page is complete.
    public static func continueAfter(_ page: FileDirectoryPage) -> String? {
        guard page.moreFollows, let last = page.entries.last?.name, !last.isEmpty else {
            return nil
        }
        return last
    }
}

/// Bytes moved so far by a download (FR-061).
public struct FileTransferProgress: Sendable, Hashable {
    public var bytesTransferred: Int64
    /// Directory-listed size when the caller knows it. Nil while unknown.
    public var totalBytes: Int64?

    public init(bytesTransferred: Int64, totalBytes: Int64? = nil) {
        self.bytesTransferred = bytesTransferred
        self.totalBytes = totalBytes
    }
}

/// What the download should do after a progress update (FR-061 cancel).
public enum FileTransferDirective: Sendable {
    case proceed
    case cancel
}
