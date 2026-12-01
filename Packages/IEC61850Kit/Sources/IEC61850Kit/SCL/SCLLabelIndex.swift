// SCLLabelIndex.swift — CDC, description, dU and enumeration labels for a
// live MMS tree, taken from a loaded SCL file (FR-096).
//
// Object references follow libiec61850: logical device name is the IED name
// plus the LDevice inst when nameStructure is IEDName (the Ed. 2 default),
// then "/" and prefix + lnClass + inst, then "." and the data path.
// Both that name and the bare inst are indexed when the bare inst is unique.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Labels an SCL file can add to one object in a live IED tree (FR-096).
public struct SCLAnnotation: Sendable, Hashable {
    public var cdc: String?
    public var lnClass: String?
    public var description: String?
    public var dU: String?
    public var fc: String?
    public var bType: String?
    public var configuredValue: String?
    public var enumeration: [SCLEnumMember]?

    public init(
        cdc: String? = nil,
        lnClass: String? = nil,
        description: String? = nil,
        dU: String? = nil,
        fc: String? = nil,
        bType: String? = nil,
        configuredValue: String? = nil,
        enumeration: [SCLEnumMember]? = nil
    ) {
        self.cdc = cdc
        self.lnClass = lnClass
        self.description = description
        self.dU = dU
        self.fc = fc
        self.bType = bType
        self.configuredValue = configuredValue
        self.enumeration = enumeration
    }

    public var hasContent: Bool {
        cdc != nil || description != nil || dU != nil || enumeration != nil || configuredValue != nil || lnClass != nil
    }
}

/// Lookup from an IEC 61850 object reference to SCL labels (FR-096).
public struct SCLLabelIndex: Sendable {
    public var sourceName: String
    private var entries: [String: SCLAnnotation]

    public init(document: SCLDocument, sourceName: String? = nil) {
        self.sourceName = sourceName ?? document.displayName
        var built: [String: SCLAnnotation] = [:]
        let templates = TemplateMaps(document.dataTypeTemplates)
        var bareInstUse: [String: Int] = [:]
        for ied in document.ieds {
            for ld in ied.logicalDevices where !ld.inst.isEmpty {
                bareInstUse[ld.inst, default: 0] += 1
            }
        }
        for ied in document.ieds {
            for ld in ied.logicalDevices {
                let ldNames = Self.logicalDeviceNames(ied: ied, inst: ld.inst, bareIsUnique: bareInstUse[ld.inst] == 1)
                if let desc = ld.desc, !desc.isEmpty {
                    let annotation = SCLAnnotation(description: desc)
                    for name in ldNames {
                        built[name] = annotation
                    }
                }
                for ln in ld.logicalNodes {
                    let lnRefSuffix = "/" + ln.name
                    let lnAnnotation = SCLAnnotation(lnClass: ln.lnClass, description: nonEmpty(ln.desc))
                    for name in ldNames {
                        built[name + lnRefSuffix] = lnAnnotation
                    }
                    guard let lnType = templates.logicalNodes[ln.lnType] else { continue }
                    for object in lnType.dataObjects {
                        Self.walk(
                            typeID: object.type,
                            doi: ln.dataInstances.first { $0.name == object.name },
                            templates: templates,
                            keys: ldNames.map { $0 + lnRefSuffix + "." + object.name },
                            inherited: SCLAnnotation(lnClass: ln.lnClass, description: nonEmpty(object.desc) ?? nonEmpty(ln.desc)),
                            into: &built
                        )
                    }
                }
            }
        }
        entries = built
    }

    public func annotation(for reference: String) -> SCLAnnotation? {
        if let direct = entries[reference] { return direct }
        var path = reference
        while let dot = path.lastIndex(of: ".") {
            path = String(path[..<dot])
            if let hit = entries[path] { return hit }
        }
        return entries[reference]
    }

    /// Logical device names a live server may report for this LDevice.
    static func logicalDeviceNames(ied: SCLIED, inst: String, bareIsUnique: Bool) -> [String] {
        var names: [String] = []
        if !ied.name.isEmpty {
            let concatenated = ied.name + inst
            names.append(concatenated)
        }
        if bareIsUnique, !inst.isEmpty, !names.contains(inst) {
            names.append(inst)
        }
        if names.isEmpty, !inst.isEmpty { names.append(inst) }
        return names
    }

