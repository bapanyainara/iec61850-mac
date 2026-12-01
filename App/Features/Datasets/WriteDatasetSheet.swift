// WriteDatasetSheet.swift — write every member of a dataset and show the
// per-member access result (FR-052).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct WriteDatasetSheet: View {
    let session: SessionViewModel
    let reference: String
    let members: [String]
    let current: [IECValue]

    @Environment(\.dismiss) private var dismiss

    @State private var drafts: [String] = []
    @State private var results: [DataSetMemberResult] = []
    @State private var errorMessage: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Write dataset")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.naraTextPrimary)
            Text(reference)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("Every member is written in one request. A server that rejects a member reports that member on its own.")
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(members.enumerated()), id: \.offset) { index, member in
                        memberRow(index: index, member: member)
                    }
                }
            }
            .frame(maxHeight: 320)

            if let errorMessage {
                Banner(kind: .alarm, message: errorMessage, systemImage: "xmark.octagon.fill")
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Write") { Task { await write() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || members.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
        .background(Color.naraBase)
        .onAppear {
            drafts = members.indices.map { index in
                index < current.count ? current[index].displayString : ""
            }
        }
    }

    @ViewBuilder
    private func memberRow(index: Int, member: String) -> some View {
        let value = index < current.count ? current[index] : IECValue.empty
        VStack(alignment: .leading, spacing: 4) {
            Text(member)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            if value.isSimpleEditable {
                TextField("Value", text: draftBinding(index))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .accessibilityLabel("Value for \(member)")
            } else {
                Text(value.displayString.isEmpty ? "—" : value.displayString)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                Text("This member is sent unchanged.")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            if index < results.count {
                if let error = results[index].error {
                    Text(error.description)
                        .font(.caption)
                        .foregroundStyle(Color.naraAlarmInk)
                } else {
                    Text("Written")
                        .font(.caption)
                        .foregroundStyle(Color.naraGoodInk)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 8))
    }

    private func draftBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < drafts.count ? drafts[index] : "" },
            set: { newValue in
                if index < drafts.count {
                    drafts[index] = newValue
                }
            }
        )
    }

    private func write() async {
        busy = true
        defer { busy = false }
        errorMessage = nil
        var values: [IECValue] = []
        for index in members.indices {
            let original = index < current.count ? current[index] : IECValue.empty
            let text = index < drafts.count ? drafts[index] : original.displayString
            if let edited = original.edited(with: text) {
                values.append(edited)
            } else {
                errorMessage = "“\(members[index])” does not accept “\(text)”."
                return
            }
        }
        do {
            results = try await session.writeDataSet(reference, values: values)
        } catch let error as IECError {
            errorMessage = error.description
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private extension IECValue {
    var isSimpleEditable: Bool {
        switch self {
        case .boolean, .int, .uint, .float, .visibleString, .mmsString: true
        default: false
        }
    }

    /// Parses a text draft back into this value's type. Complex values are
    /// returned unchanged so a dataset write can still include them.
    func edited(with text: String) -> IECValue? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .boolean:
            switch trimmed.lowercased() {
            case "true", "1", "on": return .boolean(true)
            case "false", "0", "off": return .boolean(false)
            default: return nil
            }
        case .int:
            guard let number = Int64(trimmed) else { return nil }
            return .int(number)
        case .uint:
            guard let number = UInt64(trimmed) else { return nil }
            return .uint(number)
        case .float:
            guard let number = Double(trimmed) else { return nil }
            return .float(number)
        case .visibleString:
            return .visibleString(trimmed)
        case .mmsString:
            return .mmsString(trimmed)
        default:
            return self
        }
    }
}
