// FilesView.swift — MMS file directory, download, upload, delete and rename
// (UI-UX-SPEC §3 Files · Logs, FR-060 – FR-063). Delete and rename ask for
// confirmation; the confirming button is not the default button.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IEC61850Kit

struct FilesView: View {
    let session: SessionViewModel

    @State private var path = ""
    @State private var entries: [FileEntry] = []
    @State private var selection: FileEntry.ID?
    @State private var isLoading = false
    @State private var busy = false
    @State private var errorMessage: String?

    @State private var confirmDelete = false
    @State private var renameTarget: FileEntry?
    @State private var renameName = ""
    @State private var uploadSource: URL?
    @State private var uploadName = ""
    @State private var showUpload = false

    @State private var download = DownloadModel()
    @State private var downloadTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let errorMessage {
                Banner(kind: .alarm, message: errorMessage, systemImage: "xmark.octagon.fill")
            }
            fileTable
        }
        .background(Color.naraBase)
        .task { await reload() }
        .confirmationDialog(
            "Delete \(selected?.name ?? "this file")?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await performDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the file from the IED file store. Kujang cannot restore it.")
        }
        .sheet(item: $renameTarget) { entry in
            renameSheet(entry)
        }
        .sheet(isPresented: $showUpload) {
            uploadSheet
        }
        .sheet(isPresented: downloadPresented) {
            downloadSheet
        }
    }

    private var downloadPresented: Binding<Bool> {
        Binding(
            get: { download.name != nil },
            set: { presented in
                if !presented {
                    downloadTask?.cancel()
                    download.name = nil
                }
            }
        )
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text("Files")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.naraTextPrimary)
            TextField("Directory", text: $path)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: 280)
                .accessibilityLabel("File directory")
                .onSubmit { Task { await reload() } }
            if isLoading || busy {
                ProgressView().controlSize(.small)
            }
            Spacer()
            Button {
                Task { await reload() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(isLoading || session.state != .connected)
            Button {
                chooseUpload()
            } label: {
                Label("Upload…", systemImage: "square.and.arrow.up")
            }
            .disabled(busy || session.state != .connected)
            .help("Upload a local file to the IED")
            Button {
                chooseDownload()
            } label: {
                Label("Download…", systemImage: "square.and.arrow.down")
            }
            .disabled(selected == nil || busy || session.state != .connected)
            .help("Download the selected file")
            Button {
                beginRename()
            } label: {
                Label("Rename…", systemImage: "pencil")
            }
            .disabled(selected == nil || busy || session.state != .connected)
            Button {
                confirmDelete = true
            } label: {
                Label("Delete…", systemImage: "trash")
            }
            .disabled(selected == nil || busy || session.state != .connected)
            .help("Delete the selected file after confirmation")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Table

    @ViewBuilder private var fileTable: some View {
        if entries.isEmpty && !isLoading {
            EmptyStateView(
                title: session.state == .connected ? "This directory is empty" : "Not connected",
                detail: "Browse the IED file store, then download, upload, rename or delete a file.",
                systemImage: "folder"
            )
        } else {
            Table(entries, selection: $selection) {
                TableColumn("Name") { entry in
                    Text(entry.name)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                        .help(entry.name)
                }
                TableColumn("Size") { entry in
                    Text(entry.size == 0 ? "—" : Self.bytes.string(fromByteCount: Int64(entry.size)))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(100)
                TableColumn("Modified") { entry in
                    Text(Self.modified.string(from: entry.lastModified.date))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.naraTextSecondary)
                        .help(entry.lastModified.description + " UTC")
                }
                .width(180)
            }
            .accessibilityLabel("IED file directory")
        }
    }

    // MARK: - Sheets

    private func renameSheet(_ entry: FileEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rename \(entry.name)")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            Text("The file is renamed on the IED. Kujang cannot undo the rename.")
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
            TextField("New name", text: $renameName)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .accessibilityLabel("New file name")
            HStack {
                Spacer()
                Button("Cancel") { renameTarget = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Rename") {
                    let target = entry
                    let newName = renameName
                    renameTarget = nil
                    Task { await performRename(target, to: newName) }
                }
                .disabled(renameName.trimmingCharacters(in: .whitespaces).isEmpty || renameName == entry.name)
            }
        }
        .padding(20)
        .frame(width: 440)
        .background(Color.naraOverlay)
    }

    private var uploadSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Upload to the IED")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            Text("The file is written into the IED file store under the name below.")
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
            if let uploadSource {
                Text(uploadSource.lastPathComponent)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color.naraTextSecondary)
            }
            TextField("Remote name", text: $uploadName)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .accessibilityLabel("Remote file name")
            HStack {
                Spacer()
                Button("Cancel") { showUpload = false }
                    .keyboardShortcut(.cancelAction)
                Button("Upload") {
                    showUpload = false
                    Task { await performUpload() }
                }
                .disabled(uploadName.trimmingCharacters(in: .whitespaces).isEmpty || uploadSource == nil)
            }
        }
        .padding(20)
        .frame(width: 440)
        .background(Color.naraOverlay)
    }

    private var downloadSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Downloading \(download.name ?? "file")")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            if let downloadTotal = download.total, downloadTotal > 0 {
                ProgressView(value: min(1, Double(download.bytes) / Double(downloadTotal)))
                    .accessibilityLabel("Download progress")
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .accessibilityLabel("Download progress")
            }
            Text(Self.bytes.string(fromByteCount: download.bytes))
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.naraTextSecondary)
            HStack {
                Spacer()
                Button("Cancel") { downloadTask?.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Color.naraOverlay)
    }

    // MARK: - Actions

    private var selected: FileEntry? {
        entries.first { $0.id == selection }
    }

    private func reload() async {
        guard let client = session.client, session.state == .connected else {
            entries = []
            return
        }
        isLoading = true
        errorMessage = nil
        let started = Date()
        let directory = path
        do {
            let listed = try await client.fileDirectory(path: directory.isEmpty ? nil : directory)
            entries = listed
            if let selection, !listed.contains(where: { $0.id == selection }) {
                self.selection = nil
            }
            session.activity.record(
                level: .success,
                service: "file.directory",
                objectReference: directory.isEmpty ? "/" : directory,
                message: "\(listed.count) entries",
                durationMs: elapsed(since: started)
            )
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "file.directory",
                objectReference: directory.isEmpty ? "/" : directory,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        isLoading = false
    }

    private func chooseDownload() {
        guard let entry = selected else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (entry.name as NSString).lastPathComponent
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                await performDownload(entry, to: url)
            }
        }
    }

    private func performDownload(_ entry: FileEntry, to url: URL) async {
        guard let client = session.client else { return }
        busy = true
        download.name = entry.name
        download.bytes = 0
        download.total = entry.size > 0 ? Int64(entry.size) : nil
        let started = Date()
        let model = download
        let task = Task {
            do {
                try await client.download(
                    entry.name,
                    to: url,
                    expectedSize: entry.size > 0 ? Int64(entry.size) : nil
                ) { progress in
                    let bytes = progress.bytesTransferred
                    Task { @MainActor in
                        model.bytes = bytes
                    }
                    return .proceed
                }
                session.activity.record(
                    level: .success,
                    service: "file.get",
                    objectReference: entry.name,
                    message: "Saved \(url.lastPathComponent)",
                    durationMs: elapsed(since: started)
                )
            } catch let error as IECError where error == .cancelled {
                session.activity.record(
                    level: .warning,
                    service: "file.get",
                    objectReference: entry.name,
                    message: "Download cancelled",
                    durationMs: elapsed(since: started)
                )
            } catch {
                errorMessage = error.localizedDescription
                session.activity.record(
                    level: .error,
                    service: "file.get",
                    objectReference: entry.name,
                    message: error.localizedDescription,
                    durationMs: elapsed(since: started)
                )
            }
            download.name = nil
            busy = false
        }
        downloadTask = task
        await task.value
    }

    private func chooseUpload() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                uploadSource = url
                uploadName = url.lastPathComponent
                showUpload = true
            }
        }
    }

    private func performUpload() async {
        guard let client = session.client, let source = uploadSource else { return }
        let remoteName = uploadName.trimmingCharacters(in: .whitespaces)
        guard !remoteName.isEmpty else { return }
        busy = true
        errorMessage = nil
        let started = Date()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("kujang-upload-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let localName = "upload.bin"
            try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent(localName))
            try await client.setFilestoreBasepath(directory.path)
            try await client.upload(localName: localName, remotePath: remoteName)
            session.activity.record(
                level: .success,
                service: "file.set",
                objectReference: remoteName,
                message: "Uploaded \(source.lastPathComponent)",
                durationMs: elapsed(since: started)
            )
            await reload()
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "file.set",
                objectReference: remoteName,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        try? FileManager.default.removeItem(at: directory)
        busy = false
    }

    private func performDelete() async {
        guard let client = session.client, let entry = selected else { return }
        busy = true
        errorMessage = nil
        let started = Date()
        do {
            try await client.deleteFile(entry.name)
            session.activity.record(
                level: .success,
                service: "file.delete",
                objectReference: entry.name,
                message: "Deleted",
                durationMs: elapsed(since: started)
            )
            selection = nil
            await reload()
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "file.delete",
                objectReference: entry.name,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    private func beginRename() {
        guard let entry = selected else { return }
        renameName = (entry.name as NSString).lastPathComponent
        renameTarget = entry
    }

    private func performRename(_ entry: FileEntry, to newName: String) async {
        guard let client = session.client else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != entry.name else { return }
        busy = true
        errorMessage = nil
        let started = Date()
        do {
            try await client.renameFile(from: entry.name, to: trimmed)
            session.activity.record(
                level: .success,
                service: "file.rename",
                objectReference: entry.name,
                message: "Renamed to \(trimmed)",
                durationMs: elapsed(since: started)
            )
            await reload()
        } catch {
            errorMessage = error.localizedDescription
            session.activity.record(
                level: .error,
                service: "file.rename",
                objectReference: entry.name,
                message: error.localizedDescription,
                durationMs: elapsed(since: started)
            )
        }
        busy = false
    }

    private func elapsed(since start: Date) -> Double {
        Date().timeIntervalSince(start) * 1000
    }

    private static let bytes: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private static let modified: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}

/// Download progress published on the main actor. The get-file callback only
/// captures this class (Sendable because it is main-actor isolated).
@MainActor
@Observable
final class DownloadModel {
    var name: String?
    var bytes: Int64 = 0
    var total: Int64?
}
