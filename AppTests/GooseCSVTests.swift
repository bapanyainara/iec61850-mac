// GooseCSVTests.swift — TC-GOOSE-07: GOOSE event CSV is RFC 4180 via CSVWriter
// (FR-075, FR-115).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import XCTest
import IEC61850Kit

final class GooseCSVTests: XCTestCase {
    func testQuotesGoCbRefAndUsesCRLF() {
        let frame = GooseFrame(
            sourceMAC: MACAddress(bytes: [0, 0, 0, 0, 0, 1]),
            destinationMAC: MACAddress(bytes: [1, 0x0C, 0xCD, 1, 0, 1]),
            appID: 1000,
            vlanID: nil,
            vlanPriority: nil,
            goCbRef: "LD/LN$GO$gcb,1",
            goID: "events",
            dataSetRef: "LD/LN$Events",
            confRev: 1,
            stNum: 1,
            sqNum: 0,
            timeAllowedToLiveMs: 500,
            timestampMs: 0,
            test: false,
            needsCommission: false,
            isValid: true,
            parseError: .none,
            values: [.boolean(true)],
            arrivedAt: Date(timeIntervalSince1970: 0)
        )
        let event = GooseEvent(kind: .talExpired, at: frame.arrivedAt, frame: frame)
        let data = CSVWriter.data(header: GooseCSV.header, rows: GooseCSV.rows([event]))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\r\n"))
        XCTAssertTrue(text.contains("\"LD/LN$GO$gcb,1\""))
        XCTAssertTrue(text.hasPrefix("timestamp,kind,appID,gocbRef,"))
        XCTAssertTrue(text.contains("talExpired"))
        XCTAssertTrue(text.contains("0x03E8"))
    }
}
