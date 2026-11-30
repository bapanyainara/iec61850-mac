// ActivityLogView.swift — per-session activity log panel (FR-116): timestamp,
// level chip (info=lavender, success=good, warning=warning, error=alarm),
// service, object reference, message and duration. Clearable and exportable
// to CSV (FR-115) through the panel button or the Data menu, which posts
// .kujangExportActivityCSV. The visibility toggle lives on ActivityLog
// (session.activity.isVisible) for the session-window integration.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IEC61850Kit

struct ActivityLogView: View {
    let activity: ActivityLog

    @State private var exporting = false

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Activity")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                Text("\(activity.entries.count) entries")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
                Spacer()
                Button {
                    activity.isVisible = false
                } label: {
                    Label("Hide", systemImage: "eye.slash")
                }
                .help("Hide the activity panel")
                .accessibilityLabel("Hide activity panel")
                Button {
                    activity.clear()
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(activity.entries.isEmpty)
                .help("Clear all activity entries")
                Button {
                    exportCSV()
                } label: {
                    Label("Export CSV…", systemImage: "square.and.arrow.up")
                }
                .disabled(activity.entries.isEmpty || exporting)
                .help("Export the activity log to CSV")
            }
            .padding(8)
            Divider()
            if activity.entries.isEmpty {
                EmptyStateView(
                    title: "No activity yet",
                    detail: "MMS requests, report subscriptions and control operations will appear here.",
                    systemImage: "list.bullet.rectangle"
                )
            } else {
                Table(activity.entries) {
                    TableColumn("Time") { entry in
                        Text(Self.timeFormatter.string(from: entry.timestamp))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                            .help(ISO8601DateFormatter.millisecondsFormatter.string(from: entry.timestamp) + " UTC")
                    }
                    .width(92)
                    TableColumn("Level") { entry in
                        levelChip(entry.level)
                    }
                    .width(96)
                    TableColumn("Service") { entry in
                        Text(entry.service)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                    }
                    .width(130)
                    TableColumn("Object") { entry in
                        Text(entry.objectReference ?? "—")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(entry.objectReference ?? "")
                    }
                    .width(230)
                    TableColumn("Message") { entry in
                        Text(entry.message)
                            .font(.caption)
                            .foregroundStyle(Color.naraTextPrimary)
                            .lineLimit(2)
                            .textSelection(.enabled)
                    }
                    TableColumn("Duration") { entry in
                        Text(entry.durationMs.map { String(format: "%.1f ms", $0) } ?? "—")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(80)
                }
            }
        }
        .background(Color.naraSunken)
        .onReceive(NotificationCenter.default.publisher(for: .kujangExportActivityCSV)) { _ in
            exportCSV()
        }
    }

    private func levelChip(_ level: ActivityEntry.Level) -> some View {
        switch level {
        case .info:
            StatusChip(label: "Info", systemImage: "info.circle.fill", kind: .lavender)
        case .success:
            StatusChip(label: "Success", systemImage: "checkmark.circle.fill", kind: .good)
        case .warning:
            StatusChip(label: "Warning", systemImage: "exclamationmark.triangle.fill", kind: .warning)
        case .error:
            StatusChip(label: "Error", systemImage: "xmark.octagon.fill", kind: .alarm)
        }
    }

    private func exportCSV() {
        guard !activity.entries.isEmpty, !exporting else { return }
        exporting = true
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "activity.csv"
        panel.begin { response in
            exporting = false
            guard response == .OK, let url = panel.url else { return }
            try? activity.csvData().write(to: url)
        }
    }
}
