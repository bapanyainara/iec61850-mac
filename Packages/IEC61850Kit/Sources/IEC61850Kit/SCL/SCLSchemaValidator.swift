// SCLSchemaValidator.swift — optional XSD validation with a user-supplied
// schema file or folder (FR-093). IEC 61850-6 schemas are not bundled;
// their licence is still an open question (OQ-4). Validation runs libxml2's
// xmllint (`--schema`), which is part of macOS.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public struct SCLSchemaValidation: Sendable {
    public var passed: Bool
    public var toolAvailable: Bool
    public var schemaURL: URL?
    public var findings: [SCLFinding]
    /// Short status line for the viewer, with no schema dump.
    public var summary: String

    public init(
        passed: Bool,
        toolAvailable: Bool,
        schemaURL: URL? = nil,
        findings: [SCLFinding] = [],
        summary: String
    ) {
        self.passed = passed
        self.toolAvailable = toolAvailable
        self.schemaURL = schemaURL
        self.findings = findings
        self.summary = summary
    }
}

public enum SCLSchemaValidator {
    /// `schema` may be an `.xsd` file or a folder that contains one.
    /// A folder is searched for `SCL.xsd` (any case), then a single `.xsd`.
    public static func validate(file: URL, schema: URL) -> SCLSchemaValidation {
        guard let tool = xmllintURL() else {
            return SCLSchemaValidation(
                passed: false,
                toolAvailable: false,
                findings: [SCLFinding(
                    severity: .warning,
                    code: "schemaToolMissing",
                    message: "libxml2 xmllint was not found, so XSD validation did not run.",
                    location: file.lastPathComponent,
                    line: 1
                )],
                summary: "XSD validation needs libxml2 xmllint, which was not found."
            )
        }
        let resolved: URL
        do {
            resolved = try resolveSchema(schema)
        } catch {
            return SCLSchemaValidation(
                passed: false,
                toolAvailable: true,
                findings: [SCLFinding(
                    severity: .error,
                    code: "schemaNotFound",
                    message: error.localizedDescription,
                    location: schema.lastPathComponent,
                    line: 1
                )],
                summary: error.localizedDescription
            )
        }
        let process = Process()
        process.executableURL = tool
        // --nonet keeps a schema from fetching remote resources.
        process.arguments = ["--nonet", "--noout", "--schema", resolved.path, file.path]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        do {
            try process.run()
        } catch {
            return SCLSchemaValidation(
                passed: false,
                toolAvailable: true,
                schemaURL: resolved,
                findings: [SCLFinding(
                    severity: .error,
                    code: "schemaToolFailed",
                    message: "Could not run xmllint: \(error.localizedDescription)",
                    location: file.lastPathComponent,
                    line: 1
                )],
                summary: "Could not run xmllint."
            )
        }
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        if process.terminationStatus == 0 {
            return SCLSchemaValidation(
                passed: true,
                toolAvailable: true,
                schemaURL: resolved,
                summary: "Schema validation passed (\(resolved.lastPathComponent))."
            )
        }
        let findings = findingsFromXmllint(output, fileName: file.lastPathComponent)
        let summary = findings.isEmpty
            ? "Schema validation failed (\(resolved.lastPathComponent))."
            : "Schema validation failed with \(findings.count) message\(findings.count == 1 ? "" : "s")."
        return SCLSchemaValidation(
            passed: false,
            toolAvailable: true,
            schemaURL: resolved,
            findings: findings.isEmpty
                ? [SCLFinding(
                    severity: .error,
                    code: "schemaInvalid",
                    message: output.isEmpty ? "The file does not match the schema." : output,
                    location: file.lastPathComponent,
                    line: 1
                )]
                : findings,
            summary: summary
        )
    }

    /// Same as `validate`, on the SCL work queue.
    public static func validateDetached(file: URL, schema: URL) async -> SCLSchemaValidation {
        await withCheckedContinuation { continuation in
            DispatchQueue(label: "org.kujang.iec61850.scl.schema", qos: .userInitiated).async {
                continuation.resume(returning: validate(file: file, schema: schema))
            }
        }
    }

    public static func resolveSchema(_ url: URL) throws -> URL {
        let values = try url.resourceValues(forKeys: [.isDirectoryKey])
        if values.isDirectory == true {
            return try schemaInFolder(url)
        }
        guard url.pathExtension.lowercased() == "xsd" else {
            throw SchemaLookupError("Choose an .xsd file or a folder that contains the schema.")
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SchemaLookupError("Schema file \(url.lastPathComponent) was not found.")
        }
        return url
    }

    private static func schemaInFolder(_ folder: URL) throws -> URL {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil
        )) ?? []
        let xsds = contents.filter { $0.pathExtension.lowercased() == "xsd" }
        if let scl = xsds.first(where: { $0.deletingPathExtension().lastPathComponent.caseInsensitiveCompare("SCL") == .orderedSame }) {
            return scl
        }
        if xsds.count == 1, let only = xsds.first { return only }
        if xsds.isEmpty {
            throw SchemaLookupError("That folder has no .xsd file. Point at the schema entry file (often SCL.xsd).")
        }
        let names = xsds.map(\.lastPathComponent).sorted().joined(separator: ", ")
        throw SchemaLookupError("That folder has several schemas (\(names)) and no SCL.xsd. Choose the entry schema file.")
    }

    private static func xmllintURL() -> URL? {
        let candidates = ["/usr/bin/xmllint", "/opt/homebrew/bin/xmllint", "/usr/local/bin/xmllint"]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    /// xmllint writes `file:line: message`.
    private static func findingsFromXmllint(_ output: String, fileName: String) -> [SCLFinding] {
        var findings: [SCLFinding] = []
        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine)
            guard let parsed = parseXmllintLine(line) else { continue }
            findings.append(SCLFinding(
                severity: .error,
                code: "schemaInvalid",
                message: parsed.message,
                location: fileName,
                line: parsed.line
            ))
        }
        return findings
    }

    /// Finds the first `:digits:` token and treats the rest of the line as the message.
    private static func parseXmllintLine(_ line: String) -> (line: Int, message: String)? {
        if line.hasSuffix("fails to validate") { return nil }
        var search = line.startIndex
        while search < line.endIndex, let colon = line[search...].firstIndex(of: ":") {
            var digits = line.index(after: colon)
            let numberStart = digits
            while digits < line.endIndex, line[digits].isNumber {
                digits = line.index(after: digits)
            }
            if digits > numberStart, digits < line.endIndex, line[digits] == ":",
               let number = Int(line[numberStart..<digits]), number > 0
            {
                let message = line[line.index(after: digits)...].trimmingCharacters(in: .whitespaces)
                if message.isEmpty { return nil }
                return (number, message)
            }
            search = line.index(after: colon)
        }
        return nil
    }
}

private struct SchemaLookupError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
