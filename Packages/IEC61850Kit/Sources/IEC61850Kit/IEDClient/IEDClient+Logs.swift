// IEDClient+Logs.swift — LCB attributes (FC=LG) and journal queries
// (F-11, FR-065, FR-066). There is no dedicated client LCB object in
// libiec61850; attributes are ordinary reads and writes.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Foundation

public extension IEDClient {
    /// Log control block names of one logical node (FR-014, FR-065).
    func lcbs(of lnReference: String) throws -> [String] {
        try lnNames(lnReference, acsiClass: CIEC61850.ACSI_CLASS_LCB)
    }

    /// Log (journal) names of one logical node (FR-066).
    func logs(of lnReference: String) throws -> [String] {
        try lnNames(lnReference, acsiClass: CIEC61850.ACSI_CLASS_LOG)
    }

    /// Reads LogEna, LogRef, DatSet, TrgOps, IntgPd and the entry window (FR-065).
    func logControlBlock(_ reference: String) throws -> LCBSettings {
        try requireConnected()
        var settings = LCBSettings(reference: reference)
        settings.logEna = boolValue(try read("\(reference).LogEna", fc: .lg))
        settings.logRef = textValue(try read("\(reference).LogRef", fc: .lg))
        settings.dataSet = textValue(try read("\(reference).DatSet", fc: .lg))
        settings.trgOps = trgOpsValue(try read("\(reference).TrgOps", fc: .lg))
        settings.intgPd = uint32Value(try read("\(reference).IntgPd", fc: .lg))
        settings.oldEntryTime = timeValue(try read("\(reference).OldEntrTm", fc: .lg))
        settings.newEntryTime = timeValue(try read("\(reference).NewEntrTm", fc: .lg))
        settings.oldEntry = dataValue(try read("\(reference).OldEntr", fc: .lg))
        settings.newEntry = dataValue(try read("\(reference).NewEntr", fc: .lg))
        return settings
    }

    /// Writes the attributes selected by `mask` (FR-065). Each attribute is
    /// its own MMS write. A server may reject LCB writes; the error is returned
    /// and earlier attributes in the mask may already have been written.
    func apply(_ settings: LCBSettings, mask: LCBMask) throws {
        let reference = settings.reference
        if mask.contains(.logEna), let logEna = settings.logEna {
            try write("\(reference).LogEna", fc: .lg, value: .boolean(logEna))
        }
        if mask.contains(.logRef), let logRef = settings.logRef {
            try write("\(reference).LogRef", fc: .lg, value: .visibleString(logRef))
        }
        if mask.contains(.dataSet), let dataSet = settings.dataSet {
            try write("\(reference).DatSet", fc: .lg, value: .visibleString(dataSet))
        }
        if mask.contains(.trgOps), let trgOps = settings.trgOps {
            try write("\(reference).TrgOps", fc: .lg, value: .bitString(trgOps.lcbBitString))
        }
        if mask.contains(.intgPd), let intgPd = settings.intgPd {
            try write("\(reference).IntgPd", fc: .lg, value: .uint(UInt64(intgPd)))
        }
    }

    /// One page of QueryLogByTime (FR-066). Times are UTC.
    func queryLogPage(reference: String, from start: Date, to end: Date) throws -> LogPage {
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        var moreFollows = false
        let list = reference.withCString { name in
            IedConnection_queryLogByTime(
                connection, &error, name,
                utcMilliseconds(start), utcMilliseconds(end), &moreFollows
            )
        }
        if error != CIEC61850.IED_ERROR_OK {
            destroyJournal(list)
            throw IECError.from(error)
        }
        return LogPage(entries: parseJournal(list), moreFollows: moreFollows)
    }

    /// One page of QueryLogAfter (FR-066).
    func queryLogPage(reference: String, after entryID: Data, time: Date) throws -> LogPage {
        guard !entryID.isEmpty else { throw IECError.invalidArgument }
        try requireConnected()
        let connection = try requireConnection()
        guard let entryValue = makeOctetString(entryID) else { throw IECError.invalidArgument }
        defer { MmsValue_delete(entryValue) }
        var error = CIEC61850.IED_ERROR_OK
        var moreFollows = false
        let list = reference.withCString { name in
            IedConnection_queryLogAfter(
                connection, &error, name, entryValue,
                utcMilliseconds(time), &moreFollows
            )
        }
        if error != CIEC61850.IED_ERROR_OK {
            destroyJournal(list)
            throw IECError.from(error)
        }
        return LogPage(entries: parseJournal(list), moreFollows: moreFollows)
    }

