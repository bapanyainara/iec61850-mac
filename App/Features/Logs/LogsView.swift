// LogsView.swift — LCB list and editor, log query by time or after an entry,
// and CSV export (FR-065, FR-066, FR-115).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IEC61850Kit

struct LogsView: View {
    let session: SessionViewModel
    /// Incremented by the Data menu. A non-zero value exports the current query.
    var exportTick: Int

    struct LCBRow: Identifiable, Equatable {
        var id: String { reference }
        var reference: String
        var name: String
        var logicalNode: String
        var logEna: Bool?
        var dataSet: String?
        var logRef: String?
    }

    struct ResultRow: Identifiable {
        let entryID: String
        let timestamp: IECTimestamp
        let variable: String
        let value: String
        let reason: String
        let entry: LogEntry
        var id: String { "\(entryID)|\(variable)|\(value)|\(reason)" }
    }

    @State private var rows: [LCBRow] = []
    @State private var selection: String?
    @State private var isLoading = false
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var statusMessage: String?

    @State private var loaded: LCBSettings?
    @State private var logEna = false
    @State private var logRefText = ""
    @State private var dataSetText = ""
    @State private var intgPdText = ""
    @State private var trgOps = TriggerOptions()

    @State private var queryReference = ""
    @State private var rangeStart = Date().addingTimeInterval(-86_400)
    @State private var rangeEnd = Date().addingTimeInterval(120)
    @State private var entries: [LogEntry] = []
    @State private var moreFollows = false
    @State private var selectedResult: ResultRow.ID?

    var body: some View {
        HSplitView {
            lcbList
                .frame(minWidth: 260, idealWidth: 300, maxWidth: 420)
            VSplitView {
                editor
                    .frame(minHeight: 220, idealHeight: 280)
                queryPane
                    .frame(minHeight: 220)
            }
        }
        .background(Color.naraBase)
        .task { await reload() }
        .task(id: exportTick) {
            guard exportTick > 0 else { return }
            exportCSV()
        }
        .onChange(of: selection) { _, newValue in
            Task { await loadSelection(newValue) }
        }
    }

    // MARK: - LCB list

