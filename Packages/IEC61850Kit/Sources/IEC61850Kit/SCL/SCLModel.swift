// SCLModel.swift — value types for an IEC 61850-6 SCL document
// (FR-090 – FR-096). The kit parses SCL itself; libiec61850 does not
// parse SCL at runtime (SAD §6.4). IEC XSDs are not bundled (FR-093, OQ-4).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// File kinds the viewer opens (FR-090). `.xml` is a generic SCL container.
public enum SCLFileKind: String, Sendable, Hashable, CaseIterable {
    case icd
    case cid
    case iid
    case scd
    case ssd
    case xml

    public static let pathExtensions = ["icd", "cid", "iid", "scd", "ssd", "xml"]

    public init?(url: URL) {
        self.init(pathExtension: url.pathExtension)
    }

    public init?(pathExtension: String) {
        self.init(rawValue: pathExtension.lowercased())
    }

    public var label: String {
        switch self {
        case .xml: "SCL"
        default: rawValue.uppercased()
        }
    }
}

/// One structural or schema finding (FR-092, FR-093).
public struct SCLFinding: Sendable, Hashable, Identifiable, Codable {
    public enum Severity: String, Sendable, Hashable, Codable {
        case error
        case warning
        case info
    }

    /// Where a double-click should land in the viewer.
    public enum Focus: String, Sendable, Hashable, Codable {
        case tree
        case communication
        case datasets
    }

    public var severity: Severity
    /// Stable machine code, e.g. `unresolvedType`, `danglingFCDA`.
    public var code: String
    public var message: String
    /// XPath-like location, for the findings table.
    public var location: String
    public var line: Int
    public var column: Int
    /// Matches `SCLOutlineItem.id` / model `nodeID` when a node is known.
    public var nodeID: String?
    public var focus: Focus

    public var id: String { "\(line):\(column):\(code):\(location):\(message)" }

    public init(
        severity: Severity,
        code: String,
        message: String,
        location: String,
        line: Int,
        column: Int = 1,
        nodeID: String? = nil,
        focus: Focus = .tree
    ) {
        self.severity = severity
        self.code = code
        self.message = message
        self.location = location
        self.line = line
        self.column = column
        self.nodeID = nodeID
        self.focus = focus
    }
}

/// Result of opening a file. `document` is nil only when the bytes could not be read.
public struct SCLOpenResult: Sendable {
    public var document: SCLDocument?
    public var errorMessage: String?

    public init(document: SCLDocument? = nil, errorMessage: String? = nil) {
        self.document = document
        self.errorMessage = errorMessage
    }
}

public struct SCLDocument: Sendable {
    public var sourceURL: URL?
    public var fileKind: SCLFileKind?
    public var version: String?
    public var revision: String?
    public var release: String?
    public var header: SCLHeader?
    public var substations: [SCLSubstation]
    public var communication: SCLCommunication
    public var ieds: [SCLIED]
    public var dataTypeTemplates: SCLDataTypeTemplates
    /// XML well-formedness problems. Structural findings are computed by `SCLValidator`.
    public var parseFindings: [SCLFinding]
    public var structuralFindings: [SCLFinding]
    public var schemaFindings: [SCLFinding]

    public init(
        sourceURL: URL? = nil,
        fileKind: SCLFileKind? = nil,
        version: String? = nil,
        revision: String? = nil,
        release: String? = nil,
        header: SCLHeader? = nil,
        substations: [SCLSubstation] = [],
        communication: SCLCommunication = SCLCommunication(),
        ieds: [SCLIED] = [],
        dataTypeTemplates: SCLDataTypeTemplates = SCLDataTypeTemplates(),
        parseFindings: [SCLFinding] = [],
        structuralFindings: [SCLFinding] = [],
        schemaFindings: [SCLFinding] = []
    ) {
        self.sourceURL = sourceURL
        self.fileKind = fileKind
        self.version = version
        self.revision = revision
        self.release = release
        self.header = header
        self.substations = substations
        self.communication = communication
        self.ieds = ieds
        self.dataTypeTemplates = dataTypeTemplates
        self.parseFindings = parseFindings
        self.structuralFindings = structuralFindings
        self.schemaFindings = schemaFindings
    }

