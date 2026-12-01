// GooseSupervision.swift — per-stream ring buffer, stNum changes and TAL
// expiry (FR-074, FR-075, NFR-REL-05). The clock is injected so tests do not
// sleep and do not depend on the C subscriber's monotonic clock.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Bounded oldest-dropped log. Append is O(1).
public struct GooseEventLog: Sendable {
    public static let defaultCapacity = 10_000

    public let capacity: Int
    private var storage: [GooseEvent?]
    private var start = 0
    private var stored = 0

    public init(capacity: Int = GooseEventLog.defaultCapacity) {
        self.capacity = max(1, capacity)
        self.storage = Array(repeating: nil, count: self.capacity)
    }

    public var count: Int { stored }

    public mutating func append(_ event: GooseEvent) {
        if stored < capacity {
            storage[(start + stored) % capacity] = event
            stored += 1
        } else {
            storage[start] = event
            start = (start + 1) % capacity
        }
    }

    /// Oldest first.
    public var events: [GooseEvent] {
        (0..<stored).compactMap { storage[(start + $0) % capacity] }
    }
}

/// TAL supervision and stNum-change detection (FR-074).
public struct GooseTALSupervisor: Sendable {
    public struct StreamState: Sendable {
        public var latest: GooseFrame
        public var expired: Bool
        public var lastStateChangeAt: Date?
        public var log: GooseEventLog
    }

    public private(set) var streams: [String: StreamState] = [:]
    private var order: [String] = []
    public let eventCapacity: Int

    public init(eventCapacity: Int = GooseEventLog.defaultCapacity) {
        self.eventCapacity = eventCapacity
    }

    /// Records one decoded frame. Returns the events appended for it.
    public mutating func observe(_ frame: GooseFrame, nowMs: Int64) -> [GooseEvent] {
        var stamped = frame
        stamped.arrivedAtMonotonicMs = nowMs
        let previous = streams[stamped.streamID]
        let kind: GooseEvent.Kind
        if !stamped.isValid {
            kind = .invalid
        } else if let previous, previous.latest.stNum != stamped.stNum {
            kind = .stateChange
        } else {
            kind = .received
        }
        let event = GooseEvent(kind: kind, at: stamped.arrivedAt, frame: stamped)
        var state = previous ?? StreamState(
            latest: stamped,
            expired: false,
            lastStateChangeAt: nil,
            log: GooseEventLog(capacity: eventCapacity)
        )
        state.latest = stamped
        state.expired = false
        if kind == .stateChange {
            state.lastStateChangeAt = stamped.arrivedAt
        }
        state.log.append(event)
        if streams[stamped.streamID] == nil {
            order.append(stamped.streamID)
        }
        streams[stamped.streamID] = state
        return [event]
    }

    /// Emits one TAL-expired event per stream whose latest frame is older than
    /// its timeAllowedToLive. A stream alarms once until the next frame.
    public mutating func poll(nowMs: Int64) -> [GooseEvent] {
        var emitted: [GooseEvent] = []
        for id in order {
            guard var state = streams[id], !state.expired else { continue }
            let deadline = state.latest.arrivedAtMonotonicMs + Int64(state.latest.timeAllowedToLiveMs)
            guard nowMs >= deadline else { continue }
            state.expired = true
            let event = GooseEvent(kind: .talExpired, at: Date(), frame: state.latest)
            state.log.append(event)
            streams[id] = state
            emitted.append(event)
        }
        return emitted
    }

    public func snapshot(nowMs: Int64) -> [GooseStream] {
        order.compactMap { id in
            guard let state = streams[id] else { return nil }
            let age = max(0, nowMs - state.latest.arrivedAtMonotonicMs)
            let status: GooseStream.Status
            if state.expired {
                status = .expired
            } else if !state.latest.isValid {
                status = .invalid
            } else {
                status = .live
            }
            return GooseStream(
                id: id,
                latest: state.latest,
                status: status,
                lastStateChangeAt: state.lastStateChangeAt,
                eventCount: state.log.count,
                ageMs: age
            )
        }
    }

    public func events(streamID: String) -> [GooseEvent] {
        streams[streamID]?.log.events ?? []
    }

    public func allEvents() -> [GooseEvent] {
        order.flatMap { streams[$0]?.log.events ?? [] }
    }

    public mutating func reset() {
        streams.removeAll()
        order.removeAll()
    }
}

/// CSV columns for a GOOSE event log (FR-075, FR-115). Quoting is the caller's
/// `CSVWriter`; cells may contain commas.
public enum GooseCSV {
    public static let header: [String] = [
        "timestamp", "kind", "appID", "gocbRef", "goID", "datSet", "confRev",
        "stNum", "sqNum", "tal_ms", "test", "ndsCom", "srcMAC", "dstMAC",
        "vlanID", "vlanPrio", "valid", "parseError", "values",
    ]

    public static func rows(_ events: [GooseEvent]) -> [[String]] {
        events.map { event in
            let frame = event.frame
            return [
                ISO8601DateFormatter.millisecondsFormatter.string(from: event.at),
                event.kind.rawValue,
                String(format: "0x%04X", frame.appID),
                frame.goCbRef,
                frame.goID,
                frame.dataSetRef,
                String(frame.confRev),
                String(frame.stNum),
                String(frame.sqNum),
                String(frame.timeAllowedToLiveMs),
                frame.test ? "true" : "false",
                frame.needsCommission ? "true" : "false",
                frame.sourceMAC.description,
                frame.destinationMAC.description,
                frame.vlanID.map(String.init) ?? "",
                frame.vlanPriority.map(String.init) ?? "",
                frame.isValid ? "true" : "false",
                frame.parseError.rawValue,
                frame.values.map(\.displayString).joined(separator: " | "),
            ]
        }
    }
}

/// Monotonic millisecond clock for live TAL supervision.
public enum GooseClock {
    public static func monotonicMillis() -> Int64 {
        Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
    }
}
