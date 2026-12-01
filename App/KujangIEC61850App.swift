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
    public var appearance: Appearance = .system
    public var showWelcome = true

    public init() {}

    public func connect(profile: ConnectionProfile) async {
        let session = SessionViewModel(profile: profile, activity: activity)
        activeSession = session
        showWelcome = false
        await session.connect()
        session.startPolling()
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

@main
struct KujangIEC61850App: App {
    @State private var appModel = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .preferredColorScheme(appModel.effectiveColorScheme)
                .frame(minWidth: 1100, minHeight: 700)
                .background(GooseWindowOpener())
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Connection…") {
                    appModel.showWelcome = true
                }
                .keyboardShortcut("n", modifiers: .command)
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