    public var displayName: String {
        sourceURL?.lastPathComponent ?? "SCL"
    }

    public var findings: [SCLFinding] {
        parseFindings + structuralFindings + schemaFindings
    }

    public var errorCount: Int { findings.filter { $0.severity == .error }.count }
    public var warningCount: Int { findings.filter { $0.severity == .warning }.count }

    public var logicalDeviceCount: Int {
        ieds.reduce(0) { $0 + $1.logicalDevices.count }
    }

    public var logicalNodeCount: Int {
        ieds.reduce(0) { partial, ied in
            partial + ied.logicalDevices.reduce(0) { $0 + $1.logicalNodes.count }
        }
    }

    public var dataSetCount: Int {
        ieds.reduce(0) { partial, ied in
            partial + ied.logicalDevices.reduce(0) { ldSum, ld in
                ldSum + ld.logicalNodes.reduce(0) { $0 + $1.dataSets.count }
            }
        }
    }

    public var reportControlCount: Int { countNodes { $0.reportControls.count } }
    public var gseControlCount: Int { countNodes { $0.gseControls.count } }
    public var sampledValueControlCount: Int { countNodes { $0.sampledValueControls.count } }
    public var logControlCount: Int { countNodes { $0.logControls.count } }

    /// `<DO>` elements inside `LNodeType` (definitions, not instances).
    public var definedDataObjectCount: Int {
        dataTypeTemplates.logicalNodeTypes.reduce(0) { $0 + $1.dataObjects.count }
    }

    public var definedSubDataObjectCount: Int {
        dataTypeTemplates.dataObjectTypes.reduce(0) { $0 + $1.subDataObjects.count }
    }

    public var definedDataAttributeCount: Int {
        dataTypeTemplates.dataObjectTypes.reduce(0) { $0 + $1.dataAttributes.count }
    }

    public var definedBasicDataAttributeCount: Int {
        dataTypeTemplates.dataAttributeTypes.reduce(0) { $0 + $1.attributes.count }
    }

    private func countNodes(_ pick: (SCLLogicalNode) -> Int) -> Int {
        ieds.reduce(0) { partial, ied in
            partial + ied.logicalDevices.reduce(0) { ldSum, ld in
                ldSum + ld.logicalNodes.reduce(0) { $0 + pick($1) }
            }
        }
    }
}

public struct SCLHeader: Sendable, Hashable {
    public var id: String
    public var version: String?
    public var revision: String?
    public var toolID: String?
    public var nameStructure: String?
    public var line: Int
    public var nodeID: String

    public init(
        id: String,
        version: String? = nil,
        revision: String? = nil,
        toolID: String? = nil,
        nameStructure: String? = nil,
        line: Int,
        nodeID: String = "header"
    ) {
        self.id = id
        self.version = version
        self.revision = revision
        self.toolID = toolID
        self.nameStructure = nameStructure
        self.line = line
        self.nodeID = nodeID
    }
}

/// A named element under `Substation` (voltage level, bay, equipment, LNode, …).
public struct SCLNamedNode: Sendable, Hashable, Identifiable {
    public var element: String
    public var name: String?
    public var desc: String?
    public var type: String?
    public var line: Int
    public var nodeID: String
    public var attributes: [String: String]
    public var children: [SCLNamedNode]
    public var text: String?

    public var id: String { nodeID }

    public init(
        element: String,
        name: String? = nil,
        desc: String? = nil,
        type: String? = nil,
        line: Int,
        nodeID: String,
        attributes: [String: String] = [:],
        children: [SCLNamedNode] = [],
        text: String? = nil
    ) {
        self.element = element
        self.name = name
        self.desc = desc
        self.type = type
        self.line = line
        self.nodeID = nodeID
        self.attributes = attributes
        self.children = children
        self.text = text
    }

