// CSVWriter.swift — RFC 4180 CSV export (FR-115, TC-EXP-01/02).
// UTF-8, comma-separated, quotes when needed, ISO 8601 UTC timestamps
// with milliseconds, "." decimal separator.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import IEC61850Kit

public enum CSVWriter {
    /// Quotes a field per RFC 4180 (only when it contains a delimiter,
    /// quotes or line breaks).
    public static func quote(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    /// Builds CSV data from a header and rows. All cells are quoted/escaped.
    public static func data(header: [String], rows: [[String]]) -> Data {
        var lines: [String] = [header.map(quote).joined(separator: ",")]
        for row in rows {
            lines.append(row.map(quote).joined(separator: ","))
        }
        lines.append("") // trailing newline
        let text = lines.joined(separator: "\r\n")
        return Data(text.utf8)
    }

    /// Value formatted for CSV: locale-independent with "." decimals.
    public static func cell(_ value: IECValue) -> String {
        value.displayString
    }
}
