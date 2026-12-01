// ControlSheet.swift — modal control dialog (UI-UX-SPEC §4.5, FR-030 –
// FR-039, NFR-SEC-01, SAD §6.2). Flow by ctlModel:
//   direct-normal   → operate
//   sbo-normal      → select → operate
//   direct-enhanced → operate → await CommandTermination
//   sbo-enhanced    → selectWithValue → operate → await CommandTermination
// Safety: operate always requires an explicit confirmation naming the object
// reference, control model and value (FR-038). Production-tagged profiles
// additionally require typing the object's last name component (NFR-SEC-01).
// Operate is never the default button — Return does not operate. The test
// flag defaults to off and interlock check to on (ControlParameters defaults).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

private enum FlowStep: Equatable {
    case select
    case operate
    case termination
}

private enum StepStatus: Equatable {
    case pending
    case current
    case done
    case failed
}

private enum ControlResult: Equatable {
    case success(String)
    case failure(String)
}

struct ControlSheet: View {
    let session: SessionViewModel
    let objectReference: String

    @Environment(\.dismiss) private var dismiss

    // Control session (created on appear through session.control).
    @State private var control: ControlObject?
    @State private var setupError: String?
    @State private var controlModel: ControlModel = .statusOnly
    @State private var ctlValType: MMSType = .noResponse

    // Current state row (stVal / q / t read with FC .st).
    @State private var currentValue: IECValue?
    @State private var currentQuality: QualityValue?
    @State private var currentTimestamp: IECTimestamp?
    @State private var stateReadError: String?

    // ctlVal editor state.
    @State private var booleanOpen = true
    @State private var numericText = ""

    // Parameters (FR-036; defaults match ControlParameters).
    @State private var originCategory: OriginCategory = .bayControl
    @State private var originIdentifier = ""
    @State private var ctlNumText = ""
    @State private var testFlag = false
    @State private var interlockCheck = true
    @State private var synchroCheck = false

    // Flow state (SAD §6.2).
    @State private var selected = false
    @State private var operated = false
    @State private var terminated: Bool?
    @State private var failedStep: FlowStep?
    @State private var busy = false
    @State private var result: ControlResult?
    @State private var showConfirmation = false
    @State private var confirmationText = ""
    @State private var terminationTask: Task<Void, Never>?

