// DatasetsView.swift — datasets listed per logical node (FR-050) with a
// member table read in one request (FR-051). Datasets are discovered by
// walking the lazy browser tree (.dataSet children of logical nodes); the
// member table shows each member reference (mono) and its value.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct DatasetsView: View {
    let session: SessionViewModel

    struct DataSetRow: Identifiable {
        var id: String { reference }
        let reference: String
        let name: String
        let logicalNode: String
    }

    private struct MemberRow: Identifiable {
        let index: Int
        var id: Int { index }
        let reference: String
        let value: IECValue
    }

    @State private var rows: [DataSetRow] = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var selection: String?
    @State private var members: [String] = []
    @State private var values: [IECValue] = []
    @State private var deletable = false
    @State private var memberError: String?
    @State private var memberBusy = false
    @State private var showingCreate = false
    @State private var showingWrite = false
    @State private var confirmingDelete = false
    @State private var actionError: String?

    var body: some View {
        HStack(spacing: 0) {
            listPane
                .frame(width: 280)
            Divider()
            detailPane
        }
        .background(Color.naraBase)
        .task { await reload() }
        .sheet(isPresented: $showingCreate) {
            CreateDatasetSheet(session: session) {
                Task { await reload() }
            }
        }
        .sheet(isPresented: $showingWrite) {
            WriteDatasetSheet(
                session: session,
                reference: selection ?? "",
                members: members,
                current: values
            )
        }
        .alert("Delete dataset?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { Task { await deleteSelection() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("“\(selection ?? "")” will be deleted on the IED.")
        }
        .onChange(of: selection) { _, newValue in
            Task { await loadMembers(newValue) }
        }
    }

    // MARK: - Dataset list

    private var listPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Datasets")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                if !rows.isEmpty {
                    StatusChip(label: "\(rows.count)", systemImage: "tray.full", kind: .lavender)
                }
                Spacer()
                if isLoading {
                    ProgressView().controlSize(.small)
                }
                Button {
                    showingCreate = true
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .disabled(session.state != .connected)
                .help("Create a dynamic dataset (FR-053)")
                .accessibilityLabel("Create dataset")
                Button {
                    Task { await reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(isLoading || session.state != .connected)
                .help("Re-list datasets from the IED")
                .accessibilityLabel("Refresh datasets")
            }
            .padding(8)
            Divider()
            if let loadError {
                Banner(kind: .alarm, message: loadError, systemImage: "xmark.octagon.fill")
            }
            if rows.isEmpty && !isLoading {
                EmptyStateView(
                    title: session.state == .connected ? "No datasets found" : "Not connected",
                    detail: "Connect to an IED; datasets are listed per logical node.",
                    systemImage: "tray.full"
                )
            } else {
                List(selection: $selection) {
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.name)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Color.naraTextPrimary)
                            Text(row.logicalNode)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Color.naraTextTertiary)
                        }
                        .tag(row.reference)
                        .help(row.reference)
                    }
                }
            }
        }
        .background(Color.naraSunken)
    }

    // MARK: - Member table

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let selection {
                HStack(spacing: 8) {
                    CopyableReference(text: selection)
                    if deletable {
                        StatusChip(label: "Dynamic", systemImage: "wand.and.stars", kind: .lavender)
                    }
                    if memberBusy {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                    Button("Write…") { showingWrite = true }
                        .disabled(members.isEmpty || memberBusy)
                        .help("Write all dataset members in one request (FR-052)")
                        .accessibilityLabel("Write dataset values")
                    if deletable {
                        Button("Delete") { confirmingDelete = true }
                            .disabled(memberBusy)
                            .help("Delete this dynamic dataset (FR-053)")
                            .accessibilityLabel("Delete dataset")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                Divider()
                if let memberError {
                    Banner(kind: .alarm, message: memberError, systemImage: "xmark.octagon.fill")
                }
                if let actionError {
                    Banner(kind: .alarm, message: actionError, systemImage: "xmark.octagon.fill")
                }
                if members.isEmpty && !memberBusy && memberError == nil {
                    EmptyStateView(
                        title: "Empty dataset",
                        detail: "This dataset has no members on the IED.",
                        systemImage: "tray"
                    )
                } else {
                    Table(memberRows) {
                        TableColumn("Member reference") { row in
                            Text(row.reference.isEmpty ? "—" : row.reference)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Color.naraTextSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(row.reference)
                        }
                        TableColumn("Value") { row in
                            ValueText(value: row.value)
                        }
                    }
                }
            } else {
                EmptyStateView(
                    title: "Select a dataset",
                    detail: "Datasets are listed per logical node on the left; select one to read its members and values.",
                    systemImage: "tray.full"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.naraBase)
    }

    private var memberRows: [MemberRow] {
        let count = max(members.count, values.count)
        return (0..<count).map { index in
            MemberRow(
                index: index,
                reference: index < members.count ? members[index] : "",
                value: index < values.count ? values[index] : .empty
            )
        }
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
        var found: [DataSetRow] = []
        for device in session.browserRoots {
            await session.expand(device)
            guard let logicalNodes = device.children else { continue }
            for ln in logicalNodes where ln.kind == .logicalNode {
                await session.expand(ln)
                guard let children = ln.children else { continue }
                for child in children where child.kind == .dataSet {
                    found.append(DataSetRow(
                        reference: child.reference,
                        name: child.name,
                        logicalNode: ln.reference
                    ))
                }
            }
        }
        rows = found
        if selection == nil || !found.contains(where: { $0.reference == selection }) {
            selection = found.first?.reference
        }
    }

    private func loadMembers(_ reference: String?) async {
        guard let reference else {
            members = []
            values = []
            deletable = false
            return
        }
        memberBusy = true
        defer { memberBusy = false }
        memberError = nil
        do {
            let directory = try await session.dataSetDirectory(reference)
            let data = try await session.dataSetValues(reference)
            // A later selection change supersedes this result.
            guard selection == reference else { return }
            members = directory.members
            deletable = directory.deletable
            values = data.values
            if data.memberReferences.count > members.count {
                members = data.memberReferences
            }
        } catch let error as IECError {
            if selection == reference { memberError = error.description }
        } catch {
            if selection == reference { memberError = error.localizedDescription }
        }
    }

    private func deleteSelection() async {
        guard let selection else { return }
        actionError = nil
        do {
            try await session.deleteDataSet(selection)
            await reload()
        } catch let error as IECError {
            actionError = error.description
        } catch {
            actionError = error.localizedDescription
        }
    }
}
