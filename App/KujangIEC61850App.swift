// KujangIEC61850App.swift — application entry point, app model, menu bar
// (UI-UX-SPEC §3: Connection / Data / Control / Window / Help menus).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

/// Root app state (profiles, appearance, active session).
@MainActor
@Observable
public final class AppModel {
    public enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .system: "System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    public let profileStore = ProfileStore()
    public let activity = ActivityLog()
    public let gooseMonitor = GooseMonitorModel()
    public var activeSession: SessionViewModel?
    /// SCL labels applied to the live browser (FR-096). Kept so the next session inherits them.
    public var sclLabelIndex: SCLLabelIndex?
    public var sclLabelSource: String?
    public var appearance: Appearance = .system
    public var showWelcome = true

    public init() {}

    public func connect(profile: ConnectionProfile) async {
        let session = SessionViewModel(profile: profile, activity: activity)
        session.sclLabels = sclLabelIndex
        activeSession = session
        showWelcome = false
        await session.connect()
        session.startPolling()
    }

    /// Arms CDC / description / dU / enumeration labels from this file (FR-096).
    public func useSCLLabels(_ document: SCLDocument) {
        let index = SCLLabelIndex(document: document, sourceName: document.displayName)
        sclLabelIndex = index
        sclLabelSource = document.displayName
        activeSession?.sclLabels = index
        activity.record(
            level: .info,
            service: "scl.labels",
            message: "Using \(document.displayName) for CDC, description and enumeration labels"
        )
    }

    public func disconnectCurrent() async {
        activeSession?.stopPolling()
        await activeSession?.disconnect()
        activeSession = nil
        showWelcome = true
    }

    public var effectiveColorScheme: ColorScheme? {
        switch appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

final class KujangAppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        let scl = urls.filter { SCLFileKind(url: $0) != nil }
        guard !scl.isEmpty else { return }
        Task { @MainActor in
            SCLLaunchQueue.pending.append(contentsOf: scl)
            NotificationCenter.default.post(name: .kujangOpenSCLFiles, object: scl)
        }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        guard SCLFileKind(url: url) != nil else { return false }
        Task { @MainActor in
            SCLLaunchQueue.pending.append(url)
            NotificationCenter.default.post(name: .kujangOpenSCLFiles, object: [url])
        }
        return true
    }
}

@main
struct KujangIEC61850App: App {
    @NSApplicationDelegateAdaptor(KujangAppDelegate.self) private var appDelegate
    @State private var appModel = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .preferredColorScheme(appModel.effectiveColorScheme)
                .frame(minWidth: 1100, minHeight: 700)
                .background(GooseWindowOpener())
        }
        WindowGroup(id: "scl-file", for: URL.self) { $url in
            if let url {
                SCLFileWindow(url: url)
                    .environment(appModel)
                    .preferredColorScheme(appModel.effectiveColorScheme)
            }
        }
        .defaultSize(width: 1100, height: 720)
        Window("Glossary", id: "glossary") {
            GlossaryView()
                .environment(appModel)
                .preferredColorScheme(appModel.effectiveColorScheme)
        }
        .defaultSize(width: 840, height: 560)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Connection…") {
                    appModel.showWelcome = true
                }
                .keyboardShortcut("n", modifiers: .command)
                Button("Open SCL File…") {
                    NotificationCenter.default.post(name: .kujangOpenSCLPanel, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                .accessibilityLabel("Open SCL File")
                Menu("Open Sample SCL") {
                    ForEach(SCLFileActions.sampleFiles(), id: \.path) { url in
                        Button(url.lastPathComponent) {
                            SCLLaunchQueue.pending.append(url)
                            NotificationCenter.default.post(name: .kujangOpenSCLFiles, object: [url])
                        }
                    }
                }
            }
            CommandMenu("Connection") {
                Button("Connect") { Task { await appModel.activeSession?.connect() } }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(appModel.activeSession == nil)
                Button("Disconnect") { Task { await appModel.disconnectCurrent() } }
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .disabled(appModel.activeSession == nil)
            }
            CommandMenu("Streams") {
                Button("GOOSE Monitor") {
                    NotificationCenter.default.post(name: .kujangOpenGooseMonitor, object: nil)
                }
                .keyboardShortcut("1", modifiers: .command)
            }
            CommandMenu("Data") {
                Button("Export Watch List CSV…") {
                    NotificationCenter.default.post(name: .kujangExportWatchCSV, object: nil)
                }
                Button("Export Activity Log CSV…") {
                    NotificationCenter.default.post(name: .kujangExportActivityCSV, object: nil)
                }
                Button("Export Log Query CSV…") {
                    NotificationCenter.default.post(name: .kujangExportLogCSV, object: nil)
                }
            }
            CommandGroup(after: .help) {
                Button("Glossary") {
                    NotificationCenter.default.post(name: .kujangShowGlossary, object: nil)
                }
                .accessibilityLabel("Glossary")
            }
            CommandGroup(replacing: .appInfo) {
                Button("About Kujang IEC 61850") {
                    NSApp.orderFrontStandardAboutPanel(options: [
                        .applicationName: "Kujang IEC 61850",
                        .applicationVersion: "0.1.0",
                        .credits: NSAttributedString(
                            string: """
                            Built on libiec61850 \(libIEC61850Version) — © MZ Automation GmbH (GPLv3).
                            Kujang IEC 61850 is free software licensed under GPL-3.0-or-later.
                            """,
                            attributes: [.font: NSFont.systemFont(ofSize: 11)]
                        ),
                    ])
                }
            }
        }

        Window("GOOSE Monitor", id: "goose-monitor") {
            GooseMonitorView()
                .environment(appModel)
                .preferredColorScheme(appModel.effectiveColorScheme)
                .frame(minWidth: 980, minHeight: 640)
        }
    }
}

extension Notification.Name {
    static let kujangExportWatchCSV = Notification.Name("org.kujang.iec61850.export.watch")
    static let kujangExportActivityCSV = Notification.Name("org.kujang.iec61850.export.activity")
    static let kujangExportLogCSV = Notification.Name("org.kujang.iec61850.export.log")
    static let kujangOpenGooseMonitor = Notification.Name("org.kujang.iec61850.window.goose")
}

/// Opens the GOOSE monitor from the Streams menu (⌘1). Lives in the main
/// window so `openWindow` is available.
private struct GooseWindowOpener: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .kujangOpenGooseMonitor)) { _ in
                openWindow(id: "goose-monitor")
            }
            .accessibilityHidden(true)
    }
}
