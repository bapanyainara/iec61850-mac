// SCLFileActions.swift — File › Open, drag-and-drop, Finder Open With,
// and the bundled sample SCL files (FR-090, F-23).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import AppKit
import Foundation
import UniformTypeIdentifiers
import IEC61850Kit

extension UTType {
    /// Declared in Info.plist. Extensions: icd, cid, iid, scd, ssd.
    static let kujangSCL = UTType(importedAs: "org.kujang.iec61850.scl")
}

extension Notification.Name {
    static let kujangOpenSCLPanel = Notification.Name("org.kujang.iec61850.openSCLPanel")
    static let kujangOpenSCLFiles = Notification.Name("org.kujang.iec61850.openSCLFiles")
    static let kujangShowGlossary = Notification.Name("org.kujang.iec61850.showGlossary")
}

/// URLs that arrived before the main window was on screen (Finder Open With).
@MainActor
enum SCLLaunchQueue {
    static var pending: [URL] = []
}

enum SCLFileActions {
    @MainActor
    static func chooseFile() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.kujangSCL, .xml]
        panel.message = "Open an IEC 61850 SCL file (ICD, CID, IID, SCD, SSD, or XML)."
        panel.prompt = "Open"
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    @MainActor
    static func chooseSchema() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.folder, .xml]
        if let xsd = UTType(filenameExtension: "xsd") {
            types.append(xsd)
        }
        panel.allowedContentTypes = types
        panel.message = "Choose an XSD file or a folder of schemas. IEC 61850 schemas are not included with Kujang."
        panel.prompt = "Validate"
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    static func isSCLFile(_ url: URL) -> Bool {
        SCLFileKind(url: url) != nil
    }

    /// Bundled samples. Looks in SampleSCL/ and, if the copy flattened, the bundle root.
    static func sampleFiles() -> [URL] {
        let bundle = Bundle.main
        var found: [URL] = []
        for ext in ["icd", "cid", "iid", "scd", "ssd"] {
            let inFolder = bundle.urls(forResourcesWithExtension: ext, subdirectory: "SampleSCL") ?? []
            if inFolder.isEmpty {
                found += bundle.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
            } else {
                found += inFolder
            }
        }
        var seen: Set<String> = []
        return found.filter { url in
            let name = url.lastPathComponent
            guard name.hasPrefix("kujang-demo.") else { return false }
            return seen.insert(name).inserted
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
