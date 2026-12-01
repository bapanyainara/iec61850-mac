// TLSLogRedactor.swift — strip key material from TLS event text before it
// reaches the activity log, os.Logger, or CSV (FR-111, FR-112, NFR-SEC-04).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public enum TLSLogRedactor {
    /// Replaces PEM blocks and any line that names a private key.
    public static func redact(_ message: String) -> String {
        var text = message
        if let expression = try? NSRegularExpression(
            pattern: "-----BEGIN [^-]+-----.*?-----END [^-]+-----",
            options: [.dotMatchesLineSeparators]
        ) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = expression.stringByReplacingMatches(
                in: text, options: [], range: range, withTemplate: "[redacted]"
            )
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let folded = line.uppercased()
            if folded.contains("PRIVATE KEY") || folded.contains("BEGIN RSA") {
                return "[redacted]"
            }
            return String(line)
        }
        return lines.joined(separator: "\n")
    }
}
