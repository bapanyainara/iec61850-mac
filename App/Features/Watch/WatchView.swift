// WatchView.swift — watch list (FR-024 – FR-026, UI-UX-SPEC §4.4): Table
// with source dot (MMS poll / report), monospace name, value, quality chip
// (or "Stale" offline chip), timestamp, per-row interval (0.1…60 s) and
// protocol chip; zebra rows; header bar with poll pause/resume and CSV
// export. The Data-menu notification .kujangExportWatchCSV is observed once
// by SessionWindowView (always in the hierarchy) and routed to the shared
// exporter below.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IEC61850Kit

struct WatchView: View {
    let session: SessionViewModel

    @State private var exportError: String?

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            if session.watchEntries.isEmpty {
                EmptyStateView(
                    title: "Watch list is empty",
                    detail: "Select a data attribute in the browser and press ⌘D to pin it here.",
                    systemImage: "eye"
                )
            } else {
                Table(rows) {
                    TableColumn("") { row in
                        zebraCell(row) {
                            sourceDot(row.entry)
                                .frame(width: 20)
                                .accessibilityLabel(sourceLabel(row.entry))
                        }
                    }
                    .width(26)
                    TableColumn("Name") { row in
                        zebraCell(row) {
                            Text(row.entry.name)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(staleTint(row.entry))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help("\(row.entry.reference) — \(sourceLabel(row.entry))")
                        }
                    }
                    TableColumn("Value") { row in
                        zebraCell(row) {
                            ValueText(value: row.entry.value)
                        }
                    }
                    TableColumn("Quality") { row in
                        zebraCell(row) {
                            qualityCell(row.entry)
                        }
                    }
                    .width(120)
                    TableColumn("Timestamp") { row in
                        zebraCell(row) {
                            Text(row.entry.timestamp?.description ?? "—")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(
                                    row.entry.isStale ? Color.naraTextTertiary : Color.naraTextSecondary
                                )
                                .lineLimit(1)
                                .help(row.entry.timestamp.map { "Timestamp (UTC): \($0.description)" } ?? "")
                        }
                    }
                    .width(170)
                    TableColumn("Interval") { row in
                        zebraCell(row) {
                            intervalCell(row.entry)
                        }
                    }
                    .width(150)
                    TableColumn("Protocol") { row in
                        zebraCell(row) {
                            ProtocolChip(proto: row.entry.source == .poll ? .mms : .report)
                        }
                    }
                    .width(88)
                }
            }
        }
        .background(Color.naraBase)
    }

    // MARK: - Rows

    private struct WatchRow: Identifiable {
        let index: Int
        let entry: WatchEntry
        var id: WatchEntry.ID { entry.id }
    }

    private var rows: [WatchRow] {
        session.watchEntries.enumerated().map {
            WatchRow(index: $0.offset, entry: $0.element)
        }
    }

    /// Zebra cell: `naraRowAlt` on odd rows; removal lives in the row's
    /// context menu (UI-UX-SPEC §4.4).
    @ViewBuilder
    private func zebraCell<Content: View>(
        _ row: WatchRow,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(row.index.isMultiple(of: 2) ? Color.naraBase : Color.naraRowAlt)
            .contentShape(Rectangle())
            .contextMenu {
                Button("Remove from Watch") {
                    session.removeFromWatch(row.entry)
                }
                .accessibilityLabel("Remove \(row.entry.name) from the watch list")
            }
    }

    private func staleTint(_ entry: WatchEntry) -> Color {
        entry.isStale ? Color.naraTextTertiary : Color.naraTextPrimary
    }

    private func sourceDot(_ entry: WatchEntry) -> some View {
        Circle()
            .fill(entry.source == .poll ? Color.naraMmsMid : Color.naraReportMid)
            .frame(width: 7, height: 7)
    }

    private func sourceLabel(_ entry: WatchEntry) -> String {
        if entry.source == .report { return "Source: report" }
        if entry.polledAsDataSet { return "Source: dataset poll" }
        return "Source: MMS polling"
    }

    @ViewBuilder
    private func qualityCell(_ entry: WatchEntry) -> some View {
        Group {
            if entry.isStale {
                StatusChip(label: "Stale", systemImage: "wifi.slash", kind: .offline)
            } else if let quality = entry.quality {
                StatusChip(label: quality.chipLabel, systemImage: quality.chipSymbol, kind: quality.chipKind)
            } else {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
        }
        .help(entry.lastError.map { "Last error: \($0)" } ?? "")
    }

    private func intervalCell(_ entry: WatchEntry) -> some View {
        HStack(spacing: 4) {
            TextField("Interval", value: intervalBinding(entry), format: .number.precision(.fractionLength(1)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 44)
                .accessibilityLabel("Poll interval for \(entry.name) in seconds")
            Stepper("Interval", value: intervalBinding(entry), in: 0.1...60, step: 0.1)
                .labelsHidden()
                .controlSize(.small)
            Text("s")
                .font(.caption)
                .foregroundStyle(Color.naraTextTertiary)
        }
    }

    /// Clamped to FR-024's 0.1…60 s range.
    private func intervalBinding(_ entry: WatchEntry) -> Binding<Double> {
        Binding(
            get: { entry.interval },
            set: { entry.interval = min(max($0, 0.1), 60) }
        )
    }

    // MARK: - Header bar

    private var headerBar: some View {
        HStack(spacing: 10) {
            Button {
                if session.isPolling {
                    session.stopPolling()
                } else {
                    session.startPolling()
                }
            } label: {
                Label(session.isPolling ? "Pause" : "Resume", systemImage: session.isPolling ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.bordered)
            .help(session.isPolling ? "Pause polling (FR-024)" : "Resume polling (FR-024)")
            .accessibilityLabel(session.isPolling ? "Pause polling" : "Resume polling")

            Text("\(session.watchEntries.count) pinned")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)

            Toggle("Poll as dataset", isOn: Binding(
                get: { session.pollAsDataSet },
                set: { session.setPollAsDataSet($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .help("Read watched members of the same dataset in one MMS request (FR-025)")
            .accessibilityLabel("Poll as dataset")

            if let exportError {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.naraAlarmMid)
                    Text(exportError)
                        .foregroundStyle(Color.naraAlarmInk)
                }
                .font(.caption)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Export failed: \(exportError)")
            }

            Spacer()

            Button {
                exportWatchCSV()
            } label: {
                Label("Export CSV…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .help("Export the watch list as CSV")
            .accessibilityLabel("Export watch list as CSV")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.naraSunken)
    }

    private func exportWatchCSV() {
        exportError = nil
        WatchCSVExporter.presentSavePanel(for: session) { error in
            exportError = error
        }
    }
}

// MARK: - Shared CSV export (FR-115)

/// Shared watch-list CSV export (UI-UX-SPEC §4.4): ISO 8601 UTC timestamps
/// with milliseconds, RFC 4180 quoting via CSVWriter. Used by the WatchView
/// button and by the Data-menu notification handled in SessionWindowView.
@MainActor
enum WatchCSVExporter {
    static func csvData(for session: SessionViewModel) -> Data {
        CSVWriter.data(
            header: ["timestamp", "reference", "fc", "value", "quality", "source"],
            rows: session.watchEntries.map { entry in
                [
                    timestampCell(entry),
                    entry.reference,
                    entry.functionalConstraint.rawValue,
                    entry.value?.displayString ?? "",
                    entry.quality?.summary ?? "",
                    entry.source == .poll ? "poll" : "report",
                ]
            }
        )
    }

    private static func timestampCell(_ entry: WatchEntry) -> String {
        let date = entry.timestamp?.date ?? entry.lastSuccess
        guard let date else { return "" }
        return ISO8601DateFormatter.millisecondsFormatter.string(from: date)
    }

    /// Presents the save panel; `completion` receives the error message on
    /// failure and `nil` on success.
    static func presentSavePanel(
        for session: SessionViewModel,
        completion: ((String?) -> Void)? = nil
    ) {
        let panel = NSSavePanel()
        panel.title = "Export Watch List"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "watch-list.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try csvData(for: session).write(to: url, options: .atomic)
            session.activity.record(level: .success, service: "watch.export", message: url.path)
            completion?(nil)
        } catch {
            completion?(error.localizedDescription)
        }
    }
}
