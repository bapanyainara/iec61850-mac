// BrowserView.swift — lazy IED browser outline (FR-010 – FR-016): Name / FC /
// Type / Value / Quality / Timestamp columns, chevron-triggered lazy loading
// (Task { await session.expand(node) }), search filter on name/reference
// (⌘F, FR-015), context menu (Copy Reference ⌘⇧C, Read ⌘R, Write… ⌘E,
// Add to Watch ⌘D), Nara Pastel selection with a 3-pt left bar
// (UI-UX-SPEC §4.3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import IEC61850Kit

/// Column widths shared by the header and every row.
private enum BrowserColumn {
    static let fc: CGFloat = 44
    static let type: CGFloat = 100
    static let value: CGFloat = 150
    static let quality: CGFloat = 118
    static let timestamp: CGFloat = 168
}

/// A tree position in the browser. `filteredChildren` carries the
/// search-filtered children (FR-015); `nil` means "render the node's full
/// subtree".
private struct BrowserBranch: Identifiable {
    let node: BrowserNode
    let filteredChildren: [BrowserBranch]?
    var id: BrowserNode.ID { node.id }
}

extension BrowserNode {
    /// Depth-first search over the loaded tree (resolves a selection id).
    func node(matching id: BrowserNode.ID) -> BrowserNode? {
        if self.id == id { return self }
        for child in children ?? [] {
            if let match = child.node(matching: id) { return match }
        }
        return nil
    }

    /// Kinds that can have children (loaded via `session.expand`).
    var isExpandable: Bool {
        switch kind {
        case .logicalDevice, .logicalNode, .dataObject: true
        default: false
        }
    }
}

struct BrowserView: View {
    let session: SessionViewModel
    let searchText: String
    @Binding var selection: BrowserNode.ID?
    var onWrite: (BrowserNode) -> Void

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var roots: [BrowserBranch] {
        if query.isEmpty {
            return session.browserRoots.map { BrowserBranch(node: $0, filteredChildren: nil) }
        }
        return Self.filteredBranches(session.browserRoots, query: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            columnHeader
            if session.browserRoots.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(roots) { branch in
                        BrowserNodeRow(
                            branch: branch,
                            query: query,
                            session: session,
                            selectionID: selection,
                            onSelect: { selection = $0 },
                            onWrite: onWrite
                        )
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.naraBase)
            }
        }
        // ⌘⇧C copies the reference of the selected node even when no context
        // menu is open (UI-UX-SPEC §6).
        .background {
            Button("Copy Reference") { copySelection() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Header

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 46, height: 1)
            Text("Name")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("FC")
                .frame(width: BrowserColumn.fc, alignment: .leading)
            Text("Type")
                .frame(width: BrowserColumn.type, alignment: .leading)
            Text("Value")
                .frame(width: BrowserColumn.value, alignment: .leading)
            Text("Quality")
                .frame(width: BrowserColumn.quality, alignment: .leading)
            Text("Timestamp")
                .frame(width: BrowserColumn.timestamp, alignment: .leading)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.naraTextSecondary)
        .padding(.horizontal, 4)
        .padding(.vertical, 5)
        .background(Color.naraSunken)
    }

    private var emptyState: some View {
        EmptyStateView(
            title: session.state == .connected ? "No logical devices" : "Not connected",
            detail: session.state == .connected
                ? "The server reported no logical devices."
                : "Connect to an IED to browse its information model.",
            systemImage: session.state == .connected ? "cube" : "wifi.slash"
        )
    }

    // MARK: - Selection / copy

    private func selectedNode() -> BrowserNode? {
        guard let selection else { return nil }
        for root in session.browserRoots {
            if let match = root.node(matching: selection) { return match }
        }
        return nil
    }

    private func copySelection() {
        guard let node = selectedNode() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(node.reference, forType: .string)
    }

    // MARK: - Search filter (FR-015)

    private static func matches(_ node: BrowserNode, query: String) -> Bool {
        node.name.lowercased().contains(query) || node.reference.lowercased().contains(query)
    }

    /// Keeps nodes that match by name/reference (full subtree) plus the
    /// ancestors of deeper matches (with their children filtered).
    private static func filteredBranches(_ nodes: [BrowserNode], query: String) -> [BrowserBranch] {
        var result: [BrowserBranch] = []
        for node in nodes {
            if matches(node, query: query) {
                result.append(BrowserBranch(node: node, filteredChildren: nil))
            } else if let children = node.children {
                let nested = filteredBranches(children, query: query)
                if !nested.isEmpty {
                    result.append(BrowserBranch(node: node, filteredChildren: nested))
                }
            }
        }
        return result
    }
}

