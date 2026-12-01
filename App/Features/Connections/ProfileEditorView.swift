// ProfileEditorView.swift — the connection profile form used by the
// connection manager (UI-UX-SPEC §4.2, FR-001): General, Endpoint,
// Timeouts, ACSE (disclosure) and Notes. The draft is a value-type
// ConnectionProfile owned by the presenting view (@State there, @Binding
// here); the ACSE password is a separate string that is only written to
// the Keychain on Save (FR-002, NFR-SEC-04).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

/// The six brand accents available as profile color tags (UI-UX-SPEC §4.2).
/// Color is never the only signal: the tag name is always shown as text.
enum ProfileColorTag: Int, CaseIterable, Identifiable {
    case lavender, mint, peach, sky, butter, rose

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .lavender: "Lavender"
        case .mint: "Mint"
        case .peach: "Peach"
        case .sky: "Sky"
        case .butter: "Butter"
        case .rose: "Rose"
        }
    }

    var color: Color {
        switch self {
        case .lavender: .naraLavenderMid
        case .mint: .naraMintMid
        case .peach: .naraPeachMid
        case .sky: .naraSkyMid
        case .butter: .naraButterMid
        case .rose: .naraRoseMid
        }
    }

    static func tag(for index: Int) -> ProfileColorTag {
        ProfileColorTag(rawValue: index) ?? .lavender
    }

    static func color(for index: Int) -> Color {
        tag(for: index).color
    }

    static func name(for index: Int) -> String {
        tag(for: index).name
    }
}

struct ProfileEditorView: View {
    @Binding var profile: ConnectionProfile
    @Binding var password: String
    @Binding var tlsPassphrase: String
    @Binding var importedTLSKey: Data?
    @Binding var removeStoredTLSKey: Bool
    var keychainKeyPresent: Bool

    @State private var acseDisclosed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sectionCard("General") {
                    formRow("Name") {
                        TextField("e.g. Bay relay 1", text: $profile.name)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                            .accessibilityLabel("Profile name")
                            .help("Display name of this connection profile")
                    }
                    formRow("Color tag", hint: nil) { colorTagPicker }
                    formRow("Production") { productionRow }
                }

                sectionCard("Endpoint") {
                    formRow("Host") {
                        TextField("192.168.0.10", text: $profile.host)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                            .accessibilityLabel("Host")
                            .help("IPv4, IPv6 or DNS name of the IED")
                    }
                    formRow("Port", hint: "102 MMS · 3782 TLS") { portRow }
                    formRow("Local address") {
                        TextField("optional", text: localAddressBinding)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                            .accessibilityLabel("Local address")
                            .help("Optional local bind address (IP or hostname)")
                    }
                }

                sectionCard("Timeouts") {
                    formRow("Connect timeout", hint: "ms") { connectTimeoutRow }
                    formRow("Request timeout", hint: "ms") { requestTimeoutRow }
                    formRow("Auto-reconnect") { autoReconnectRow }
                }

                DisclosureGroup(isExpanded: $acseDisclosed) {
                    VStack(alignment: .leading, spacing: 10) {
                        acseTextField("Remote AP-title", placeholder: "e.g. 1 3 9999 33",
                                      binding: acseBinding(\.remoteAPTitle),
                                      help: "Remote (server) AP-title; empty = don't send")
                        acseTextField("Local AP-title", placeholder: "default when empty",
                                      binding: acseBinding(\.localAPTitle),
                                      help: "Local AP-title; empty = library default")
                        formRow("AE qualifier", hint: "optional, 0–255") {
                            TextField("0–255", text: aeQualifierBinding)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                                .accessibilityLabel("AE qualifier")
                                .help("AE-qualifier byte of the AP-title (0–255)")
                        }
                        acseTextField("P selector (hex)", placeholder: "00 01",
                                      binding: acseBinding(\.presentationSelectorHex),
                                      help: "Presentation selector as hex bytes, e.g. 00 01 00 00")
                        acseTextField("S selector (hex)", placeholder: "00 01",
                                      binding: acseBinding(\.sessionSelectorHex),
                                      help: "Session selector as hex bytes")
                        acseTextField("T selector (hex)", placeholder: "00 01",
                                      binding: acseBinding(\.transportSelectorHex),
                                      help: "Transport selector as hex bytes")
                        formRow("Password", hint: "Keychain") {
                            SecureField("ACSE password", text: $password)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                                .accessibilityLabel("ACSE password")
                                .help("Password authentication, stored in the macOS Keychain (FR-002)")
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.naraBorderSubtle))
                    .padding(.top, 2)
                } label: {
                    sectionLabel("ACSE")
                }
                .accessibilityLabel("ACSE parameters")

                TLSProfileSection(
                    profile: $profile,
                    passphrase: $tlsPassphrase,
                    importedKey: $importedTLSKey,
                    removeStoredKey: $removeStoredTLSKey,
                    keychainKeyPresent: keychainKeyPresent
                )

