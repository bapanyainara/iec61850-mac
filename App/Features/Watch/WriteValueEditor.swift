// WriteValueEditor.swift — type-specific write editor (⌘E, FR-022):
// toggle for BOOLEAN, field + stepper with range hint for INTn/UINTn,
// locale-aware decimal field for FLOAT, length-limited field for strings,
// hex field for OctetString, checkbox grid for BitString (and Quality),
// ISO 8601 field for timestamps. Primary "Write" button with result chip and
// human-readable error mapping (FR-023, UI-UX-SPEC §4.4).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct WriteValueEditor: View {
    let session: SessionViewModel
    let node: BrowserNode

    @Environment(\.dismiss) private var dismiss

    @State private var inferredType: MMSType?
    @State private var inferenceFailed: String?
    @State private var phase: Phase = .editing

    @State private var boolValue = false
    @State private var intText = ""
    @State private var uintText = ""
    @State private var floatValue: Double = 0
    @State private var stringText = ""
    @State private var hexText = ""
    @State private var bitValues: [Bool] = []
    @State private var utcText = ""

    private enum Phase: Equatable {
        case editing
        case writing
        case success(String)
        case failure(String)
    }

    /// MMS type: from the node (set by a previous read) or inferred from the
    /// value read on open.
    private var type: MMSType? { node.mmsType ?? inferredType }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(node.name)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
            Text(node.reference)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.naraTextTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(node.reference)
            if let type {
                HStack(spacing: 6) {
                    Text("MMS type")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextSecondary)
                    Text(type.label)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                }
                .accessibilityElement(children: .combine)
            } else if inferenceFailed == nil {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Determining MMS type…")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextSecondary)
                }
            }
            Divider()
            control
            if let hint = hintText {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            if let validation = validationMessage {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.naraAlarmMid)
                    Text(validation)
                        .foregroundStyle(Color.naraAlarmInk)
                }
                .font(.caption)
                .accessibilityElement(children: .combine)
            }
            if let failed = inferenceFailed {
                Text(failed)
                    .font(.caption)
                    .foregroundStyle(Color.naraAlarmInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            resultArea
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Write") { performWrite() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.naraLavenderSolid)
                    .foregroundStyle(Color.naraTextOnAccent)
                    .disabled(!canWrite)
                    .accessibilityLabel("Write value to \(node.name)")
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(Color.naraOverlay)
        .task { await loadTypeAndSeed() }
        .onAppear { reconcileBitValues() }
        .onChange(of: node.mmsType) {
            reconcileBitValues()
        }
    }

    // MARK: - Type inference & seeding

    private func loadTypeAndSeed() async {
        if node.mmsType == nil, let fc = node.functionalConstraint {
            let result = await session.readValue(node.reference, fc: fc)
            switch result {
            case .success(let value):
                if let mapped = Self.typeFromValue(value) {
                    inferredType = mapped
                } else {
                    inferenceFailed = "The attribute's value type cannot be edited (data access error or empty value)."
                }
            case .failure(let error):
                inferenceFailed = "Could not read the attribute to infer its type: \(error.description)"
            }
        }
        if let value = node.value {
            seed(from: value)
        }
        reconcileBitValues()
    }

    /// Maps the value read on open to an MMS type when the node has none
    /// (SessionViewModel does not expose the client, so the type is inferred
    /// from the returned IECValue, FR-022).
    static func typeFromValue(_ value: IECValue) -> MMSType? {
        switch value {
        case .boolean: .boolean
        case .int: .int64
        case .uint: .uint64
        case .float: .float64
        case .bitString(let bits): .bitString(size: bits.bitCount)
        case .octetString(let data): .octetString(maxSize: max(data.count, 1))
        case .visibleString(let text): .visibleString(maxSize: max(text.count, 1))
        case .mmsString(let text): .mmsString(maxSize: max(text.count, 1))
        case .utcTime: .utcTime
        case .binaryTime: .binaryTime(size: 8)
        case .quality: .quality
        case .structure(let members): .structure(members.map { typeFromValue($0) ?? .noResponse })
        case .array: .array(element: .noResponse, count: 0)
        case .dataAccessError, .empty: nil
        }
    }

    private func seed(from value: IECValue) {
        switch value {
        case .boolean(let v): boolValue = v
        case .int(let v): intText = String(v)
        case .uint(let v): uintText = String(v)
        case .float(let v): floatValue = v
        case .octetString(let data):
            hexText = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        case .visibleString(let s), .mmsString(let s): stringText = s
        case .bitString(let bits): bitValues = bits.bitValues
        case .utcTime(let t), .binaryTime(let t): utcText = t.description
        case .quality(let q):
            var bits = Array(repeating: false, count: 14)
            let raw = q.raw
            for index in 0..<14 {
                bits[index] = (raw & (1 << UInt16(index))) != 0
            }
            bitValues = bits
        default: break
        }
    }

    private func reconcileBitValues() {
        guard let type else { return }
        let expected: Int?
        switch type {
        case .bitString(let size): expected = size
        case .quality: expected = 14
        default: expected = nil
        }
        if let expected, bitValues.count != expected {
            bitValues = Array(repeating: false, count: expected)
        }
    }

    // MARK: - Type-specific controls

    @ViewBuilder
    private var control: some View {
        if let type {
            switch type {
            case .boolean:
                Toggle("Value", isOn: $boolValue)
                    .toggleStyle(.switch)
                    .accessibilityLabel("New value for \(node.name), boolean")
            case .int8, .int16, .int32, .int64:
                integerControl(unsigned: false)
            case .uint8, .uint16, .uint32, .uint64:
                integerControl(unsigned: true)
            case .float32, .float64:
                TextField("Value", value: $floatValue, format: .number.precision(.fractionLength(8)))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
                    .accessibilityLabel("New value for \(node.name), floating point number")
            case .visibleString(let max), .mmsString(let max):
                stringControl(max: max)
            case .octetString:
                VStack(alignment: .leading, spacing: 4) {
                    TextField("Hex bytes", text: $hexText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                        .accessibilityLabel("New value for \(node.name), hexadecimal octet string")
                    Text("Enter bytes as hex, e.g. 01 A0 FF.")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }
            case .bitString(let size):
                bitGrid(size: size, named: { "Bit \($0)" })
            case .quality:
                VStack(alignment: .leading, spacing: 4) {
                    bitGrid(size: 14, named: qualityBitName)
                    Text("Quality bits: validity, detail, source, test, operatorBlocked, derived.")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }
            case .utcTime, .binaryTime:
                TextField("ISO 8601 UTC", text: $utcText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .accessibilityLabel("New value for \(node.name), ISO 8601 UTC timestamp")
            default:
                Text("Structured values cannot be edited in this editor yet.")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
            }
        }
    }

    @ViewBuilder
    private func integerControl(unsigned: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let members = session.sclLabels?.annotation(for: node.reference)?.enumeration, !members.isEmpty {
                Picker("Enumeration", selection: Binding(
                    get: { Int(unsigned ? uintText : intText) ?? members[0].ordinal },
                    set: { value in
                        if unsigned {
                            uintText = String(value)
                        } else {
                            intText = String(value)
                        }
                    }
                )) {
                    ForEach(members) { member in
                        Text("\(member.ordinal) · \(member.text)").tag(member.ordinal)
                    }
                }
                .accessibilityLabel("Enumeration for \(node.name)")
            }
            HStack(spacing: 6) {
            TextField("Value", text: unsigned ? $uintText : $intText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)
                .accessibilityLabel(
                    "New value for \(node.name), \(unsigned ? "unsigned" : "signed") integer"
                )
            if unsigned {
                Stepper("Value", value: uintStepperBinding(), in: 0...UInt64(Int64.max), step: 1)
                    .labelsHidden()
                    .controlSize(.small)
            } else {
                Stepper(
                    "Value",
                    value: intStepperBinding(),
                    in: type?.integerRange ?? (Int64.min...Int64.max),
                    step: 1
                )
                .labelsHidden()
                .controlSize(.small)
            }
            }
        }
    }

    private func intStepperBinding() -> Binding<Int64> {
        Binding(
            get: { Int64(intText.trimmingCharacters(in: .whitespaces)) ?? 0 },
            set: { intText = String($0) }
        )
    }

    private func uintStepperBinding() -> Binding<UInt64> {
        Binding(
            get: { UInt64(uintText.trimmingCharacters(in: .whitespaces)) ?? 0 },
            set: { uintText = String($0) }
        )
    }

    private func stringControl(max: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Value", text: Binding(
                get: { stringText },
                set: { stringText = String($0.prefix(max)) }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(width: 220)
            .accessibilityLabel("New value for \(node.name), text of at most \(max) characters")
            Text("\(stringText.count)/\(max) characters")
                .font(.caption)
                .foregroundStyle(stringText.count >= max ? Color.naraAlarmInk : Color.naraTextTertiary)
                .accessibilityLabel("\(stringText.count) of \(max) characters")
        }
    }

    private func bitGrid(size: Int, named: @escaping (Int) -> String) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 100), alignment: .leading)],
            alignment: .leading,
            spacing: 4
        ) {
            ForEach(0..<size, id: \.self) { index in
                Toggle(named(index), isOn: bitBinding(index))
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .accessibilityLabel(named(index))
            }
        }
    }

    private func bitBinding(_ index: Int) -> Binding<Bool> {
        Binding(
            get: { bitValues.indices.contains(index) ? bitValues[index] : false },
            set: { newValue in
                if bitValues.indices.contains(index) {
                    bitValues[index] = newValue
                }
            }
        )
    }

    private func qualityBitName(_ index: Int) -> String {
        switch index {
        case 0: "validity bit 0"
        case 1: "validity bit 1"
        case 2: "overflow"
        case 3: "out of range"
        case 4: "bad reference"
        case 5: "oscillatory"
        case 6: "failure"
        case 7: "old data"
        case 8: "inconsistent"
        case 9: "inaccurate"
        case 10: "substituted"
        case 11: "test"
        case 12: "operator blocked"
        case 13: "derived"
        default: "bit \(index)"
        }
    }

    // MARK: - Validation & value building (FR-022)

    private var hintText: String? {
        guard let type else { return nil }
        switch type {
        case .int8, .int16, .int32, .int64, .uint8, .uint16, .uint32, .uint64:
            if let range = type.integerRange {
                return "Range: \(range.lowerBound) … \(range.upperBound)"
            }
            return nil
        case .float32:
            return "Single precision; locale-aware decimal."
        case .float64:
            return "Double precision; locale-aware decimal."
        default:
            return nil
        }
    }

    private var validationMessage: String? {
        guard let type else { return nil }
        switch type {
        case .int8, .int16, .int32, .int64:
            let trimmed = intText.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let value = Int64(trimmed) else { return "Enter a whole number." }
            if let range = type.integerRange, !range.contains(value) {
                return "Value must be within \(range.lowerBound) … \(range.upperBound)."
            }
            return nil
        case .uint8, .uint16, .uint32, .uint64:
            let trimmed = uintText.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let value = UInt64(trimmed) else {
                return "Enter a non-negative whole number."
            }
            if let range = type.integerRange, value > UInt64(range.upperBound) {
                return "Value must be at most \(range.upperBound)."
            }
            return nil
        case .float32, .float64:
            if floatValue.isNaN || floatValue.isInfinite { return "Enter a finite number." }
            return nil
        case .visibleString, .mmsString:
            return nil // length enforced by truncation
        case .octetString(let max):
            guard let data = Self.parseHex(hexText) else { return "Enter bytes as hex (e.g. 01 A0 FF)." }
            if data.count > max { return "At most \(max) bytes." }
            return nil
        case .bitString(let size):
            if bitValues.count != size { return "Expected \(size) bits." }
            return nil
        case .quality:
            return nil
        case .utcTime, .binaryTime:
            let trimmed = utcText.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return "Enter an ISO 8601 UTC timestamp." }
            if Self.parseISODate(trimmed) == nil {
                return "Enter a valid ISO 8601 UTC timestamp, e.g. 2026-11-30T12:44:15Z."
            }
            return nil
        default:
            return nil
        }
    }

    private var writeValue: IECValue? {
        guard let type else { return nil }
        switch type {
        case .boolean:
            return .boolean(boolValue)
        case .int8, .int16, .int32, .int64:
            guard let value = Int64(intText.trimmingCharacters(in: .whitespaces)) else { return nil }
            if let range = type.integerRange, !range.contains(value) { return nil }
            return .int(value)
        case .uint8, .uint16, .uint32, .uint64:
            guard let value = UInt64(uintText.trimmingCharacters(in: .whitespaces)) else { return nil }
            if let range = type.integerRange, value > UInt64(range.upperBound) { return nil }
            return .uint(value)
        case .float32, .float64:
            guard !floatValue.isNaN, !floatValue.isInfinite else { return nil }
            return .float(floatValue)
        case .visibleString(let max):
            guard stringText.count <= max else { return nil }
            return .visibleString(stringText)
        case .mmsString(let max):
            guard stringText.count <= max else { return nil }
            return .mmsString(stringText)
        case .octetString(let max):
            guard let data = Self.parseHex(hexText), data.count <= max else { return nil }
            return .octetString(data)
        case .bitString(let size):
            guard bitValues.count == size else { return nil }
            return .bitString(BitString(bits: bitValues))
        case .quality:
            guard let quality = buildQuality() else { return nil }
            return .quality(quality)
        case .utcTime:
            guard let date = Self.parseISODate(utcText.trimmingCharacters(in: .whitespaces)) else { return nil }
            return .utcTime(IECTimestamp(milliseconds: Int64((date.timeIntervalSince1970 * 1000).rounded())))
        case .binaryTime:
            guard let date = Self.parseISODate(utcText.trimmingCharacters(in: .whitespaces)) else { return nil }
            return .binaryTime(IECTimestamp(milliseconds: Int64((date.timeIntervalSince1970 * 1000).rounded())))
        default:
            return nil
        }
    }

    private var canWrite: Bool {
        phase != .writing
            && type != nil
            && writeValue != nil
            && validationMessage == nil
            && session.state == .connected
    }

    private func buildQuality() -> QualityValue? {
        guard bitValues.count == 14 else { return nil }
        func bit(_ index: Int) -> Bool {
            bitValues.indices.contains(index) ? bitValues[index] : false
        }
        let validityRaw = (bit(1) ? 2 : 0) + (bit(0) ? 1 : 0)
        guard let validity = QualityValue.Validity(rawValue: UInt16(validityRaw)) else { return nil }
        return QualityValue(
            validity: validity,
            overflow: bit(2),
            outOfRange: bit(3),
            badReference: bit(4),
            oscillatory: bit(5),
            failure: bit(6),
            oldData: bit(7),
            inconsistent: bit(8),
            inaccurate: bit(9),
            sourceSubstituted: bit(10),
            test: bit(11),
            operatorBlocked: bit(12),
            derived: bit(13)
        )
    }

    // MARK: - Write (FR-023)

    private func performWrite() {
        guard let value = writeValue, let fc = node.functionalConstraint else { return }
        phase = .writing
        Task {
            do {
                try await session.write(node.reference, fc: fc, value: value)
                phase = .success("Write succeeded")
                await session.read(node)
            } catch let error as IECError {
                phase = .failure(error.description)
            } catch {
                phase = .failure(error.localizedDescription)
            }
        }
    }

    @ViewBuilder
    private var resultArea: some View {
        switch phase {
        case .editing:
            EmptyView()
        case .writing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Writing…")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Writing value")
        case .success(let message):
            StatusChip(label: message, systemImage: "checkmark.circle.fill", kind: .good)
        case .failure(let message):
            VStack(alignment: .leading, spacing: 4) {
                StatusChip(label: "Write failed", systemImage: "xmark.octagon.fill", kind: .alarm)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.naraAlarmInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Write failed: \(message)")
        }
    }

    // MARK: - Parsing helpers

    /// Parses "01 A0 FF", "01:A0:FF" or "01A0FF" into bytes.
    static func parseHex(_ text: String) -> Data? {
        let cleaned = text
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .uppercased()
        guard !cleaned.isEmpty,
              cleaned.count.isMultiple(of: 2),
              cleaned.allSatisfy(\.isHexDigit)
        else { return nil }
        var bytes = Data()
        bytes.reserveCapacity(cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        return bytes
    }

    static func parseISODate(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        return plain.date(from: text)
    }
}
