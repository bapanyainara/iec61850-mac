// IECTimestamp.swift — decoded IEC 61850 UTC timestamp with quality flags.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// IEC 61850 UtcTime: milliseconds since epoch plus TimeQuality flags
/// (FR-021, TC-RW-04).
public struct IECTimestamp: Sendable, Hashable, Codable, CustomStringConvertible {
    public var milliseconds: Int64
    public var microseconds: Int32
    /// bit 7 of TimeQuality
    public var leapSecondKnown: Bool
    /// bit 6 of TimeQuality
    public var clockFailure: Bool
    /// bit 5 of TimeQuality
    public var clockNotSynchronized: Bool
    /// bits 0–4 of TimeQuality: significant bits of the subsecond fraction
    public var timeAccuracy: UInt8

    public init(
        milliseconds: Int64,
        microseconds: Int32 = 0,
        leapSecondKnown: Bool = false,
        clockFailure: Bool = false,
        clockNotSynchronized: Bool = false,
        timeAccuracy: UInt8 = 0
    ) {
        self.milliseconds = milliseconds
        self.microseconds = microseconds
        self.leapSecondKnown = leapSecondKnown
        self.clockFailure = clockFailure
        self.clockNotSynchronized = clockNotSynchronized
        self.timeAccuracy = timeAccuracy
    }

    public var date: Date {
        let seconds = Double(milliseconds) / 1000.0 + Double(microseconds) / 1_000_000.0
        return Date(timeIntervalSince1970: seconds)
    }

    /// True when the timestamp is trustworthy (clock ok and synchronized).
    public var isValid: Bool { !clockFailure && !clockNotSynchronized }

    public var description: String {
        ISO8601DateFormatter.millisecondsFormatter.string(from: date)
    }
}

public extension ISO8601DateFormatter {
    /// Shared formatter for "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'" (UTC, milliseconds).
    nonisolated(unsafe) static let millisecondsFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime, .withDashSeparatorInDate,
            .withColonSeparatorInTime, .withColonSeparatorInTimeZone,
            .withFractionalSeconds,
        ]
        return formatter
    }()
}
