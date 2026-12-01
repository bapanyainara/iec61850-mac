// GoCBEditorView.swift — read and write a GOOSE control block over MMS
// (FR-076). Enabling GoEna asks the IED to publish; that write is confirmed.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct GoCBEditorView: View {
    var session: SessionViewModel?

    @State private var references: [String] = []
    @State private var reference = ""
    @State private var block: GooseControlBlock?
    @State private var goEna = false
    @State private var goID = ""
    @State private var datSet = ""
    @State private var mac = ""
    @State private var appID = ""
    @State private var vlanID = ""
    @State private var vlanPriority = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var isBusy = false
    @State private var confirmEnable = false
    @State private var pendingMask: GoCBMask = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GoCB via MMS")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.naraTextPrimary)
            Text("Reads and writes the GOOSE control block on the connected IED. ConfRev, NdsCom, MinTime, MaxTime and FixedOffs are read-only in IEC 61850-7-2.")
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if session?.state != .connected {
                EmptyStateView(
                    title: "Not connected",
                    detail: "Connect to an IED to read its GOOSE control blocks. The reference looks like simpleIOGenericIO/LLN0.gcbEvents.",
                    systemImage: "link"
                )
            } else {
                editor
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.naraBase)
        .confirmationDialog(
            "Enable GOOSE publishing on this GoCB?",
            isPresented: $confirmEnable,
            titleVisibility: .visible
        ) {
            Button("Enable GoEna") { Task { await write(mask: pendingMask) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The IED may start sending GOOSE on its process bus.")
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("simpleIOGenericIO/LLN0.gcbEvents", text: $reference)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .accessibilityLabel("GoCB reference")
                Button("Discover") { Task { await discover() } }
                    .disabled(isBusy)
                Button("Read") { Task { await read() } }
                    .disabled(isBusy || reference.trimmingCharacters(in: .whitespaces).isEmpty)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }
            if !references.isEmpty {
                Picker("Discovered GoCBs", selection: $reference) {
                    Text("Choose").tag("")
                    ForEach(references, id: \.self) { ref in
                        Text(ref).tag(ref)
                    }
                }
                .accessibilityLabel("Discovered GoCBs")
            }
            if let message {
                Banner(
                    kind: messageIsError ? .alarm : .good,
                    message: message,
                    systemImage: messageIsError ? "xmark.octagon.fill" : "checkmark.circle.fill"
                )
            }
            if let block {
                form(block)
            }
            Spacer(minLength: 0)
        }
    }

    private func form(_ block: GooseControlBlock) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            labeled("GoEna") {
                Toggle("GoEna", isOn: $goEna)
                    .labelsHidden()
                    .accessibilityLabel("GoEna")
            }
            labeled("GoID") {
                TextField("GoID", text: $goID)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            }
            labeled("DatSet") {
                TextField("DatSet", text: $datSet)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            }
            labeled("Dst MAC") {
                TextField("01-0C-CD-01-00-01", text: $mac)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            }
            HStack {
                labeled("APPID") {
                    TextField("1000", text: $appID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                }
                labeled("VLAN") {
                    TextField("1", text: $vlanID)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                }
                labeled("Priority") {
                    TextField("4", text: $vlanPriority)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 50)
                }
            }
            readOnlyGrid(block)
            HStack {
                Button("Write changes") { Task { await commit() } }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.naraLavenderSolid)
                    .foregroundStyle(Color.naraTextOnAccent)
                    .disabled(isBusy)
                if isBusy { ProgressView().controlSize(.small) }
            }
        }
    }

    private func readOnlyGrid(_ block: GooseControlBlock) -> some View {
        let rows: [(String, String)] = [
            ("ConfRev", String(block.confRev)),
            ("NdsCom", block.needsCommission ? "true" : "false"),
            ("MinTime", "\(block.minTimeMs) ms"),
            ("MaxTime", "\(block.maxTimeMs) ms"),
            ("FixedOffs", block.fixedOffsets ? "true" : "false"),
        ]
        return VStack(alignment: .leading, spacing: 4) {
            Text("Read-only")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.naraTextTertiary)
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0)
                        .frame(width: 90, alignment: .leading)
                        .foregroundStyle(Color.naraTextSecondary)
                    Text(row.1)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                }
                .font(.caption)
            }
        }
        .padding(8)
        .background(Color.naraSunken, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private func labeled(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
            content()
        }
    }

    private func discover() async {
        guard let client = session?.client else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            references = try await client.discoverGooseControlBlocks()
            if reference.isEmpty, let first = references.first {
                reference = first
            }
            note("Found \(references.count) GoCB\(references.count == 1 ? "" : "s").", error: false)
        } catch {
            note(error.localizedDescription, error: true)
        }
    }

    private func read() async {
        guard let client = session?.client else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let loaded = try await client.readGoCB(reference.trimmingCharacters(in: .whitespaces))
            apply(loaded)
            note("Read \(loaded.reference).", error: false)
            session?.activity.record(level: .success, service: "gocb.read", objectReference: loaded.reference, message: "GoEna=\(loaded.goEna)")
        } catch {
            note(error.localizedDescription, error: true)
        }
    }

    private func commit() async {
        guard block != nil else { return }
        var mask: GoCBMask = [.goID, .datSet, .destination]
        if goEna != block?.goEna { mask.insert(.goEna) }
        if goEna, block?.goEna == false {
            pendingMask = mask
            confirmEnable = true
            return
        }
        await write(mask: mask)
    }

    private func write(mask: GoCBMask) async {
        guard let client = session?.client, var updated = block else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            updated.goEna = goEna
            updated.goID = goID
            updated.datSet = datSet
            updated.destination.destinationMAC = try MACAddress(parsing: mac)
            updated.destination.appID = try parseUInt16(appID, name: "APPID")
            updated.destination.vlanID = try parseUInt16(vlanID, name: "VLAN ID")
            let priority = try parseUInt16(vlanPriority, name: "VLAN priority")
            guard priority <= 7 else {
                note("VLAN priority must be 0…7.", error: true)
                return
            }
            updated.destination.vlanPriority = UInt8(priority)
            try await client.writeGoCB(updated, mask: mask)
            let loaded = try await client.readGoCB(updated.reference)
            apply(loaded)
            note("Wrote \(updated.reference).", error: false)
            session?.activity.record(level: .success, service: "gocb.write", objectReference: updated.reference, message: "mask \(mask.rawValue)")
        } catch {
            note(error.localizedDescription, error: true)
            session?.activity.record(level: .error, service: "gocb.write", objectReference: reference, message: error.localizedDescription)
        }
    }

    private func apply(_ loaded: GooseControlBlock) {
        block = loaded
        reference = loaded.reference
        goEna = loaded.goEna
        goID = loaded.goID
        datSet = loaded.datSet
        mac = loaded.destination.destinationMAC.description
        appID = String(loaded.destination.appID)
        vlanID = String(loaded.destination.vlanID)
        vlanPriority = String(loaded.destination.vlanPriority)
    }

    private func parseUInt16(_ text: String, name: String) throws -> UInt16 {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
        let radix: Int = trimmed.hasPrefix("0x") ? 16 : 10
        guard let value = UInt16(digits, radix: radix) else {
            throw GooseError.invalidSubscription("\(name) is not a number.")
        }
        return value
    }

    private func note(_ text: String, error: Bool) {
        message = text
        messageIsError = error
    }
}
