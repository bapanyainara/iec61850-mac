// ControlLauncherButton.swift — toolbar entry point for the control dialog
// (UI-UX-SPEC §3 Control menu, §6 keyboard map: Operate… ⌘⇧O). Prompts for
// an object reference and presents ControlSheet. The browser agent may also
// present ControlSheet directly from its context menu.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI

struct ControlLauncherButton: View {
    let session: SessionViewModel

    private struct ControlTarget: Identifiable {
        let id = UUID()
        let reference: String
    }

    @State private var isPrompting = false
    @State private var pendingReference = ""
    @State private var presentedTarget: ControlTarget?

    var body: some View {
        Button {
            pendingReference = ""
            isPrompting = true
        } label: {
            Label("Operate…", systemImage: "bolt.fill")
        }
        .keyboardShortcut("o", modifiers: [.command, .shift])
        .disabled(session.state != .connected)
        .help("Open the control dialog for a data object (⌘⇧O)")
        .accessibilityLabel("Operate a control object")
        .alert("Operate…", isPresented: $isPrompting) {
            TextField("Object reference", text: $pendingReference)
                .accessibilityLabel("Object reference")
            Button("Open Control") { confirmReference() }
                .disabled(pendingReference.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter the reference of a controllable data object, e.g. simpleIOGenericIO/LLN0.SPCSO1.")
        }
        .sheet(item: $presentedTarget) { target in
            ControlSheet(session: session, objectReference: target.reference)
        }
    }

    private func confirmReference() {
        let trimmed = pendingReference.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        presentedTarget = ControlTarget(reference: trimmed)
    }
}
