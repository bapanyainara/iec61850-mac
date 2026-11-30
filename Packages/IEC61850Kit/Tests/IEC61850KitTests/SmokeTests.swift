// Smoke test: verifies the CIEC61850 XCFramework links and its version
// string is readable (FR-122, TC-LIC-01).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import IEC61850Kit

@Suite("IEC61850Kit smoke")
struct SmokeTests {
    @Test("libiec61850 links and reports a version")
    func versionString() {
        let version = libIEC61850Version
        #expect(!version.isEmpty)
        #expect(version.contains("1.6.2"), "expected 1.6.2.x, got \(version)")
    }
}
