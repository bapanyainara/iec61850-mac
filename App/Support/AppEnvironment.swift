// AppEnvironment.swift — shared app services: logging (FR-117) and the
// per-session activity log (FR-116, TC-EXP-03).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import IEC61850Kit
import OSLog

/// os.Logger categories (SAD §10). Object references are public; values are
/// private by default.
public enum AppLog {
    private static let subsystem = "org.kujang.iec61850"

    public static let mms = Logger(subsystem: subsystem, category: "mms")
    public static let control = Logger(subsystem: subsystem, category: "control")
    public static let report = Logger(subsystem: subsystem, category: "report")
    public static let session = Logger(subsystem: subsystem, category: "session")
    public static let app = Logger(subsystem: subsystem, category: "app")
}

/// One entry of the per-session activity log (FR-116).
public struct ActivityEntry: Sendable, Hashable, Identifiable {
    public enum Level: String, Sendable, Hashable {
        case info
        case success
        case warning
        case error
    }

    public var id = UUID()
    public var timestamp: Date
    public var level: Level
    /// Service name, e.g. "read", "write", "connect", "control.operate".
    public var service: String
    /// Object reference when applicable.
    public var objectReference: String?
    public var message: String
    /// Duration of the service call, when measured.
    public var durationMs: Double?

    public init(
        timestamp: Date = Date(),
        level: Level = .info,
        service: String,
        objectReference: String? = nil,
        message: String,
        durationMs: Double? = nil
    ) {
        self.timestamp = timestamp
        self.level = level
        self.service = service
        self.objectReference = objectReference
        self.message = message
        self.durationMs = durationMs
    }
}

/// Thread-safe per-session activity log, fed by view models (FR-116).
@MainActor
@Observable
public final class ActivityLog {
    public private(set) var entries: [ActivityEntry] = []
    public var isVisible = false

    private let capacity = 5_000

    public init() {}

    public func record(
        level: ActivityEntry.Level = .info,
        service: String,
        objectReference: String? = nil,
        message: String,
        durationMs: Double? = nil
    ) {
        entries.append(ActivityEntry(
            level: level,
            service: service,
            objectReference: objectReference,
            message: message,
            durationMs: durationMs
        ))
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
        // Never log secrets: message values are already sanitized by callers.
        AppLog.session.info("\(service, privacy: .public) \(message, privacy: .public)")
    }

    public func clear() {
        entries.removeAll()
    }

    /// CSV rows: timestamp, level, service, object, message, duration.
    public func csvData() -> Data {
        CSVWriter.data(
            header: ["timestamp", "level", "service", "object", "message", "duration_ms"],
            rows: entries.map { entry in
                [
                    ISO8601DateFormatter.millisecondsFormatter.string(from: entry.timestamp),
                    entry.level.rawValue,
                    entry.service,
                    entry.objectReference ?? "",
                    CSVWriter.quote(entry.message),
                    entry.durationMs.map { String(format: "%.1f", $0) } ?? "",
                ]
            }
        )
    }
}
