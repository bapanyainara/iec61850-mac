// StaleDetector.swift — pure stale-marking logic for the watch list
// (FR-026, TC-RW-08): a value is stale when no successful read occurred
// within 3 × the polling interval.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public enum StaleDetector {
    /// Interval multiplier after which a value counts as stale (FR-026).
    public static let staleMultiplier: Double = 3

    /// True when `lastSuccess` is nil or older than 3 × interval at `now`.
    public static func isStale(
        lastSuccess: Date?,
        interval: Double,
        now: Date = Date()
    ) -> Bool {
        guard let lastSuccess else { return true }
        return now.timeIntervalSince(lastSuccess) > max(interval, 0.1) * staleMultiplier
    }
}