    private var isProduction: Bool { session.profile.isProduction }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                header
                if isProduction {
                    Banner(
                        kind: .alarm,
                        message: "Production IED — operate requires typed confirmation.",
                        systemImage: "exclamationmark.octagon.fill"
                    )
                }
                if let setupError {
                    failureCard("Control unavailable", message: setupError)
                    Spacer()
                } else if control == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Creating control session…")
                            .font(.callout)
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    Spacer()
                } else {
                    currentStateRow
                    ctlValEditor
                    parametersDisclosure
                    stepIndicator
                    resultArea
                    Spacer(minLength: 0)
                    buttonRow
                }
            }
            .padding(16)
            .frame(width: 520)
            .background(Color.naraOverlay)

            if showConfirmation {
                confirmationOverlay
            }
        }
        .task { await setup() }
        .onDisappear { terminationTask?.cancel() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Control")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                CopyableReference(text: objectReference)
            }
            Spacer()
            StatusChip(label: controlModel.label, systemImage: controlModelSymbol, kind: .lavender)
        }
    }

    private var controlModelSymbol: String {
        switch controlModel {
        case .statusOnly: "info.circle"
        case .directNormal, .directEnhanced: "bolt.fill"
        case .sboNormal, .sboEnhanced: "hand.raised.fill"
        }
    }

    // MARK: - Current state row

    private var currentStateRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Current state")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                Spacer()
                Button {
                    Task { await refreshCurrentState() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Re-read the current state (stVal, q, t)")
                .accessibilityLabel("Re-read current state")
                .disabled(session.state != .connected)
            }
            HStack(spacing: 10) {
                ValueText(value: currentValue)
                    .frame(width: 130, alignment: .leading)
                if let currentQuality {
                    StatusChip(
                        label: currentQuality.chipLabel,
                        systemImage: currentQuality.chipSymbol,
                        kind: currentQuality.chipKind
                    )
                }
                if let currentTimestamp {
                    Text(currentTimestamp.description)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextTertiary)
                        .help("Quality timestamp reported by the IED (UTC)")
                }
                if let stateReadError {
                    StatusChip(label: "Read failed", systemImage: "wifi.slash", kind: .offline)
                    Text(stateReadError)
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                        .lineLimit(1)
                }
                Spacer()
            }
        }
    }

    // MARK: - ctlVal editor

    private var ctlValEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Command value (ctlVal)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.naraTextSecondary)
            switch ctlValType {
            case .boolean:
                Picker("ctlVal", selection: $booleanOpen) {
                    Text("Open").tag(true)
                    Text("Close").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                .accessibilityLabel("ctlVal")
                .accessibilityHint("Command value sent to the IED: Open or Close")
            case .int8, .int16, .int32, .int64, .uint8, .uint16, .uint32, .uint64, .float32, .float64:
                HStack(spacing: 8) {
                    TextField("Value", text: $numericText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                        .accessibilityLabel("ctlVal")
                    Text(rangeHint)
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }
                if let ctlValError {
                    Text(ctlValError)
                        .font(.caption)
                        .foregroundStyle(Color.naraAlarmInk)
                        .accessibilityLabel("Invalid ctlVal: \(ctlValError)")
                }
            default:
                if ctlValType == .noResponse {
                    Text("The command value type could not be determined — control is unavailable.")
                        .font(.callout)
                        .foregroundStyle(Color.naraTextTertiary)
                } else {
                    Text("No editor for \(ctlValType.label) — this control cannot be operated from this build.")
                        .font(.callout)
                        .foregroundStyle(Color.naraTextTertiary)
                }
            }
        }
    }

    private var rangeHint: String {
        switch ctlValType {
        case .int8, .int16, .int32, .uint8, .uint16, .uint32:
            if let range = ctlValType.integerRange {
                return "\(range.lowerBound) … \(range.upperBound)"
            }
            return ""
        case .float32: return "32-bit float"
        default: return ""
        }
    }

    private var ctlValError: String? {
        switch ctlValType {
        case .boolean:
            return nil
        case .int8, .int16, .int32, .int64:
            guard let value = Int64(numericText) else { return "Enter an integer." }
            if let range = ctlValType.integerRange, !range.contains(value) {
                return "Value must be within \(range.lowerBound) … \(range.upperBound)."
            }
            return nil
        case .uint8, .uint16, .uint32, .uint64:
            guard let value = UInt64(numericText) else { return "Enter an unsigned integer." }
            if let range = ctlValType.integerRange, value > UInt64(range.upperBound) {
                return "Value must be within \(range.lowerBound) … \(range.upperBound)."
            }
            return nil
        case .float32, .float64:
            guard let parsed = Double(numericText) else { return "Enter a number." }
            if ctlValType == .float32, abs(parsed) > Double(Float.greatestFiniteMagnitude) {
                return "Value out of FLOAT32 range."
            }
            return nil
        default:
            return nil
        }
    }

    private func makeCtlVal() -> IECValue? {
        guard ctlValError == nil else { return nil }
        switch ctlValType {
        case .boolean:
            return .boolean(booleanOpen)
        case .int8, .int16, .int32, .int64:
            guard let value = Int64(numericText) else { return nil }
            return .int(value)
        case .uint8, .uint16, .uint32, .uint64:
            guard let value = UInt64(numericText) else { return nil }
            return .uint(value)
        case .float32, .float64:
            guard let value = Double(numericText) else { return nil }
            return .float(value)
        default:
            return nil
        }
    }

    private var ctlValDisplay: String {
        switch ctlValType {
        case .boolean: return booleanOpen ? "Open (true)" : "Close (false)"
        case .int8, .int16, .int32, .int64, .uint8, .uint16, .uint32, .uint64, .float32, .float64:
            return numericText
        default: return "—"
        }
    }

    // MARK: - Parameters

    private var parametersDisclosure: some View {
        DisclosureGroup {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Origin category (orCat)").foregroundStyle(Color.naraTextSecondary)
                    Picker("", selection: $originCategory) {
                        ForEach(OriginCategory.allCases, id: \.self) { category in
                            Text(category.label).tag(category)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                    .accessibilityLabel("Origin category")
                }
                GridRow {
                    Text("Origin identifier (orIdent)").foregroundStyle(Color.naraTextSecondary)
                    TextField("Optional", text: $originIdentifier)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 170)
                        .accessibilityLabel("Origin identifier")
                }
                GridRow {
                    Text("ctlNum").foregroundStyle(Color.naraTextSecondary)
                    TextField("0 = automatic", text: $ctlNumText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 170)
                        .accessibilityLabel("Command number")
                }
                GridRow {
                    Text("Test").foregroundStyle(Color.naraTextSecondary)
                    Toggle("Test", isOn: $testFlag)
                        .labelsHidden()
                        .accessibilityLabel("Test flag")
                }
                GridRow {
                    Text("Interlock check").foregroundStyle(Color.naraTextSecondary)
                    Toggle("Interlock check", isOn: $interlockCheck)
                        .labelsHidden()
                        .accessibilityLabel("Interlock check")
                }
                GridRow {
                    Text("Synchro check").foregroundStyle(Color.naraTextSecondary)
                    Toggle("Synchro check", isOn: $synchroCheck)
                        .labelsHidden()
                        .accessibilityLabel("Synchro check")
                }
            }
            .padding(.top, 4)
        } label: {
            Text("Parameters")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.naraTextSecondary)
        }
    }

    // MARK: - Step indicator

    @ViewBuilder private var stepIndicator: some View {
        if !stepStatuses.isEmpty {
            ControlStepIndicator(steps: stepStatuses)
        } else if controlModel == .statusOnly {
            StatusChip(label: "Status only — no control services", systemImage: "info.circle.fill", kind: .offline)
        }
    }

    private var stepStatuses: [(title: String, status: StepStatus)] {
        switch controlModel {
        case .statusOnly:
            return []
        case .sboNormal:
            return [
                ("Select", statusFor(.select)),
                ("Operate", statusFor(.operate)),
            ]
        case .sboEnhanced:
            return [
                ("Select", statusFor(.select)),
                ("Operate", statusFor(.operate)),
                ("Termination", statusFor(.termination)),
            ]
        case .directNormal:
            return [("Operate", statusFor(.operate))]
        case .directEnhanced:
            return [
                ("Operate", statusFor(.operate)),
                ("Termination", statusFor(.termination)),
            ]
        }
    }

    private func statusFor(_ step: FlowStep) -> StepStatus {
        if failedStep == step { return .failed }
        switch step {
        case .select:
            return selected ? .done : .current
        case .operate:
            if operated || terminated == true { return .done }
            if controlModel.isSBO && !selected { return .pending }
            return .current
        case .termination:
            if terminated == true { return .done }
            if terminated == false { return .failed }
            return operated ? .current : .pending
        }
    }

    // MARK: - Result area

    @ViewBuilder private var resultArea: some View {
        if let result {
            switch result {
            case .success(let message):
                HStack(spacing: 8) {
                    StatusChip(label: message, systemImage: "checkmark.circle.fill", kind: .good)
                    Spacer()
                }
            case .failure(let message):
                failureCard("Operate failed", message: message)
            }
        }
    }

    private func failureCard(_ title: String, message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(Color.naraAlarmInk)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.naraAlarmInk)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.naraAlarmInk)
                    .textSelection(.enabled)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.naraAlarmFill, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(message)")
    }

    // MARK: - Buttons

    private var buttonRow: some View {
        HStack(spacing: 10) {
            Spacer()
            Button("Cancel") { cancelSelection() }
                .keyboardShortcut(.cancelAction)
                .disabled(busy)
            if controlModel.isSBO {
                Button("Select") {
                    Task { await performSelect() }
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .disabled(!canSelect || busy)
            }
            if controlModel != .statusOnly {
                Button(operateButtonTitle) { showConfirmation = true }
                    .buttonStyle(.borderedProminent)
                    .tint(isProduction ? Color.naraAlarmSolid : Color.naraLavenderSolid)
                    .disabled(!canOperate || busy)
                    .help("Operate sends the command value to the IED after confirmation")
            }
        }
    }

    private var operateButtonTitle: String {
        isProduction ? "Operate on Production IED" : "Operate"
    }

    private var canSelect: Bool {
        guard control != nil, !selected, !operated else { return false }
        switch controlModel {
        case .sboNormal: return true
        case .sboEnhanced: return makeCtlVal() != nil
        default: return false
        }
    }

    private var canOperate: Bool {
        guard control != nil, controlModel != .statusOnly, makeCtlVal() != nil else { return false }
        switch controlModel {
        case .sboNormal, .sboEnhanced: return selected
        case .directNormal, .directEnhanced: return true
        case .statusOnly: return false
        }
    }

    // MARK: - Confirmation (FR-038, NFR-SEC-01)

    private var confirmationOverlay: some View {
        ZStack {
            Color.naraShadow.opacity(0.35)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("Confirm operate")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                Text("Operating a data object changes the state of the connected IED.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                Divider()
                confirmationRow("Object", value: objectReference, monospaced: true)
                confirmationRow("Control model", value: controlModel.label)
                Text(IECGlossary.controlModel(controlModel).summary(languageCode: IECGlossary.preferredLanguageCode()))
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                confirmationRow("Value", value: ctlValDisplay, monospaced: true)
                if isProduction {
                    Text("Production IED — type the object name to confirm:")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.naraAlarmInk)
                    TextField("Object name", text: $confirmationText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Object name confirmation")
                    Text("Type “\(lastNameComponent)” exactly.")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }
                HStack {
                    Spacer()
                    Button("Cancel") {
                        showConfirmation = false
                        confirmationText = ""
                    }
                    Button(operateButtonTitle) {
                        showConfirmation = false
                        confirmationText = ""
                        Task { await performOperate() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isProduction ? Color.naraAlarmSolid : Color.naraLavenderSolid)
                    .disabled(isProduction && !productionConfirmationMatches)
                }
            }
            .padding(20)
            .frame(width: 440)
            .background(Color.naraOverlay, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.naraBorderDefault, lineWidth: 1)
            )
        }
    }

    private func confirmationRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
                .frame(width: 90, alignment: .leading)
            Text(value)
                .font(monospaced ? .system(size: 11, design: .monospaced) : .callout)
                .foregroundStyle(Color.naraTextPrimary)
                .textSelection(.enabled)
        }
    }

    private var productionConfirmationMatches: Bool {
        confirmationText.trimmingCharacters(in: .whitespacesAndNewlines) == lastNameComponent
    }

    private var lastNameComponent: String {
        objectReference.split(separator: ".").last.map(String.init) ?? objectReference
    }

    // MARK: - Control flow (SAD §6.2)

    private func setup() async {
        guard control == nil else { return }
        guard session.state == .connected else {
            setupError = "Not connected to the IED."
            return
        }
        do {
            let object = try await session.control(objectReference)
            let model = await object.controlModel
            let type = await detectCtlValType() ?? .noResponse
            control = object
            controlModel = model
            ctlValType = type
            if model.isEnhanced {
                startTerminationListener()
            }
        } catch let error as IECError {
            setupError = error.description
        } catch {
            setupError = error.localizedDescription
        }
        await refreshCurrentState()
    }

    /// `ControlObject.ctlValType` is internal to IEC61850Kit, so the sheet
    /// infers the command-value type by reading the Oper (SBO, SBOw)
    /// structure with FC=CO: the first structure member is ctlVal and its
    /// decoded IECValue case carries the MMS type. Exact integer widths are
    /// not recoverable this way; the editor validates as the widest type
    /// and the IED remains the final authority (AddCause on rejection).
    private func detectCtlValType() async -> MMSType? {
        let candidates = [
            objectReference + ".Oper",
            objectReference + ".SBO",
            objectReference + ".SBOw",
        ]
        for candidate in candidates {
            guard case .success(let value) = await session.readValue(candidate, fc: .co) else { continue }
            let member: IECValue
            if case .structure(let members) = value {
                guard let first = members.first else { continue }
                member = first
            } else {
                member = value
            }
            switch member {
            case .boolean: return .boolean
            case .int: return .int64
            case .uint: return .uint64
            case .float: return .float64
            default: return nil
            }
        }
        return nil
    }

    private func refreshCurrentState() async {
        guard session.state == .connected else { return }
        let readResult = await session.readValue(objectReference, fc: .st)
        switch readResult {
        case .success(let value):
            if case .structure(let members) = value {
                let extracted = Self.extractState(members)
                currentValue = extracted.value
                currentQuality = extracted.quality
                currentTimestamp = extracted.timestamp
                stateReadError = nil
                if extracted.value == nil {
                    await refreshStateFromAttributes()
                }
            } else {
                currentValue = value
                currentQuality = nil
                currentTimestamp = nil
                stateReadError = nil
            }
        case .failure(let error):
            stateReadError = error.description
        }
    }

    /// Fallback when the IED does not return the DO structure: read the
    /// stVal / q / t data attributes individually (all FC=ST).
    private func refreshStateFromAttributes() async {
        if case .success(let value) = await session.readValue(objectReference + ".stVal", fc: .st) {
            currentValue = value
            stateReadError = nil
        }
        if case .success(let qualityValue) = await session.readValue(objectReference + ".q", fc: .st) {
            if case .quality(let quality) = qualityValue { currentQuality = quality }
        }
        if case .success(let timeValue) = await session.readValue(objectReference + ".t", fc: .st) {
            switch timeValue {
            case .utcTime(let timestamp), .binaryTime(let timestamp): currentTimestamp = timestamp
            default: break
            }
        }
    }

    private static func extractState(
        _ members: [IECValue]
    ) -> (value: IECValue?, quality: QualityValue?, timestamp: IECTimestamp?) {
        var value: IECValue?
        var quality: QualityValue?
        var timestamp: IECTimestamp?
        for member in members {
            switch member {
            case .quality(let q): quality = q
            case .utcTime(let t), .binaryTime(let t): timestamp = t
            default:
                if value == nil { value = member }
            }
        }
        return (value, quality, timestamp)
    }

    private func applyParameters() async {
        guard let control else { return }
        let parameters = ControlParameters(
            originCategory: originCategory,
            originIdentifier: originIdentifier,
            ctlNum: UInt8(ctlNumText) ?? 0,
            test: testFlag,
            interlockCheck: interlockCheck,
            synchroCheck: synchroCheck
        )
        await control.apply(parameters)
    }

    private func performSelect() async {
        guard let control else { return }
        await applyParameters()
        busy = true
        defer { busy = false }
        failedStep = nil
        do {
            switch controlModel {
            case .sboNormal:
                try await control.select()
            case .sboEnhanced:
                guard let value = makeCtlVal() else { return }
                try await control.selectWithValue(value)
            default:
                return
            }
            selected = true
            result = .success("Selection complete — choose Operate to execute.")
        } catch let error as IECError {
            handleError(error, step: .select)
        } catch {
            failedStep = .select
            result = .failure(error.localizedDescription)
        }
    }

    private func performOperate() async {
        guard let control, let value = makeCtlVal() else { return }
        await applyParameters()
        busy = true
        defer { busy = false }
        failedStep = nil
        do {
            try await control.operate(value)
            operated = true
            if !controlModel.isEnhanced {
                result = .success("Operate completed.")
                await refreshCurrentState()
            }
            // Enhanced: the termination listener reports CommandTermination±.
        } catch let error as IECError {
            handleError(error, step: .operate)
        } catch {
            failedStep = .operate
            result = .failure(error.localizedDescription)
        }
    }

    private func handleError(_ error: IECError, step: FlowStep) {
        failedStep = step
        switch error {
        case .control(let failure):
            result = .failure("Operate failed — \(failure.plainLanguage) (ctlNum \(failure.ctlNum))")
        default:
            result = .failure(error.description)
        }
    }

    private func cancelSelection() {
        guard let control, selected else {
            dismiss()
            return
        }
        Task {
            busy = true
            defer { busy = false }
            do {
                try await control.cancel()
            } catch {
                // Cancellation failure is non-fatal; the sheet closes anyway.
            }
            selected = false
            operated = false
            terminated = nil
            failedStep = nil
            dismiss()
        }
    }

    private func startTerminationListener() {
        guard let control, terminationTask == nil else { return }
        terminationTask = Task {
            for await termination in control.terminations {
                handleTermination(termination)
            }
        }
    }

    private func handleTermination(_ termination: CommandTermination) {
        guard controlModel.isEnhanced, operated, terminated == nil else { return }
        if termination.positive {
            terminated = true
            result = .success("Operate completed — CommandTermination+ received.")
        } else {
            terminated = false
            failedStep = .termination
            let message = termination.failure?.plainLanguage
                ?? "Operate failed — negative CommandTermination."
            result = .failure(message)
        }
        Task { await refreshCurrentState() }
    }
}

