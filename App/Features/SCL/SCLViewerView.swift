// SCLViewerView.swift — document window for one SCL file (UI-UX-SPEC §4.9,
// FR-090 – FR-096): outline, tree, communication, datasets, findings.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct SCLFileWindow: View {
    let url: URL
    @State private var model: SCLViewModel?

    var body: some View {
        Group {
            if let model {
                SCLViewerView(model: model)
            } else {
                ProgressView("Opening SCL…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.naraCanvas)
            }
        }
        .task {
            guard model == nil else { return }
            let created = SCLViewModel(url: url)
            model = created
            await created.load()
        }
    }
}

struct SCLViewerView: View {
    @Bindable var model: SCLViewModel
    @Environment(AppModel.self) private var appModel

    @State private var profileSheet: UUID?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let summary = model.schemaSummary {
                Banner(
                    kind: model.document?.schemaFindings.isEmpty == false ? .alarm : .good,
                    message: summary,
                    systemImage: model.document?.schemaFindings.isEmpty == false
                        ? "exclamationmark.triangle.fill"
                        : "checkmark.seal.fill"
                )
            }
            if model.isLoading {
                ProgressView("Reading \(model.url.lastPathComponent)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.naraCanvas)
            } else if let error = model.loadError, model.document == nil {
                EmptyStateView(title: "Could not open this file", detail: error, systemImage: "doc.badge.exclamationmark")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.naraCanvas)
            } else if let document = model.document {
                HSplitView {
                    outlineList
                        .frame(minWidth: 220, idealWidth: 260, maxWidth: 340)
                    VStack(spacing: 0) {
                        tabBar(document)
                        content(document)
                    }
                }
            }
        }
        .background(Color.naraCanvas)
        .frame(minWidth: 880, minHeight: 560)
        .navigationTitle(model.url.lastPathComponent)
        .sheet(isPresented: Binding(
            get: { profileSheet != nil },
            set: { if !$0 { profileSheet = nil } }
        )) {
            ConnectionManagerView(createNew: false, initialSelection: profileSheet)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            if let kind = model.document?.fileKind {
                StatusChip(label: kind.label, systemImage: "doc.text.fill", kind: .lavender)
            }
            Text(model.url.lastPathComponent)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            if let document = model.document {
                StatusChip(
                    label: "\(document.errorCount) errors",
                    systemImage: "exclamationmark.octagon.fill",
                    kind: document.errorCount == 0 ? .good : .alarm
                )
                StatusChip(
                    label: "\(document.warningCount) warnings",
                    systemImage: "exclamationmark.triangle.fill",
                    kind: document.warningCount == 0 ? .good : .warning
                )
            }
            Spacer()
            Button {
                if let schema = SCLFileActions.chooseSchema() {
                    Task { await model.validateSchema(at: schema) }
                }
            } label: {
                if model.schemaRunning {
                    ProgressView().controlSize(.small)
                } else {
                    Text("Validate with XSD…")
                }
            }
            .disabled(model.document == nil || model.schemaRunning)
            .help("Validate this file with a schema you supply. IEC XSDs are not bundled.")
            .accessibilityLabel("Validate with XSD")

            Button("Use for labels in session") {
                guard let document = model.document else { return }
                appModel.useSCLLabels(document)
            }
            .disabled(model.document == nil)
            .help("Label the live IED tree with CDC, description, dU and enumerations from this file.")
            .accessibilityLabel("Use for labels in session")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.naraSunken)
    }

    private func tabBar(_ document: SCLDocument) -> some View {
        Picker("Section", selection: $model.tab) {
            ForEach(SCLViewerTab.allCases) { tab in
                Text(tab == .findings ? "Findings (\(document.findings.count))" : tab.title).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(8)
        .accessibilityLabel("SCL section")
    }

    private var outlineList: some View {
        List(selection: $model.selectedID) {
            OutlineGroup(model.outline, children: \.branch) { item in
                Label(item.title, systemImage: symbol(item.kind))
                    .tag(item.id)
                    .accessibilityLabel("\(item.title), line \(item.line)")
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Color.naraSunken)
        .accessibilityLabel("SCL outline")
    }

    @ViewBuilder
    private func content(_ document: SCLDocument) -> some View {
        switch model.tab {
        case .tree:
            SCLTreeDetail(
                document: document,
                selectedID: model.selectedID,
                onConnect: { connect($0, subNetwork: $1) }
            )
        case .communication:
            SCLCommunicationView(document: document, onConnect: { connect($0, subNetwork: $1) })
        case .datasets:
            SCLDatasetsView(document: document)
        case .findings:
            SCLFindingsView(document: document) { model.show($0) }
        }
    }

    private func connect(_ ap: SCLConnectedAP, subNetwork: String) {
        guard var profile = ap.makeConnectionProfile(subNetworkName: subNetwork) else { return }
        var name = profile.name
        var suffix = 2
        while appModel.profileStore.profiles.contains(where: { $0.name == name }) {
            name = profile.name + " \(suffix)"
            suffix += 1
        }
        profile.name = name
        let stored = appModel.profileStore.add(profile)
        appModel.activity.record(
            level: .info,
            service: "scl.connect",
            message: "Profile \(stored.name) prefilled from \(stored.host):\(stored.port)"
        )
        profileSheet = stored.id
    }

    private func symbol(_ kind: SCLOutlineKind) -> String {
        switch kind {
        case .header: "info.circle"
        case .substation, .substationNode: "building.2"
        case .communication, .subNetwork: "network"
        case .connectedAP: "point.3.connected.trianglepath.dotted"
        case .ied: "server.rack"
        case .accessPoint: "arrow.triangle.branch"
        case .logicalDevice: "cube"
        case .logicalNode: "square.grid.2x2"
        case .templates, .lNodeType, .doType, .daType, .enumType: "square.stack.3d.up"
        }
    }
}

extension SCLOutlineItem {
    /// `nil` marks a leaf so `OutlineGroup` does not draw a disclosure.
    var branch: [SCLOutlineItem]? {
        children.isEmpty ? nil : children
    }
}
