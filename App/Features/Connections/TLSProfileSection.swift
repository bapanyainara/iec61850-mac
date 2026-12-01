// TLSProfileSection.swift — TLS disclosure of the connection profile form
// (UI-UX-SPEC §4.2, FR-110, FR-112, NFR-SEC-05). Certificate paths are
// references to user-selected files. The private key is either a file
// reference or bytes held until Save writes them to the Keychain. The
// passphrase binding is never written into the profile JSON.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import IEC61850Kit

struct TLSProfileSection: View {
    @Binding var profile: ConnectionProfile
    @Binding var passphrase: String
    @Binding var importedKey: Data?
    @Binding var removeStoredKey: Bool
    var keychainKeyPresent: Bool

    @State private var disclosed = false

    var body: some View {
        DisclosureGroup(isExpanded: $disclosed) {
            VStack(alignment: .leading, spacing: 10) {
                if profile.tls.enabled && !profile.tls.chainValidation {
                    Banner(
                        kind: .warning,
                        message: "Certificate chain validation is off",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                }
                enableRow
                fileRow(
                    "Own certificate",
                    path: profile.tls.ownCertificatePath,
                    choose: "Choose the client certificate (PEM or DER)"
                ) { profile.tls.ownCertificatePath = $0 }
                privateKeyRow
                formRow("Key passphrase", hint: "Keychain") {
                    SecureField("Passphrase, if the key has one", text: $passphrase)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                        .accessibilityLabel("Private key passphrase")
                        .help("Stored in the macOS Keychain, never in the profile file (FR-112)")
                }
                pathList(
                    "CA certificates",
                    paths: profile.tls.caCertificatePaths,
                    addTitle: "Add a CA certificate"
                ) { profile.tls.caCertificatePaths = $0 }
                pathList(
                    "Allowed peers",
                    paths: profile.tls.allowedCertificatePaths,
                    addTitle: "Add an allowed peer certificate"
                ) { profile.tls.allowedCertificatePaths = $0 }
                toggleRow(
                    "Allow only known certificates",
                    isOn: allowOnlyKnownBinding,
                    help: "Reject peers whose certificate is not in the allowed list (pinning)"
                )
                pathList(
                    "CRLs",
                    paths: profile.tls.crlPaths,
                    addTitle: "Add a certificate revocation list"
                ) { profile.tls.crlPaths = $0 }
                toggleRow(
                    "Chain validation",
                    isOn: chainValidationBinding,
                    help: "Verify the peer certificate against the CA certificates (NFR-SEC-05)"
                )
                versionRow("Minimum", selection: minimumBinding)
                versionRow("Maximum", selection: maximumBinding)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.naraBorderSubtle))
            .padding(.top, 2)
        } label: {
            Text("TLS")
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Color.naraTextSecondary)
                .accessibilityAddTraits(.isHeader)
        }
        .accessibilityLabel("TLS settings")
    }

    private var enableRow: some View {
        formRow("Enable") {
            Toggle("Enable TLS", isOn: enabledBinding)
                .labelsHidden()
                .accessibilityLabel("Enable TLS")
                .help("MMS over TLS. Port 3782 is suggested; 102 is plain MMS.")
            Text(profile.tls.enabled ? "On" : "Off")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
        }
    }

    private var privateKeyRow: some View {
        formRow("Private key", hint: "Keychain or file") {
            VStack(alignment: .leading, spacing: 4) {
                Text(privateKeySummary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Button("Choose file…") { chooseKeyFile() }
                        .accessibilityLabel("Choose private key file")
                    Button("Import into Keychain…") { importKey() }
                        .accessibilityLabel("Import private key into Keychain")
                    Button("Clear") { clearKey() }
                        .accessibilityLabel("Clear private key")
                        .disabled(!keyIsSet)
                }
                .controlSize(.small)
            }
        }
    }

    private var privateKeySummary: String {
        if keychainKeyPresent || importedKey != nil {
            return "Stored in Keychain"
        }
        if let path = profile.tls.privateKeyPath, !path.isEmpty {
            return path
        }
        return "None"
    }

    private var keyIsSet: Bool {
        keychainKeyPresent || importedKey != nil || !(profile.tls.privateKeyPath ?? "").isEmpty
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { profile.tls.enabled },
            set: { enabled in
                profile.tls.enabled = enabled
                if enabled && profile.port == 102 {
                    profile.port = 3782
                }
            }
        )
    }

    private var allowOnlyKnownBinding: Binding<Bool> {
        Binding(
            get: { profile.tls.allowOnlyKnownCertificates },
            set: { profile.tls.allowOnlyKnownCertificates = $0 }
        )
    }

    private var chainValidationBinding: Binding<Bool> {
        Binding(
            get: { profile.tls.chainValidation },
            set: { profile.tls.chainValidation = $0 }
        )
    }

    private var minimumBinding: Binding<TLSProtocolVersion> {
        Binding(
            get: { profile.tls.minimumVersion },
            set: { profile.tls.minimumVersion = $0 }
        )
    }

    private var maximumBinding: Binding<TLSProtocolVersion> {
        Binding(
            get: { profile.tls.maximumVersion },
            set: { profile.tls.maximumVersion = $0 }
        )
    }

    private func fileRow(
        _ label: String,
        path: String?,
        choose title: String,
        set: @escaping (String?) -> Void
    ) -> some View {
        formRow(label) {
            VStack(alignment: .leading, spacing: 4) {
                Text((path?.isEmpty == false) ? path! : "None")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Button("Choose…") {
                        chooseFiles(title: title, multiple: false) { urls in
                            set(urls.first)
                        }
                    }
                    .accessibilityLabel("Choose \(label)")
                    Button("Clear") { set(nil) }
                        .disabled(path == nil || path?.isEmpty == true)
                        .accessibilityLabel("Clear \(label)")
                }
                .controlSize(.small)
            }
        }
    }

    private func pathList(
        _ label: String,
        paths: [String],
        addTitle: String,
        set: @escaping ([String]) -> Void
    ) -> some View {
        formRow(label) {
            VStack(alignment: .leading, spacing: 4) {
                if paths.isEmpty {
                    Text("None")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                } else {
                    ForEach(Array(paths.enumerated()), id: \.offset) { index, path in
                        HStack(spacing: 6) {
                            Text(path)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(Color.naraTextSecondary)
                            Button {
                                var copy = paths
                                copy.remove(at: index)
                                set(copy)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(path)")
                        }
                    }
                }
                Button("Add…") {
                    chooseFiles(title: addTitle, multiple: true) { urls in
                        var copy = paths
                        for url in urls where !copy.contains(url) {
                            copy.append(url)
                        }
                        set(copy)
                    }
                }
                .controlSize(.small)
                .accessibilityLabel("Add \(label)")
            }
        }
    }

    private func toggleRow(_ label: String, isOn: Binding<Bool>, help: String) -> some View {
        formRow(label) {
            Toggle(label, isOn: isOn)
                .labelsHidden()
                .accessibilityLabel(label)
                .help(help)
            Text(isOn.wrappedValue ? "On" : "Off")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
        }
    }

    private func versionRow(_ label: String, selection: Binding<TLSProtocolVersion>) -> some View {
        formRow(label) {
            Picker(label, selection: selection) {
                ForEach(TLSProtocolVersion.allCases, id: \.self) { version in
                    Text(version.label).tag(version)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 180)
            .accessibilityLabel("\(label) TLS version")
        }
    }

    private func formRow<Content: View>(_ label: String, hint: String? = nil, @ViewBuilder content: () -> Content) -> some View {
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

    private func chooseKeyFile() {
        chooseFiles(title: "Choose the private key (PEM or DER)", multiple: false) { urls in
            guard let path = urls.first else { return }
            profile.tls.privateKeyPath = path
            profile.tls.privateKeyInKeychain = false
            importedKey = nil
            removeStoredKey = true
        }
    }

    private func importKey() {
        let panel = NSOpenPanel()
        panel.title = "Import private key into Keychain"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return }
        importedKey = data
        removeStoredKey = false
        profile.tls.privateKeyInKeychain = true
        profile.tls.privateKeyPath = nil
    }

    private func clearKey() {
        importedKey = nil
        removeStoredKey = true
        profile.tls.privateKeyInKeychain = false
        profile.tls.privateKeyPath = nil
    }

    private func chooseFiles(title: String, multiple: Bool, apply: ([String]) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = multiple
        panel.prompt = "Choose"
        guard panel.runModal() == .OK else { return }
        apply(panel.urls.map(\.path))
    }
}
