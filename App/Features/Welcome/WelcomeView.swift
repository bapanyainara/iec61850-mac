// WelcomeView.swift — welcome / launchpad window (UI-UX-SPEC §4.1,
// FR-121): brand column with app icon, title, version, New Connection,
// Open SCL File… and docs links; recents list on the right; footer.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import AppKit
import SwiftUI
import IEC61850Kit

struct WelcomeView: View {
    @Environment(AppModel.self) private var appModel

    @State private var showManager = false
    @State private var managerCreatesNew = false
    @State private var managerInitialSelection: UUID?
    @State private var showSettings = false

    private var store: ProfileStore { appModel.profileStore }

    var body: some View {
        HStack(spacing: 0) {
            leftColumn
                .frame(width: 280)
                .frame(maxHeight: .infinity)
                .background(brandEcho)
            Rectangle().fill(Color.naraBorderSubtle).frame(width: 1)
            rightColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.naraBase)
        }
        .frame(minWidth: 720, minHeight: 460)
        .background(Color.naraCanvas)
        .overlay(alignment: .topTrailing) {
            settingsButton.padding(10)
        }
        .sheet(isPresented: $showManager) {
            ConnectionManagerView(createNew: managerCreatesNew, initialSelection: managerInitialSelection)
        }
        .popover(isPresented: $showSettings, arrowEdge: .top) {
            SettingsView()
        }
    }

    // MARK: - Left column (UI-UX-SPEC §4.1)

    /// Soft lavender-to-sky gradient echo of the brand cover, all tokens.
    private var brandEcho: some View {
        LinearGradient(
            colors: [Color.naraLavenderFill, Color.naraSkyFill.opacity(0.5)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(nsImage: NSImage(named: "AppIcon") ?? NSImage())
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityLabel("Kujang IEC 61850 app icon")
            VStack(alignment: .leading, spacing: 3) {
                Text("Kujang IEC 61850")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                Text(versionCaption)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            VStack(alignment: .leading, spacing: 10) {
                Button { openManager(createsNew: true) } label: {
                    Label("New Connection", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .help("Create a new connection profile")
                .accessibilityLabel("New Connection")

                Button { openManager(createsNew: false) } label: {
                    Label("Profiles…", systemImage: "square.stack.3d.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Color.naraLavenderMid)
                .help("Open the connection manager")
                .accessibilityLabel("Profiles")

                Button {
                    NotificationCenter.default.post(name: .kujangOpenSCLPanel, object: nil)
                } label: {
                    Label("Open SCL File…", systemImage: "doc.text")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Color.naraLavenderMid)
                .help("Open an ICD, CID, IID, SCD or SSD file")
                .accessibilityLabel("Open SCL File")

                if !SCLFileActions.sampleFiles().isEmpty {
                    Menu {
                        ForEach(SCLFileActions.sampleFiles(), id: \.path) { url in
                            Button(url.lastPathComponent) {
                                SCLLaunchQueue.pending.append(url)
                                NotificationCenter.default.post(name: .kujangOpenSCLFiles, object: [url])
                            }
                        }
                    } label: {
                        Label("Sample SCL", systemImage: "books.vertical")
                            .frame(maxWidth: .infinity)
                    }
                    .help("Open a bundled demonstration SCL file")
                    .accessibilityLabel("Sample SCL")
                }
            }
            Spacer(minLength: 12)
            linksColumn
        }
        .padding(28)
    }

    private var versionCaption: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        return "Version \(version)"
    }

    private var linksColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            externalLink("Documentation", urlString: "https://github.com/bapanyainara/iec61850-mac#readme")
            externalLink("kujang.org", urlString: "https://kujang.org")
            externalLink("Source on GitHub", urlString: "https://github.com/bapanyainara/iec61850-mac")
        }
    }

    @ViewBuilder
    private func externalLink(_ title: String, urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(title, destination: url)
                .font(.callout)
                .foregroundStyle(Color.naraTextLink)
                .help("Open \(title) in your browser")
                .accessibilityLabel(title)
        }
    }

    // MARK: - Right column (recents)

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent")
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Color.naraTextSecondary)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            if store.profiles.isEmpty {
                EmptyStateView(
                    title: "No connections yet",
                    detail: "Start a test IED with scripts/run-test-ieds.sh or connect to your own device.",
                    systemImage: "bolt.horizontal.circle"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                recentsList
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            footer
        }
    }

    private var recentsList: some View {
        List {
            ForEach(store.profiles) { profile in
                RecentProfileRow(profile: profile)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { connect(profile) }
                    .contextMenu {
                        Button("Connect") { connect(profile) }
                        Button("Edit Profile…") { openManager(createsNew: false, selection: profile.id) }
                    }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .background(Color.naraBase)
        .accessibilityLabel("Recent connections")
    }

    private var footer: some View {
        Text("Built on libiec61850 by MZ Automation · GPL-3.0")
            .font(.caption)
            .foregroundStyle(Color.naraTextTertiary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 10)
    }

    // MARK: - Chrome

    private var settingsButton: some View {
        Button { showSettings.toggle() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.naraTextSecondary)
        }
        .buttonStyle(.plain)
        .help("Settings")
        .accessibilityLabel("Settings")
    }

    // MARK: - Actions

    private func openManager(createsNew: Bool, selection: UUID? = nil) {
        managerCreatesNew = createsNew
        managerInitialSelection = selection
        showManager = true
    }

    private func connect(_ profile: ConnectionProfile) {
        Task { await appModel.connect(profile: store.profileWithSecret(profile.id) ?? profile) }
    }
}

// MARK: - Recent profile row

private struct RecentProfileRow: View {
    let profile: ConnectionProfile

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(ProfileColorTag.color(for: profile.colorTag))
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                    .font(.callout)
                    .foregroundStyle(Color.naraTextPrimary)
                Text(profile.endpointDescription)
                    .font(.caption)
                    .foregroundStyle(Color.naraTextTertiary)
            }
            Spacer(minLength: 8)
            if profile.isProduction {
                StatusChip(label: "Production", systemImage: "exclamationmark.triangle.fill", kind: .alarm)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(profile.name), \(profile.endpointDescription), color \(ProfileColorTag.name(for: profile.colorTag))"
        )
        .accessibilityHint("Double-click to connect")
        .help("Double-click to connect")
    }
}
