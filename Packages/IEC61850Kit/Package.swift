// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import PackageDescription

let package = Package(
    name: "IEC61850Kit",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "IEC61850Kit", targets: ["IEC61850Kit"])
    ],
    targets: [
        // libiec61850 v1.6.2.1 (MZ Automation GmbH, GPLv3) built into a
        // universal static XCFramework by scripts/build-libiec61850.sh.
        .binaryTarget(
            name: "CIEC61850Binary",
            path: "../../Frameworks/CIEC61850.xcframework"
        ),
        // C-interop shim: @_cdecl trampolines for libiec61850 callbacks and
        // helpers used by IEC61850Kit. See ADR-009 in docs/SAD.md.
        .target(
            name: "CIEC61850Shim",
            dependencies: ["CIEC61850Binary"],
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .target(
            name: "IEC61850Kit",
            dependencies: ["CIEC61850Shim"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .unsafeFlags(["-Xfrontend", "-strict-concurrency=complete"])
            ]
        ),
        .testTarget(
            name: "IEC61850KitTests",
            dependencies: ["IEC61850Kit"]
        )
    ]
)
