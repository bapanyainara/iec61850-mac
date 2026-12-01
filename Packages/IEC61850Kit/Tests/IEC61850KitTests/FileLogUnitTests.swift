// FileLogUnitTests.swift — pure Swift pieces of file paging, journal assembly
// and log CSV rows (FR-060, FR-066, FR-115). No IED required.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("File and log models")
struct FileLogUnitTests {
    @Test("directory cursor continues only when moreFollows is set")
    func directoryCursor() {
        let page = FileDirectoryPage(
            entries: [FileEntry(name: "a.txt", size: 1, lastModified: IECTimestamp(milliseconds: 0))],
            moreFollows: true
        )
        #expect(FileDirectoryCursor.continueAfter(page) == "a.txt")
        let done = FileDirectoryPage(entries: page.entries, moreFollows: false)
        #expect(FileDirectoryCursor.continueAfter(done) == nil)
        let empty = FileDirectoryPage(entries: [], moreFollows: true)
        #expect(FileDirectoryCursor.continueAfter(empty) == nil)
    }

    @Test("LCB TrgOps bits round-trip (bit 1 dchg, bit 2 qchg)")
    func trgOpsBits() {
        let options: TriggerOptions = [.dataChanged, .qualityChanged]
        let bits = options.lcbBitString
        #expect(bits.bitCount == 6)
        #expect(bits.bit(0) == false)
        #expect(bits.bit(1) == true)
        #expect(bits.bit(2) == true)
        #expect(bits.bit(3) == false)
        #expect(TriggerOptions(lcbBits: bits) == options)
    }

    @Test("ReasonCode is attached to the preceding journal variable")
    func journalAssembly() {
        let reason = IECValue.bitString(BitString(bits: [true, false, false, false, false, false, false]))
        let variables = LogJournalAssembly.variables(from: [
            ("GGIO1$ST$SPCSO1$stVal", .int(123)),
            (LogJournalAssembly.reasonCodeTag, reason),
            ("GGIO1$ST$SPCSO1$t", .visibleString("t")),
        ])
        #expect(variables.count == 2)
        #expect(variables[0].tag == "GGIO1$ST$SPCSO1$stVal")
        #expect(variables[0].value == .int(123))
        #expect(variables[0].reasons == [.dataChange])
        #expect(variables[1].reasons.isEmpty)
    }

    @Test("log reference query form uses a dollar before the log name")
    func queryForm() {
        #expect(LogReference.queryForm("simpleIOGenericIO/LLN0$EventLog") == "simpleIOGenericIO/LLN0$EventLog")
        #expect(LogReference.queryForm("simpleIOGenericIO/LLN0.EventLog") == "simpleIOGenericIO/LLN0$EventLog")
    }

    @Test("entry id hex round-trip")
    func entryIDHex() {
        let data = Data([0x00, 0x01, 0x0A, 0xFF])
        #expect(LogEntryID.hex(data) == "00010AFF")
        #expect(LogEntryID.parse("00010aff") == data)
        #expect(LogEntryID.parse("00 01") == Data([0x00, 0x01]))
        #expect(LogEntryID.parse("zz") == nil)
    }

    @Test("log CSV rows keep ISO time, reason and quoting inputs")
    func csvRows() {
        let entry = LogEntry(
            entryID: Data([0x0A]),
            occurrenceTime: IECTimestamp(milliseconds: 1_700_000_000_000),
            variables: [
                LogVariable(tag: "a,b", value: .visibleString("q\"q"), reasons: [.dataChange]),
            ]
        )
        let page = LogPage(entries: [entry], moreFollows: false)
        let rows = page.csvRows()
        #expect(LogPage.csvHeader == ["entry_id", "timestamp", "variable", "value", "reason"])
        #expect(rows.count == 1)
        #expect(rows[0][0] == "0A")
        #expect(rows[0][1].contains("T"))
        #expect(rows[0][1].hasSuffix("Z"))
        #expect(rows[0][2] == "a,b")
        #expect(rows[0][3] == "q\"q")
        #expect(rows[0][4] == "dchg")
        let merged = LogJournalAssembly.merged([
            LogPage(entries: [entry], moreFollows: true),
            LogPage(entries: [], moreFollows: false),
        ])
        #expect(merged.entries.count == 1)
        #expect(merged.moreFollows == false)
    }
}
