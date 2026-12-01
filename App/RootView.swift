// RootView.swift — top-level layout: welcome window or session window.
// Also opens SCL documents (File › Open, drag-and-drop, Finder) and the glossary.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import UniformTypeIdentifiers
import IEC61850Kit

struct RootView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openWindow) private var openWindow
    @State private var dropTargeted = false

    var body: some View {
        Group {
            if appModel.showWelcome || appModel.activeSession == nil {
                WelcomeView()
            } else if let session = appModel.activeSession {
                SessionWindowView(session: session)
            }
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.naraLavenderMid, lineWidth: 2)
                    .padding(6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleDrop(providers)
        }
        .onAppear(perform: drainSCLQueue)
        .onReceive(NotificationCenter.default.publisher(for: .kujangOpenSCLFiles)) { _ in
            drainSCLQueue()
        }
        .onReceive(NotificationCenter.default.publisher(for: .kujangOpenSCLPanel)) { _ in
            if let url = SCLFileActions.chooseFile() {
                openSCL(url)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kujangShowGlossary)) { _ in
            openWindow(id: "glossary")
        }
    }

    private func drainSCLQueue() {
        let urls = SCLLaunchQueue.pending
        SCLLaunchQueue.pending.removeAll()
        for url in urls {
            openSCL(url)
        }
    }

    private func openSCL(_ url: URL) {
        guard SCLFileActions.isSCLFile(url) else { return }
        _ = url.startAccessingSecurityScopedResource()
        openWindow(id: "scl-file", value: url)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }
        for provider in fileProviders {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, SCLFileActions.isSCLFile(url) else { return }
                Task { @MainActor in
                    SCLLaunchQueue.pending.append(url)
                    NotificationCenter.default.post(name: .kujangOpenSCLFiles, object: [url])
                }
            }
        }
        return true
    }
}
