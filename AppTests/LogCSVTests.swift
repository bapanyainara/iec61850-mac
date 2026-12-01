// LogCSVTests.swift — log query CSV is RFC 4180 with ISO 8601 timestamps
// (FR-115, FR-066, NFR-L10N-03).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import XCTest
import IEC61850Kit

final class LogCSVTests: XCTestCase {
    func testLogQueryCSV() {
        let entry = LogEntry(
            entryID: Data([0x01, 0x02]),
            occurrenceTime: IECTimestamp(milliseconds: 1_700_000_000_000),
            variables: [
                LogVariable(
                    tag: "note, with comma",
                    value: .visibleString("a\"b"),
                    reasons: [.dataChange]
                ),
            ]
        )
        let page = LogPage(entries: [entry], moreFollows: false)
        let data = CSVWriter.data(header: LogPage.csvHeader, rows: page.csvRows())
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("entry_id,timestamp,variable,value,reason\r\n"))
        XCTAssertTrue(text.contains("0102,"))
        XCTAssertTrue(text.contains("T"))
        XCTAssertTrue(text.contains("Z"))
        XCTAssertTrue(text.contains("\"note, with comma\""))
        XCTAssertTrue(text.contains("\"a\"\"b\""))
        XCTAssertTrue(text.contains("dchg"))
    }
}
