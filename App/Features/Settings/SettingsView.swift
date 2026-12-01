// SettingsView.swift — small settings popover (FR-120, UI-UX-SPEC §5
// "Density"): appearance override (Light / Dark / System, bound to
// AppModel.appearance) and a UI-only density preference persisted in
// UserDefaults. The About row is handled by the standard About panel
// (KujangIEC61850App.swift).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var appModel

    /// UI-only preference for v0.1; views may read it to tighten paddings.
    @AppStorage("kujang.density") private var compactDensity = false

    var body: some View {
        @Bindable var model = appModel
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader("Appearance")
            Picker("Appearance", selection: $model.appearance) {
                ForEach(AppModel.Appearance.allCases) { appearance in
                    Text(appearance.label).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Appearance")
            .help("Override the system appearance; Nara Pastel tokens adapt automatically (FR-120)")

            sectionHeader("Layout")
            Toggle(isOn: $compactDensity) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Compact density")
                    Text("Tighter table rows — a UI-only preference in v0.1")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextTertiary)
                }
            }
            .accessibilityLabel("Compact density")
            .help("Show tables at compact row height (22 pt instead of 26 pt)")

            Text("Appearance uses Nara Pastel tokens; density is stored as a plain preference.")
                .font(.caption)
                .foregroundStyle(Color.naraTextTertiary)
        }
        .padding(16)
        .frame(width: 340)
        .background(Color.naraOverlay)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Color.naraTextSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}