// MARK: - Step indicator

private struct ControlStepIndicator: View {
    struct Step: Identifiable {
        let id: Int
        let title: String
        let status: StepStatus
    }

    let steps: [Step]

    init(steps: [(title: String, status: StepStatus)]) {
        self.steps = steps.enumerated().map { index, entry in
            Step(id: index, title: entry.title, status: entry.status)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(steps) { step in
                HStack(spacing: 5) {
                    ZStack {
                        Circle()
                            .fill(step.status.badgeFill)
                            .frame(width: 18, height: 18)
                        switch step.status {
                        case .done:
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.naraTextOnAccent)
                        case .failed:
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.naraTextOnAccent)
                        case .current:
                            Text("\(step.id + 1)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.naraTextOnAccent)
                        case .pending:
                            Text("\(step.id + 1)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.naraTextSecondary)
                        }
                    }
                    Text(step.title)
                        .font(.caption.weight(step.status == .current ? .semibold : .regular))
                        .foregroundStyle(step.status.textColor)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "Step \(step.id + 1) of \(steps.count): \(step.title), \(step.status.accessibilityDescription)"
                )
                if step.id < steps.count - 1 {
                    Rectangle()
                        .fill(step.status == .done ? Color.naraGoodMid : Color.naraBorderDefault)
                        .frame(width: 18, height: 2)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private extension StepStatus {
    var badgeFill: Color {
        switch self {
        case .current: .naraLavenderMid
        case .done: .naraGoodMid
        case .failed: .naraAlarmMid
        case .pending: .naraBorderDefault
        }
    }

    var textColor: Color {
        switch self {
        case .current: .naraLavenderInk
        case .done: .naraGoodInk
        case .failed: .naraAlarmInk
        case .pending: .naraTextTertiary
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .pending: "pending"
        case .current: "in progress"
        case .done: "completed"
        case .failed: "failed"
        }
    }
}