    private var lcbList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Logs")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                if !rows.isEmpty {
                    StatusChip(label: "\(rows.count) LCB", systemImage: "list.bullet", kind: .mms)
                }
                Spacer()
                if isLoading {
                    ProgressView().controlSize(.small)
                }
                Button {
                    Task { await reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(isLoading || session.state != .connected)
                .accessibilityLabel("Refresh log control blocks")
            }
            .padding(8)
            Divider()
            if let errorMessage, rows.isEmpty {
                Banner(kind: .alarm, message: errorMessage, systemImage: "xmark.octagon.fill")
            }
            if rows.isEmpty && !isLoading {
                EmptyStateView(
                    title: session.state == .connected ? "No log control blocks" : "Not connected",
                    detail: "LCBs are listed from each logical node (FC=LG).",
                    systemImage: "clock.arrow.circlepath"
                )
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
                    TableColumn("LogEna") { row in
                        Text(row.logEna == true ? "on" : row.logEna == false ? "off" : "—")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    .width(56)
                }
                .accessibilityLabel("Log control blocks")
            }
        }
    }

    // MARK: - Editor

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Log control block")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                Spacer()
                if busy {
                    ProgressView().controlSize(.small)
                }
            }
            if let errorMessage, !rows.isEmpty {
                Banner(kind: .alarm, message: errorMessage, systemImage: "xmark.octagon.fill")
            } else if let statusMessage {
                Banner(kind: .good, message: statusMessage, systemImage: "checkmark.circle.fill")
            }
            if loaded == nil {
                Text(selection == nil ? "Select a log control block." : "Reading LCB attributes…")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                Spacer()
            } else {
                Toggle("LogEna", isOn: Binding(
                    get: { logEna },
                    set: { newValue in
                        logEna = newValue
                        Task { await writeLogEna(newValue) }
                    }
                ))
                .disabled(busy || session.state != .connected)
                labeledField("LogRef", text: $logRefText, changed: logRefText != (loaded?.logRef ?? ""))
                labeledField("DatSet", text: $dataSetText, changed: dataSetText != (loaded?.dataSet ?? ""))
                labeledField("IntgPd (ms)", text: $intgPdText, changed: intgPdChanged)
                Text("Trigger options (TrgOps)")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                HStack(spacing: 12) {
                    trgToggle(.dataChanged, "dchg", "Data change")
                    trgToggle(.qualityChanged, "qchg", "Quality change")
                    trgToggle(.dataUpdate, "dupd", "Data update")
                    trgToggle(.integrity, "period", "Integrity")
                    if trgOps != (loaded?.trgOps ?? []) {
                        Circle().fill(Color.naraLavenderMid).frame(width: 6, height: 6)
                            .accessibilityLabel("Trigger options changed")
                    }
                }
                HStack {
                    Spacer()
                    Button("Apply changes") { Task { await applyEdits() } }
                        .disabled(!hasEdits || busy || session.state != .connected)
                        .help("Write the changed LCB attributes")
                }
            }
        }
        .padding(12)
    }

    // MARK: - Query

    private var queryPane: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Query")
                        .font(.headline)
                        .foregroundStyle(Color.naraTextPrimary)
                    TextField("Log reference", text: $queryReference)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .accessibilityLabel("Log reference")
                    Spacer()
                    Button("Export CSV…") { exportCSV() }
                        .disabled(entries.isEmpty)
                }
                HStack(spacing: 8) {
                    DatePicker("From", selection: $rangeStart)
                        .labelsHidden()
                        .accessibilityLabel("Query from")
                    DatePicker("To", selection: $rangeEnd)
                        .labelsHidden()
                        .accessibilityLabel("Query to")
                    Button("Query") { Task { await queryByTime() } }
                        .disabled(queryReference.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                    Button("After selected entry") { Task { await queryAfterSelected() } }
                        .disabled(selectedLogEntry == nil || busy)
                    if moreFollows {
                        Button("Load more") { Task { await loadMore() } }
                            .disabled(busy)
                    }
                }
            }
            .padding(12)
            Divider()
            if entries.isEmpty {
                EmptyStateView(
                    title: "No journal entries",
                    detail: "Query a log by time range, or continue after a selected entry.",
                    systemImage: "clock"
                )
            } else {
                Table(resultRows, selection: $selectedResult) {
                    TableColumn("Entry ID") { row in
                        Text(row.entryID)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                            .help(row.entryID)
                    }
                    .width(140)
                    TableColumn("Time") { row in
                        Text(Self.time.string(from: row.timestamp.date))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.naraTextSecondary)
                            .help(row.timestamp.description + " UTC")
                    }
                    .width(170)
                    TableColumn("Variable") { row in
                        Text(row.variable)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                    }
                    TableColumn("Value") { row in
                        Text(row.value)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                    }
                    .width(120)
                    TableColumn("Reason") { row in
                        Text(row.reason.isEmpty ? "—" : row.reason)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    .width(80)
                }
                .accessibilityLabel("Log entries")
            }
        }
    }

    // MARK: - Loading

    private func reload() async {
        guard let client = session.client, session.state == .connected else {
            rows = []
            return
        }
        isLoading = true
        errorMessage = nil
        let started = Date()
        do {
            var found: [LCBRow] = []
            let devices = try await client.logicalDevices()
            for device in devices {
                let nodes = try await client.logicalNodes(of: device)
                for node in nodes {
                    let lnReference = "\(device)/\(node)"
                    let names = try await client.lcbs(of: lnReference)
                    for name in names {
                        let reference = "\(lnReference).\(name)"
                        let settings = try? await client.logControlBlock(reference)
                        found.append(LCBRow(
                            reference: reference,
                            name: name,
                            logicalNode: lnReference,
                            logEna: settings?.logEna,
                            dataSet: settings?.dataSet,
                            logRef: settings?.logRef
                        ))
                    }
                }
            }
            rows = found
            if selection == nil { selection = found.first?.reference }
            session.activity.record(
                level: .success,
                service: "log.list",
                message: "\(found.count) log control blocks",
                durationMs: elapsed(since: started)
            )
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "log.list",
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        isLoading = false
    }

    private func loadSelection(_ reference: String?) async {
        guard let client = session.client, let reference, session.state == .connected else {
            loaded = nil
            return
        }
        busy = true
        errorMessage = nil
        statusMessage = nil
        do {
            let settings = try await client.logControlBlock(reference)
            applyLoaded(settings)
            if let logRef = settings.logRef, !logRef.isEmpty {
                queryReference = LogReference.queryForm(logRef)
            }
        } catch {
            loaded = nil
            errorMessage = error.localizedDescription
        }
        busy = false
    }

    private func applyLoaded(_ settings: LCBSettings) {
        loaded = settings
        logEna = settings.logEna ?? false
        logRefText = settings.logRef ?? ""
        dataSetText = settings.dataSet ?? ""
        intgPdText = settings.intgPd.map(String.init) ?? ""
        trgOps = settings.trgOps ?? []
        if let index = rows.firstIndex(where: { $0.reference == settings.reference }) {
            rows[index].logEna = settings.logEna
            rows[index].dataSet = settings.dataSet
            rows[index].logRef = settings.logRef
        }
    }

    // MARK: - Writes

    private func writeLogEna(_ enabled: Bool) async {
        guard let client = session.client, var settings = loaded else { return }
        settings.logEna = enabled
        busy = true
        errorMessage = nil
        statusMessage = nil
        let started = Date()
        do {
            try await client.apply(settings, mask: .logEna)
            applyLoaded(try await client.logControlBlock(settings.reference))
            statusMessage = enabled ? "LogEna is on." : "LogEna is off."
            session.activity.record(
                level: .success,
                service: "log.write",
                objectReference: "\(settings.reference).LogEna",
                message: enabled ? "LogEna true" : "LogEna false",
                durationMs: elapsed(since: started)
            )
        } catch {
            logEna = loaded?.logEna ?? false
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "log.write",
                objectReference: "\(settings.reference).LogEna",
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    private func applyEdits() async {
        guard let client = session.client, var settings = loaded else { return }
        var mask = LCBMask()
        if logRefText != (settings.logRef ?? "") {
            settings.logRef = logRefText
            mask.insert(.logRef)
        }
        if dataSetText != (settings.dataSet ?? "") {
            settings.dataSet = dataSetText
            mask.insert(.dataSet)
        }
        if intgPdChanged, let intgPd = UInt32(intgPdText) {
            settings.intgPd = intgPd
            mask.insert(.intgPd)
        }
        if trgOps != (settings.trgOps ?? []) {
            settings.trgOps = trgOps
            mask.insert(.trgOps)
        }
        guard !mask.isEmpty else { return }
        busy = true
        errorMessage = nil
        statusMessage = nil
        let started = Date()
        do {
            try await client.apply(settings, mask: mask)
            applyLoaded(try await client.logControlBlock(settings.reference))
            statusMessage = "LCB attributes written."
            session.activity.record(
                level: .success,
                service: "log.write",
                objectReference: settings.reference,
                message: "Applied LCB changes",
                durationMs: elapsed(since: started)
            )
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "log.write",
                objectReference: settings.reference,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    // MARK: - Query

    private func queryByTime() async {
        guard let client = session.client else { return }
        let reference = LogReference.queryForm(queryReference.trimmingCharacters(in: .whitespaces))
        busy = true
        errorMessage = nil
        let started = Date()
        do {
            let page = try await client.queryLogPage(reference: reference, from: rangeStart, to: rangeEnd)
            entries = page.entries
            moreFollows = page.moreFollows
            session.activity.record(
                level: .success,
                service: "log.query",
                objectReference: reference,
                message: "\(page.entries.count) entries\(page.moreFollows ? ", more follows" : "")",
                durationMs: elapsed(since: started)
            )
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "log.query",
                objectReference: reference,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    private func queryAfterSelected() async {
        guard let entry = selectedLogEntry else { return }
        await queryAfter(entryID: entry.entryID, time: entry.occurrenceTime.date, replace: true)
    }

    private func loadMore() async {
        guard moreFollows, let last = entries.last else { return }
        await queryAfter(entryID: last.entryID, time: last.occurrenceTime.date, replace: false)
    }

    private func queryAfter(entryID: Data, time: Date, replace: Bool) async {
        guard let client = session.client else { return }
        let reference = LogReference.queryForm(queryReference.trimmingCharacters(in: .whitespaces))
        busy = true
        errorMessage = nil
        let started = Date()
        do {
            let page = try await client.queryLogPage(reference: reference, after: entryID, time: time)
            if replace {
                entries = page.entries
            } else {
                let known = Set(entries.map(\.entryID))
                entries.append(contentsOf: page.entries.filter { !known.contains($0.entryID) })
            }
            moreFollows = page.moreFollows
            session.activity.record(
                level: .success,
                service: "log.query",
                objectReference: reference,
                message: "After \(LogEntryID.hex(entryID)): \(page.entries.count) entries",
                durationMs: elapsed(since: started)
            )
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "log.query",
                objectReference: reference,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    private func exportCSV() {
        guard !entries.isEmpty else { return }
        let page = LogPage(entries: entries, moreFollows: moreFollows)
        let data = CSVWriter.data(header: LogPage.csvHeader, rows: page.csvRows())
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "log-query.csv"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url)
                Task { @MainActor in
                    session.activity.record(
                        level: .success,
                        service: "log.export",
                        message: "Exported \(entries.count) entries"
                    )
                }
            } catch {
                Task { @MainActor in
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Derived state

    private var resultRows: [ResultRow] {
        entries.flatMap { entry in
            let entryID = LogEntryID.hex(entry.entryID)
            if entry.variables.isEmpty {
                return [ResultRow(
                    entryID: entryID, timestamp: entry.occurrenceTime,
                    variable: "", value: "", reason: "", entry: entry
                )]
            }
            return entry.variables.map { variable in
                ResultRow(
                    entryID: entryID,
                    timestamp: entry.occurrenceTime,
                    variable: variable.tag,
                    value: variable.value.displayString,
                    reason: variable.reasonLabel,
                    entry: entry
                )
            }
        }
    }

    private var selectedLogEntry: LogEntry? {
        resultRows.first { $0.id == selectedResult }?.entry
    }

    private var intgPdChanged: Bool {
        let original = loaded?.intgPd.map(String.init) ?? ""
        return intgPdText != original
    }

    private var hasEdits: Bool {
        guard loaded != nil else { return false }
        return logRefText != (loaded?.logRef ?? "")
            || dataSetText != (loaded?.dataSet ?? "")
            || intgPdChanged
            || trgOps != (loaded?.trgOps ?? [])
    }

    private func labeledField(_ title: String, text: Binding<String>, changed: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
                .frame(width: 72, alignment: .leading)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
            if changed {
                Circle().fill(Color.naraLavenderMid).frame(width: 6, height: 6)
                    .accessibilityLabel("\(title) changed")
            }
        }
    }

    private func trgToggle(_ option: TriggerOptions, _ code: String, _ label: String) -> some View {
        Toggle(isOn: Binding(
            get: { trgOps.contains(option) },
            set: { enabled in
                if enabled { trgOps.insert(option) } else { trgOps.remove(option) }
            }
        )) {
            Text(code)
        }
        .toggleStyle(.checkbox)
        .help(label)
        .accessibilityLabel(label)
    }

    private func elapsed(since start: Date) -> Double {
        Date().timeIntervalSince(start) * 1000
    }

    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}