// MARK: - Recursive row

/// One outline row plus its expanded children. Lazy: expanding a node whose
/// children are not loaded yet fires `session.expand` (FR-011); a search
/// query auto-expands rows as they appear so deep matches are discovered.
private struct BrowserNodeRow: View {
    let branch: BrowserBranch
    let query: String
    let session: SessionViewModel
    let selectionID: BrowserNode.ID?
    let onSelect: (BrowserNode.ID) -> Void
    let onWrite: (BrowserNode) -> Void
    var depth: Int = 0

    private var node: BrowserNode { branch.node }
    private var isSelected: Bool { selectionID == node.id }

    var body: some View {
        row
        if showChildren {
            ForEach(renderedChildren) { child in
                BrowserNodeRow(
                    branch: child,
                    query: query,
                    session: session,
                    selectionID: selectionID,
                    onSelect: onSelect,
                    onWrite: onWrite,
                    depth: depth + 1
                )
            }
        }
    }

    // MARK: Row content

    private var row: some View {
        ZStack(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(Color.naraSelectedMid)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                disclosureControl
                Image(systemName: node.kind.symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(node.name)
                    .font(nameFont)
                    .foregroundStyle(Color.naraTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(node.reference)
                Spacer(minLength: 0)
                FCTag(fc: node.functionalConstraint)
                    .frame(width: BrowserColumn.fc, alignment: .leading)
                Text(typeLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
                    .frame(width: BrowserColumn.type, alignment: .leading)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(typeHelp)
                valueCell
                    .frame(width: BrowserColumn.value, alignment: .leading)
                qualityCell
                    .frame(width: BrowserColumn.quality, alignment: .leading)
                Text(node.timestamp?.description ?? "—")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                    .frame(width: BrowserColumn.timestamp, alignment: .leading)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(node.timestamp.map { "Timestamp (UTC): \($0.description)" } ?? "")
            }
            .padding(.leading, 4 + CGFloat(depth) * 14)
            .padding(.vertical, 2)
            .padding(.trailing, 6)
        }
        .frame(minHeight: 24)
        .background(isSelected ? Color.naraSelectedFill : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { onSelect(node.id) }
        .onTapGesture(count: 2) { readNode() }
        .onAppear { autoExpandForSearchIfNeeded() }
        .contextMenu { contextMenuItems }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(a11yLabel)
        .accessibilityValue(a11yValue)
        .accessibilityAddTraits(node.isExpandable ? .isButton : [])
        .accessibilityAction { onSelect(node.id) }
        .accessibilityAction(named: node.isExpanded ? "Collapse" : "Expand") { toggleExpand() }
        .accessibilityAction(named: "Read") { readNode() }
    }

    @ViewBuilder
    private var disclosureControl: some View {
        if node.isLoading {
            ProgressView()
                .controlSize(.mini)
                .frame(width: 14, height: 14)
                .accessibilityLabel("Loading children of \(node.name)")
        } else if showsDisclosure {
            Button {
                toggleExpand()
            } label: {
                Image(systemName: node.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                    .frame(width: 14, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(node.isExpanded ? "Collapse \(node.name)" : "Expand \(node.name)")
        } else {
            Color.clear.frame(width: 14, height: 14)
        }
    }

    @ViewBuilder
    private var valueCell: some View {
        if let message = node.loadFailedMessage ?? node.lastReadError {
            HStack(spacing: 3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.naraAlarmMid)
                Text(message)
                    .font(.system(size: 10))
                    .foregroundStyle(Color.naraAlarmInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .help(message)
        } else {
            ValueText(value: node.value)
        }
    }

    @ViewBuilder
    private var qualityCell: some View {
        if let quality = node.quality {
            StatusChip(label: quality.chipLabel, systemImage: quality.chipSymbol, kind: quality.chipKind)
        } else {
            Text("—")
                .font(.caption)
                .foregroundStyle(Color.naraTextTertiary)
        }
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button("Copy Reference") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(node.reference, forType: .string)
        }
        .keyboardShortcut("c", modifiers: [.command, .shift])

        Button("Read") { readNode() }
            .keyboardShortcut("r")
            .disabled(node.functionalConstraint == nil)

        if node.kind == .dataAttribute {
            Button("Write…") { onWrite(node) }
                .keyboardShortcut("e")
            Button("Add to Watch") {
                if let fc = node.functionalConstraint {
                    session.addToWatch(node.reference, fc: fc, name: node.reference)
                }
            }
            .keyboardShortcut("d")
        }
    }

    // MARK: Expansion & reading

    private var showsDisclosure: Bool {
        guard node.isExpandable else { return false }
        guard let children = node.children else { return true } // not loaded yet
        return !children.isEmpty
    }

    private var showChildren: Bool {
        // Search-filtered ancestors always reveal their matching descendants.
        branch.filteredChildren != nil || node.isExpanded
    }

    private var renderedChildren: [BrowserBranch] {
        if let filtered = branch.filteredChildren { return filtered }
        return (node.children ?? []).map { BrowserBranch(node: $0, filteredChildren: nil) }
    }

    private func toggleExpand() {
        guard node.isExpandable else { return }
        node.loadFailedMessage = nil
        node.isExpanded.toggle()
        if node.children == nil && !node.isLoading {
            Task { await session.expand(node) }
        }
    }

    private func readNode() {
        guard node.functionalConstraint != nil else { return }
        Task { await session.read(node) }
    }

    /// While a search is active, expand (and lazily load) unloaded rows as
    /// they appear, so matches deeper in the tree are discovered (FR-015).
    private func autoExpandForSearchIfNeeded() {
        guard !query.isEmpty,
              node.isExpandable,
              node.children == nil,
              !node.isLoading,
              node.loadFailedMessage == nil,
              !node.isExpanded
        else { return }
        node.isExpanded = true
        Task { await session.expand(node) }
    }

    // MARK: Presentation helpers

    private var iconColor: Color {
        switch node.kind {
        case .logicalDevice: .naraMmsMid
        case .logicalNode: .naraLavenderMid
        case .dataObject: .naraTextSecondary
        case .dataAttribute: .naraTextTertiary
        case .dataSet, .unbufferedRCB, .bufferedRCB: .naraReportMid
        default: .naraTextSecondary
        }
    }

    private var nameFont: Font {
        switch node.kind {
        case .logicalDevice, .logicalNode: .system(size: 12, weight: .medium)
        default: .system(size: 12, design: .monospaced)
        }
    }

    private var typeLabel: String {
        if let cdc = sclAnnotation?.cdc, !cdc.isEmpty { return cdc }
        return node.mmsType?.label ?? "—"
    }

    private var typeHelp: String {
        var parts: [String] = []
        if let cdc = sclAnnotation?.cdc { parts.append("CDC \(cdc)") }
        if let type = node.mmsType?.label { parts.append("MMS type \(type)") }
        if let desc = sclAnnotation?.description { parts.append(desc) }
        if let du = sclAnnotation?.dU { parts.append(du) }
        return parts.isEmpty ? "Type" : parts.joined(separator: " · ")
    }

    private var sclAnnotation: SCLAnnotation? {
        session.sclLabels?.annotation(for: node.reference)
    }

    private var a11yLabel: String {
        let fc = node.functionalConstraint?.rawValue ?? "none"
        let type = typeLabel
        return "\(node.name), FC \(fc), type \(type)"
    }

    private var a11yValue: String {
        node.value?.displayString ?? "no value read"
    }
}
