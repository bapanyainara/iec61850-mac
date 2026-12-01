// GooseMonitorView.swift — GOOSE monitor window (UI-UX-SPEC §4.7,
// FR-070 – FR-076). Observe-all or subscribe, TAL age, stNum flash, CSV.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import AppKit
import SwiftUI
import UniformTypeIdentifiers
import IEC61850Kit

struct GooseMonitorView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Pane: String, CaseIterable, Identifiable {
        case monitor = "Monitor"
        case gocb = "GoCB"
        var id: String { rawValue }
    }

    @State private var pane: Pane = .monitor

    private var model: GooseMonitorModel { appModel.gooseMonitor }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let lastError = model.lastError {
                Banner(kind: .alarm, message: lastError, systemImage: "xmark.octagon.fill")
            }
            switch pane {
            case .monitor:
                monitorBody
            case .gocb:
                GoCBEditorView(session: appModel.activeSession)
            }
        }
        .background(Color.naraCanvas)
        .task {
            model.startListening()
            await model.refreshAccess()
        }
        .sheet(isPresented: Bindable(model).showBPFSetup) {
            BPFSetupView(access: model.access) {
                Task { await model.refreshAccess() }
            }
            .frame(minWidth: 560, minHeight: 520)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            ProtocolChip(proto: .goose)
            Text("GOOSE")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            accessChip
            Spacer()
            Picker("Pane", selection: $pane) {
                Text("Monitor").tag(Pane.monitor)
                Text("GoCB").tag(Pane.gocb)
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
            .accessibilityLabel("GOOSE pane")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.naraSunken)
    }

    private var accessChip: some View {
        let presentation = BPFAccessPresentation(model.access)
        return Button {
            model.showBPFSetup = true
        } label: {
            StatusChip(label: presentation.chip, systemImage: presentation.symbol, kind: presentation.kind)
        }
        .buttonStyle(.plain)
        .help(presentation.detail)
        .accessibilityLabel("Raw Ethernet access: \(presentation.chip). \(presentation.detail)")
    }

    @ViewBuilder
    private var monitorBody: some View {
        VStack(spacing: 0) {
            captureBar
            if model.access.showsOnboarding && !model.isCapturing {
                onboarding
            }
            if model.mode == .subscribed {
                subscriptionEditor
            }
            streamTable
            Divider()
            detail
        }
    }

    private var captureBar: some View {
        HStack(spacing: 8) {
            Picker("Interface", selection: Bindable(model).interfaceName) {
                if model.interfaces.isEmpty {
                    Text("No interfaces").tag("")
                }
                ForEach(model.interfaces) { interface in
                    Text(interface.menuLabel).tag(interface.name)
                }
            }
            .frame(maxWidth: 280)
            .accessibilityLabel("Network interface")
            Button {
                Task { await model.refreshAccess() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh interfaces and BPF access")
            .accessibilityLabel("Refresh interfaces and BPF access")

            Picker("Mode", selection: Bindable(model).mode) {
                Text("Observe all").tag(GooseCaptureMode.observeAll)
                Text("Subscribed").tag(GooseCaptureMode.subscribed)
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .disabled(model.isCapturing)
            .accessibilityLabel("Capture mode")

            Spacer()
            if model.isCapturing {
                Button("Stop") { Task { await model.stop() } }
                    .keyboardShortcut(.cancelAction)
            } else {
                Button("Start") { Task { await model.start() } }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.naraLavenderSolid)
                    .foregroundStyle(Color.naraTextOnAccent)
                    .disabled(model.isBusy || model.interfaceName.isEmpty)
            }
            Button("Export CSV…") { exportCSV() }
                .disabled(model.events.isEmpty && model.streams.isEmpty)
            Button("Clear") { Task { await model.clearHistory() } }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var onboarding: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wifi.slash")
                .foregroundStyle(Color.naraOfflineMid)
            VStack(alignment: .leading, spacing: 4) {
                Text("Raw Ethernet access is not available")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                Text("MMS keeps working. GOOSE capture needs BPF permission on this Mac. The setup does not install a privileged helper.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                Button("Set up BPF access…") { model.showBPFSetup = true }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.naraLavenderSolid)
                    .foregroundStyle(Color.naraTextOnAccent)
            }
            Spacer()
        }
        .padding(12)
        .background(Color.naraOfflineFill)
        .accessibilityElement(children: .contain)
    }

    private var subscriptionEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("gocbRef", text: Bindable(model).draftGoCbRef)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .accessibilityLabel("gocbRef")
                TextField("APPID", text: Bindable(model).draftAppID)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .accessibilityLabel("APPID")
                TextField("Dst MAC", text: Bindable(model).draftMAC)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
                    .accessibilityLabel("Destination MAC")
                Button("Add") { model.addSubscription() }
            }
            ForEach(model.subscriptions) { subscription in
                HStack {
                    Text(subscription.goCbRef)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                    if let appID = subscription.appID {
                        Text(String(format: "0x%04X", appID))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    if let mac = subscription.destinationMAC {
                        Text(mac.description)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    Spacer()
                    Button {
                        model.removeSubscription(subscription)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel("Remove subscription \(subscription.goCbRef)")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var streamTable: some View {
        if model.streams.isEmpty {
            EmptyStateView(
                title: model.isCapturing ? "Waiting for GOOSE" : "GOOSE monitor",
                detail: model.isCapturing
                    ? "Frames on the selected interface will be listed here."
                    : "Choose an interface and start. Observe all lists every GOOSE stream. Subscribed keeps only the gocbRef and APPID you add.",
                systemImage: "bolt.fill"
            )
        } else {
            Table(model.streams, selection: Bindable(model).selectedStreamID) {
                TableColumn("Status") { stream in
                    streamStatus(stream)
                }
                .width(110)
                TableColumn("APPID") { stream in
                    Text(String(format: "0x%04X", stream.latest.appID))
                        .font(.system(size: 11, design: .monospaced))
                }
                .width(70)
                TableColumn("gocbRef") { stream in
                    Text(stream.latest.goCbRef)
                        .font(.system(size: 11, design: .monospaced))
                        .lineLimit(1)
                }
                TableColumn("stNum") { stream in
                    Text(String(stream.latest.stNum))
                        .font(.system(size: 11, design: .monospaced))
                }
                .width(70)
                TableColumn("sqNum") { stream in
                    Text(String(stream.latest.sqNum))
                        .font(.system(size: 11, design: .monospaced))
                }
                .width(70)
                TableColumn("TAL") { stream in
                    talCell(stream)
                }
                .width(140)
                TableColumn("Test") { stream in
                    if stream.latest.test {
                        StatusChip(label: "Test", systemImage: "exclamationmark.triangle.fill", kind: .warning)
                    } else {
                        Text("—").foregroundStyle(Color.naraTextTertiary)
                    }
                }
                .width(80)
            }
            rowTint
        }
    }

    private var rowTint: some View {
        // The table itself paints rows. A legend under it names the tints.
        HStack(spacing: 12) {
            legend("stNum changed", color: .naraGooseFill)
            legend("TAL expired", color: .naraOfflineFill)
            Spacer()
        }
        .font(.caption2)
        .foregroundStyle(Color.naraTextTertiary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func legend(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 8)
            Text(text)
        }
    }

    private func streamStatus(_ stream: GooseStream) -> some View {
        let highlighted = model.highlightsStateChange(stream)
        return HStack(spacing: 4) {
            switch stream.status {
            case .live:
                StatusChip(label: "Live", systemImage: "checkmark.circle.fill", kind: .good)
            case .expired:
                StatusChip(label: "Offline", systemImage: "wifi.slash", kind: .offline)
            case .invalid:
                StatusChip(label: "Invalid", systemImage: "questionmark.diamond.fill", kind: .invalid)
            }
            if highlighted {
                StatusChip(label: "stNum", systemImage: "bolt.fill", kind: .goose)
            }
            if stream.latest.needsCommission {
                StatusChip(label: "ndsCom", systemImage: "wrench", kind: .warning)
            }
        }
        .padding(.vertical, 2)
        .background(background(for: stream, highlighted: highlighted))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func background(for stream: GooseStream, highlighted: Bool) -> some View {
        if stream.status == .expired {
            Color.naraOfflineFill
        } else if highlighted && !reduceMotion {
            Color.naraGooseFill
        } else {
            Color.clear
        }
    }

    private func talCell(_ stream: GooseStream) -> some View {
        let tal = stream.latest.timeAllowedToLiveMs
        let fraction = tal == 0 ? 1 : min(1, Double(stream.ageMs) / Double(tal))
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(stream.ageMs) / \(tal) ms")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.naraSunken)
                    Capsule()
                        .fill(stream.status == .expired ? Color.naraOfflineMid : Color.naraGooseMid)
                        .frame(width: max(0, geo.size.width * fraction))
                }
            }
            .frame(height: 6)
            .accessibilityLabel("Age \(stream.ageMs) of \(tal) milliseconds")
        }
    }

    private var detail: some View {
        HSplitView {
            valuesPane
                .frame(minWidth: 280, idealWidth: 360)
            timelinePane
                .frame(minWidth: 280)
        }
        .frame(minHeight: 180, idealHeight: 240)
    }

    private var valuesPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dataset")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            if let stream = selectedStream {
                Text(stream.latest.dataSetRef)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
                Text("goID \(stream.latest.goID) · confRev \(stream.latest.confRev) · \(stream.latest.sourceMAC.description) → \(stream.latest.destinationMAC.description)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                    .lineLimit(2)
                if let vlan = stream.latest.vlanID {
                    Text("VLAN \(vlan) priority \(stream.latest.vlanPriority.map(String.init) ?? "—")")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextSecondary)
                }
                if stream.latest.parseError != .none {
                    StatusChip(label: stream.latest.parseError.rawValue, systemImage: "exclamationmark.triangle.fill", kind: .invalid)
                }
                ForEach(Array(stream.latest.values.enumerated()), id: \.offset) { index, value in
                    HStack {
                        Text("[\(index)]")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                            .frame(width: 36, alignment: .leading)
                        ValueText(value: value)
                    }
                }
            } else {
                Text("Select a stream")
                    .foregroundStyle(Color.naraTextTertiary)
            }
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.naraBase)
    }

    private var timelinePane: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Events")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            let shown = Array(model.events.suffix(40).reversed())
            if shown.isEmpty {
                Text("State changes, TAL expiry and invalid frames are listed here.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextTertiary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(shown) { event in
                            HStack(spacing: 8) {
                                eventChip(event)
                                Text(event.at.formatted(date: .omitted, time: .standard))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Color.naraTextSecondary)
                                Text("st \(event.frame.stNum) sq \(event.frame.sqNum)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Color.naraTextPrimary)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.naraBase)
    }

    private func eventChip(_ event: GooseEvent) -> some View {
        switch event.kind {
        case .received:
            StatusChip(label: "Frame", systemImage: "arrow.down", kind: .goose)
        case .stateChange:
            StatusChip(label: "stNum", systemImage: "bolt.fill", kind: .goose)
        case .talExpired:
            StatusChip(label: "TAL", systemImage: "wifi.slash", kind: .offline)
        case .invalid:
            StatusChip(label: "Invalid", systemImage: "questionmark.diamond.fill", kind: .invalid)
        }
    }

    private var selectedStream: GooseStream? {
        if let selectedStreamID = model.selectedStreamID {
            return model.streams.first { $0.id == selectedStreamID }
        }
        return model.streams.first
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "goose-events.csv"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let data = await model.csvData()
                    try data.write(to: url)
                    appModel.activeSession?.activity.record(
                        level: .success, service: "goose.export", message: url.lastPathComponent
                    )
                } catch {
                    model.lastError = error.localizedDescription
                }
            }
        }
    }
}
