// ProtocolChip.swift — protocol chips per UI-UX-SPEC §2.1/§2.4: a small
// filled dot in the protocol `.mid` color plus the protocol label on the
// matching `.fill` (MMS sky, GOOSE peach, Sampled Values teal, Report
// butter). Color is never the only signal: every chip carries text and an
// SF Symbol (NFR-ACC-02).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI

/// Protocol identity for chips (UI-UX-SPEC §2.1).
enum SessionProtocol: String, CaseIterable, Sendable {
    case mms = "MMS"
    case report = "Report"
    case goose = "GOOSE"
    case sv = "SV"

    var chipKind: StatusChip.Kind {
        switch self {
        case .mms: .mms
        case .report: .report
        case .goose: .goose
        case .sv: .sv
        }
    }

    var systemImage: String {
        switch self {
        case .mms: "bolt"
        case .report: "arrow.up.doc"
        case .goose: "bolt.fill"
        case .sv: "waveform"
        }
    }
}

/// Small protocol chip: `.mid` dot + protocol label (UI-UX-SPEC §2.4).
struct ProtocolChip: View {
    var proto: SessionProtocol

    var body: some View {
        StatusChip(
            label: proto.rawValue,
            systemImage: proto.systemImage,
            kind: proto.chipKind
        )
    }
}
