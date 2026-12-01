// CreateDatasetSheet.swift — create a persistent or association-specific
// dynamic dataset from FCDA references (FR-053, UI-UX-SPEC datasets).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct CreateDatasetSheet: View {
    let session: SessionViewModel
    var onCreated: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var persistent = true
    @State private var logicalDevice = ""
    @State private var logicalNode = "LLN0"
    @State private var datasetName = ""
    @State private var associationName = ""
    @State private var membersText = ""
    @State private var errorMessage: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New dataset")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.naraTextPrimary)
            Text("Persistent datasets stay on the IED. Association-specific datasets (@Name) exist only for this connection.")
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Scope", selection: $persistent) {
                Text("Persistent").tag(true)
                Text("This association").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Dataset scope")

            if persistent {
                labeledField("Logical device", text: $logicalDevice, prompt: "simpleIOGenericIO")
                labeledField("Logical node", text: $logicalNode, prompt: "LLN0")
                labeledField("Name", text: $datasetName, prompt: "DynValues")
            } else {
                labeledField("Name", text: $associationName, prompt: "DynValues")
            }

            Text(preview)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
                .accessibilityLabel("Dataset reference \(preview)")

            Text("Members, one FCDA per line (LD/LN.DO.DA[FC])")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
            TextEditor(text: $membersText)
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 120)
                .padding(6)
                .scrollContentBackground(.hidden)
                .background(Color.naraRowAlt, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.naraBorderSubtle))
                .accessibilityLabel("Dataset members")

            if let errorMessage {
                Banner(kind: .alarm, message: errorMessage, systemImage: "xmark.octagon.fill")
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create") { Task { await create() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || members.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Color.naraBase)
    }

    private var preview: String {
        if persistent {
            let device = logicalDevice.trimmingCharacters(in: .whitespaces)
            let node = logicalNode.trimmingCharacters(in: .whitespaces)
            let name = datasetName.trimmingCharacters(in: .whitespaces)
            if device.isEmpty || node.isEmpty || name.isEmpty { return "LD/LN.Name" }
            return "\(device)/\(node).\(name)"
        }
        let name = associationName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "@Name" : "@\(name)"
    }

    private var members: [String] {
        membersText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func labeledField(_ label: String, text: Binding<String>, prompt: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(Color.naraTextSecondary)
                .frame(width: 110, alignment: .trailing)
            TextField(prompt, text: text)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(label)
        }
    }

    private func create() async {
        busy = true
        defer { busy = false }
        errorMessage = nil
        do {
            try await session.createDataSet(preview, members: members)
            onCreated()
            dismiss()
        } catch let error as IECError {
            errorMessage = error.description
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
