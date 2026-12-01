// LogTypes.swift — log control blocks and journal entries (F-11, FR-065, FR-066).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Which LCB attributes a write should touch (FR-065).
public struct LCBMask: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let logEna = LCBMask(rawValue: 1 << 0)
    public static let logRef = LCBMask(rawValue: 1 << 1)
    public static let dataSet = LCBMask(rawValue: 1 << 2)
    public static let trgOps = LCBMask(rawValue: 1 << 3)
    public static let intgPd = LCBMask(rawValue: 1 << 4)
}

/// Log control block attributes read or written with FC=LG (FR-065).
public struct LCBSettings: Sendable, Hashable {
    /// Object reference without FC, e.g. "simpleIOGenericIO/LLN0.EventLog".
    public var reference: String
    public var logEna: Bool?
    /// Journal reference, usually "LD/LN$Log".
    public var logRef: String?
    public var dataSet: String?
    public var trgOps: TriggerOptions?
    public var intgPd: UInt32?
    public var oldEntryTime: IECTimestamp?
    public var newEntryTime: IECTimestamp?
    public var oldEntry: Data?
    public var newEntry: Data?

    public init(reference: String) {
        self.reference = reference
    }
}

extension TriggerOptions {
    /// Decodes an LCB TrgOps bit-string.
    /// libiec61850 stores dchg/qchg/dupd/integrity at bit indexes 1…4; bit 0 is reserved.
    public init(lcbBits: BitString) {
        var value = 0
        if lcbBits.bit(1) { value |= TriggerOptions.dataChanged.rawValue }
        if lcbBits.bit(2) { value |= TriggerOptions.qualityChanged.rawValue }
        if lcbBits.bit(3) { value |= TriggerOptions.dataUpdate.rawValue }
        if lcbBits.bit(4) { value |= TriggerOptions.integrity.rawValue }
        self.init(rawValue: value)
    }

    /// Encodes TrgOps the way libiec61850's LCB does (6 bits, bit 0 reserved).
    public var lcbBitString: BitString {
        var bits = Array(repeating: false, count: 6)
        if contains(.dataChanged) { bits[1] = true }
        if contains(.qualityChanged) { bits[2] = true }
        if contains(.dataUpdate) { bits[3] = true }
        if contains(.integrity) { bits[4] = true }
        return BitString(bits: bits)
    }
}

/// QueryLog reference helpers. The ACSI query wants `LD/LN$Log`.
public enum LogReference {
    public static func queryForm(_ logRef: String) -> String {
        if logRef.contains("$") { return logRef }
        guard let slash = logRef.firstIndex(of: "/") else { return logRef }
        let tail = logRef[logRef.index(after: slash)...]
        guard let dot = tail.lastIndex(of: ".") else { return logRef }
        var result = logRef
        result.replaceSubrange(dot...dot, with: "$")
        return result
    }
}

/// Entry identifier helpers (8-octet journal entry id, shown as hex).
public enum LogEntryID {
    public static func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined()
    }

    public static func parse(_ text: String) -> Data? {
        let cleaned = text.filter { !$0.isWhitespace }
        guard !cleaned.isEmpty, cleaned.count.isMultiple(of: 2) else { return nil }
        var data = Data()
        data.reserveCapacity(cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }
}

/// One variable inside a journal entry, with the ReasonCode that followed it (FR-066).
public struct LogVariable: Sendable, Hashable {
    public var tag: String
    public var value: IECValue
    public var reasons: [ReasonForInclusion]

    public init(tag: String, value: IECValue, reasons: [ReasonForInclusion] = []) {
        self.tag = tag
        self.value = value
        self.reasons = reasons
    }

    public var reasonLabel: String {
        reasons.map(\.rawValue).joined(separator: "|")
    }
}

/// One journal entry (FR-066).
public struct LogEntry: Sendable, Hashable, Identifiable {
    public var entryID: Data
    public var occurrenceTime: IECTimestamp
    public var variables: [LogVariable]

    public var id: String { LogEntryID.hex(entryID) }

    public init(entryID: Data, occurrenceTime: IECTimestamp, variables: [LogVariable]) {
        self.entryID = entryID
        self.occurrenceTime = occurrenceTime
        self.variables = variables
    }
}

/// Cursor for QueryLogAfter (the last entry of a page when `moreFollows` is set).
public struct LogContinuation: Sendable, Hashable {
    public var entryID: Data
    public var time: IECTimestamp

    public init(entryID: Data, time: IECTimestamp) {
        self.entryID = entryID
        self.time = time
    }
}

/// One page of a log query (FR-066).
public struct LogPage: Sendable, Hashable {
    public var entries: [LogEntry]
    public var moreFollows: Bool

    public init(entries: [LogEntry], moreFollows: Bool) {
        self.entries = entries
        self.moreFollows = moreFollows
    }

    public var continuation: LogContinuation? {
        guard moreFollows, let last = entries.last else { return nil }
        return LogContinuation(entryID: last.entryID, time: last.occurrenceTime)
    }

    public static let csvHeader = ["entry_id", "timestamp", "variable", "value", "reason"]

    /// RFC 4180 rows for FR-115. Timestamps are the IECTimestamp ISO 8601 form.
    public func csvRows() -> [[String]] {
        var rows: [[String]] = []
        for entry in entries {
            let entryID = LogEntryID.hex(entry.entryID)
            let timestamp = entry.occurrenceTime.description
            if entry.variables.isEmpty {
                rows.append([entryID, timestamp, "", "", ""])
                continue
            }
            for variable in entry.variables {
                rows.append([
                    entryID,
                    timestamp,
                    variable.tag,
                    variable.value.displayString,
                    variable.reasonLabel,
                ])
            }
        }
        return rows
    }
}

/// Pairs each journal variable with the following ReasonCode entry (FR-066).
public enum LogJournalAssembly {
    public static let reasonCodeTag = "ReasonCode"

    public static func variables(from raw: [(tag: String, value: IECValue)]) -> [LogVariable] {
        var variables: [LogVariable] = []
        var pending: (tag: String, value: IECValue)?
        for item in raw {
            if item.tag == reasonCodeTag {
                let reasons = reasons(from: item.value)
                if let current = pending {
                    variables.append(LogVariable(tag: current.tag, value: current.value, reasons: reasons))
                    pending = nil
                } else {
                    variables.append(LogVariable(tag: item.tag, value: item.value, reasons: reasons))
                }
            } else {
                if let current = pending {
                    variables.append(LogVariable(tag: current.tag, value: current.value, reasons: []))
                }
                pending = (item.tag, item.value)
            }
        }
        if let pending {
            variables.append(LogVariable(tag: pending.tag, value: pending.value, reasons: []))
        }
        return variables
    }

    public static func reasons(from value: IECValue) -> [ReasonForInclusion] {
        guard case .bitString(let bits) = value else { return [] }
        var result: [ReasonForInclusion] = []
        // MmsValue_setBitStringFromInteger maps integer bit 0 onto bit-string index 0.
        if bits.bit(0) { result.append(.dataChange) }
        if bits.bit(1) { result.append(.qualityChange) }
        if bits.bit(2) { result.append(.dataUpdate) }
        if bits.bit(3) { result.append(.integrity) }
        if bits.bit(4) { result.append(.generalInterrogation) }
        return result
    }

    /// Concatenates pages. `moreFollows` and the continuation come from the last page.
    public static func merged(_ pages: [LogPage]) -> LogPage {
        guard let last = pages.last else {
            return LogPage(entries: [], moreFollows: false)
        }
        return LogPage(
            entries: pages.flatMap(\.entries),
            moreFollows: last.moreFollows
        )
    }
}
