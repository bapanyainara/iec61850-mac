// ConnectionManagerView.swift — the connection manager sheet
// (UI-UX-SPEC §4.2, FR-001 – FR-003, FR-006, FR-007, FR-110): profile list
// with search on the left, editor form on the right, JSON import/export,
// Test Connection, Save and Connect.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import UniformTypeIdentifiers
import IEC61850Kit

/// Result of a Test Connection attempt (UI-UX-SPEC §4.2).
private enum ConnectionTestState: Equatable {
    case idle
    case testing
    case succeeded
    case failed(String)
}

struct ConnectionManagerView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss

    /// When true, the manager opens with a fresh unsaved draft.
    var createNew: Bool
    /// Profile to select on open (e.g. "Edit Profile…" from the recents list).
    var initialSelection: UUID?

    @State private var searchText = ""
    @State private var selection: UUID?
    @State private var draft = ConnectionProfile(name: "", host: "")
    @State private var draftPassword = ""
    @State private var draftTLSPassphrase = ""
    @State private var draftTLSKey: Data?
    @State private var removeStoredTLSKey = false
    @State private var draftSavedToStore = false
    @State private var testState: ConnectionTestState = .idle
    @State private var fileOperationNote: String?
    @State private var fileOperationError: String?
    @State private var confirmingDelete: UUID?

    private var store: ProfileStore { appModel.profileStore }

    /// True when a private key will be available from the Keychain on connect.
    private var keychainKeyPresent: Bool {
        if draftTLSKey != nil { return true }
        if removeStoredTLSKey { return false }
        return store.tlsPrivateKey(for: draft.id) != nil
    }

    private var filteredProfiles: [ConnectionProfile] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return store.profiles }
        return store.profiles.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.host.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(Color.naraBorderSubtle).frame(height: 1)
            HSplitView {
                profileListPane
                    .frame(minWidth: 210, idealWidth: 250, maxWidth: 340)
                VStack(spacing: 0) {
                    ProfileEditorView(
                        profile: $draft,
                        password: $draftPassword,
                        tlsPassphrase: $draftTLSPassphrase,
                        importedTLSKey: $draftTLSKey,
                        removeStoredTLSKey: $removeStoredTLSKey,
                        keychainKeyPresent: keychainKeyPresent
                    )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(Color.naraBorderSubtle).frame(height: 1)
                    bottomBar
                }
                .frame(minWidth: 470)
            }
        }
        .frame(minWidth: 800, minHeight: 520)
        .background(Color.naraCanvas)
        .alert(
            "Delete profile?",
            isPresented: Binding(
                get: { confirmingDelete != nil },
                set: { if !$0 { confirmingDelete = nil } }
            ),
            presenting: confirmingDelete
        ) { id in
            Button("Delete", role: .destructive) { deleteProfile(id: id) }
            Button("Cancel", role: .cancel) { confirmingDelete = nil }
        } message: { id in
            Text(
                "“\(store.profile(with: id)?.name ?? "This profile")” will be removed from the list "
                + "and its Keychain secrets deleted."
            )
        }
        .onAppear(perform: prepareInitialState)
        .onChange(of: selection) { _, newValue in loadDraft(for: newValue) }
        .onChange(of: draft) { _, _ in testState = .idle }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Connection Profiles")
                    .font(.headline)
                    .foregroundStyle(Color.naraTextPrimary)
                Text("\(store.profiles.count) profile\(store.profiles.count == 1 ? "" : "s") stored")
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            Spacer()
            Button { importProfiles() } label: {
                Label("Import…", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
            .help("Import profiles from a JSON file; secrets are never imported (FR-003)")
            .accessibilityLabel("Import profiles from JSON")
            Button { exportProfiles() } label: {
                Label("Export…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .help("Export all profiles as JSON without secrets (FR-003)")
            .accessibilityLabel("Export profiles as JSON")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.naraSunken)
    }

    private var profileListPane: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.naraTextTertiary)
                TextField("Search", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Search profiles")
                    .help("Filter profiles by name or host")
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            List(selection: $selection) {
                ForEach(filteredProfiles) { profile in
                    ProfileListRow(profile: profile)
                        .tag(profile.id)
                        .contextMenu {
                            Button("Connect") { connectToProfile(profile) }
                            Button("Duplicate") { duplicateProfile(profile) }
                            Divider()
                            Button("Delete…", role: .destructive) { confirmingDelete = profile.id }
                        }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.naraSunken)
            .accessibilityLabel("Profiles")

            HStack(spacing: 6) {
                Button { startNewDraft() } label: { Image(systemName: "plus") }
                    .help("New profile")
                    .accessibilityLabel("New profile")
                Button { duplicateSelected() } label: { Image(systemName: "plus.square.on.square") }
                    .help("Duplicate selected profile")
                    .accessibilityLabel("Duplicate selected profile")
                    .disabled(selection == nil)
                Button { if let id = selection { confirmingDelete = id } } label: { Image(systemName: "trash") }
                    .help("Delete selected profile")
                    .accessibilityLabel("Delete selected profile")
                    .disabled(selection == nil)
                Spacer(minLength: 0)
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .background(Color.naraSunken)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let error = draft.validationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error)
                    Spacer()
                }
                .font(.callout)
                .foregroundStyle(Color.naraAlarmInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.naraAlarmFill)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Validation error: \(error)")
            }
            if let note = fileOperationNote {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                    Text(note)
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(Color.naraGoodInk)
                .padding(.horizontal, 12)
                .accessibilityElement(children: .combine)
            }
            if let error = fileOperationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error)
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(Color.naraAlarmInk)
                .padding(.horizontal, 12)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 10) {
                Button { runConnectionTest() } label: {
                    Label("Test Connection", systemImage: "bolt.horizontal.circle")
                }
                .buttonStyle(.bordered)
                .disabled(draft.validationError != nil || testState == .testing)
                .help("Open a short-lived test association with the current draft profile")
                .accessibilityLabel("Test Connection")

                testResultView

                if !draftSavedToStore {
                    Text("New profile — not saved yet")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }

                Spacer()

                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Discard draft changes and close the manager")
                    .accessibilityLabel("Cancel")
                Button("Save") { saveDraft() }
                    .disabled(draft.validationError != nil)
                    .help("Save this profile without connecting")
                    .accessibilityLabel("Save")
                Button { connectToDraft() } label: {
                    Label("Connect", systemImage: "bolt.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .keyboardShortcut(.defaultAction)
                .disabled(draft.validationError != nil)
                .help("Save and connect to \(draft.endpointDescription)")
                .accessibilityLabel("Connect")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(Color.naraSunken)
    }

    @ViewBuilder
    private var testResultView: some View {
        switch testState {
        case .idle:
            EmptyView()
        case .testing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                StatusChip(label: "Testing", systemImage: "hourglass", kind: .warning)
            }
        case .succeeded:
            StatusChip(label: "OK — association established", systemImage: "checkmark.circle.fill", kind: .good)
        case .failed(let message):
            HStack(spacing: 8) {
                StatusChip(label: "Test failed", systemImage: "xmark.octagon.fill", kind: .alarm)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.naraAlarmInk)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: 340, alignment: .leading)
                    .help(message)
            }
        }
    }

    // MARK: - Draft lifecycle

    private func prepareInitialState() {
        if createNew {
            startNewDraft()
            return
        }
        if let initialSelection, store.profile(with: initialSelection) != nil {
            selection = initialSelection
            loadDraft(for: initialSelection)
            return
        }
        if let first = store.profiles.first {
            selection = first.id
            loadDraft(for: first.id)
        } else {
            startNewDraft()
        }
    }

    private func startNewDraft() {
        draft = ConnectionProfile(name: "New connection", host: "")
        draftPassword = ""
        draftTLSPassphrase = ""
        draftTLSKey = nil
        removeStoredTLSKey = false
        draftSavedToStore = false
        testState = .idle
        fileOperationNote = nil
        fileOperationError = nil
        selection = nil
    }

    private func loadDraft(for id: UUID?) {
        guard let id, let profile = store.profile(with: id) else { return }
        draft = profile
        draftPassword = store.password(for: id) ?? ""
        draftTLSPassphrase = store.tlsPassphrase(for: id) ?? ""
        draftTLSKey = nil
        removeStoredTLSKey = false
        draftSavedToStore = true
        testState = .idle
    }

    // MARK: - Store operations

    private func duplicateSelected() {
        guard let id = selection, let profile = store.profile(with: id) else { return }
        duplicateProfile(profile)
    }

    private func duplicateProfile(_ original: ConnectionProfile) {
        let copy = store.duplicate(original)
        selection = copy.id
        draftPassword = ""
        appModel.activity.record(service: "profile.duplicate", message: "duplicated “\(original.name)”")
    }

    private func deleteProfile(id: UUID) {
        confirmingDelete = nil
        guard let profile = store.profile(with: id) else { return }
        store.delete(profile)
        if selection == id {
            if let next = store.profiles.first {
                selection = next.id
            } else {
                startNewDraft()
            }
        }
        appModel.activity.record(service: "profile.delete", message: "deleted “\(profile.name)”")
    }

    @discardableResult
    private func saveDraft() -> Bool {
        guard draft.validationError == nil else { return false }
        if removeStoredTLSKey && draftTLSKey == nil {
            draft.tls.privateKeyInKeychain = false
            store.setTLSPrivateKey(nil, for: draft.id)
        }
        if let key = draftTLSKey {
            store.setTLSPrivateKey(key, for: draft.id)
            draft.tls.privateKeyInKeychain = true
            draft.tls.privateKeyPath = nil
        }
        if store.profile(with: draft.id) != nil {
            store.update(draft)
        } else {
            store.add(draft)
        }
        store.setPassword(draftPassword.isEmpty ? nil : draftPassword, for: draft.id)
        store.setTLSPassphrase(draftTLSPassphrase.isEmpty ? nil : draftTLSPassphrase, for: draft.id)
        draftSavedToStore = true
        selection = draft.id
        appModel.activity.record(level: .success, service: "profile.save", message: "saved “\(draft.name)”")
        return true
    }

    private func connectToDraft() {
        guard saveDraft() else { return }
        var profile = store.profileWithSecret(draft.id) ?? draft
        if !draftPassword.isEmpty { profile.password = draftPassword }
        dismiss()
        Task { await appModel.connect(profile: profile) }
    }

    private func connectToProfile(_ profile: ConnectionProfile) {
        let withSecret = store.profileWithSecret(profile.id) ?? profile
        dismiss()
        Task { await appModel.connect(profile: withSecret) }
    }

    // MARK: - Test connection (UI-UX-SPEC §4.2; never blocks the UI)

    private func runConnectionTest() {
        guard draft.validationError == nil, testState != .testing else { return }
        var candidate = draft
        if !draftPassword.isEmpty { candidate.password = draftPassword }
        if !draftTLSPassphrase.isEmpty { candidate.tlsPrivateKeyPassphrase = draftTLSPassphrase }
        if let key = draftTLSKey {
            candidate.tlsPrivateKeyData = key
            candidate.tls.privateKeyInKeychain = true
        } else if !removeStoredTLSKey {
            candidate.tlsPrivateKeyData = store.tlsPrivateKey(for: draft.id)
        }
        testState = .testing
        Task {
            let client = IEDClient(profile: candidate)
            do {
                try await client.connect()
                await client.release()
                testState = .succeeded
            } catch let error as IECError {
                testState = .failed(error.description)
            } catch {
                testState = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: - Import / export (FR-003)

    private func exportProfiles() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "kujang-profiles.json"
        panel.title = "Export Profiles"
        panel.prompt = "Export"
        guard let window = NSApp.keyWindow else {
            if panel.runModal() == .OK, let url = panel.url { finishExport(to: url) }
            return
        }
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { finishExport(to: url) }
        }
    }

    private func finishExport(to url: URL) {
        fileOperationError = nil
        do {
            try store.exportAll(to: url)
            let count = store.profiles.count
            fileOperationNote = "Exported \(count) profile\(count == 1 ? "" : "s") to \(url.lastPathComponent)"
            appModel.activity.record(
                level: .success, service: "profile.export",
                message: "exported \(count) profiles to \(url.lastPathComponent)"
            )
        } catch {
            fileOperationNote = nil
            fileOperationError = "Export failed: \(error.localizedDescription)"
            appModel.activity.record(level: .error, service: "profile.export", message: error.localizedDescription)
        }
    }

    private func importProfiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.title = "Import Profiles"
        panel.prompt = "Import"
        guard let window = NSApp.keyWindow else {
            if panel.runModal() == .OK, let url = panel.url { finishImport(from: url) }
            return
        }
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { finishImport(from: url) }
        }
    }

    private func finishImport(from url: URL) {
        fileOperationError = nil
        do {
            let count = try store.importProfiles(from: url)
            fileOperationNote = "Imported \(count) profile\(count == 1 ? "" : "s")"
            appModel.activity.record(
                level: .success, service: "profile.import",
                message: "imported \(count) profiles from \(url.lastPathComponent)"
            )
            if count > 0, selection == nil, let first = store.profiles.first {
                selection = first.id
            }
        } catch {
            fileOperationNote = nil
            fileOperationError = "Import failed: \(error.localizedDescription)"
            appModel.activity.record(level: .error, service: "profile.import", message: error.localizedDescription)
        }
    }
}

// MARK: - Profile list row

private struct ProfileListRow: View {
    let profile: ConnectionProfile

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(ProfileColorTag.color(for: profile.colorTag))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                    .font(.callout)
                    .foregroundStyle(Color.naraTextPrimary)
                Text(profile.endpointDescription)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            if profile.isProduction {
                StatusChip(label: "Production", systemImage: "exclamationmark.triangle.fill", kind: .alarm)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(profile.name), \(profile.endpointDescription), color \(ProfileColorTag.name(for: profile.colorTag))"
        )
        .help("\(profile.endpointDescription) — single-click to edit; unsaved draft changes are discarded on switch")
    }
}