    private static func walk(
        typeID: String,
        doi: SCLDataInstance?,
        templates: TemplateMaps,
        keys: [String],
        inherited: SCLAnnotation,
        into entries: inout [String: SCLAnnotation]
    ) {
        guard let doType = templates.dataObjects[typeID] else {
            var annotation = inherited
            annotation.description = nonEmpty(doi?.desc) ?? annotation.description
            annotation.dU = dU(in: doi) ?? annotation.dU
            store(annotation, at: keys, into: &entries)
            return
        }
        var annotation = inherited
        if !doType.cdc.isEmpty { annotation.cdc = doType.cdc }
        annotation.description = nonEmpty(doi?.desc) ?? nonEmpty(doType.desc) ?? annotation.description
        annotation.dU = dU(in: doi) ?? annotation.dU
        if let configured = configuredValue(in: doi) {
            annotation.configuredValue = configured
        }
        store(annotation, at: keys, into: &entries)

        for attribute in doType.dataAttributes {
            let attributeKeys = keys.map { $0 + "." + attribute.name }
            let dai = doi?.attributes.first { $0.name == attribute.name }
            var child = annotation
            child.fc = attribute.fc
            child.bType = attribute.bType
            child.description = nonEmpty(dai?.desc) ?? nonEmpty(attribute.desc) ?? annotation.description
            child.configuredValue = dai?.valueText ?? attribute.value
            if attribute.bType.caseInsensitiveCompare("Enum") == .orderedSame, let type = attribute.type {
                child.enumeration = templates.enums[type]?.values
            } else {
                child.enumeration = nil
            }
            if attribute.name == "dU" {
                child.dU = dai?.valueText ?? child.dU
            }
            store(child, at: attributeKeys, into: &entries)
            if attribute.bType.caseInsensitiveCompare("Struct") == .orderedSame, let type = attribute.type {
                walkStruct(
                    typeID: type,
                    prefixKeys: attributeKeys,
                    parent: child,
                    templates: templates,
                    into: &entries
                )
            }
        }
        for sub in doType.subDataObjects {
            let nestedDOI = doi?.children.first { $0.name == sub.name }
            walk(
                typeID: sub.type,
                doi: nestedDOI,
                templates: templates,
                keys: keys.map { $0 + "." + sub.name },
                inherited: SCLAnnotation(
                    lnClass: inherited.lnClass,
                    description: nonEmpty(sub.desc) ?? annotation.description,
                    dU: annotation.dU
                ),
                into: &entries
            )
        }
    }

    private static func walkStruct(
        typeID: String,
        prefixKeys: [String],
        parent: SCLAnnotation,
        templates: TemplateMaps,
        into entries: inout [String: SCLAnnotation]
    ) {
        guard let daType = templates.dataAttributes[typeID] else { return }
        for attribute in daType.attributes {
            let keys = prefixKeys.map { $0 + "." + attribute.name }
            var child = parent
            child.bType = attribute.bType
            child.fc = attribute.fc ?? parent.fc
            child.description = nonEmpty(attribute.desc) ?? parent.description
            child.configuredValue = attribute.value
            if attribute.bType.caseInsensitiveCompare("Enum") == .orderedSame, let type = attribute.type {
                child.enumeration = templates.enums[type]?.values
            } else {
                child.enumeration = nil
            }
            store(child, at: keys, into: &entries)
            if attribute.bType.caseInsensitiveCompare("Struct") == .orderedSame, let type = attribute.type {
                walkStruct(typeID: type, prefixKeys: keys, parent: child, templates: templates, into: &entries)
            }
        }
    }

    private static func store(_ annotation: SCLAnnotation, at keys: [String], into entries: inout [String: SCLAnnotation]) {
        guard annotation.hasContent else { return }
        for key in keys where entries[key] == nil {
            entries[key] = annotation
        }
    }

    private static func dU(in instance: SCLDataInstance?) -> String? {
        guard let instance else { return nil }
        if let dai = instance.attributes.first(where: { $0.name == "dU" }), let text = dai.valueText {
            return text
        }
        for child in instance.children {
            if let text = dU(in: child) { return text }
        }
        return nil
    }

    /// A single configured status/control value (stVal or ctlModel), for the inspector.
    private static func configuredValue(in instance: SCLDataInstance?) -> String? {
        guard let instance else { return nil }
        for name in ["stVal", "ctlModel", "setVal"] {
            if let text = instance.attributes.first(where: { $0.name == name })?.valueText {
                return text
            }
        }
        return nil
    }
}

private struct TemplateMaps {
    var logicalNodes: [String: SCLLNodeType] = [:]
    var dataObjects: [String: SCLDOType] = [:]
    var dataAttributes: [String: SCLDAType] = [:]
    var enums: [String: SCLEnumType] = [:]

    init(_ templates: SCLDataTypeTemplates) {
        for item in templates.logicalNodeTypes { logicalNodes[item.id] = item }
        for item in templates.dataObjectTypes { dataObjects[item.id] = item }
        for item in templates.dataAttributeTypes { dataAttributes[item.id] = item }
        for item in templates.enumTypes { enums[item.id] = item }
    }
}

private func nonEmpty(_ text: String?) -> String? {
    guard let text else { return nil }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}
