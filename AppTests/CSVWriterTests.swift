// CSVWriterTests.swift — TC-EXP-01: RFC 4180 quoting, header row, stable
// output (FR-115, NFR-L10N-03).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import XCTest


final class CSVWriterTests: XCTestCase {
    func testHeaderAndPlainCells() {
        let data = CSVWriter.data(
            header: ["timestamp", "value"],
            rows: [["2026-11-30T00:00:00.000Z", "3.5"]]
        )
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("timestamp,value\r\n2026-11-30T00:00:00.000Z,3.5\r\n"))
    }

    func testRFC4180Quoting() {
        let data = CSVWriter.data(
            header: ["a"],
            rows: [["comma, in cell"], ["quote \" inside"], ["line\nbreak"]]
        )
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"comma, in cell\""))
        XCTAssertTrue(text.contains("\"quote \"\" inside\""))
        XCTAssertTrue(text.contains("\"line\nbreak\""))
    }

    func testQuoteOnlyWhenNeeded() {
        XCTAssertEqual(CSVWriter.quote("plain"), "plain")
        XCTAssertEqual(CSVWriter.quote("a,b"), "\"a,b\"")
        XCTAssertEqual(CSVWriter.quote("a\"b"), "\"a\"\"b\"")
    }
}

final class StaleDetectorTests: XCTestCase {
    func testStaleAfterThreeIntervals() {
        let now = Date()
        let fresh = StaleDetector.isStale(lastSuccess: now.addingTimeInterval(-2.9), interval: 1, now: now)
        XCTAssertFalse(fresh, "2.9 s since last success must not be stale at 1 s interval")
        let stale = StaleDetector.isStale(lastSuccess: now.addingTimeInterval(-3.1), interval: 1, now: now)
        XCTAssertTrue(stale, "3.1 s since last success must be stale at 1 s interval")
    }

    func testNeverReadIsStale() {
        XCTAssertTrue(StaleDetector.isStale(lastSuccess: nil, interval: 1))
    }

    func testCustomInterval() {
        let now = Date()
        XCTAssertTrue(
            StaleDetector.isStale(lastSuccess: now.addingTimeInterval(-31), interval: 10, now: now)
        )
        XCTAssertFalse(
            StaleDetector.isStale(lastSuccess: now.addingTimeInterval(-29), interval: 10, now: now)
        )
    }
}