    public var title: String {
        if let name, !name.isEmpty { return "\(element) \(name)" }
        return element
    }
}

public struct SCLSubstationLNode: Sendable, Hashable {
    public var iedName: String
    public var ldInst: String
    public var prefix: String
    public var lnClass: String
    public var lnInst: String
    public var lnType: String?
    public var line: Int
    public var nodeID: String

    public init(
        iedName: String,
        ldInst: String,
        prefix: String,
        lnClass: String,
        lnInst: String,
        lnType: String?,
        line: Int,
        nodeID: String
    ) {
        self.iedName = iedName
        self.ldInst = ldInst
        self.prefix = prefix
        self.lnClass = lnClass
        self.lnInst = lnInst
        self.lnType = lnType
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLSubstation: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var line: Int
    public var nodeID: String
    public var nodes: [SCLNamedNode]
    public var logicalNodes: [SCLSubstationLNode]

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        line: Int,
        nodeID: String,
        nodes: [SCLNamedNode] = [],
        logicalNodes: [SCLSubstationLNode] = []
    ) {
        self.name = name
        self.desc = desc
        self.line = line
        self.nodeID = nodeID
        self.nodes = nodes
        self.logicalNodes = logicalNodes
    }
}

public struct SCLParameter: Sendable, Hashable, Identifiable {
    public var type: String
    public var value: String
    public var id: String { type + "=" + value }

    public init(type: String, value: String) {
        self.type = type
        self.value = value
    }
}

public struct SCLAddress: Sendable, Hashable {
    public var parameters: [SCLParameter]
    public var line: Int

    public init(parameters: [SCLParameter] = [], line: Int = 0) {
        self.parameters = parameters
        self.line = line
    }

    public func value(_ type: String) -> String? {
        parameters.first { $0.type.caseInsensitiveCompare(type) == .orderedSame }?.value
    }

    public var ip: String? { value("IP") }
    public var ipSubnet: String? { value("IP-SUBNET") }
    public var ipGateway: String? { value("IP-GATEWAY") }
    public var osiAPTitle: String? { value("OSI-AP-Title") }
    public var osiAEQualifier: String? { value("OSI-AE-Qualifier") }
    public var osiPSEL: String? { value("OSI-PSEL") }
    public var osiSSEL: String? { value("OSI-SSEL") }
    public var osiTSEL: String? { value("OSI-TSEL") }
    public var mmsPort: String? { value("MMS-Port") ?? value("Port") }
    public var macAddress: String? { value("MAC-Address") }
    public var appID: String? { value("APPID") }
    public var vlanID: String? { value("VLAN-ID") }
    public var vlanPriority: String? { value("VLAN-PRIORITY") }

    /// True when a GSE/SMV address carries a destination MAC or APPID.
    public var hasLayer2Address: Bool {
        let mac = macAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let app = appID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !mac.isEmpty || !app.isEmpty
    }
}

public struct SCLTimeValue: Sendable, Hashable {
    public var value: String
    public var unit: String?
    public var multiplier: String?
    public var line: Int

    public init(value: String, unit: String? = nil, multiplier: String? = nil, line: Int) {
        self.value = value
        self.unit = unit
        self.multiplier = multiplier
        self.line = line
    }

    /// Friendly reading. `unit="s"` and `multiplier="m"` is milliseconds (IEC 61850-6).
    public var display: String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if unit == "s", multiplier == "m" { return "\(trimmed) ms" }
        if unit == "s", multiplier == "u" { return "\(trimmed) µs" }
        if let unit, !unit.isEmpty {
            let mult = multiplier ?? ""
            return "\(trimmed) \(mult)\(unit)"
        }
        return trimmed
    }
}

