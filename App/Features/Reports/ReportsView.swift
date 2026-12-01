// ReportsView.swift — report control blocks: RCB list, attribute editor and
// live report stream (UI-UX-SPEC §4.6, FR-040 – FR-045). The RCB list is
// discovered by walking the lazy browser tree (logical-node children of kind
// .unbufferedRCB / .bufferedRCB); the editor writes only changed attributes
// (RCBMask) and marks them with a lavender dot until applied; the live
// stream subscribes through SessionViewModel and can be paused, cleared and
// exported to CSV (FR-115).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IEC61850Kit

struct ReportsView: View {
    let session: SessionViewModel

    struct RCBRow: Identifiable, Equatable {
        var id: String { reference }
        let reference: String
        let name: String
        let logicalNode: String
        let isBuffered: Bool
        var rptID: String?
        var dataSet: String?
        var confRev: UInt32?
        var rptEna: Bool?
        var owner: String?
    }

    // List state.
    @State private var rows: [RCBRow] = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var selection: String?
    @State private var operationError: String?

    // Editor state.
    @State private var editor: RCBEditor?
    @State private var editorBusy = false
    @State private var editorMessage: String?
    @State private var editorMessageIsSuccess = true

    // Live stream state.
    @State private var watchLive = false
    @State private var watchedReference: String?
    @State private var paused = false
    @State private var frozenEvents: [ReportEvent] = []
    @State private var clearedAt: Date?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let bannerMessage = operationError ?? loadError {
                Banner(kind: .alarm, message: bannerMessage, systemImage: "xmark.octagon.fill")
            }
            rcbTable
            Divider()
            HSplitView {
                editorPane
                    .frame(minWidth: 340, idealWidth: 400, maxWidth: 560)
                liveStreamPane
                    .frame(minWidth: 340, idealWidth: 520, maxWidth: .infinity)
            }
        }
        .background(Color.naraBase)
        .task { await reload() }
        .onChange(of: selection) { _, newValue in
            Task { await handleSelectionChange(newValue) }
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text("Reports")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.naraTextPrimary)
            if !rows.isEmpty {
                StatusChip(label: "\(rows.count) RCB", systemImage: "list.bullet", kind: .report)
            }
            Spacer()
            if isLoading {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await reload() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(isLoading || session.state != .connected)
            .help("Re-list report control blocks from the IED")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - RCB table

    @ViewBuilder private var rcbTable: some View {
        if rows.isEmpty && !isLoading {
            EmptyStateView(
                title: session.state == .connected ? "No report control blocks found" : "Not connected",
                detail: "Connect to an IED; the BRCBs and URCBs of its logical nodes will be listed here.",
                systemImage: "dot.radiowaves.left.and.right"
            )
            .frame(minHeight: 150)
        } else {
            Table(rows, selection: $selection) {
                TableColumn("Name") { row in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.name)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                        Text(row.logicalNode)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                    }
                    .help(row.reference)
                }
                TableColumn("Type") { row in
                    StatusChip(
                        label: row.isBuffered ? "BRCB" : "URCB",
                        systemImage: row.isBuffered ? "archivebox" : "arrow.up.doc",
                        kind: .report
                    )
                }
                .width(80)
                TableColumn("RptID") { row in
                    Text(row.rptID ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                }
                TableColumn("DatSet") { row in
                    Text(row.dataSet ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                }
                TableColumn("Enabled") { row in
                    Toggle("Enable", isOn: Binding(
                        get: { rows.first(where: { $0.reference == row.reference })?.rptEna ?? false },
                        set: { newValue in
                            Task { await setEnabled(row.reference, newValue) }
                        }
                    ))
                    .labelsHidden()
                    .controlSize(.small)
                    .accessibilityLabel("Enable \(row.reference)")
                }
                .width(64)
                TableColumn("ConfRev") { row in
                    Text(row.confRev.map(String.init) ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(70)
            }
            .frame(minHeight: 150)
        }
    }

    // MARK: - Editor pane

    @ViewBuilder private var editorPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("RCB editor")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                if let editor {
                    StatusChip(
                        label: editor.isBuffered ? "BRCB" : "URCB",
                        systemImage: editor.isBuffered ? "archivebox" : "arrow.up.doc",
                        kind: .report
                    )
                    if let confRev = editor.confRev {
                        Text("ConfRev \(confRev)")
                            .font(.caption)
                            .foregroundStyle(Color.naraTextTertiary)
                    }
                }
                Spacer()
                Button {
                    Task { await triggerGI() }
                } label: {
                    Label("GI", systemImage: "wave.3.right.circle")
                }
                .disabled(editor == nil || editorBusy || session.state != .connected)
                .help("Trigger a general interrogation on the selected RCB")
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            if let editor {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        fieldRow("RptID", dirty: editor.dirtyMask.contains(.rptID)) {
                            TextField("RptID", text: editorBinding(\.rptID, fallback: ""))
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Report ID")
                        }
                        fieldRow("DatSet", dirty: editor.dirtyMask.contains(.dataSet)) {
                            TextField("Dataset reference", text: editorBinding(\.dataSet, fallback: ""))
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Dataset reference")
                        }
                        trgOpsGroup
                        optFldsGroup
                        HStack(spacing: 16) {
                            fieldRow("IntgPd (ms)", dirty: editor.dirtyMask.contains(.intgPd)) {
                                TextField("", text: editorBinding(\.intgPdText, fallback: ""))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 110)
                                    .accessibilityLabel("Integrity period milliseconds")
                            }
                            fieldRow("BufTm (ms)", dirty: editor.dirtyMask.contains(.bufTm)) {
                                TextField("", text: editorBinding(\.bufTmText, fallback: ""))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 110)
                                    .accessibilityLabel("Buffer time milliseconds")
                            }
                        }
                        HStack(spacing: 16) {
                            Toggle("Reserved (Resv)", isOn: editorBinding(\.resv, fallback: false))
                                .controlSize(.small)
                                .accessibilityLabel("Reserved (Resv)")
                            fieldRow("ResvTms", dirty: editor.dirtyMask.contains(.resvTms)) {
                                TextField("", text: editorBinding(\.resvTmsText, fallback: ""))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 90)
                                    .accessibilityLabel("Reservation time milliseconds")
                            }
                        }
                        if editor.isBuffered {
                            Toggle("Purge buffer (PurgeBuf)", isOn: editorBinding(\.purgeBuf, fallback: false))
                                .controlSize(.small)
                                .accessibilityLabel("Purge buffer")
                        }
                        fieldRow("EntryID (hex)", dirty: editor.dirtyMask.contains(.entryID)) {
                            TextField("e.g. 00 01 02", text: editorBinding(\.entryIDHex, fallback: ""))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 200)
                                .accessibilityLabel("Entry ID hex")
                        }
                        if let editorMessage {
                            HStack(spacing: 6) {
                                Image(systemName: editorMessageIsSuccess
                                    ? "checkmark.circle.fill"
                                    : "exclamationmark.triangle.fill")
                                .foregroundStyle(editorMessageIsSuccess ? Color.naraGoodMid : Color.naraWarningMid)
                                Text(editorMessage)
                                    .font(.caption)
                                    .foregroundStyle(Color.naraTextPrimary)
                                    .textSelection(.enabled)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        HStack {
                            Toggle("Enabled (RptEna)", isOn: enabledBinding)
                                .controlSize(.small)
                                .accessibilityLabel("Enabled (RptEna)")
                            Spacer()
                            Button("Apply changes") {
                                Task { await applyChanges() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.naraLavenderSolid)
                            .disabled(editorBusy || editor.dirtyMask.isEmpty || session.state != .connected)
                            .help("Write only the changed attributes to the IED")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
            } else {
                EmptyStateView(
                    title: "No RCB selected",
                    detail: "Select a report control block in the table above to view and edit its attributes.",
                    systemImage: "slider.horizontal.3"
                )
            }
        }
        .background(Color.naraBase)
    }

    private func fieldRow(
        _ label: String,
        dirty: Bool,
        @ViewBuilder content: () -> some View
    ) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                if dirty {
                    dirtyDot("\(label) changed")
                }
            }
            .frame(width: 118, alignment: .leading)
            content()
        }
    }

    private func dirtyDot(_ label: String) -> some View {
        Image(systemName: "circle.fill")
            .font(.system(size: 5))
            .foregroundStyle(Color.naraLavenderMid)
            .accessibilityLabel(label)
    }

    private var trgOpsGroup: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("Trigger options (TrgOps)")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                if let editor, editor.trgOps != editor.serverTrgOps {
                    dirtyDot("Trigger options changed")
                }
            }
            ForEach(Array(TriggerOptions.displayOrder.enumerated()), id: \.offset) { _, entry in
                let (flag, code, label) = entry
                Toggle(isOn: Binding(
                    get: { editor?.trgOps.contains(flag) ?? false },
                    set: { on in
                        if on {
                            editor?.trgOps.insert(flag)
                        } else {
                            editor?.trgOps.remove(flag)
                        }
                    }
                )) {
                    HStack(spacing: 6) {
                        Text(label)
                            .font(.caption)
                            .foregroundStyle(Color.naraTextPrimary)
                        Text(code)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                    }
                }
                .controlSize(.small)
                .accessibilityLabel("\(label) (\(code))")
                .help(IECGlossary.triggerOption(code: code)?.summary(languageCode: IECGlossary.preferredLanguageCode()) ?? label)
            }
        }
    }

    private var optFldsGroup: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("Optional fields (OptFlds)")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                if let editor, editor.optFlds != editor.serverOptFlds {
                    dirtyDot("Optional fields changed")
                }
            }
            ForEach(Array(OptionalFields.displayOrder.enumerated()), id: \.offset) { _, entry in
                let (flag, code, label) = entry
                Toggle(isOn: Binding(
                    get: { editor?.optFlds.contains(flag) ?? false },
                    set: { on in
                        if on {
                            editor?.optFlds.insert(flag)
                        } else {
                            editor?.optFlds.remove(flag)
                        }
                    }
                )) {
                    HStack(spacing: 6) {
                        Text(label)
                            .font(.caption)
                            .foregroundStyle(Color.naraTextPrimary)
                        Text(code)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                    }
                }
                .controlSize(.small)
                .accessibilityLabel("\(label) (\(code))")
                .help(IECGlossary.optionalField(code: code)?.summary(languageCode: IECGlossary.preferredLanguageCode()) ?? label)
            }
        }
    }

    private func editorBinding<T>(_ keyPath: WritableKeyPath<RCBEditor, T>, fallback: T) -> Binding<T> {
        Binding(
            get: { editor?[keyPath: keyPath] ?? fallback },
            set: { newValue in
                editor?[keyPath: keyPath] = newValue
            }
        )
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { editor?.rptEna ?? false },
            set: { newValue in
                editor?.rptEna = newValue
                guard let reference = editor?.reference else { return }
                Task { await setEnabled(reference, newValue) }
            }
        )
    }

    // MARK: - Live stream pane

    @ViewBuilder private var liveStreamPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Live reports")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                if watchLive, let rate = reportRate {
                    StatusChip(label: "\(rate)/min", systemImage: "dot.radiowaves.left.and.right", kind: .report)
                }
                Spacer()
                Toggle("Watch live", isOn: Binding(
                    get: { watchLive },
                    set: { newValue in
                        Task { await setWatchLive(newValue) }
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(selection == nil)
                .accessibilityLabel("Watch live reports")
                Button(paused ? "Resume" : "Pause") { togglePause() }
                    .disabled(!watchLive)
                Button("Clear") { clearEvents() }
                    .disabled(!watchLive || visibleEvents.isEmpty)
                Button("Export CSV…") { exportCSV() }
                    .disabled(visibleEvents.isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Divider()
            if selection == nil {
                EmptyStateView(
                    title: "No report control block selected",
                    detail: "Select an RCB in the table above, then toggle \"Watch live\" to receive reports.",
                    systemImage: "dot.radiowaves.left.and.right"
                )
            } else if !watchLive {
                EmptyStateView(
                    title: "Live reports are off",
                    detail: "Toggle \"Watch live\" to subscribe to \(selection ?? "") and stream its reports here.",
                    systemImage: "pause.circle"
                )
            } else if displayedEvents.isEmpty {
                EmptyStateView(
                    title: "Waiting for reports",
                    detail: "No reports received yet. Trigger a general interrogation with the GI button to see current values.",
                    systemImage: "hourglass"
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(displayedEvents) { event in
                            ReportCard(event: event)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .background(Color.naraSunken)
    }

    private var visibleEvents: [ReportEvent] {
        guard let selection else { return [] }
        let events = session.reportEvents[selection] ?? []
        guard let clearedAt else { return events }
        return events.filter { $0.arrival > clearedAt }
    }

    private var displayedEvents: [ReportEvent] {
        paused ? frozenEvents : visibleEvents
    }

    private var reportRate: Int? {
        guard let selection else { return nil }
        let events = session.reportEvents[selection] ?? []
        guard let newest = events.first?.arrival else { return nil }
        let cutoff = newest.addingTimeInterval(-60)
        return events.filter { $0.arrival >= cutoff }.count
    }

    private func togglePause() {
        if paused {
            paused = false
            frozenEvents = []
        } else {
            frozenEvents = visibleEvents
            paused = true
        }
    }

    private func clearEvents() {
        clearedAt = Date()
        frozenEvents = []
    }

    // MARK: - Loading

    private func reload() async {
        guard session.state == .connected else {
            loadError = "Not connected."
            rows = []
            return
        }
        isLoading = true
        defer { isLoading = false }
        loadError = nil
        var found: [RCBRow] = []
        for device in session.browserRoots {
            await session.expand(device)
            guard let logicalNodes = device.children else { continue }
            for ln in logicalNodes where ln.kind == .logicalNode {
                await session.expand(ln)
                guard let children = ln.children else { continue }
                for child in children {
                    switch child.kind {
                    case .bufferedRCB:
                        found.append(RCBRow(
                            reference: child.reference,
                            name: child.name,
                            logicalNode: ln.reference,
                            isBuffered: true
                        ))
                    case .unbufferedRCB:
                        found.append(RCBRow(
                            reference: child.reference,
                            name: child.name,
                            logicalNode: ln.reference,
                            isBuffered: false
                        ))
                    default:
                        break
                    }
                }
            }
        }
        rows = found
        if selection == nil || !found.contains(where: { $0.reference == selection }) {
            selection = found.first?.reference
        }
        await refreshRowSettings()
    }

    private func refreshRowSettings() async {
        for index in rows.indices {
            guard let settings = try? await session.rcbValues(rows[index].reference) else { continue }
            rows[index].rptID = settings.rptID
            rows[index].dataSet = settings.dataSetReference
            rows[index].confRev = settings.confRev
            rows[index].rptEna = settings.rptEna
            rows[index].owner = settings.owner
        }
        await reloadEditor()
    }

    private func reloadEditor() async {
        guard let reference = selection else {
            editor = nil
            return
        }
        do {
            let settings = try await session.rcbValues(reference)
            editor = RCBEditor(settings: settings)
            editorMessage = nil
        } catch let error as IECError {
            editorMessage = error.description
            editorMessageIsSuccess = false
        } catch {
            editorMessage = error.localizedDescription
            editorMessageIsSuccess = false
        }
    }

    private func handleSelectionChange(_ newValue: String?) async {
        if watchLive {
            if newValue != nil {
                await setWatchLive(true)
            } else {
                await setWatchLive(false)
            }
        }
        await reloadEditor()
    }

    // MARK: - Actions

    private func setEnabled(_ reference: String, _ enabled: Bool) async {
        operationError = nil
        do {
            let current = try await session.rcbValues(reference)
            var settings = current
            settings.rptEna = enabled
            try await session.apply(settings, mask: .rptEna)
            guard let index = rows.firstIndex(where: { $0.reference == reference }) else { return }
            rows[index].rptEna = enabled
            rows[index].rptID = current.rptID
            rows[index].dataSet = current.dataSetReference
            rows[index].confRev = current.confRev
            rows[index].owner = current.owner
            if reference == selection {
                await reloadEditor()
            }
        } catch let error as IECError {
            operationError = error.description
        } catch {
            operationError = error.localizedDescription
        }
    }

    private func triggerGI() async {
        guard let reference = editor?.reference else { return }
        editorBusy = true
        defer { editorBusy = false }
        do {
            try await session.triggerGI(reference)
            editorMessage = "General interrogation triggered."
            editorMessageIsSuccess = true
        } catch let error as IECError {
            editorMessage = error.description
            editorMessageIsSuccess = false
        } catch {
            editorMessage = error.localizedDescription
            editorMessageIsSuccess = false
        }
    }

    private func applyChanges() async {
        guard let currentEditor = editor else { return }
        if let error = currentEditor.validationError {
            editorMessage = error
            editorMessageIsSuccess = false
            return
        }
        let mask = currentEditor.dirtyMask
        guard !mask.isEmpty else {
            editorMessage = "No changed attributes to apply."
            editorMessageIsSuccess = true
            return
        }
        editorBusy = true
        defer { editorBusy = false }

        var settings = RCBSettings(reference: currentEditor.reference, isBuffered: currentEditor.isBuffered)
        settings.rptID = currentEditor.rptID.isEmpty ? nil : currentEditor.rptID
        settings.dataSetReference = currentEditor.dataSet.isEmpty ? nil : currentEditor.dataSet
        settings.trgOps = currentEditor.trgOps
        settings.optFlds = currentEditor.optFlds
        settings.intgPd = UInt32(currentEditor.intgPdText)
        settings.bufTm = UInt32(currentEditor.bufTmText)
        settings.resv = currentEditor.resv
        settings.resvTms = Int16(currentEditor.resvTmsText)
        settings.purgeBuf = currentEditor.purgeBuf
        settings.entryID = RCBEditor.hexToData(currentEditor.entryIDHex) ?? Data()

        do {
            try await session.apply(settings, mask: mask)
            editorMessage = "Applied: \(maskDescription(mask))."
            editorMessageIsSuccess = true
            await refreshRowSettings()
        } catch let error as IECError {
            editorMessage = error.description
            editorMessageIsSuccess = false
        } catch {
            editorMessage = error.localizedDescription
            editorMessageIsSuccess = false
        }
    }

    private func setWatchLive(_ live: Bool) async {
        if live {
            guard let reference = selection else {
                watchLive = false
                return
            }
            if watchedReference != reference {
                if let old = watchedReference {
                    session.unsubscribe(rcbReference: old)
                }
                await session.subscribe(rcbReference: reference)
                watchedReference = reference
            }
        } else if let old = watchedReference {
            session.unsubscribe(rcbReference: old)
            watchedReference = nil
        }
    }

    private func maskDescription(_ mask: RCBMask) -> String {
        var names: [String] = []
        if mask.contains(.rptID) { names.append("RptID") }
        if mask.contains(.rptEna) { names.append("RptEna") }
        if mask.contains(.resv) { names.append("Resv") }
        if mask.contains(.dataSet) { names.append("DatSet") }
        if mask.contains(.optFlds) { names.append("OptFlds") }
        if mask.contains(.bufTm) { names.append("BufTm") }
        if mask.contains(.trgOps) { names.append("TrgOps") }
        if mask.contains(.intgPd) { names.append("IntgPd") }
        if mask.contains(.gi) { names.append("GI") }
        if mask.contains(.purgeBuf) { names.append("PurgeBuf") }
        if mask.contains(.resvTms) { names.append("ResvTms") }
        if mask.contains(.entryID) { names.append("EntryID") }
        return names.joined(separator: ", ")
    }

    // MARK: - CSV export (FR-115)

    private func exportCSV() {
        let events = visibleEvents
        guard !events.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "reports.csv"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            var rows: [[String]] = []
            for event in events {
                let arrival = ISO8601DateFormatter.millisecondsFormatter.string(from: event.arrival)
                for member in event.members {
                    rows.append([
                        arrival,
                        event.rptID ?? "",
                        event.sequenceNumber.map(String.init) ?? "",
                        member.dataReference ?? "",
                        member.value.displayString,
                        member.reasonForInclusion?.rawValue ?? "",
                    ])
                }
            }
            let data = CSVWriter.data(
                header: ["arrival", "rptid", "seqnum", "reference", "value", "reason"],
                rows: rows
            )
            try? data.write(to: url)
        }
    }
}

// MARK: - Editor model

/// Editable copy of an RCB's attributes plus the server values they were
/// loaded from, so changed fields can be detected (lavender dot) and written
/// with the correct RCBMask (FR-041).
private struct RCBEditor: Equatable {
    let reference: String
    let isBuffered: Bool
    let confRev: UInt32?
    let owner: String?

    let serverRptID: String?
    let serverDataSet: String?
    let serverTrgOps: TriggerOptions
    let serverOptFlds: OptionalFields
    let serverIntgPd: UInt32?
    let serverBufTm: UInt32?
    let serverResv: Bool?
    let serverResvTms: Int16?
    let serverPurgeBuf: Bool?
    let serverEntryID: Data?
    let serverRptEna: Bool?

    var rptID: String
    var dataSet: String
    var trgOps: TriggerOptions
    var optFlds: OptionalFields
    var intgPdText: String
    var bufTmText: String
    var resv: Bool
    var resvTmsText: String
    var purgeBuf: Bool
    var entryIDHex: String
    var rptEna: Bool

    init(settings: RCBSettings) {
        reference = settings.reference
        isBuffered = settings.isBuffered
        confRev = settings.confRev
        owner = settings.owner
        serverRptID = settings.rptID
        serverDataSet = settings.dataSetReference
        serverTrgOps = settings.trgOps ?? []
        serverOptFlds = settings.optFlds ?? []
        serverIntgPd = settings.intgPd
        serverBufTm = settings.bufTm
        serverResv = settings.resv
        serverResvTms = settings.resvTms
        serverPurgeBuf = settings.purgeBuf
        serverEntryID = settings.entryID
        serverRptEna = settings.rptEna
        rptID = settings.rptID ?? ""
        dataSet = settings.dataSetReference ?? ""
        trgOps = settings.trgOps ?? []
        optFlds = settings.optFlds ?? []
        intgPdText = settings.intgPd.map(String.init) ?? ""
        bufTmText = settings.bufTm.map(String.init) ?? ""
        resv = settings.resv ?? false
        resvTmsText = settings.resvTms.map(String.init) ?? ""
        purgeBuf = settings.purgeBuf ?? false
        entryIDHex = settings.entryID.map { $0.map { String(format: "%02X", $0) }.joined() } ?? ""
        rptEna = settings.rptEna ?? false
    }

    var dirtyMask: RCBMask {
        var mask: RCBMask = []
        if rptID != (serverRptID ?? "") { mask.insert(.rptID) }
        if dataSet != (serverDataSet ?? "") { mask.insert(.dataSet) }
        if trgOps != serverTrgOps { mask.insert(.trgOps) }
        if optFlds != serverOptFlds { mask.insert(.optFlds) }
        if UInt32(intgPdText) != serverIntgPd { mask.insert(.intgPd) }
        if UInt32(bufTmText) != serverBufTm { mask.insert(.bufTm) }
        if resv != (serverResv ?? false) { mask.insert(.resv) }
        if Int16(resvTmsText) != serverResvTms { mask.insert(.resvTms) }
        if isBuffered && purgeBuf != (serverPurgeBuf ?? false) { mask.insert(.purgeBuf) }
        if (Self.hexToData(entryIDHex) ?? Data()) != (serverEntryID ?? Data()) {
            mask.insert(.entryID)
        }
        return mask
    }

    var validationError: String? {
        if !intgPdText.isEmpty && UInt32(intgPdText) == nil {
            return "IntgPd must be a whole number of milliseconds."
        }
        if !bufTmText.isEmpty && UInt32(bufTmText) == nil {
            return "BufTm must be a whole number of milliseconds."
        }
        if !resvTmsText.isEmpty && Int16(resvTmsText) == nil {
            return "ResvTms must be an integer between \(Int16.min) and \(Int16.max)."
        }
        if !entryIDHex.isEmpty && Self.hexToData(entryIDHex) == nil {
            return "EntryID must be an even number of hex digits."
        }
        return nil
    }

    static func hexToData(_ text: String) -> Data? {
        let cleaned = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ":", with: "")
        guard !cleaned.isEmpty else { return Data() }
        guard cleaned.count % 2 == 0, cleaned.allSatisfy(\.isHexDigit) else { return nil }
        var bytes: [UInt8] = []
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        return Data(bytes)
    }
}

// MARK: - Report card

private struct ReportCard: View {
    let event: ReportEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(ISO8601DateFormatter.millisecondsFormatter.string(from: event.arrival))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                    .help("Arrival time (UTC)")
                if let rptID = event.rptID {
                    Text(rptID)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.naraTextPrimary)
                }
                Text("Seq \(event.sequenceNumber.map(String.init) ?? "?")")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                if let entryID = event.entryID {
                    Text(entryID.map { String(format: "%02X", $0) }.joined())
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.naraTextTertiary)
                        .help("EntryID")
                }
                if event.bufferOverflow == true {
                    StatusChip(label: "BufOvfl", systemImage: "exclamationmark.triangle.fill", kind: .warning)
                }
                Spacer()
            }
            ForEach(Array(event.members.enumerated()), id: \.offset) { _, member in
                HStack(spacing: 8) {
                    Text(member.dataReference ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 300, alignment: .leading)
                    ValueText(value: member.value)
                    if let reason = member.reasonForInclusion {
                        StatusChip(label: reason.rawValue, systemImage: "flag.fill", kind: .lavender)
                            .help(reason.label)
                    }
                }
            }
        }
        .padding(10)
        .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.naraBorderSubtle, lineWidth: 1)
        )
    }
}
