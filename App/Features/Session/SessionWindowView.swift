// SessionWindowView.swift — the three-pane session window (UI-UX-SPEC §4.3):
// toolbar (connection chip, search field, Read/Write/Watch, inspector toggle,
// Browser/Watch tabs), content area (BrowserView or WatchView plus the
// InspectorView), optional activity log panel, reconnect banner for
// disconnected/lost states, and a 24-pt status bar (endpoint, open report
// count, activity count).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct SessionWindowView: View {
    let session: SessionViewModel

    @State private var searchText = ""
    @State private var selectedID: BrowserNode.ID?
    @State private var showInspector = true
    @State private var tab: SessionTab = .browser
    @State private var writeTarget: BrowserNode?
    @State private var logExportTick = 0
    @FocusState private var searchFocused: Bool

    private enum SessionTab: String, CaseIterable, Identifiable {
        case browser = "Browser"
        case watch = "Watch"
        case reports = "Reports"
        case dataSets = "Datasets"
        case files = "Files"
        case logs = "Logs"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if session.state == .connecting {
                ProgressView()
                    .progressViewStyle(.linear)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .accessibilityLabel("Connecting to the IED")
            }
            if session.state == .lost || session.state == .closed {
                reconnectBanner
            }
            if session.profile.tls.enabled && !session.profile.tls.chainValidation {
                Banner(
                    kind: .warning,
                    message: "Certificate chain validation is off",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .accessibilityLabel("Certificate chain validation is off")
            }
            HSplitView {
                leftPane
                if showInspector {
                    InspectorView(session: session, node: selectedNode, onWrite: { writeTarget = $0 })
                }
            }
            statusBar
        }
        .background(Color.naraCanvas)
        // The Data menu posts .kujangExportWatchCSV; this window is always in
        // the hierarchy, so it observes once and routes to the shared exporter
        // (WatchView's button uses the same exporter).
        .onReceive(NotificationCenter.default.publisher(for: .kujangExportWatchCSV)) { _ in
            Task { @MainActor in
                WatchCSVExporter.presentSavePanel(for: session) { error in
                    if let error {
                        session.activity.record(level: .error, service: "watch.export", message: error)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kujangExportLogCSV)) { _ in
            tab = .logs
            logExportTick += 1
        }
    }

    // MARK: - Toolbar (UI-UX-SPEC §4.3, §6)

    private var toolbar: some View {
        HStack(spacing: 10) {
            StatusChip(
                label: session.state.chipLabel,
                systemImage: session.state.chipSymbol,
                kind: session.state.chipKind
            )
            Text("· \(session.profile.endpointDescription)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
            ProtocolChip(proto: .mms)
            Spacer()
            searchField
            Divider().frame(height: 18)

            Button {
                Task { await readSelected() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("r")
            .help("Read selected object (⌘R)")
            .accessibilityLabel("Read selected object")
            .disabled(!canRead)

            Button {
                beginWrite()
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("e")
            .help("Write selected object (⌘E)")
            .accessibilityLabel("Write selected object")
            .disabled(!canWrite)
            .popover(item: $writeTarget) { node in
                WriteValueEditor(session: session, node: node)
            }

            Button {
                addSelectedToWatch()
            } label: {
                Image(systemName: "eye")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("d")
            .help("Add to Watch (⌘D)")
            .accessibilityLabel("Add selected object to the watch list")
            .disabled(!canWatch)

            ControlLauncherButton(session: session)
                .buttonStyle(.borderless)

            Picker("Content", selection: $tab) {
                Text("Browser").tag(SessionTab.browser)
                Text("Watch").tag(SessionTab.watch)
                Text("Reports").tag(SessionTab.reports)
                Text("Datasets").tag(SessionTab.dataSets)
                Text("Files").tag(SessionTab.files)
                Text("Logs").tag(SessionTab.logs)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 520)
            .accessibilityLabel("Content tab")

            Button {
                showInspector.toggle()
            } label: {
                Image(systemName: "sidebar.right")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("i", modifiers: [.command, .option])
            .help("Toggle Inspector (⌘⌥I)")
            .accessibilityLabel("Toggle inspector")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.naraSunken)
    }

    private var searchField: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.naraTextTertiary)
            TextField("Search data objects", text: $searchText)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .accessibilityLabel("Search data objects")
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.naraTextTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.naraBase, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.naraBorderDefault, lineWidth: 1))
        .frame(width: 240)
        // ⌘F focuses the search field (UI-UX-SPEC §6).
        .background {
            Button("Focus Search") { searchFocused = true }
                .keyboardShortcut("f")
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Banner for disconnected / lost states

    private var reconnectBanner: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Banner(
                    kind: .offline,
                    message: session.state == .lost
                        ? "Connection lost — Reconnect"
                        : "Disconnected — Reconnect",
                    systemImage: "wifi.slash"
                )
                Button("Reconnect") {
                    Task { await session.connect() }
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .foregroundStyle(Color.naraTextOnAccent)
                .accessibilityLabel("Reconnect to the IED")
                .padding(.trailing, 12)
            }
            if let error = session.connectionError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Color.naraOfflineInk)
                    .padding(.horizontal, 12)
            }
        }
        .background(Color.naraOfflineFill)
    }

    // MARK: - Content & activity panel

    @ViewBuilder
    private var leftPane: some View {
        VStack(spacing: 0) {
            content
            if session.activity.isVisible {
                Divider()
                    .background(Color.naraBorderSubtle)
                ActivityLogView(activity: session.activity)
                    .frame(minHeight: 180, idealHeight: 220, maxHeight: 320)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .browser:
            BrowserView(
                session: session,
                searchText: searchText,
                selection: $selectedID,
                onWrite: { writeTarget = $0 }
            )
        case .watch:
            WatchView(session: session)
        case .reports:
            ReportsView(session: session)
        case .dataSets:
            DatasetsView(session: session)
        case .files:
            FilesView(session: session)
        case .logs:
            LogsView(session: session, exportTick: logExportTick)
        }
    }

    // MARK: - Status bar (24 pt, UI-UX-SPEC §4.3)

    private var statusBar: some View {
        HStack(spacing: 12) {
            StatusChip(
                label: session.state.chipLabel,
                systemImage: session.state.chipSymbol,
                kind: session.state.chipKind
            )
            Text("MMS \(session.profile.endpointDescription)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
            if let source = session.sclLabels?.sourceName {
                Text("SCL \(source)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
                    .lineLimit(1)
                    .help("CDC, description and enumeration labels from \(source)")
            }
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.naraReportMid)
                    .frame(width: 6, height: 6)
                Text("\(session.reportEvents.count) report subscription\(session.reportEvents.count == 1 ? "" : "s")")
                    .foregroundStyle(Color.naraTextSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(session.reportEvents.count) open report subscriptions")
            Button {
                session.activity.isVisible.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet.rectangle")
                    Text("\(session.activity.entries.count) activity entries")
                }
                .foregroundStyle(Color.naraTextSecondary)
            }
            .buttonStyle(.plain)
            .help("Show or hide the activity log")
            .accessibilityLabel(
                session.activity.isVisible
                    ? "Hide activity log, \(session.activity.entries.count) entries"
                    : "Show activity log, \(session.activity.entries.count) entries"
            )
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .frame(height: 24)
        .background(Color.naraSunken)
    }

    // MARK: - Actions

    private var selectedNode: BrowserNode? {
        guard let selectedID else { return nil }
        for root in session.browserRoots {
            if let match = root.node(matching: selectedID) { return match }
        }
        return nil
    }

    private var canRead: Bool {
        session.state == .connected && selectedNode?.functionalConstraint != nil
    }

    private var canWrite: Bool {
        session.state == .connected && selectedNode?.kind == .dataAttribute
    }

    private var canWatch: Bool {
        canWrite && selectedNode?.functionalConstraint != nil
    }

    private func readSelected() async {
        guard let node = selectedNode else { return }
        await session.read(node)
    }

    private func beginWrite() {
        guard let node = selectedNode, node.kind == .dataAttribute else { return }
        writeTarget = node
    }

    private func addSelectedToWatch() {
        guard let node = selectedNode,
              node.kind == .dataAttribute,
              let fc = node.functionalConstraint
        else { return }
        session.addToWatch(node.reference, fc: fc, name: node.reference)
    }
}