public struct SCLGSE: Sendable, Hashable, Identifiable {
    public var ldInst: String
    public var cbName: String
    public var address: SCLAddress
    public var minTime: SCLTimeValue?
    public var maxTime: SCLTimeValue?
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        ldInst: String,
        cbName: String,
        address: SCLAddress = SCLAddress(),
        minTime: SCLTimeValue? = nil,
        maxTime: SCLTimeValue? = nil,
        line: Int,
        nodeID: String
    ) {
        self.ldInst = ldInst
        self.cbName = cbName
        self.address = address
        self.minTime = minTime
        self.maxTime = maxTime
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLSMV: Sendable, Hashable, Identifiable {
    public var ldInst: String
    public var cbName: String
    public var address: SCLAddress
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        ldInst: String,
        cbName: String,
        address: SCLAddress = SCLAddress(),
        line: Int,
        nodeID: String
    ) {
        self.ldInst = ldInst
        self.cbName = cbName
        self.address = address
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLPhysConn: Sendable, Hashable, Identifiable {
    public var type: String?
    public var parameters: [SCLParameter]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(type: String?, parameters: [SCLParameter], line: Int, nodeID: String) {
        self.type = type
        self.parameters = parameters
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLConnectedAP: Sendable, Hashable, Identifiable {
    public var iedName: String
    public var apName: String
    public var desc: String?
    public var address: SCLAddress
    public var gses: [SCLGSE]
    public var smvs: [SCLSMV]
    public var physConns: [SCLPhysConn]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        iedName: String,
        apName: String,
        desc: String? = nil,
        address: SCLAddress = SCLAddress(),
        gses: [SCLGSE] = [],
        smvs: [SCLSMV] = [],
        physConns: [SCLPhysConn] = [],
        line: Int,
        nodeID: String
    ) {
        self.iedName = iedName
        self.apName = apName
        self.desc = desc
        self.address = address
        self.gses = gses
        self.smvs = smvs
        self.physConns = physConns
        self.line = line
        self.nodeID = nodeID
    }

    /// A connection profile prefilled from this ConnectedAP (FR-095).
    /// Nil when the address has no IP — MMS needs a host.
    public func makeConnectionProfile(subNetworkName: String) -> ConnectionProfile? {
        guard let host = address.ip?.trimmingCharacters(in: .whitespacesAndNewlines), !host.isEmpty else {
            return nil
        }
        let port = UInt16(address.mmsPort ?? "") ?? 102
        var notes = "Created from SCL ConnectedAP \(iedName)/\(apName) on \(subNetworkName)."
        var aeQualifier: UInt8?
        if let raw = address.osiAEQualifier?.trimmingCharacters(in: .whitespaces), !raw.isEmpty {
            if let value = UInt8(raw) {
                aeQualifier = value
            } else {
                notes += " OSI-AE-Qualifier \(raw) does not fit the profile field (0…255); it was left unset."
            }
        }
        let apTitle = address.osiAPTitle?.trimmingCharacters(in: .whitespaces)
        let psel = address.osiPSEL?.trimmingCharacters(in: .whitespaces)
        let ssel = address.osiSSEL?.trimmingCharacters(in: .whitespaces)
        let tsel = address.osiTSEL?.trimmingCharacters(in: .whitespaces)
        let acse = ACSEParameters(
            remoteAPTitle: (apTitle?.isEmpty == false) ? apTitle : nil,
            localAPTitle: nil,
            aeQualifier: aeQualifier,
            presentationSelectorHex: (psel?.isEmpty == false) ? psel : nil,
            sessionSelectorHex: (ssel?.isEmpty == false) ? ssel : nil,
            transportSelectorHex: (tsel?.isEmpty == false) ? tsel : nil
        )
        let name = iedName.isEmpty ? host : "\(iedName) (\(host))"
        return ConnectionProfile(
            name: name,
            host: host,
            port: port,
            acse: acse.isEmpty ? nil : acse,
            notes: notes
        )
    }
}

public struct SCLSubNetwork: Sendable, Hashable, Identifiable {
    public var name: String
    public var type: String?
    public var desc: String?
    public var text: String?
    public var bitRate: String?
    public var connectedAPs: [SCLConnectedAP]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        type: String? = nil,
        desc: String? = nil,
        text: String? = nil,
        bitRate: String? = nil,
        connectedAPs: [SCLConnectedAP] = [],
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.type = type
        self.desc = desc
        self.text = text
        self.bitRate = bitRate
        self.connectedAPs = connectedAPs
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLCommunication: Sendable, Hashable {
    public var subNetworks: [SCLSubNetwork]
    public var line: Int
    public var nodeID: String

    public init(subNetworks: [SCLSubNetwork] = [], line: Int = 0, nodeID: String = "communication") {
        self.subNetworks = subNetworks
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLService: Sendable, Hashable, Identifiable {
    public var name: String
    public var attributes: [String: String]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(name: String, attributes: [String: String], line: Int, nodeID: String) {
        self.name = name
        self.attributes = attributes
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLFCDA: Sendable, Hashable {
    public var ldInst: String
    public var prefix: String
    public var lnClass: String
    public var lnInst: String
    public var doName: String
    public var daName: String?
    public var fc: String
    public var line: Int

    public init(
        ldInst: String,
        prefix: String = "",
        lnClass: String,
        lnInst: String = "",
        doName: String,
        daName: String? = nil,
        fc: String,
        line: Int
    ) {
        self.ldInst = ldInst
        self.prefix = prefix
        self.lnClass = lnClass
        self.lnInst = lnInst
        self.doName = doName
        self.daName = daName
        self.fc = fc
        self.line = line
    }

    public var objectText: String {
        let ln = prefix + lnClass + lnInst
        let da = daName.map { ".\($0)" } ?? ""
        return "\(ldInst)/\(ln).\(doName)\(da) [\(fc)]"
    }
}

public struct SCLDataSet: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var fcdas: [SCLFCDA]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(name: String, desc: String? = nil, fcdas: [SCLFCDA] = [], line: Int, nodeID: String) {
        self.name = name
        self.desc = desc
        self.fcdas = fcdas
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLTriggerOptions: Sendable, Hashable {
    public var dchg: Bool
    public var qchg: Bool
    public var dupd: Bool
    public var period: Bool
    public var gi: Bool

    public init(dchg: Bool = false, qchg: Bool = false, dupd: Bool = false, period: Bool = false, gi: Bool = false) {
        self.dchg = dchg
        self.qchg = qchg
        self.dupd = dupd
        self.period = period
        self.gi = gi
    }
}

public struct SCLOptionalFields: Sendable, Hashable {
    public var seqNum: Bool
    public var timeStamp: Bool
    public var dataSet: Bool
    public var reasonCode: Bool
    public var dataRef: Bool
    public var entryID: Bool
    public var configRef: Bool
    public var bufOvfl: Bool

    public init(
        seqNum: Bool = false,
        timeStamp: Bool = false,
        dataSet: Bool = false,
        reasonCode: Bool = false,
        dataRef: Bool = false,
        entryID: Bool = false,
        configRef: Bool = false,
        bufOvfl: Bool = false
    ) {
        self.seqNum = seqNum
        self.timeStamp = timeStamp
        self.dataSet = dataSet
        self.reasonCode = reasonCode
        self.dataRef = dataRef
        self.entryID = entryID
        self.configRef = configRef
        self.bufOvfl = bufOvfl
    }
}

public struct SCLReportControl: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var datSet: String?
    public var rptID: String?
    public var confRev: String?
    public var buffered: Bool
    public var intgPd: String?
    public var bufTime: String?
    public var indexed: Bool?
    public var trgOps: SCLTriggerOptions?
    public var optFields: SCLOptionalFields?
    public var rptEnabledMax: String?
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        datSet: String? = nil,
        rptID: String? = nil,
        confRev: String? = nil,
        buffered: Bool = false,
        intgPd: String? = nil,
        bufTime: String? = nil,
        indexed: Bool? = nil,
        trgOps: SCLTriggerOptions? = nil,
        optFields: SCLOptionalFields? = nil,
        rptEnabledMax: String? = nil,
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.datSet = datSet
        self.rptID = rptID
        self.confRev = confRev
        self.buffered = buffered
        self.intgPd = intgPd
        self.bufTime = bufTime
        self.indexed = indexed
        self.trgOps = trgOps
        self.optFields = optFields
        self.rptEnabledMax = rptEnabledMax
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLGSEControl: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var datSet: String?
    public var appID: String?
    public var confRev: String?
    public var type: String?
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        datSet: String? = nil,
        appID: String? = nil,
        confRev: String? = nil,
        type: String? = nil,
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.datSet = datSet
        self.appID = appID
        self.confRev = confRev
        self.type = type
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLSampledValueControl: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var datSet: String?
    public var smvID: String?
    public var smpRate: String?
    public var nofASDU: String?
    public var confRev: String?
    public var multicast: Bool?
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        datSet: String? = nil,
        smvID: String? = nil,
        smpRate: String? = nil,
        nofASDU: String? = nil,
        confRev: String? = nil,
        multicast: Bool? = nil,
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.datSet = datSet
        self.smvID = smvID
        self.smpRate = smpRate
        self.nofASDU = nofASDU
        self.confRev = confRev
        self.multicast = multicast
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLLogControl: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var datSet: String?
    public var logName: String?
    public var logEna: Bool?
    public var intgPd: String?
    public var reasonCode: Bool?
    public var trgOps: SCLTriggerOptions?
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        datSet: String? = nil,
        logName: String? = nil,
        logEna: Bool? = nil,
        intgPd: String? = nil,
        reasonCode: Bool? = nil,
        trgOps: SCLTriggerOptions? = nil,
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.datSet = datSet
        self.logName = logName
        self.logEna = logEna
        self.intgPd = intgPd
        self.reasonCode = reasonCode
        self.trgOps = trgOps
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLDAI: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var sAddr: String?
    public var valKind: String?
    public var values: [String]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        sAddr: String? = nil,
        valKind: String? = nil,
        values: [String] = [],
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.sAddr = sAddr
        self.valKind = valKind
        self.values = values
        self.line = line
        self.nodeID = nodeID
    }

    public var valueText: String? {
        let joined = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return joined.isEmpty ? nil : joined.joined(separator: ", ")
    }
}

/// A DOI or nested SDI.
public struct SCLDataInstance: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var ix: String?
    public var children: [SCLDataInstance]
    public var attributes: [SCLDAI]
    public var line: Int
    public var nodeID: String

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        ix: String? = nil,
        children: [SCLDataInstance] = [],
        attributes: [SCLDAI] = [],
        line: Int,
        nodeID: String
    ) {
        self.name = name
        self.desc = desc
        self.ix = ix
        self.children = children
        self.attributes = attributes
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLLogicalNode: Sendable, Hashable, Identifiable {
    public var isLN0: Bool
    public var prefix: String
    public var lnClass: String
    public var inst: String
    public var lnType: String
    public var desc: String?
    public var line: Int
    public var nodeID: String
    public var dataSets: [SCLDataSet]
    public var reportControls: [SCLReportControl]
    public var gseControls: [SCLGSEControl]
    public var sampledValueControls: [SCLSampledValueControl]
    public var logControls: [SCLLogControl]
    public var dataInstances: [SCLDataInstance]

    public var id: String { nodeID }
    public var name: String { prefix + lnClass + inst }

    public init(
        isLN0: Bool,
        prefix: String = "",
        lnClass: String,
        inst: String = "",
        lnType: String,
        desc: String? = nil,
        line: Int,
        nodeID: String,
        dataSets: [SCLDataSet] = [],
        reportControls: [SCLReportControl] = [],
        gseControls: [SCLGSEControl] = [],
        sampledValueControls: [SCLSampledValueControl] = [],
        logControls: [SCLLogControl] = [],
        dataInstances: [SCLDataInstance] = []
    ) {
        self.isLN0 = isLN0
        self.prefix = prefix
        self.lnClass = lnClass
        self.inst = inst
        self.lnType = lnType
        self.desc = desc
        self.line = line
        self.nodeID = nodeID
        self.dataSets = dataSets
        self.reportControls = reportControls
        self.gseControls = gseControls
        self.sampledValueControls = sampledValueControls
        self.logControls = logControls
        self.dataInstances = dataInstances
    }

    public func matches(fcda: SCLFCDA) -> Bool {
        lnClass == fcda.lnClass && inst == fcda.lnInst && prefix == fcda.prefix
    }
}

public struct SCLLogicalDevice: Sendable, Hashable, Identifiable {
    public var inst: String
    public var desc: String?
    public var line: Int
    public var nodeID: String
    public var logicalNodes: [SCLLogicalNode]

    public var id: String { nodeID }

    public init(
        inst: String,
        desc: String? = nil,
        line: Int,
        nodeID: String,
        logicalNodes: [SCLLogicalNode] = []
    ) {
        self.inst = inst
        self.desc = desc
        self.line = line
        self.nodeID = nodeID
        self.logicalNodes = logicalNodes
    }
}

public struct SCLAccessPoint: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var line: Int
    public var nodeID: String
    public var logicalDevices: [SCLLogicalDevice]

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        line: Int,
        nodeID: String,
        logicalDevices: [SCLLogicalDevice] = []
    ) {
        self.name = name
        self.desc = desc
        self.line = line
        self.nodeID = nodeID
        self.logicalDevices = logicalDevices
    }
}

public struct SCLIED: Sendable, Hashable, Identifiable {
    public var name: String
    public var desc: String?
    public var type: String?
    public var manufacturer: String?
    public var configVersion: String?
    public var line: Int
    public var nodeID: String
    public var services: [SCLService]
    public var accessPoints: [SCLAccessPoint]

    public var id: String { nodeID }

    public init(
        name: String,
        desc: String? = nil,
        type: String? = nil,
        manufacturer: String? = nil,
        configVersion: String? = nil,
        line: Int,
        nodeID: String,
        services: [SCLService] = [],
        accessPoints: [SCLAccessPoint] = []
    ) {
        self.name = name
        self.desc = desc
        self.type = type
        self.manufacturer = manufacturer
        self.configVersion = configVersion
        self.line = line
        self.nodeID = nodeID
        self.services = services
        self.accessPoints = accessPoints
    }

    public var logicalDevices: [SCLLogicalDevice] {
        accessPoints.flatMap(\.logicalDevices)
    }
}

public struct SCLDataObjectRef: Sendable, Hashable {
    public var name: String
    public var type: String
    public var desc: String?
    public var line: Int

    public init(name: String, type: String, desc: String? = nil, line: Int) {
        self.name = name
        self.type = type
        self.desc = desc
        self.line = line
    }
}

public struct SCLDataAttributeDef: Sendable, Hashable {
    public var name: String
    public var bType: String
    public var type: String?
    public var fc: String?
    public var count: String?
    public var dchg: Bool
    public var qchg: Bool
    public var dupd: Bool
    public var valKind: String?
    public var value: String?
    public var desc: String?
    public var line: Int

    public init(
        name: String,
        bType: String,
        type: String? = nil,
        fc: String? = nil,
        count: String? = nil,
        dchg: Bool = false,
        qchg: Bool = false,
        dupd: Bool = false,
        valKind: String? = nil,
        value: String? = nil,
        desc: String? = nil,
        line: Int
    ) {
        self.name = name
        self.bType = bType
        self.type = type
        self.fc = fc
        self.count = count
        self.dchg = dchg
        self.qchg = qchg
        self.dupd = dupd
        self.valKind = valKind
        self.value = value
        self.desc = desc
        self.line = line
    }
}

public struct SCLLNodeType: Sendable, Hashable, Identifiable {
    public var id: String
    public var lnClass: String
    public var desc: String?
    public var dataObjects: [SCLDataObjectRef]
    public var line: Int
    public var nodeID: String

    public init(
        id: String,
        lnClass: String,
        desc: String? = nil,
        dataObjects: [SCLDataObjectRef] = [],
        line: Int,
        nodeID: String
    ) {
        self.id = id
        self.lnClass = lnClass
        self.desc = desc
        self.dataObjects = dataObjects
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLDOType: Sendable, Hashable, Identifiable {
    public var id: String
    public var cdc: String
    public var desc: String?
    public var subDataObjects: [SCLDataObjectRef]
    public var dataAttributes: [SCLDataAttributeDef]
    public var line: Int
    public var nodeID: String

    public init(
        id: String,
        cdc: String,
        desc: String? = nil,
        subDataObjects: [SCLDataObjectRef] = [],
        dataAttributes: [SCLDataAttributeDef] = [],
        line: Int,
        nodeID: String
    ) {
        self.id = id
        self.cdc = cdc
        self.desc = desc
        self.subDataObjects = subDataObjects
        self.dataAttributes = dataAttributes
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLDAType: Sendable, Hashable, Identifiable {
    public var id: String
    public var desc: String?
    public var attributes: [SCLDataAttributeDef]
    public var line: Int
    public var nodeID: String

    public init(
        id: String,
        desc: String? = nil,
        attributes: [SCLDataAttributeDef] = [],
        line: Int,
        nodeID: String
    ) {
        self.id = id
        self.desc = desc
        self.attributes = attributes
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLEnumMember: Sendable, Hashable, Identifiable {
    public var ordinal: Int
    public var text: String
    public var line: Int

    public var id: Int { ordinal }

    public init(ordinal: Int, text: String, line: Int) {
        self.ordinal = ordinal
        self.text = text
        self.line = line
    }
}

public struct SCLEnumType: Sendable, Hashable, Identifiable {
    public var id: String
    public var desc: String?
    public var values: [SCLEnumMember]
    public var line: Int
    public var nodeID: String

    public init(
        id: String,
        desc: String? = nil,
        values: [SCLEnumMember] = [],
        line: Int,
        nodeID: String
    ) {
        self.id = id
        self.desc = desc
        self.values = values
        self.line = line
        self.nodeID = nodeID
    }
}

public struct SCLDataTypeTemplates: Sendable, Hashable {
    public var logicalNodeTypes: [SCLLNodeType]
    public var dataObjectTypes: [SCLDOType]
    public var dataAttributeTypes: [SCLDAType]
    public var enumTypes: [SCLEnumType]
    public var line: Int
    public var nodeID: String

    public init(
        logicalNodeTypes: [SCLLNodeType] = [],
        dataObjectTypes: [SCLDOType] = [],
        dataAttributeTypes: [SCLDAType] = [],
        enumTypes: [SCLEnumType] = [],
        line: Int = 0,
        nodeID: String = "templates"
    ) {
        self.logicalNodeTypes = logicalNodeTypes
        self.dataObjectTypes = dataObjectTypes
        self.dataAttributeTypes = dataAttributeTypes
        self.enumTypes = enumTypes
        self.line = line
        self.nodeID = nodeID
    }
}

public enum SCLOutlineKind: String, Sendable, Hashable {
    case header
    case substation
    case substationNode
    case communication
    case subNetwork
    case connectedAP
    case ied
    case accessPoint
    case logicalDevice
    case logicalNode
    case templates
    case lNodeType
    case doType
    case daType
    case enumType
}

public struct SCLOutlineItem: Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var kind: SCLOutlineKind
    public var line: Int
    public var children: [SCLOutlineItem]

    public init(id: String, title: String, kind: SCLOutlineKind, line: Int, children: [SCLOutlineItem] = []) {
        self.id = id
        self.title = title
        self.kind = kind
        self.line = line
        self.children = children
    }
}
