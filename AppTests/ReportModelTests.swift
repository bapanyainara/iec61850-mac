// ReportModelTests.swift — pure unit tests against IEC61850Kit model types
// (no server): TriggerOptions / OptionalFields display-order coverage, RCBMask
// raw-bit uniqueness, ReasonForInclusion labels, and a CSV roundtrip for
// report-shaped rows through CSVWriter (TC-EXP-02, FR-115).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import XCTest
import IEC61850Kit


final class ReportModelTests: XCTestCase {
    func testTriggerOptionsDisplayOrder() {
        let order = TriggerOptions.displayOrder
        XCTAssertEqual(order.count, 5, "dchg, qchg, dupd, period, GI")

        var seenFlags = Set<Int>()
        var seenCodes = Set<String>()
        for (flag, code, label) in order {
            XCTAssertGreaterThan(flag.rawValue, 0)
            XCTAssertEqual(flag.rawValue & (flag.rawValue - 1), 0, "\(code) must be a single bit")
            XCTAssertTrue(seenFlags.insert(flag.rawValue).inserted, "duplicate flag bit for \(code)")
            XCTAssertFalse(code.isEmpty)
            XCTAssertFalse(label.isEmpty)
            XCTAssertTrue(seenCodes.insert(code).inserted, "duplicate code \(code)")
        }
        XCTAssertEqual(order.map { $0.1 }, ["dchg", "qchg", "dupd", "period", "GI"])
        let allTriggerFlags = order.map { $0.0 }.reduce(TriggerOptions()) { $0.union($1) }
        XCTAssertTrue(TriggerOptions.all.isSuperset(of: allTriggerFlags))
    }

    func testOptionalFieldsDisplayOrder() {
        let order = OptionalFields.displayOrder
        XCTAssertEqual(order.count, 8)

        var seenFlags = Set<Int>()
        var seenCodes = Set<String>()
        for (flag, code, label) in order {
            XCTAssertGreaterThan(flag.rawValue, 0)
            XCTAssertEqual(flag.rawValue & (flag.rawValue - 1), 0, "\(code) must be a single bit")
            XCTAssertTrue(seenFlags.insert(flag.rawValue).inserted, "duplicate flag bit for \(code)")
            XCTAssertFalse(code.isEmpty)
            XCTAssertFalse(label.isEmpty)
            XCTAssertTrue(seenCodes.insert(code).inserted, "duplicate code \(code)")
        }
        XCTAssertEqual(
            order.map { $0.1 },
            ["seq-num", "time-stamp", "reason", "data-set", "data-ref", "buf-ovfl", "entryID", "conf-rev"]
        )
        let allOptionalFlags = order.map { $0.0 }.reduce(OptionalFields()) { $0.union($1) }
        XCTAssertTrue(OptionalFields.all.isSuperset(of: allOptionalFlags))
    }

    func testRCBMaskRawBitsUnique() {
        let masks: [RCBMask] = [
            .rptID, .rptEna, .resv, .dataSet, .optFlds, .bufTm,
            .trgOps, .intgPd, .gi, .purgeBuf, .resvTms, .entryID,
        ]
        XCTAssertEqual(masks.count, 12)

        var seen = Set<Int>()
        for mask in masks {
            XCTAssertGreaterThan(mask.rawValue, 0)
            XCTAssertEqual(mask.rawValue & (mask.rawValue - 1), 0, "mask \(mask.rawValue) must be a single bit")
            XCTAssertTrue(seen.insert(mask.rawValue).inserted, "duplicate RCBMask bit \(mask.rawValue)")
        }
    }

    func testReasonForInclusionLabels() {
        let cases = ReasonForInclusion.allCases
        XCTAssertFalse(cases.isEmpty)

        var seenRaw = Set<String>()
        for reason in cases {
            XCTAssertFalse(reason.label.isEmpty, "\(reason.rawValue) needs a label")
            XCTAssertFalse(reason.rawValue.isEmpty)
            XCTAssertTrue(seenRaw.insert(reason.rawValue).inserted, "duplicate raw value \(reason.rawValue)")
        }
        XCTAssertEqual(ReasonForInclusion.dataChange.rawValue, "dchg")
        XCTAssertEqual(ReasonForInclusion.qualityChange.rawValue, "qchg")
        XCTAssertEqual(ReasonForInclusion.dataUpdate.rawValue, "dupd")
        XCTAssertEqual(ReasonForInclusion.integrity.rawValue, "period")
        XCTAssertEqual(ReasonForInclusion.generalInterrogation.rawValue, "GI")
        XCTAssertEqual(ReasonForInclusion.dataChange.label, "Data change")
    }

    func testReportCSVRoundtrip() {
        // TC-EXP-02: header row, one row per member per report, RFC 4180
        // quoting and escaping survive a full roundtrip.
        let header = ["arrival", "rptid", "seqnum", "reference", "value", "reason"]
        let rows: [[String]] = [
            ["2026-11-30T04:00:00.123Z", "EventsRpt", "1", "simpleIOGenericIO/GGIO1.SPCSO1.stVal", "true", "dchg"],
            ["2026-11-30T04:00:00.123Z", "EventsRpt", "1", "simpleIOGenericIO/GGIO1.AnIn1.mag.f", "3,5", "period"],
            ["2026-11-30T04:00:01.000Z", "EventsRpt", "2", "simpleIOGenericIO/GGIO1.AnIn1.mag.f", "1e-3", "qchg"],
            ["2026-11-30T04:00:02.500Z", "EventsRpt", "3", "simpleIOGenericIO/GGIO1.Alm1", "say \"hi\", now", ""],
        ]
        let data = CSVWriter.data(header: header, rows: rows)
        let text = String(decoding: data, as: UTF8.self)

        XCTAssertTrue(text.hasPrefix("arrival,rptid,seqnum,reference,value,reason\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n"))
        XCTAssertTrue(text.contains("\"3,5\""), "comma-containing cells must be quoted")
        XCTAssertTrue(text.contains("\"say \"\"hi\"\", now\""), "embedded quotes must be escaped")

        let parsed = Self.parseCSV(text)
        XCTAssertEqual(parsed.count, rows.count + 1, "header + one line per row")
        XCTAssertEqual(parsed[0], header)
        for (index, row) in rows.enumerated() {
            XCTAssertEqual(parsed[index + 1], row, "row \(index) must survive the roundtrip")
        }
    }

    /// Minimal RFC 4180 parser (quoted cells, escaped quotes, embedded
    /// line breaks) used only to verify the CSV roundtrip. Works on Unicode
    /// scalars: Swift grapheme clustering joins "\r\n" into a single
    /// Character, which would defeat Character-level parsing.
    private static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let scalars = Array(text.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if inQuotes {
                if scalar == "\"" {
                    if index + 1 < scalars.count, scalars[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
            } else {
                switch scalar {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(field)
                    field = ""
                case "\r":
                    break
                case "\n":
                    row.append(field)
                    field = ""
                    rows.append(row)
                    row = []
                default:
                    field.unicodeScalars.append(scalar)
                }
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }
}
