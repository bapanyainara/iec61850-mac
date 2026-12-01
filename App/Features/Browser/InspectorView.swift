// InspectorView.swift — right-hand inspector for the selected browser node:
// full reference with copy button, kind, FC explanation (FR-017), MMS type,
// last read value as a recursive tree (FR-020) with q/t chips, inline errors
// and actions Read / Write… / Add to Watch (UI-UX-SPEC §4.3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct InspectorView: View {
    let session: SessionViewModel
    let node: BrowserNode?
    var onWrite: (BrowserNode) -> Void

    var body: some View {
        Group {
            if let node {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        referenceSection(node)
                        kindSection(node)
                        valueSection(node)
                        errorSection(node)
                        actionSection(node)
                    }
                    .padding(14)
                }
            } else {
                EmptyStateView(
                    title: "Nothing selected",
                    detail: "Select a node in the browser to inspect its reference, FC, MMS type and last read value.",
                    systemImage: "magnifyingglass"
                )
            }
        }
        .frame(minWidth: 280, idealWidth: 320, maxWidth: 360)
        .background(Color.naraRaised)
    }

    // MARK: - Sections

    /// Section header per UI-UX-SPEC §2.2: 13/600 uppercase, tracking.
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1)
                .foregroundStyle(Color.naraTextSecondary)
            content()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func referenceSection(_ node: BrowserNode) -> some View {
        section("Reference") {
            HStack(spacing: 6) {
                Image(systemName: node.kind.symbolName)
                    .foregroundStyle(Color.naraTextSecondary)
                Text(node.name)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            CopyableReference(text: node.reference)
        }
    }

    private func kindSection(_ node: BrowserNode) -> some View {
        section("Model") {
            HStack(spacing: 8) {
                FCTag(fc: node.functionalConstraint)
                Text(kindName(node.kind))
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
            }
            if let fc = node.functionalConstraint {
                Text(IECGlossary.functionalConstraint(fc).summary(languageCode: IECGlossary.preferredLanguageCode()))
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                let other = IECGlossary.preferredLanguageCode() == "id" ? "en" : "id"
                Text(IECGlossary.functionalConstraint(fc).summary(languageCode: other))
                    .font(.caption2)
                    .foregroundStyle(Color.naraTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let annotation = session.sclLabels?.annotation(for: node.reference) {
                sclLabels(annotation, node: node)
            }
            HStack(spacing: 6) {
                Text("MMS type")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
                Text(node.mmsType?.label ?? "—")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
            }
        }
    }

    private func sclLabels(_ annotation: SCLAnnotation, node: BrowserNode) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let cdc = annotation.cdc {
                Text("CDC \(cdc)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
                if let entry = IECGlossary.cdc(cdc) {
                    Text(entry.summary(languageCode: IECGlossary.preferredLanguageCode()))
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if node.kind == .logicalNode, let lnClass = annotation.lnClass, let entry = IECGlossary.logicalNodeClass(lnClass) {
                Text(entry.summary(languageCode: IECGlossary.preferredLanguageCode()))
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let desc = annotation.description {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
            }
            if let du = annotation.dU {
                Text("dU · \(du)")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
            }
            if let members = annotation.enumeration, !members.isEmpty {
                Text(members.map { "\($0.ordinal) \($0.text)" }.joined(separator: " · "))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func valueSection(_ node: BrowserNode) -> some View {
        section("Last value") {
            if node.isLoading {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Loading…")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextSecondary)
                }
            } else if let value = node.value {
                ValueTreeView(value: value)
            } else {
                Text("No value read yet — select the attribute and press Read (⌘R).")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            HStack(spacing: 8) {
                if let quality = node.quality {
                    StatusChip(
                        label: "q · \(quality.chipLabel)",
                        systemImage: quality.chipSymbol,
                        kind: quality.chipKind
                    )
                    .help("Quality: \(quality.summary)")
                }
                if let timestamp = node.timestamp {
                    StatusChip(label: "t · \(timestamp.description)", systemImage: "clock.fill", kind: .lavender)
                        .help("Timestamp (UTC): \(timestamp.description)")
                }
            }
        }
    }

    @ViewBuilder
    private func errorSection(_ node: BrowserNode) -> some View {
        if let message = node.lastReadError ?? node.loadFailedMessage {
            section("Error") {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.naraAlarmMid)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Color.naraAlarmInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func actionSection(_ node: BrowserNode) -> some View {
        section("Actions") {
            HStack(spacing: 8) {
                Button {
                    Task { await session.read(node) }
                } label: {
                    Label("Read", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .disabled(node.functionalConstraint == nil || session.state != .connected)
                .accessibilityLabel("Read \(node.name)")

                Button {
                    onWrite(node)
                } label: {
                    Label("Write…", systemImage: "pencil")
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .foregroundStyle(Color.naraTextOnAccent)
                .disabled(node.kind != .dataAttribute || session.state != .connected)
                .accessibilityLabel("Write \(node.name)")

                Button {
                    if let fc = node.functionalConstraint {
                        session.addToWatch(node.reference, fc: fc, name: node.reference)
                    }
                } label: {
                    Label("Watch", systemImage: "eye")
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .disabled(node.kind != .dataAttribute || node.functionalConstraint == nil || session.state != .connected)
                .accessibilityLabel("Add \(node.name) to the watch list")
            }
        }
    }

    private func kindName(_ kind: ModelNode.Kind) -> String {
        switch kind {
        case .logicalDevice: "Logical Device"
        case .logicalNode: "Logical Node"
        case .dataObject: "Data Object"
        case .dataAttribute: "Data Attribute"
        case .dataSet: "Data Set"
        case .unbufferedRCB: "Unbuffered RCB"
        case .bufferedRCB: "Buffered RCB"
        case .logControlBlock: "Log Control Block"
        case .log: "Log"
        case .goCB: "GOOSE Control Block"
        case .gsCB: "GSSE Control Block"
        case .multicastSV: "Multicast SV Control Block"
        case .unicastSV: "Unicast SV Control Block"
        case .settingGroupControlBlock: "Setting Group Control Block"
        }
    }
}

// MARK: - Recursive value tree (FR-020)

/// Recursive tree for `.structure` / `.array` values with indentation;
/// leaves render the monospace display string.
struct ValueTreeView: View {
    let value: IECValue
    var depth: Int = 0

    var body: some View {
        switch value {
        case .structure(let members), .array(let members):
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(members.enumerated()), id: \.offset) { index, member in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(index)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.naraTextTertiary)
                            .frame(width: 20, alignment: .trailing)
                        if member.isComposite {
                            ValueTreeView(value: member, depth: depth + 1)
                        } else {
                            Text(member.displayString)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Color.naraTextPrimary)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.leading, CGFloat(depth) * 12)
                }
            }
            .accessibilityElement(children: .contain)
        default:
            Text(value.displayString)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
                .textSelection(.enabled)
        }
    }
}

private extension IECValue {
    var isComposite: Bool {
        switch self {
        case .structure, .array: true
        default: false
        }
    }
}