    /// QueryLogByTime, following `moreFollows` up to `maximumPages` (FR-066).
    func queryLog(reference: String, from start: Date, to end: Date, maximumPages: Int = 32) throws -> LogPage {
        var pages: [LogPage] = []
        let first = try queryLogPage(reference: reference, from: start, to: end)
        pages.append(first)
        var cursor = first.continuation
        var guardCount = 1
        while guardCount < max(maximumPages, 1), let current = cursor {
            let next = try queryLogPage(reference: reference, after: current.entryID, time: current.time.date)
            pages.append(next)
            cursor = next.continuation
            if cursor?.entryID == current.entryID { break }
            guardCount += 1
        }
        return LogJournalAssembly.merged(pages)
    }
}

// MARK: - Directory helpers

private extension IEDClient {
    func lnNames(_ lnReference: String, acsiClass: ACSIClass) throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = lnReference.withCString { ref in
            IedConnection_getLogicalNodeDirectory(connection, &error, ref, acsiClass)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }
}

private func boolValue(_ value: IECValue) -> Bool? {
    if case .boolean(let flag) = value { return flag }
    return nil
}

private func textValue(_ value: IECValue) -> String? {
    switch value {
    case .visibleString(let text), .mmsString(let text): return text
    default: return nil
    }
}

private func trgOpsValue(_ value: IECValue) -> TriggerOptions? {
    if case .bitString(let bits) = value { return TriggerOptions(lcbBits: bits) }
    return nil
}

private func uint32Value(_ value: IECValue) -> UInt32? {
    switch value {
    case .uint(let number): return UInt32(exactly: number)
    case .int(let number): return UInt32(exactly: number)
    default: return nil
    }
}

private func timeValue(_ value: IECValue) -> IECTimestamp? {
    switch value {
    case .binaryTime(let time), .utcTime(let time): return time
    default: return nil
    }
}

private func dataValue(_ value: IECValue) -> Data? {
    if case .octetString(let data) = value { return data }
    return nil
}

private func utcMilliseconds(_ date: Date) -> UInt64 {
    let milliseconds = date.timeIntervalSince1970 * 1000
    if milliseconds <= 0 { return 0 }
    if milliseconds >= Double(UInt64.max) { return UInt64.max }
    return UInt64(milliseconds)
}

private func makeOctetString(_ data: Data) -> OpaquePointer? {
    let value = MmsValue_newOctetString(Int32(data.count), Int32(max(data.count, 1)))
    data.withUnsafeBytes { raw in
        if let base = raw.bindMemory(to: UInt8.self).baseAddress {
            MmsValue_setOctetString(value, base, Int32(data.count))
        }
    }
    return value
}

// MARK: - Journal parsing

private let journalEntryDestroyer: LinkedListValueDeleteFunction = kujangDestroyJournalEntry

private func destroyJournal(_ list: LinkedList?) {
    guard let list else { return }
    LinkedList_destroyDeep(list, journalEntryDestroyer)
}

private func parseJournal(_ list: LinkedList?) -> [LogEntry] {
    guard let list else { return [] }
    defer { destroyJournal(list) }
    var entries: [LogEntry] = []
    var element = LinkedList_getNext(list)
    while let current = element {
        if let data = current.pointee.data {
            entries.append(decodeJournalEntry(data.assumingMemoryBound(to: sMmsJournalEntry.self)))
        }
        element = LinkedList_getNext(current)
    }
    return entries
}

private func decodeJournalEntry(_ entry: MmsJournalEntry) -> LogEntry {
    let entryID: Data
    if case .octetString(let data) = MMSValueCodec.decode(MmsJournalEntry_getEntryID(entry)) {
        entryID = data
    } else {
        entryID = Data()
    }
    let time: IECTimestamp
    switch MMSValueCodec.decode(MmsJournalEntry_getOccurenceTime(entry)) {
    case .binaryTime(let stamp), .utcTime(let stamp):
        time = stamp
    default:
        time = IECTimestamp(milliseconds: 0)
    }
    var raw: [(tag: String, value: IECValue)] = []
    if let variables = MmsJournalEntry_getJournalVariables(entry) {
        var element = LinkedList_getNext(variables)
        while let current = element {
            if let data = current.pointee.data {
                let variable = data.assumingMemoryBound(to: sMmsJournalVariable.self)
                let tag = MmsJournalVariable_getTag(variable).map { String(cString: $0) } ?? ""
                let value = MMSValueCodec.decode(MmsJournalVariable_getValue(variable))
                raw.append((tag, value))
            }
            element = LinkedList_getNext(current)
        }
    }
    return LogEntry(
        entryID: entryID,
        occurrenceTime: time,
        variables: LogJournalAssembly.variables(from: raw)
    )
}

@_cdecl("kujang_destroy_journal_entry")
func kujangDestroyJournalEntry(_ value: UnsafeMutableRawPointer?) {
    guard let value else { return }
    MmsJournalEntry_destroy(value.assumingMemoryBound(to: sMmsJournalEntry.self))
}
