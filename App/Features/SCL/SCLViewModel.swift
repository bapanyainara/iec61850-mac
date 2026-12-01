// SCLViewModel.swift — document state for one SCL viewer window
// (FR-090 – FR-095). Parsing and XSD validation run off the main actor.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Observation
import IEC61850Kit

enum SCLViewerTab: String, CaseIterable, Identifiable {
    case tree
    case communication
    case datasets
    case findings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tree: "Tree"
        case .communication: "Communication"
        case .datasets: "Datasets & control blocks"
        case .findings: "Findings"
        }
    }
}

@MainActor
@Observable
final class SCLViewModel {
    let url: URL
    var document: SCLDocument?
    var outline: [SCLOutlineItem] = []
    var loadError: String?
    var isLoading = true
    var selectedID: String?
    var tab: SCLViewerTab = .tree
    var schemaSummary: String?
    var schemaRunning = false

    init(url: URL) {
        self.url = url
    }

    func load() async {
        isLoading = true
        let result = await SCLParser.openDetached(contentsOf: url)
        document = result.document
        loadError = result.errorMessage
        outline = result.document.map { SCLOutline.items(for: $0) } ?? []
        if selectedID == nil {
            selectedID = outline.first?.id
        }
        isLoading = false
    }

    func validateSchema(at schema: URL) async {
        schemaRunning = true
        let result = await SCLSchemaValidator.validateDetached(file: url, schema: schema)
        document?.schemaFindings = result.findings
        schemaSummary = result.summary
        schemaRunning = false
        if !result.passed {
            tab = .findings
        }
    }

    func show(_ finding: SCLFinding) {
        if let nodeID = finding.nodeID {
            selectedID = nodeID
        }
        switch finding.focus {
        case .communication: tab = .communication
        case .datasets: tab = .datasets
        case .tree: tab = .tree
        }
    }
}