                sectionCard("Notes") {
                    TextEditor(text: $profile.notes)
                        .font(.callout)
                        .frame(height: 72)
                        .padding(6)
                        .scrollContentBackground(.hidden)
                        .background(Color.naraRowAlt, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.naraBorderSubtle))
                        .accessibilityLabel("Notes")
                        .help("Free-form notes shown with this profile")
                }
            }
            .padding(16)
        }
        .background(Color.naraBase)
    }

    // MARK: - Rows

    private var colorTagPicker: some View {
        HStack(spacing: 8) {
            ForEach(ProfileColorTag.allCases) { tag in
                Button {
                    profile.colorTag = tag.rawValue
                } label: {
                    ZStack {
                        Circle()
                            .fill(tag.color)
                            .frame(width: 18, height: 18)
                        if profile.colorTag == tag.rawValue {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.naraTextOnAccent)
                        }
                    }
                    .overlay(
                        Circle().strokeBorder(
                            profile.colorTag == tag.rawValue
                                ? Color.naraBorderStrong
                                : Color.naraBorderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(.plain)
                .help("Color tag: \(tag.name)")
                .accessibilityLabel("Color tag \(tag.name)")
                .accessibilityAddTraits(profile.colorTag == tag.rawValue ? .isSelected : [])
            }
            Text(ProfileColorTag.name(for: profile.colorTag))
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
            Spacer(minLength: 0)
        }
    }

    private var productionRow: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $profile.isProduction)
                .labelsHidden()
                .help("Production IEDs require extra confirmation before operating (NFR-SEC-01)")
                .accessibilityLabel("Production profile")
            Text("Tag as production IED")
                .foregroundStyle(Color.naraTextPrimary)
            if profile.isProduction {
                StatusChip(label: "Production", systemImage: "exclamationmark.triangle.fill", kind: .alarm)
            }
        }
    }

    private var portRow: some View {
        HStack(spacing: 8) {
            Stepper("Port", value: portBinding, in: 1...65_535)
                .labelsHidden()
                .accessibilityLabel("Port")
                .help("TCP port of the IED; 102 MMS, 3782 TLS")
            TextField("Port", value: portBinding, format: .number)
                .frame(width: 68)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Port")
        }
    }

    private var connectTimeoutRow: some View {
        timeoutRow(binding: connectTimeoutBinding, accessibilityLabel: "Connect timeout")
    }

    private var requestTimeoutRow: some View {
        timeoutRow(binding: requestTimeoutBinding, accessibilityLabel: "Request timeout")
    }

    private func timeoutRow(binding: Binding<Int>, accessibilityLabel: String) -> some View {
        HStack(spacing: 8) {
            Stepper(accessibilityLabel, value: binding, in: 100...300_000, step: 100)
                .labelsHidden()
                .accessibilityLabel(accessibilityLabel)
                .help("Timeout in milliseconds (minimum 100 ms)")
            TextField(accessibilityLabel, value: binding, format: .number)
                .frame(width: 80)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private var autoReconnectRow: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $profile.autoReconnect)
                .labelsHidden()
                .help("Automatically reconnect with exponential back-off (FR-006)")
                .accessibilityLabel("Auto-reconnect")
            Text(profile.autoReconnect ? "On" : "Off")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
        }
    }

    // MARK: - Bindings

    private var portBinding: Binding<Int> {
        Binding(
            get: { Int(profile.port) },
            set: { profile.port = UInt16(min(max($0, 1), 65_535)) }
        )
    }

    private var connectTimeoutBinding: Binding<Int> {
        Binding(
            get: { Int(profile.connectTimeoutMs) },
            set: { profile.connectTimeoutMs = UInt32(min(max($0, 0), 3_600_000)) }
        )
    }

    private var requestTimeoutBinding: Binding<Int> {
        Binding(
            get: { Int(profile.requestTimeoutMs) },
            set: { profile.requestTimeoutMs = UInt32(min(max($0, 0), 3_600_000)) }
        )
    }

    private var localAddressBinding: Binding<String> {
        Binding(
            get: { profile.localAddress ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespaces)
                profile.localAddress = trimmed.isEmpty ? nil : trimmed
            }
        )
    }

    private var aeQualifierBinding: Binding<String> {
        Binding(
            get: { profile.acse?.aeQualifier.map { String($0) } ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespaces)
                var acse = profile.acse ?? ACSEParameters()
                acse.aeQualifier = UInt8(trimmed)
                profile.acse = acse.isEmpty ? nil : acse
            }
        )
    }

    private func acseBinding(_ keyPath: WritableKeyPath<ACSEParameters, String?>) -> Binding<String> {
        Binding(
            get: { profile.acse?[keyPath: keyPath] ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespaces)
                var acse = profile.acse ?? ACSEParameters()
                acse[keyPath: keyPath] = trimmed.isEmpty ? nil : trimmed
                profile.acse = acse.isEmpty ? nil : acse
            }
        )
    }

    // MARK: - Layout helpers

    private func sectionCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel(title)
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.naraBorderSubtle))
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 13, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Color.naraTextSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func formRow<Content: View>(
        _ label: String,
        hint: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .foregroundStyle(Color.naraTextSecondary)
                .frame(width: 118, alignment: .trailing)
            content()
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            Spacer(minLength: 0)
        }
    }

    private func acseTextField(
        _ label: String,
        placeholder: String,
        binding: Binding<String>,
        help: String
    ) -> some View {
        formRow(label) {
            TextField(placeholder, text: binding)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .accessibilityLabel(label)
                .help(help)
        }
    }
}
