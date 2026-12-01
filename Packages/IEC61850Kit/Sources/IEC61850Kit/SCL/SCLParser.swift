// SCLParser.swift — streaming XML parse of ICD/CID/IID/SCD/SSD into
// SCLDocument (FR-090, FR-091). External entities are not resolved.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public enum SCLParser {
    /// Blocking parse. Callers on the main actor should use `openDetached`.
    public static func open(contentsOf url: URL) -> SCLOpenResult {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return SCLOpenResult(errorMessage: "Could not read \(url.lastPathComponent): \(error.localizedDescription)")
        }
        var document = parse(data: data, sourceURL: url)
        document.structuralFindings = SCLValidator.validate(document)
        return SCLOpenResult(document: document)
    }

    public static func parse(data: Data, sourceURL: URL? = nil) -> SCLDocument {
        let delegate = TreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.parse()
        return interpret(delegate.root, findings: delegate.findings, sourceURL: sourceURL)
    }

    /// Runs `open(contentsOf:)` on a dedicated queue so the main actor and the
    /// cooperative pool are not blocked on XML parsing (NFR-PERF-01).
    public static func openDetached(contentsOf url: URL) async -> SCLOpenResult {
        await withCheckedContinuation { continuation in
            workQueue.async {
                continuation.resume(returning: open(contentsOf: url))
            }
        }
    }

    private static let workQueue = DispatchQueue(label: "org.kujang.iec61850.scl", qos: .userInitiated)

    // MARK: - Raw tree

    fileprivate struct RawElement {
        var name: String
        var attributes: [String: String]
        var children: [RawElement] = []
        var text: String = ""
        var line: Int
        var column: Int
    }

    private final class TreeBuilder: NSObject, XMLParserDelegate {
        var root: RawElement?
        var findings: [SCLFinding] = []
        private var stack: [RawElement] = []

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let raw = RawElement(
                name: SCLParser.localName(elementName),
                attributes: attributeDict,
                line: parser.lineNumber,
                column: parser.columnNumber
            )
            stack.append(raw)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard !stack.isEmpty else { return }
            stack[stack.count - 1].text += string
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            guard !stack.isEmpty else { return }
            let finished = stack.removeLast()
            if stack.isEmpty {
                root = finished
            } else {
                stack[stack.count - 1].children.append(finished)
            }
        }

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            findings.append(SCLFinding(
                severity: .error,
                code: "xml",
                message: parseError.localizedDescription,
                location: "/SCL",
                line: parser.lineNumber,
                column: parser.columnNumber
            ))
        }
    }

    fileprivate static func localName(_ name: String) -> String {
        guard let colon = name.firstIndex(of: ":") else { return name }
        return String(name[name.index(after: colon)...])
    }

    fileprivate static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    fileprivate static func attr(_ element: RawElement, _ key: String) -> String? {
        element.attributes[key]
    }

    fileprivate static func flag(_ element: RawElement, _ key: String) -> Bool {
        guard let raw = element.attributes[key]?.lowercased() else { return false }
        return raw == "true" || raw == "1"
    }

    // MARK: - Interpret

    private static func interpret(
        _ root: RawElement?,
        findings: [SCLFinding],
        sourceURL: URL?
    ) -> SCLDocument {
        var document = SCLDocument(
            sourceURL: sourceURL,
            fileKind: sourceURL.flatMap { SCLFileKind(url: $0) },
            parseFindings: findings
        )
        guard let root else {
            document.parseFindings.append(SCLFinding(
                severity: .error,
                code: "xml",
                message: "The file has no XML root element.",
                location: "/",
                line: 1
            ))
            return document
        }
        guard root.name == "SCL" else {
            document.parseFindings.append(SCLFinding(
                severity: .error,
                code: "notSCL",
                message: "The root element is <\(root.name)>, not <SCL>.",
                location: "/\(root.name)",
                line: root.line,
                column: root.column
            ))
            return document
        }
        document.version = attr(root, "version")
        document.revision = attr(root, "revision")
        document.release = attr(root, "release")
        for child in root.children {
            switch child.name {
            case "Header":
                document.header = header(child)
            case "Substation":
                document.substations.append(substation(child, index: document.substations.count))
            case "Communication":
                document.communication = communication(child)
            case "IED":
                document.ieds.append(ied(child, index: document.ieds.count))
            case "DataTypeTemplates":
                document.dataTypeTemplates = templates(child)
            default:
                break
            }
        }
        return document
    }

    private static func header(_ element: RawElement) -> SCLHeader {
        SCLHeader(
            id: attr(element, "id") ?? "",
            version: attr(element, "version"),
            revision: attr(element, "revision"),
            toolID: attr(element, "toolID"),
            nameStructure: attr(element, "nameStructure"),
            line: element.line
        )
    }

    private static func substation(_ element: RawElement, index: Int) -> SCLSubstation {
        let nodeID = "substation/\(index)"
        var logicalNodes: [SCLSubstationLNode] = []
        let nodes = namedChildren(of: element, parentID: nodeID, logicalNodes: &logicalNodes)
        return SCLSubstation(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            line: element.line,
            nodeID: nodeID,
            nodes: nodes,
            logicalNodes: logicalNodes
        )
    }

    private static func namedChildren(
        of element: RawElement,
        parentID: String,
        logicalNodes: inout [SCLSubstationLNode]
    ) -> [SCLNamedNode] {
        var nodes: [SCLNamedNode] = []
        for (offset, child) in element.children.enumerated() where child.name != "Private" {
            let nodeID = "\(parentID)/\(child.name)/\(offset)"
            if child.name == "LNode" {
                logicalNodes.append(SCLSubstationLNode(
                    iedName: attr(child, "iedName") ?? "",
                    ldInst: attr(child, "ldInst") ?? "",
                    prefix: attr(child, "prefix") ?? "",
                    lnClass: attr(child, "lnClass") ?? "",
                    lnInst: attr(child, "lnInst") ?? "",
                    lnType: attr(child, "lnType"),
                    line: child.line,
                    nodeID: nodeID
                ))
            }
            var nested: [SCLSubstationLNode] = []
            let children = namedChildren(of: child, parentID: nodeID, logicalNodes: &nested)
            logicalNodes.append(contentsOf: nested)
            let text = trimmed(child.text)
            nodes.append(SCLNamedNode(
                element: child.name,
                name: attr(child, "name"),
                desc: attr(child, "desc"),
                type: attr(child, "type"),
                line: child.line,
                nodeID: nodeID,
                attributes: child.attributes,
                children: children,
                text: text.isEmpty ? nil : text
            ))
        }
        return nodes
    }

    private static func communication(_ element: RawElement) -> SCLCommunication {
        var networks: [SCLSubNetwork] = []
        for child in element.children where child.name == "SubNetwork" {
            let nodeID = "communication/sn/\(networks.count)"
            networks.append(subNetwork(child, nodeID: nodeID))
        }
        return SCLCommunication(subNetworks: networks, line: element.line)
    }

    private static func subNetwork(_ element: RawElement, nodeID: String) -> SCLSubNetwork {
        var aps: [SCLConnectedAP] = []
        var text: String?
        var bitRate: String?
        for child in element.children {
            switch child.name {
            case "ConnectedAP":
                aps.append(connectedAP(child, nodeID: "\(nodeID)/ap/\(aps.count)"))
            case "Text":
                let value = trimmed(child.text)
                if !value.isEmpty { text = value }
            case "BitRate":
                let value = trimmed(child.text)
                if !value.isEmpty { bitRate = value }
            default:
                break
            }
        }
        return SCLSubNetwork(
            name: attr(element, "name") ?? "",
            type: attr(element, "type"),
            desc: attr(element, "desc"),
            text: text,
            bitRate: bitRate,
            connectedAPs: aps,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func connectedAP(_ element: RawElement, nodeID: String) -> SCLConnectedAP {
        var address = SCLAddress()
        var gses: [SCLGSE] = []
        var smvs: [SCLSMV] = []
        var phys: [SCLPhysConn] = []
        for child in element.children {
            switch child.name {
            case "Address":
                address = parseAddress(child)
            case "GSE":
                gses.append(gse(child, nodeID: "\(nodeID)/gse/\(gses.count)"))
            case "SMV":
                smvs.append(smv(child, nodeID: "\(nodeID)/smv/\(smvs.count)"))
            case "PhysConn":
                phys.append(physConn(child, nodeID: "\(nodeID)/phys/\(phys.count)"))
            default:
                break
            }
        }
        return SCLConnectedAP(
            iedName: attr(element, "iedName") ?? "",
            apName: attr(element, "apName") ?? "",
            desc: attr(element, "desc"),
            address: address,
            gses: gses,
            smvs: smvs,
            physConns: phys,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func parseAddress(_ element: RawElement) -> SCLAddress {
        var parameters: [SCLParameter] = []
        for child in element.children where child.name == "P" {
            let type = attr(child, "type") ?? ""
            parameters.append(SCLParameter(type: type, value: trimmed(child.text)))
        }
        return SCLAddress(parameters: parameters, line: element.line)
    }

    private static func gse(_ element: RawElement, nodeID: String) -> SCLGSE {
        var address = SCLAddress()
        var minTime: SCLTimeValue?
        var maxTime: SCLTimeValue?
        for child in element.children {
            switch child.name {
            case "Address": address = parseAddress(child)
            case "MinTime": minTime = timeValue(child)
            case "MaxTime": maxTime = timeValue(child)
            default: break
            }
        }
        return SCLGSE(
            ldInst: attr(element, "ldInst") ?? "",
            cbName: attr(element, "cbName") ?? "",
            address: address,
            minTime: minTime,
            maxTime: maxTime,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func smv(_ element: RawElement, nodeID: String) -> SCLSMV {
        var address = SCLAddress()
        for child in element.children where child.name == "Address" {
            address = parseAddress(child)
        }
        return SCLSMV(
            ldInst: attr(element, "ldInst") ?? "",
            cbName: attr(element, "cbName") ?? "",
            address: address,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func timeValue(_ element: RawElement) -> SCLTimeValue {
        SCLTimeValue(
            value: trimmed(element.text),
            unit: attr(element, "unit"),
            multiplier: attr(element, "multiplier"),
            line: element.line
        )
    }

    private static func physConn(_ element: RawElement, nodeID: String) -> SCLPhysConn {
        var parameters: [SCLParameter] = []
        for child in element.children where child.name == "P" {
            parameters.append(SCLParameter(type: attr(child, "type") ?? "", value: trimmed(child.text)))
        }
        return SCLPhysConn(type: attr(element, "type"), parameters: parameters, line: element.line, nodeID: nodeID)
    }

    private static func ied(_ element: RawElement, index: Int) -> SCLIED {
        let name = attr(element, "name") ?? ""
        let nodeID = "ied/\(index)"
        var services: [SCLService] = []
        var accessPoints: [SCLAccessPoint] = []
        for child in element.children {
            switch child.name {
            case "Services":
                for (offset, service) in child.children.enumerated() where service.name != "Private" {
                    services.append(SCLService(
                        name: service.name,
                        attributes: service.attributes,
                        line: service.line,
                        nodeID: "\(nodeID)/service/\(offset)"
                    ))
                }
            case "AccessPoint":
                accessPoints.append(accessPoint(child, nodeID: "\(nodeID)/ap/\(accessPoints.count)"))
            default:
                break
            }
        }
        return SCLIED(
            name: name,
            desc: attr(element, "desc"),
            type: attr(element, "type"),
            manufacturer: attr(element, "manufacturer"),
            configVersion: attr(element, "configVersion"),
            line: element.line,
            nodeID: nodeID,
            services: services,
            accessPoints: accessPoints
        )
    }

    private static func accessPoint(_ element: RawElement, nodeID: String) -> SCLAccessPoint {
        var devices: [SCLLogicalDevice] = []
        for child in element.children where child.name == "Server" {
            for device in child.children where device.name == "LDevice" {
                devices.append(logicalDevice(device, nodeID: "\(nodeID)/ld/\(devices.count)"))
            }
        }
        return SCLAccessPoint(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            line: element.line,
            nodeID: nodeID,
            logicalDevices: devices
        )
    }

    private static func logicalDevice(_ element: RawElement, nodeID: String) -> SCLLogicalDevice {
        var nodes: [SCLLogicalNode] = []
        for child in element.children where child.name == "LN0" || child.name == "LN" {
            nodes.append(logicalNode(child, isLN0: child.name == "LN0", nodeID: "\(nodeID)/ln/\(nodes.count)"))
        }
        return SCLLogicalDevice(
            inst: attr(element, "inst") ?? "",
            desc: attr(element, "desc"),
            line: element.line,
            nodeID: nodeID,
            logicalNodes: nodes
        )
    }

    private static func logicalNode(_ element: RawElement, isLN0: Bool, nodeID: String) -> SCLLogicalNode {
        var dataSets: [SCLDataSet] = []
        var reports: [SCLReportControl] = []
        var gses: [SCLGSEControl] = []
        var svs: [SCLSampledValueControl] = []
        var logs: [SCLLogControl] = []
        var dois: [SCLDataInstance] = []
        for child in element.children {
            switch child.name {
            case "DataSet":
                dataSets.append(dataSet(child, nodeID: "\(nodeID)/ds/\(dataSets.count)"))
            case "ReportControl":
                reports.append(reportControl(child, nodeID: "\(nodeID)/rcb/\(reports.count)"))
            case "GSEControl":
                gses.append(gseControl(child, nodeID: "\(nodeID)/gse/\(gses.count)"))
            case "SampledValueControl":
                svs.append(svControl(child, nodeID: "\(nodeID)/sv/\(svs.count)"))
            case "LogControl":
                logs.append(logControl(child, nodeID: "\(nodeID)/log/\(logs.count)"))
            case "DOI":
                dois.append(dataInstance(child, nodeID: "\(nodeID)/doi/\(dois.count)"))
            default:
                break
            }
        }
        return SCLLogicalNode(
            isLN0: isLN0,
            prefix: attr(element, "prefix") ?? "",
            lnClass: attr(element, "lnClass") ?? "",
            inst: attr(element, "inst") ?? "",
            lnType: attr(element, "lnType") ?? "",
            desc: attr(element, "desc"),
            line: element.line,
            nodeID: nodeID,
            dataSets: dataSets,
            reportControls: reports,
            gseControls: gses,
            sampledValueControls: svs,
            logControls: logs,
            dataInstances: dois
        )
    }

    private static func dataSet(_ element: RawElement, nodeID: String) -> SCLDataSet {
        let fcdas = element.children.filter { $0.name == "FCDA" }.map { fcda($0) }
        return SCLDataSet(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            fcdas: fcdas,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func fcda(_ element: RawElement) -> SCLFCDA {
        SCLFCDA(
            ldInst: attr(element, "ldInst") ?? "",
            prefix: attr(element, "prefix") ?? "",
            lnClass: attr(element, "lnClass") ?? "",
            lnInst: attr(element, "lnInst") ?? "",
            doName: attr(element, "doName") ?? "",
            daName: attr(element, "daName"),
            fc: attr(element, "fc") ?? "",
            line: element.line
        )
    }

    private static func reportControl(_ element: RawElement, nodeID: String) -> SCLReportControl {
        var trg: SCLTriggerOptions?
        var opt: SCLOptionalFields?
        var rptMax: String?
        for child in element.children {
            switch child.name {
            case "TrgOps":
                trg = SCLTriggerOptions(
                    dchg: flag(child, "dchg"),
                    qchg: flag(child, "qchg"),
                    dupd: flag(child, "dupd"),
                    period: flag(child, "period"),
                    gi: flag(child, "gi")
                )
            case "OptFields":
                opt = SCLOptionalFields(
                    seqNum: flag(child, "seqNum"),
                    timeStamp: flag(child, "timeStamp"),
                    dataSet: flag(child, "dataSet"),
                    reasonCode: flag(child, "reasonCode"),
                    dataRef: flag(child, "dataRef"),
                    entryID: flag(child, "entryID"),
                    configRef: flag(child, "configRef"),
                    bufOvfl: flag(child, "bufOvfl")
                )
            case "RptEnabled":
                rptMax = attr(child, "max")
            default:
                break
            }
        }
        return SCLReportControl(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            datSet: attr(element, "datSet"),
            rptID: attr(element, "rptID"),
            confRev: attr(element, "confRev"),
            buffered: flag(element, "buffered"),
            intgPd: attr(element, "intgPd"),
            bufTime: attr(element, "bufTime"),
            indexed: element.attributes["indexed"].map { _ in flag(element, "indexed") },
            trgOps: trg,
            optFields: opt,
            rptEnabledMax: rptMax,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func gseControl(_ element: RawElement, nodeID: String) -> SCLGSEControl {
        SCLGSEControl(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            datSet: attr(element, "datSet"),
            appID: attr(element, "appID"),
            confRev: attr(element, "confRev"),
            type: attr(element, "type"),
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func svControl(_ element: RawElement, nodeID: String) -> SCLSampledValueControl {
        SCLSampledValueControl(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            datSet: attr(element, "datSet"),
            smvID: attr(element, "smvID"),
            smpRate: attr(element, "smpRate"),
            nofASDU: attr(element, "nofASDU"),
            confRev: attr(element, "confRev"),
            multicast: element.attributes["multicast"].map { _ in flag(element, "multicast") },
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func logControl(_ element: RawElement, nodeID: String) -> SCLLogControl {
        var trg: SCLTriggerOptions?
        for child in element.children where child.name == "TrgOps" {
            trg = SCLTriggerOptions(
                dchg: flag(child, "dchg"),
                qchg: flag(child, "qchg"),
                dupd: flag(child, "dupd"),
                period: flag(child, "period"),
                gi: flag(child, "gi")
            )
        }
        return SCLLogControl(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            datSet: attr(element, "datSet"),
            logName: attr(element, "logName"),
            logEna: element.attributes["logEna"].map { _ in flag(element, "logEna") },
            intgPd: attr(element, "intgPd"),
            reasonCode: element.attributes["reasonCode"].map { _ in flag(element, "reasonCode") },
            trgOps: trg,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func dataInstance(_ element: RawElement, nodeID: String) -> SCLDataInstance {
        var children: [SCLDataInstance] = []
        var dais: [SCLDAI] = []
        for child in element.children {
            switch child.name {
            case "SDI":
                children.append(dataInstance(child, nodeID: "\(nodeID)/sdi/\(children.count)"))
            case "DAI":
                dais.append(dai(child, nodeID: "\(nodeID)/dai/\(dais.count)"))
            default:
                break
            }
        }
        return SCLDataInstance(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            ix: attr(element, "ix"),
            children: children,
            attributes: dais,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func dai(_ element: RawElement, nodeID: String) -> SCLDAI {
        let values = element.children.filter { $0.name == "Val" }.map { trimmed($0.text) }
        return SCLDAI(
            name: attr(element, "name") ?? "",
            desc: attr(element, "desc"),
            sAddr: attr(element, "sAddr"),
            valKind: attr(element, "valKind"),
            values: values,
            line: element.line,
            nodeID: nodeID
        )
    }

    private static func templates(_ element: RawElement) -> SCLDataTypeTemplates {
        var ln: [SCLLNodeType] = []
        var dobj: [SCLDOType] = []
        var da: [SCLDAType] = []
        var enums: [SCLEnumType] = []
        for child in element.children {
            switch child.name {
            case "LNodeType":
                ln.append(lNodeType(child))
            case "DOType":
                dobj.append(doType(child))
            case "DAType":
                da.append(daType(child))
            case "EnumType":
                enums.append(enumType(child))
            default:
                break
            }
        }
        return SCLDataTypeTemplates(
            logicalNodeTypes: ln,
            dataObjectTypes: dobj,
            dataAttributeTypes: da,
            enumTypes: enums,
            line: element.line
        )
    }

    private static func lNodeType(_ element: RawElement) -> SCLLNodeType {
        let id = attr(element, "id") ?? ""
        let objects = element.children.filter { $0.name == "DO" }.map { dataObjectRef($0) }
        return SCLLNodeType(
            id: id,
            lnClass: attr(element, "lnClass") ?? "",
            desc: attr(element, "desc"),
            dataObjects: objects,
            line: element.line,
            nodeID: "templates/ln/\(id)"
        )
    }

    private static func dataObjectRef(_ element: RawElement) -> SCLDataObjectRef {
        SCLDataObjectRef(
            name: attr(element, "name") ?? "",
            type: attr(element, "type") ?? "",
            desc: attr(element, "desc"),
            line: element.line
        )
    }

    private static func doType(_ element: RawElement) -> SCLDOType {
        let id = attr(element, "id") ?? ""
        var sdo: [SCLDataObjectRef] = []
        var das: [SCLDataAttributeDef] = []
        for child in element.children {
            switch child.name {
            case "SDO": sdo.append(dataObjectRef(child))
            case "DA": das.append(attributeDef(child))
            default: break
            }
        }
        return SCLDOType(
            id: id,
            cdc: attr(element, "cdc") ?? "",
            desc: attr(element, "desc"),
            subDataObjects: sdo,
            dataAttributes: das,
            line: element.line,
            nodeID: "templates/do/\(id)"
        )
    }

    private static func daType(_ element: RawElement) -> SCLDAType {
        let id = attr(element, "id") ?? ""
        let bdas = element.children.filter { $0.name == "BDA" }.map { attributeDef($0) }
        return SCLDAType(
            id: id,
            desc: attr(element, "desc"),
            attributes: bdas,
            line: element.line,
            nodeID: "templates/da/\(id)"
        )
    }

    private static func attributeDef(_ element: RawElement) -> SCLDataAttributeDef {
        let val = element.children.first { $0.name == "Val" }.map { trimmed($0.text) }
        return SCLDataAttributeDef(
            name: attr(element, "name") ?? "",
            bType: attr(element, "bType") ?? "",
            type: attr(element, "type"),
            fc: attr(element, "fc"),
            count: attr(element, "count"),
            dchg: flag(element, "dchg"),
            qchg: flag(element, "qchg"),
            dupd: flag(element, "dupd"),
            valKind: attr(element, "valKind"),
            value: val,
            desc: attr(element, "desc"),
            line: element.line
        )
    }

    private static func enumType(_ element: RawElement) -> SCLEnumType {
        let id = attr(element, "id") ?? ""
        let values: [SCLEnumMember] = element.children.enumerated().compactMap { offset, child in
            guard child.name == "EnumVal" else { return nil }
            return SCLEnumMember(
                ordinal: Int(attr(child, "ord") ?? "") ?? offset,
                text: trimmed(child.text),
                line: child.line
            )
        }
        return SCLEnumType(
            id: id,
            desc: attr(element, "desc"),
            values: values,
            line: element.line,
            nodeID: "templates/enum/\(id)"
        )
    }
}
