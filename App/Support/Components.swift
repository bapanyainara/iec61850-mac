// Components.swift — shared Nara Pastel UI building blocks: status chips,
// banners, FC tags, value text (UI-UX-SPEC §2, §5). Color is never the only
// signal: every chip carries text and an SF Symbol (NFR-ACC-02).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

// MARK: - Status chip

/// Semantic status chip: `.fill` background, `.ink` label, `.mid` dot
/// (UI-UX-SPEC §2.1).
struct StatusChip: View {
    enum Kind {
        case good, warning, alarm, offline, invalid, selected
        case mms, goose, sv, report, lavender

        var fill: Color {
            switch self {
            case .good: .naraGoodFill
            case .warning: .naraWarningFill
            case .alarm: .naraAlarmFill
            case .offline: .naraOfflineFill
            case .invalid: .naraInvalidFill
            case .selected: .naraSelectedFill
            case .mms: .naraMmsFill
            case .goose: .naraGooseFill
            case .sv: .naraSvFill
            case .report: .naraReportFill
            case .lavender: .naraLavenderFill
            }
        }

        var ink: Color {
            switch self {
            case .good: .naraGoodInk
            case .warning: .naraWarningInk
            case .alarm: .naraAlarmInk
            case .offline: .naraOfflineInk
            case .invalid: .naraInvalidInk
            case .selected: .naraSelectedInk
            case .mms: .naraMmsInk
            case .goose: .naraGooseInk
            case .sv: .naraSvInk
            case .report: .naraReportInk
            case .lavender: .naraLavenderInk
            }
        }

        var mid: Color {
            switch self {
            case .good: .naraGoodMid
            case .warning: .naraWarningMid
            case .alarm: .naraAlarmMid
            case .offline: .naraOfflineMid
            case .invalid: .naraInvalidMid
            case .selected: .naraSelectedMid
            case .mms: .naraMmsMid
            case .goose: .naraGooseMid
            case .sv: .naraSvMid
            case .report: .naraReportMid
            case .lavender: .naraLavenderMid
            }
        }
    }

    var label: String
    var systemImage: String
    var kind: Kind

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(kind.mid)
                .frame(width: 6, height: 6)
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .semibold))
            Text(label)
                .font(.caption)
        }
        .foregroundStyle(kind.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(kind.fill, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label)")
    }
}

// MARK: - Connection state → chip

extension ConnectionState {
    /// Nara Pastel status mapping for connection state (FR-004, F-20).
    var chipKind: StatusChip.Kind {
        switch self {
        case .connected: .good
        case .connecting, .closing: .warning
        case .lost: .offline
        case .closed: .offline
        }
    }

    var chipLabel: String {
        switch self {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .closing: "Closing"
        case .lost: "Connection lost"
        case .closed: "Disconnected"
        }
    }

    var chipSymbol: String {
        switch self {
        case .connected: "checkmark.circle.fill"
        case .connecting: "hourglass"
        case .closing: "hourglass"
        case .lost: "wifi.slash"
        case .closed: "wifi.slash"
        }
    }
}

// MARK: - Quality chip

extension QualityValue {
    var chipKind: StatusChip.Kind {
        if isGood { return .good }
        if validity == .invalid { return .invalid }
        return .warning
    }

    var chipLabel: String {
        switch validity {
        case .good: isGood ? "Good" : "Good · flags"
        case .invalid: "Invalid"
        case .questionable: "Questionable"
        case .reserved: "Reserved"
        }
    }

    var chipSymbol: String {
        switch validity {
        case .good: isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
        case .invalid: "questionmark.diamond.fill"
        case .questionable: "exclamationmark.triangle.fill"
        case .reserved: "questionmark.diamond.fill"
        }
    }
}

// MARK: - FC tag

/// Monospace functional-constraint tag (UI-UX-SPEC §4.3).
struct FCTag: View {
    var fc: FunctionalConstraint?

    var body: some View {
        Text(fc?.rawValue ?? "—")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color.naraTextSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Color.naraRowAlt, in: RoundedRectangle(cornerRadius: 4))
            .help(fc?.explanation ?? "")
            .accessibilityLabel("FC \(fc?.rawValue ?? "none")")
    }
}

// MARK: - Value text

/// Monospace value cell with right alignment for numbers (UI-UX-SPEC §2.2).
struct ValueText: View {
    var value: IECValue?

    var body: some View {
        Text(value?.displayString ?? "—")
            .font(.system(size: 12, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: value?.isNumeric == true ? .trailing : .leading)
            .lineLimit(2)
            .truncationMode(.middle)
            .foregroundStyle(value == nil ? Color.naraTextTertiary : Color.naraTextPrimary)
    }
}

// MARK: - Banner

/// Full-width banner under the toolbar (UI-UX-SPEC §5).
struct Banner: View {
    var kind: StatusChip.Kind
    var message: String
    var systemImage: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
            Text(message)
                .font(.callout)
            Spacer()
        }
        .foregroundStyle(kind.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(kind.fill)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    var title: String
    var detail: String?
    var systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 34))
                .foregroundStyle(Color.naraTextTertiary)
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.naraBase)
    }
}

// MARK: - Monospace reference with copy button (FR-016)

struct CopyableReference: View {
    var text: String

    @State private var copied = false

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .truncationMode(.middle)
                .lineLimit(1)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    copied = false
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10))
            }
            .buttonStyle(.borderless)
            .help("Copy object reference")
            .accessibilityLabel("Copy object reference")
        }
    }
}
