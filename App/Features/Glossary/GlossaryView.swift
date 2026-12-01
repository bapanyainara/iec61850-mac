// GlossaryView.swift — Help ▸ Glossary (FR-017, F-23). IEC terms stay
// untranslated; each entry has English and Bahasa Indonesia.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct GlossaryView: View {
    @State private var query = ""
    @State private var language = IECGlossary.preferredLanguageCode()
    @State private var selection: String?

    private var entries: [GlossaryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = IECGlossary.allEntries
        guard !trimmed.isEmpty else { return all }
        return all.filter {
            $0.term.localizedCaseInsensitiveContains(trimmed)
                || $0.english.localizedCaseInsensitiveContains(trimmed)
                || $0.indonesian.localizedCaseInsensitiveContains(trimmed)
                || $0.category.title.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private var selected: GlossaryEntry? {
        entries.first { $0.id == selection } ?? entries.first
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                TextField("Search glossary", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .padding(8)
                    .accessibilityLabel("Search glossary")
                List(entries, selection: $selection) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.term)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                        Text(entry.category.title)
                            .font(.caption)
                            .foregroundStyle(Color.naraTextTertiary)
                    }
                    .tag(entry.id)
                    .accessibilityLabel("\(entry.term), \(entry.category.title)")
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            .background(Color.naraSunken)
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            ScrollView {
                if let selected {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(selected.category.title.uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(1)
                            .foregroundStyle(Color.naraTextSecondary)
                        Text(selected.term)
                            .font(.system(size: 28, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.naraTextPrimary)
                        Picker("Language", selection: $language) {
                            Text("English").tag("en")
                            Text("Bahasa Indonesia").tag("id")
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 320)
                        .accessibilityLabel("Glossary language")
                        Text(selected.summary(languageCode: language))
                            .font(.title3)
                            .foregroundStyle(Color.naraTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        let other = language == "id" ? "en" : "id"
                        Text(selected.summary(languageCode: other))
                            .font(.body)
                            .foregroundStyle(Color.naraTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(other == "id" ? "Bahasa Indonesia" : "English")
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(Color.naraBase)
        }
        .frame(minWidth: 720, minHeight: 460)
        .background(Color.naraCanvas)
    }
}
