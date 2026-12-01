// SCLValidator.swift — structural checks for an SCL document (FR-092):
// unresolved type references, duplicate names, FCDA targets, control-block
// datasets, and missing Communication addresses for GSE/SMV control blocks.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public enum SCLValidator {
    public static func validate(_ document: SCLDocument) -> [SCLFinding] {
        var findings: [SCLFinding] = []
        let templates = indexTemplates(document.dataTypeTemplates, findings: &findings)
        validateIEDs(document, templates: templates, findings: &findings)
        validateSubstations(document, templates: templates, findings: &findings)
        validateCommunication(document, findings: &findings)
        return findings
    }

    // MARK: - Templates

    private struct Templates {
        var logicalNodes: [String: SCLLNodeType] = [:]
        var dataObjects: [String: SCLDOType] = [:]
        var dataAttributes: [String: SCLDAType] = [:]
        var enums: [String: SCLEnumType] = [:]
    }

    private static func indexTemplates(
        _ templates: SCLDataTypeTemplates,
        findings: inout [SCLFinding]
    ) -> Templates {
        var index = Templates()
        var claimed: [String: String] = [:]
        func claim(_ id: String, kind: String, line: Int, nodeID: String) {
            let trimmed = id.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                findings.append(missing(
                    "\(kind) is missing id",
                    location: "/SCL/DataTypeTemplates/\(kind)",
                    line: line,
                    nodeID: nodeID
                ))
                return
            }
            if let existing = claimed[trimmed] {
                findings.append(duplicate(
                    "Type id \(trimmed) is already used by \(existing)",
                    location: "/SCL/DataTypeTemplates/\(kind)[@id='\(trimmed)']",
                    line: line,
                    nodeID: nodeID
                ))
            } else {
                claimed[trimmed] = kind
            }
        }
        for item in templates.logicalNodeTypes {
            claim(item.id, kind: "LNodeType", line: item.line, nodeID: item.nodeID)
            index.logicalNodes[item.id] = item
            var names: Set<String> = []
            for object in item.dataObjects {
                if object.name.isEmpty || object.type.isEmpty {
                    findings.append(missing(
                        "DO in LNodeType \(item.id) needs name and type",
                        location: "/SCL/DataTypeTemplates/LNodeType[@id='\(item.id)']/DO",
                        line: object.line,
                        nodeID: item.nodeID
                    ))
                }
                if !object.name.isEmpty, !names.insert(object.name).inserted {
                    findings.append(duplicate(
                        "DO \(object.name) is duplicated in LNodeType \(item.id)",
                        location: "/SCL/DataTypeTemplates/LNodeType[@id='\(item.id)']/DO[@name='\(object.name)']",
                        line: object.line,
                        nodeID: item.nodeID
                    ))
                }
            }
        }
        for item in templates.dataObjectTypes {
            claim(item.id, kind: "DOType", line: item.line, nodeID: item.nodeID)
            index.dataObjects[item.id] = item
            var names: Set<String> = []
            for object in item.subDataObjects {
                recordName(object.name, into: &names, what: "SDO", owner: "DOType \(item.id)", line: object.line, nodeID: item.nodeID, findings: &findings)
                if object.type.isEmpty {
                    findings.append(missing(
                        "SDO \(object.name) in DOType \(item.id) has no type",
                        location: "/SCL/DataTypeTemplates/DOType[@id='\(item.id)']/SDO[@name='\(object.name)']",
                        line: object.line,
                        nodeID: item.nodeID
                    ))
                }
            }
            for attribute in item.dataAttributes {
                recordName(attribute.name, into: &names, what: "DA", owner: "DOType \(item.id)", line: attribute.line, nodeID: item.nodeID, findings: &findings)
            }
        }
        for item in templates.dataAttributeTypes {
            claim(item.id, kind: "DAType", line: item.line, nodeID: item.nodeID)
            index.dataAttributes[item.id] = item
            var names: Set<String> = []
            for attribute in item.attributes {
                recordName(attribute.name, into: &names, what: "BDA", owner: "DAType \(item.id)", line: attribute.line, nodeID: item.nodeID, findings: &findings)
            }
        }
        for item in templates.enumTypes {
            claim(item.id, kind: "EnumType", line: item.line, nodeID: item.nodeID)
            index.enums[item.id] = item
        }
        for item in templates.logicalNodeTypes {
            for object in item.dataObjects where !object.type.isEmpty && index.dataObjects[object.type] == nil {
                findings.append(unresolved(
                    "DO \(object.name) in LNodeType \(item.id) references missing DOType \(object.type)",
                    location: "/SCL/DataTypeTemplates/LNodeType[@id='\(item.id)']/DO[@name='\(object.name)']",
                    line: object.line,
                    nodeID: item.nodeID
                ))
            }
        }
        for item in templates.dataObjectTypes {
            for object in item.subDataObjects where !object.type.isEmpty && index.dataObjects[object.type] == nil {
                findings.append(unresolved(
                    "SDO \(object.name) in DOType \(item.id) references missing DOType \(object.type)",
                    location: "/SCL/DataTypeTemplates/DOType[@id='\(item.id)']/SDO[@name='\(object.name)']",
                    line: object.line,
                    nodeID: item.nodeID
                ))
            }
            for attribute in item.dataAttributes {
                resolveAttributeType(attribute, owner: "DOType \(item.id)", nodeID: item.nodeID, index: index, findings: &findings)
            }
        }
        for item in templates.dataAttributeTypes {
            for attribute in item.attributes {
                resolveAttributeType(attribute, owner: "DAType \(item.id)", nodeID: item.nodeID, index: index, findings: &findings)
            }
        }
        return index
    }

    private static func resolveAttributeType(
        _ attribute: SCLDataAttributeDef,
        owner: String,
        nodeID: String,
        index: Templates,
        findings: inout [SCLFinding]
    ) {
        let basic = attribute.bType
        let needsStruct = basic.caseInsensitiveCompare("Struct") == .orderedSame
        let needsEnum = basic.caseInsensitiveCompare("Enum") == .orderedSame
        guard needsStruct || needsEnum else { return }
        guard let type = attribute.type, !type.isEmpty else {
            findings.append(unresolved(
                "\(basic) attribute \(attribute.name) in \(owner) has no type",
                location: "/SCL/DataTypeTemplates/\(owner)",
                line: attribute.line,
                nodeID: nodeID
            ))
            return
        }
        if needsStruct, index.dataAttributes[type] == nil {
            findings.append(unresolved(
                "Attribute \(attribute.name) in \(owner) references missing DAType \(type)",
                location: "/SCL/DataTypeTemplates/\(owner)",
                line: attribute.line,
                nodeID: nodeID
            ))
        }
        if needsEnum, index.enums[type] == nil {
            findings.append(unresolved(
                "Attribute \(attribute.name) in \(owner) references missing EnumType \(type)",
                location: "/SCL/DataTypeTemplates/\(owner)",
                line: attribute.line,
                nodeID: nodeID
            ))
        }
    }

    // MARK: - IEDs

    private static func validateIEDs(
        _ document: SCLDocument,
        templates: Templates,
        findings: inout [SCLFinding]
    ) {
        var iedNames: Set<String> = []
        for ied in document.ieds {
            let iedLocation = "/SCL/IED[@name='\(ied.name)']"
            if ied.name.isEmpty {
                findings.append(missing("IED is missing name", location: "/SCL/IED", line: ied.line, nodeID: ied.nodeID))
            } else if !iedNames.insert(ied.name).inserted {
                findings.append(duplicate(
                    "IED name \(ied.name) is duplicated",
                    location: iedLocation,
                    line: ied.line,
                    nodeID: ied.nodeID
                ))
            }
            var apNames: Set<String> = []
            for ap in ied.accessPoints {
                if ap.name.isEmpty {
                    findings.append(missing(
                        "AccessPoint in IED \(ied.name) is missing name",
                        location: "\(iedLocation)/AccessPoint",
                        line: ap.line,
                        nodeID: ap.nodeID
                    ))
                } else if !apNames.insert(ap.name).inserted {
                    findings.append(duplicate(
                        "AccessPoint \(ap.name) is duplicated in IED \(ied.name)",
                        location: "\(iedLocation)/AccessPoint[@name='\(ap.name)']",
                        line: ap.line,
                        nodeID: ap.nodeID
                    ))
                }
                var ldInsts: Set<String> = []
                for ld in ap.logicalDevices {
                    if ld.inst.isEmpty {
                        findings.append(missing(
                            "LDevice in \(ied.name)/\(ap.name) is missing inst",
                            location: "\(iedLocation)/AccessPoint[@name='\(ap.name)']/Server/LDevice",
                            line: ld.line,
                            nodeID: ld.nodeID
                        ))
                    } else if !ldInsts.insert(ld.inst).inserted {
                        findings.append(duplicate(
                            "LDevice inst \(ld.inst) is duplicated in \(ied.name)/\(ap.name)",
                            location: "\(iedLocation)/AccessPoint[@name='\(ap.name)']/Server/LDevice[@inst='\(ld.inst)']",
                            line: ld.line,
                            nodeID: ld.nodeID
                        ))
                    }
                    var lnNames: Set<String> = []
                    for ln in ld.logicalNodes {
                        let lnLocation = "\(iedLocation)/AccessPoint[@name='\(ap.name)']/Server/LDevice[@inst='\(ld.inst)']/\(ln.isLN0 ? "LN0" : "LN")[@lnClass='\(ln.lnClass)']"
                        if ln.lnClass.isEmpty {
                            findings.append(missing("Logical node is missing lnClass", location: lnLocation, line: ln.line, nodeID: ln.nodeID))
                        }
                        if ln.lnType.isEmpty {
                            findings.append(unresolved(
                                "Logical node \(ln.name) has no lnType",
                                location: lnLocation,
                                line: ln.line,
                                nodeID: ln.nodeID
                            ))
                        } else if templates.logicalNodes[ln.lnType] == nil {
                            findings.append(unresolved(
                                "Logical node \(ln.name) references missing LNodeType \(ln.lnType)",
                                location: lnLocation,
                                line: ln.line,
                                nodeID: ln.nodeID
                            ))
                        }
                        if !ln.name.isEmpty, !lnNames.insert(ln.name).inserted {
                            findings.append(duplicate(
                                "Logical node \(ln.name) is duplicated in LDevice \(ld.inst)",
                                location: lnLocation,
                                line: ln.line,
                                nodeID: ln.nodeID
                            ))
                        }
                        validateNodeContents(ln, ied: ied, ap: ap, ld: ld, templates: templates, findings: &findings)
                    }
                }
            }
        }
    }

    private static func validateNodeContents(
        _ ln: SCLLogicalNode,
        ied: SCLIED,
        ap: SCLAccessPoint,
        ld: SCLLogicalDevice,
        templates: Templates,
        findings: inout [SCLFinding]
    ) {
        var datasetNames: Set<String> = []
        for dataSet in ln.dataSets {
            if dataSet.name.isEmpty {
                findings.append(missing("DataSet is missing name", location: location(ied, ap, ld, ln, "DataSet"), line: dataSet.line, nodeID: dataSet.nodeID))
            } else if !datasetNames.insert(dataSet.name).inserted {
                findings.append(duplicate(
                    "DataSet \(dataSet.name) is duplicated in \(ln.name)",
                    location: location(ied, ap, ld, ln, "DataSet[@name='\(dataSet.name)']"),
                    line: dataSet.line,
                    nodeID: dataSet.nodeID
                ))
            }
            for fcda in dataSet.fcdas {
                resolve(fcda, ied: ied, dataSet: dataSet, templates: templates, findings: &findings)
            }
        }
        for report in ln.reportControls {
            requireDataset(report.datSet, owner: "ReportControl \(report.name)", line: report.line, nodeID: report.nodeID, ln: ln, ied: ied, ap: ap, ld: ld, findings: &findings)
        }
        for gse in ln.gseControls {
            requireDataset(gse.datSet, owner: "GSEControl \(gse.name)", line: gse.line, nodeID: gse.nodeID, ln: ln, ied: ied, ap: ap, ld: ld, findings: &findings)
        }
        for sv in ln.sampledValueControls {
            requireDataset(sv.datSet, owner: "SampledValueControl \(sv.name)", line: sv.line, nodeID: sv.nodeID, ln: ln, ied: ied, ap: ap, ld: ld, findings: &findings)
        }
        for log in ln.logControls {
            requireDataset(log.datSet, owner: "LogControl \(log.name)", line: log.line, nodeID: log.nodeID, ln: ln, ied: ied, ap: ap, ld: ld, findings: &findings)
        }
    }

    private static func resolve(
        _ fcda: SCLFCDA,
        ied: SCLIED,
        dataSet: SCLDataSet,
        templates: Templates,
        findings: inout [SCLFinding]
    ) {
        let whereText = "FCDA \(fcda.objectText) in DataSet \(dataSet.name)"
        let locationText = "/SCL/IED[@name='\(ied.name)']/DataSet[@name='\(dataSet.name)']/FCDA"
        guard let ld = ied.logicalDevices.first(where: { $0.inst == fcda.ldInst }) else {
            findings.append(dangling("\(whereText) points at missing LDevice \(fcda.ldInst)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        guard let ln = ld.logicalNodes.first(where: { $0.matches(fcda: fcda) }) else {
            let lnName = fcda.prefix + fcda.lnClass + fcda.lnInst
            findings.append(dangling("\(whereText) points at missing logical node \(lnName)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        guard let lnType = templates.logicalNodes[ln.lnType] else {
            findings.append(dangling("\(whereText) uses logical node \(ln.name) whose lnType \(ln.lnType) is not defined", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        let doParts = fcda.doName.split(separator: ".").map(String.init).filter { !$0.isEmpty }
        guard let firstName = doParts.first else {
            findings.append(dangling("\(whereText) has an empty doName", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        guard let object = lnType.dataObjects.first(where: { $0.name == firstName }) else {
            findings.append(dangling("\(whereText) points at missing DO \(firstName)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        guard var doType = templates.dataObjects[object.type] else {
            findings.append(dangling("\(whereText) points at DO \(firstName) whose type \(object.type) is not defined", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        for part in doParts.dropFirst() {
            guard let sub = doType.subDataObjects.first(where: { $0.name == part }) else {
                findings.append(dangling("\(whereText) points at missing SDO \(part) in \(doType.id)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
                return
            }
            guard let next = templates.dataObjects[sub.type] else {
                findings.append(dangling("\(whereText) points at SDO \(part) whose type \(sub.type) is not defined", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
                return
            }
            doType = next
        }
        guard let daName = fcda.daName, !daName.isEmpty else { return }
        let daParts = daName.split(separator: ".").map(String.init).filter { !$0.isEmpty }
        guard let firstDA = daParts.first, var attribute = doType.dataAttributes.first(where: { $0.name == firstDA }) else {
            findings.append(dangling("\(whereText) points at missing DA \(daName) in \(doType.id)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
            return
        }
        for part in daParts.dropFirst() {
            guard attribute.bType.caseInsensitiveCompare("Struct") == .orderedSame,
                  let typeID = attribute.type,
                  let daType = templates.dataAttributes[typeID]
            else {
                findings.append(dangling("\(whereText) cannot walk into \(part) of \(daName)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
                return
            }
            guard let next = daType.attributes.first(where: { $0.name == part }) else {
                findings.append(dangling("\(whereText) points at missing BDA \(part) in \(typeID)", location: locationText, line: fcda.line, nodeID: dataSet.nodeID))
                return
            }
            attribute = next
        }
    }

    private static func requireDataset(
        _ datSet: String?,
        owner: String,
        line: Int,
        nodeID: String,
        ln: SCLLogicalNode,
        ied: SCLIED,
        ap: SCLAccessPoint,
        ld: SCLLogicalDevice,
        findings: inout [SCLFinding]
    ) {
        guard let datSet, !datSet.isEmpty else { return }
        guard ln.dataSets.contains(where: { $0.name == datSet }) else {
            findings.append(SCLFinding(
                severity: .error,
                code: "missingDataset",
                message: "\(owner) references missing DataSet \(datSet)",
                location: location(ied, ap, ld, ln, owner),
                line: line,
                nodeID: nodeID
            ))
            return
        }
    }

    // MARK: - Communication addresses

    private static func validateCommunication(_ document: SCLDocument, findings: inout [SCLFinding]) {
        var seenIED: Set<String> = []
        for ied in document.ieds where !ied.name.isEmpty {
            seenIED.insert(ied.name)
        }
        var seenAP: Set<String> = []
        for ied in document.ieds {
            for ap in ied.accessPoints where !ied.name.isEmpty && !ap.name.isEmpty {
                seenAP.insert("\(ied.name)/\(ap.name)")
            }
        }
        for network in document.communication.subNetworks {
            for ap in network.connectedAPs {
                let locationText = "/SCL/Communication/SubNetwork[@name='\(network.name)']/ConnectedAP[@iedName='\(ap.iedName)'][@apName='\(ap.apName)']"
                if !ap.iedName.isEmpty, !seenIED.contains(ap.iedName) {
                    findings.append(SCLFinding(
                        severity: .warning,
                        code: "unknownConnectedAP",
                        message: "ConnectedAP names IED \(ap.iedName), which is not in this file",
                        location: locationText,
                        line: ap.line,
                        nodeID: ap.nodeID,
                        focus: .communication
                    ))
                } else if !ap.iedName.isEmpty, !ap.apName.isEmpty, !seenAP.contains("\(ap.iedName)/\(ap.apName)") {
                    findings.append(SCLFinding(
                        severity: .warning,
                        code: "unknownConnectedAP",
                        message: "ConnectedAP \(ap.iedName)/\(ap.apName) does not match an AccessPoint",
                        location: locationText,
                        line: ap.line,
                        nodeID: ap.nodeID,
                        focus: .communication
                    ))
                }
                for gse in ap.gses where !controlExists(gse: true, iedName: ap.iedName, apName: ap.apName, ldInst: gse.ldInst, cbName: gse.cbName, document: document) {
                    findings.append(SCLFinding(
                        severity: .warning,
                        code: "orphanControlAddress",
                        message: "GSE address \(gse.cbName) on \(gse.ldInst) does not match a GSEControl",
                        location: locationText + "/GSE[@cbName='\(gse.cbName)']",
                        line: gse.line,
                        nodeID: gse.nodeID,
                        focus: .communication
                    ))
                }
                for smv in ap.smvs where !controlExists(gse: false, iedName: ap.iedName, apName: ap.apName, ldInst: smv.ldInst, cbName: smv.cbName, document: document) {
                    findings.append(SCLFinding(
                        severity: .warning,
                        code: "orphanControlAddress",
                        message: "SMV address \(smv.cbName) on \(smv.ldInst) does not match a SampledValueControl",
                        location: locationText + "/SMV[@cbName='\(smv.cbName)']",
                        line: smv.line,
                        nodeID: smv.nodeID,
                        focus: .communication
                    ))
                }
            }
        }
        for ied in document.ieds {
            for ap in ied.accessPoints {
                for ld in ap.logicalDevices {
                    for ln in ld.logicalNodes {
                        for gse in ln.gseControls where !hasAddress(gse: true, ied: ied, ap: ap, ld: ld, cbName: gse.name, document: document) {
                            findings.append(SCLFinding(
                                severity: .warning,
                                code: "missingCommunicationAddress",
                                message: "GSEControl \(gse.name) has no Communication address (MAC / APPID)",
                                location: location(ied, ap, ld, ln, "GSEControl[@name='\(gse.name)']"),
                                line: gse.line,
                                nodeID: gse.nodeID,
                                focus: .communication
                            ))
                        }
                        for sv in ln.sampledValueControls where !hasAddress(gse: false, ied: ied, ap: ap, ld: ld, cbName: sv.name, document: document) {
                            findings.append(SCLFinding(
                                severity: .warning,
                                code: "missingCommunicationAddress",
                                message: "SampledValueControl \(sv.name) has no Communication address (MAC / APPID)",
                                location: location(ied, ap, ld, ln, "SampledValueControl[@name='\(sv.name)']"),
                                line: sv.line,
                                nodeID: sv.nodeID,
                                focus: .communication
                            ))
                        }
                    }
                }
            }
        }
    }

    private static func hasAddress(
        gse: Bool,
        ied: SCLIED,
        ap: SCLAccessPoint,
        ld: SCLLogicalDevice,
        cbName: String,
        document: SCLDocument
    ) -> Bool {
        for network in document.communication.subNetworks {
            for connected in network.connectedAPs where connected.iedName == ied.name && connected.apName == ap.name {
                if gse {
                    if connected.gses.contains(where: { $0.ldInst == ld.inst && $0.cbName == cbName && $0.address.hasLayer2Address }) {
                        return true
                    }
                } else if connected.smvs.contains(where: { $0.ldInst == ld.inst && $0.cbName == cbName && $0.address.hasLayer2Address }) {
                    return true
                }
            }
        }
        return false
    }

    private static func controlExists(
        gse: Bool,
        iedName: String,
        apName: String,
        ldInst: String,
        cbName: String,
        document: SCLDocument
    ) -> Bool {
        guard let ied = document.ieds.first(where: { $0.name == iedName }),
              let ap = ied.accessPoints.first(where: { $0.name == apName }),
              let ld = ap.logicalDevices.first(where: { $0.inst == ldInst })
        else { return false }
        for ln in ld.logicalNodes {
            if gse, ln.gseControls.contains(where: { $0.name == cbName }) { return true }
            if !gse, ln.sampledValueControls.contains(where: { $0.name == cbName }) { return true }
        }
        return false
    }

    private static func validateSubstations(
        _ document: SCLDocument,
        templates: Templates,
        findings: inout [SCLFinding]
    ) {
        var names: Set<String> = []
        for substation in document.substations {
            if substation.name.isEmpty {
                findings.append(missing("Substation is missing name", location: "/SCL/Substation", line: substation.line, nodeID: substation.nodeID))
            } else if !names.insert(substation.name).inserted {
                findings.append(duplicate(
                    "Substation \(substation.name) is duplicated",
                    location: "/SCL/Substation[@name='\(substation.name)']",
                    line: substation.line,
                    nodeID: substation.nodeID
                ))
            }
            for node in substation.logicalNodes {
                guard let lnType = node.lnType, !lnType.isEmpty else { continue }
                if templates.logicalNodes[lnType] == nil {
                    findings.append(unresolved(
                        "Substation LNode \(node.prefix)\(node.lnClass)\(node.lnInst) references missing LNodeType \(lnType)",
                        location: "/SCL/Substation[@name='\(substation.name)']/LNode",
                        line: node.line,
                        nodeID: node.nodeID
                    ))
                }
            }
        }
    }

    // MARK: - Finding builders

    private static func recordName(
        _ name: String,
        into names: inout Set<String>,
        what: String,
        owner: String,
        line: Int,
        nodeID: String,
        findings: inout [SCLFinding]
    ) {
        if name.isEmpty {
            findings.append(missing("\(what) in \(owner) is missing name", location: owner, line: line, nodeID: nodeID))
        } else if !names.insert(name).inserted {
            findings.append(duplicate("\(what) \(name) is duplicated in \(owner)", location: owner, line: line, nodeID: nodeID))
        }
    }

    private static func location(_ ied: SCLIED, _ ap: SCLAccessPoint, _ ld: SCLLogicalDevice, _ ln: SCLLogicalNode, _ tail: String) -> String {
        "/SCL/IED[@name='\(ied.name)']/AccessPoint[@name='\(ap.name)']/Server/LDevice[@inst='\(ld.inst)']/\(ln.name)/\(tail)"
    }

    private static func unresolved(_ message: String, location: String, line: Int, nodeID: String) -> SCLFinding {
        SCLFinding(severity: .error, code: "unresolvedType", message: message, location: location, line: line, nodeID: nodeID)
    }

    private static func duplicate(_ message: String, location: String, line: Int, nodeID: String) -> SCLFinding {
        SCLFinding(severity: .error, code: "duplicateName", message: message, location: location, line: line, nodeID: nodeID)
    }

    private static func missing(_ message: String, location: String, line: Int, nodeID: String) -> SCLFinding {
        SCLFinding(severity: .error, code: "missingAttribute", message: message, location: location, line: line, nodeID: nodeID)
    }

    private static func dangling(_ message: String, location: String, line: Int, nodeID: String) -> SCLFinding {
        SCLFinding(severity: .error, code: "danglingFCDA", message: message, location: location, line: line, nodeID: nodeID, focus: .datasets)
    }
}
