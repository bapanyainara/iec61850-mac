// SCLSectionViews.swift — tree detail, Communication, datasets and findings
// (FR-091, FR-094, FR-095, UI-UX-SPEC §4.9).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI
import IEC61850Kit

struct SCLTreeDetail: View {
    let document: SCLDocument
    let selectedID: String?
    var onConnect: (SCLConnectedAP, String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let selectedID {
                    detail(selectedID)
                } else {
                    EmptyStateView(
                        title: "Nothing selected",
                        detail: "Choose Header, a substation, an IED or a type in the outline.",
                        systemImage: "sidebar.left"
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.naraBase)
    }

    @ViewBuilder
    private func detail(_ id: String) -> some View {
        if document.header?.nodeID == id, let header = document.header {
            section("Header") {
                row("id", header.id)
                row("version", header.version)
                row("revision", header.revision)
                row("toolID", header.toolID)
                row("nameStructure", header.nameStructure)
                row("line", "\(header.line)")
            }
        } else if let substation = document.substations.first(where: { $0.nodeID == id }) {
            section(substation.name.isEmpty ? "Substation" : substation.name) {
                row("desc", substation.desc)
                row("line", "\(substation.line)")
            }
        } else if let node = findNamed(id, in: document.substations.flatMap(\.nodes)) {
            section(node.title) {
                row("element", node.element)
                row("desc", node.desc)
                row("type", node.type)
                row("text", node.text)
                ForEach(node.attributes.keys.sorted(), id: \.self) { key in
                    row(key, node.attributes[key])
                }
            }
        } else if id == document.communication.nodeID {
            section("Communication") {
                Text("\(document.communication.subNetworks.count) subnetworks. Open the Communication tab for the address tables.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
            }
        } else if let match = connectedAP(id) {
            connectedDetail(match.0, subNetwork: match.1)
        } else if let ied = document.ieds.first(where: { $0.nodeID == id }) {
            section(ied.name.isEmpty ? "IED" : ied.name) {
                row("desc", ied.desc)
                row("type", ied.type)
                row("manufacturer", ied.manufacturer)
                row("configVersion", ied.configVersion)
                if !ied.services.isEmpty {
                    Text("Services")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.naraTextSecondary)
                    Text(ied.services.map(\.name).joined(separator: ", "))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                        .textSelection(.enabled)
                }
            }
        } else if let ap = accessPoint(id) {
            section(ap.name.isEmpty ? "AccessPoint" : ap.name) {
                row("desc", ap.desc)
                row("logical devices", "\(ap.logicalDevices.count)")
            }
        } else if let ld = logicalDevice(id) {
            section(ld.inst.isEmpty ? "LDevice" : ld.inst) {
                row("desc", ld.desc)
                row("logical nodes", "\(ld.logicalNodes.count)")
            }
        } else if let located = logicalNode(id) {
            logicalNodeDetail(located.ln, ied: located.ied)
        } else if let lnType = document.dataTypeTemplates.logicalNodeTypes.first(where: { $0.nodeID == id }) {
            section(lnType.id) {
                row("lnClass", lnType.lnClass)
                row("desc", lnType.desc)
                if let entry = IECGlossary.logicalNodeClass(lnType.lnClass) {
                    glossary(entry)
                }
                ForEach(Array(lnType.dataObjects.enumerated()), id: \.offset) { _, object in
                    row(object.name, object.type)
                }
            }
        } else if let doType = document.dataTypeTemplates.dataObjectTypes.first(where: { $0.nodeID == id }) {
            section("\(doType.id) · \(doType.cdc)") {
                if let entry = IECGlossary.cdc(doType.cdc) { glossary(entry) }
                ForEach(Array(doType.subDataObjects.enumerated()), id: \.offset) { _, object in
                    row("SDO \(object.name)", object.type)
                }
                ForEach(Array(doType.dataAttributes.enumerated()), id: \.offset) { _, attribute in
                    row(attribute.name, "\(attribute.bType) \(attribute.fc ?? "") \(attribute.type ?? "")")
                }
            }
        } else if let daType = document.dataTypeTemplates.dataAttributeTypes.first(where: { $0.nodeID == id }) {
            section(daType.id) {
                ForEach(Array(daType.attributes.enumerated()), id: \.offset) { _, attribute in
                    row(attribute.name, attribute.bType + " " + (attribute.type ?? ""))
                }
            }
        } else if let enumType = document.dataTypeTemplates.enumTypes.first(where: { $0.nodeID == id }) {
            section(enumType.id) {
                ForEach(enumType.values) { member in
                    row("\(member.ordinal)", member.text)
                }
            }
        } else if id == document.dataTypeTemplates.nodeID {
            section("DataTypeTemplates") {
                row("LNodeType", "\(document.dataTypeTemplates.logicalNodeTypes.count)")
                row("DOType", "\(document.dataTypeTemplates.dataObjectTypes.count)")
                row("DAType", "\(document.dataTypeTemplates.dataAttributeTypes.count)")
                row("EnumType", "\(document.dataTypeTemplates.enumTypes.count)")
            }
        } else {
            Text("No detail for this node.")
                .foregroundStyle(Color.naraTextSecondary)
        }
    }

    private func connectedDetail(_ ap: SCLConnectedAP, subNetwork: String) -> some View {
        section("\(ap.iedName) / \(ap.apName)") {
            row("SubNetwork", subNetwork)
            row("IP", ap.address.ip)
            row("IP-SUBNET", ap.address.ipSubnet)
            row("IP-GATEWAY", ap.address.ipGateway)
            row("MMS-Port", ap.address.mmsPort ?? "102")
            Button("Connect to this IED") { onConnect(ap, subNetwork) }
                .buttonStyle(.borderedProminent)
                .tint(Color.naraLavenderSolid)
                .disabled(ap.address.ip == nil)
                .help(ap.address.ip == nil ? "This ConnectedAP has no IP address." : "Create a connection profile from this address.")
                .accessibilityLabel("Connect to \(ap.iedName)")
        }
    }

    @ViewBuilder
    private func logicalNodeDetail(_ ln: SCLLogicalNode, ied: SCLIED) -> some View {
        section(ln.name) {
            row("lnType", ln.lnType)
            row("desc", ln.desc)
            if let entry = IECGlossary.logicalNodeClass(ln.lnClass) { glossary(entry) }
            if !ln.dataInstances.isEmpty {
                Text("DOI / DAI")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                ForEach(ln.dataInstances) { instance in
                    SCLInstanceTree(instance: instance)
                }
            }
            if !ln.dataSets.isEmpty {
                row("datasets", ln.dataSets.map(\.name).joined(separator: ", "))
            }
            _ = ied
        }
    }

    private func connectedAP(_ id: String) -> (SCLConnectedAP, String)? {
        for network in document.communication.subNetworks {
            if let ap = network.connectedAPs.first(where: { $0.nodeID == id }) {
                return (ap, network.name)
            }
        }
        return nil
    }

    private func accessPoint(_ id: String) -> SCLAccessPoint? {
        document.ieds.flatMap(\.accessPoints).first { $0.nodeID == id }
    }

    private func logicalDevice(_ id: String) -> SCLLogicalDevice? {
        document.ieds.flatMap(\.logicalDevices).first { $0.nodeID == id }
    }

    private func logicalNode(_ id: String) -> (ln: SCLLogicalNode, ied: SCLIED)? {
        for ied in document.ieds {
            for ld in ied.logicalDevices {
                if let ln = ld.logicalNodes.first(where: { $0.nodeID == id }) {
                    return (ln, ied)
                }
            }
        }
        return nil
    }

    private func findNamed(_ id: String, in nodes: [SCLNamedNode]) -> SCLNamedNode? {
        for node in nodes {
            if node.nodeID == id { return node }
            if let nested = findNamed(id, in: node.children) { return nested }
        }
        return nil
    }
}

struct SCLInstanceTree: View {
    let instance: SCLDataInstance
    var depth: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(instance.name + (instance.desc.map { " — \($0)" } ?? ""))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
            ForEach(instance.attributes) { dai in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(dai.name)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextSecondary)
                    Text(dai.valueText ?? "—")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                        .textSelection(.enabled)
                }
                .padding(.leading, 12)
            }
            ForEach(instance.children) { child in
                SCLInstanceTree(instance: child, depth: depth + 1)
                    .padding(.leading, 12)
            }
        }
        .padding(.leading, CGFloat(depth) * 4)
        .accessibilityElement(children: .combine)
    }
}

struct SCLCommunicationView: View {
    let document: SCLDocument
    var onConnect: (SCLConnectedAP, String) -> Void

    var body: some View {
        if document.communication.subNetworks.isEmpty {
            EmptyStateView(
                title: "No Communication section",
                detail: "This file does not list SubNetworks or ConnectedAPs. ICD files often leave addresses for a later CID or SCD.",
                systemImage: "network"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.naraBase)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(document.communication.subNetworks) { network in
                        subNetwork(network)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.naraBase)
        }
    }

    private func subNetwork(_ network: SCLSubNetwork) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(network.name.isEmpty ? "SubNetwork" : network.name)
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            HStack(spacing: 8) {
                if let type = network.type { StatusChip(label: type, systemImage: "network", kind: .mms) }
                if let text = network.text {
                    Text(text).font(.caption).foregroundStyle(Color.naraTextSecondary)
                }
                if let rate = network.bitRate {
                    Text(rate + " bit rate").font(.caption).foregroundStyle(Color.naraTextTertiary)
                }
            }
            ForEach(network.connectedAPs) { ap in
                connected(ap, subNetwork: network.name)
            }
        }
    }

    private func connected(_ ap: SCLConnectedAP, subNetwork: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(ap.iedName) · \(ap.apName)")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
                Spacer()
                Button("Connect to this IED") { onConnect(ap, subNetwork) }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.naraLavenderSolid)
                    .disabled(ap.address.ip == nil)
                    .accessibilityLabel("Connect to \(ap.iedName)")
            }
            addressGrid(ap.address)
            if !ap.gses.isEmpty {
                Text("GSE")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                ForEach(ap.gses) { gse in
                    gseRow(gse)
                }
            }
            if !ap.smvs.isEmpty {
                Text("SMV")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                ForEach(ap.smvs) { smv in
                    HStack(spacing: 8) {
                        ProtocolChip(proto: .sv)
                        Text(smv.cbName).font(.system(size: 12, design: .monospaced))
                        Text(smv.ldInst).foregroundStyle(Color.naraTextTertiary)
                        Text(smv.address.macAddress ?? "—").font(.system(size: 11, design: .monospaced))
                        Text("APPID \(smv.address.appID ?? "—")").font(.system(size: 11, design: .monospaced))
                        Text("VLAN \(smv.address.vlanID ?? "—") / \(smv.address.vlanPriority ?? "—")")
                            .font(.caption)
                            .foregroundStyle(Color.naraTextSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(10)
        .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.naraBorderSubtle))
    }

    private func addressGrid(_ address: SCLAddress) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            labeled("IP", address.ip)
            labeled("IP-SUBNET", address.ipSubnet)
            labeled("IP-GATEWAY", address.ipGateway)
            labeled("OSI-AP-Title", address.osiAPTitle)
            labeled("OSI-AE-Qualifier", address.osiAEQualifier)
            labeled("OSI-PSEL", address.osiPSEL)
            labeled("OSI-SSEL", address.osiSSEL)
            labeled("OSI-TSEL", address.osiTSEL)
            labeled("MMS-Port", address.mmsPort)
        }
    }

    private func gseRow(_ gse: SCLGSE) -> some View {
        HStack(spacing: 8) {
            ProtocolChip(proto: .goose)
            Text(gse.cbName).font(.system(size: 12, design: .monospaced))
            Text(gse.ldInst).foregroundStyle(Color.naraTextTertiary)
            Text(gse.address.macAddress ?? "—").font(.system(size: 11, design: .monospaced))
            Text("APPID \(gse.address.appID ?? "—")").font(.system(size: 11, design: .monospaced))
            Text("VLAN \(gse.address.vlanID ?? "—") / \(gse.address.vlanPriority ?? "—")")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
            Text("Min \(gse.minTime?.display ?? "—")")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
            Text("Max \(gse.maxTime?.display ?? "—")")
                .font(.caption)
                .foregroundStyle(Color.naraTextSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("GSE \(gse.cbName)")
    }

    @ViewBuilder
    private func labeled(_ name: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(spacing: 8) {
                Text(name)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.naraTextTertiary)
                    .frame(width: 140, alignment: .leading)
                Text(value)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
                    .textSelection(.enabled)
            }
        }
    }
}

struct SCLDatasetsView: View {
    let document: SCLDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(document.ieds) { ied in
                    ForEach(ied.logicalDevices) { ld in
                        ForEach(ld.logicalNodes) { ln in
                            if !ln.dataSets.isEmpty || !ln.reportControls.isEmpty || !ln.gseControls.isEmpty
                                || !ln.sampledValueControls.isEmpty || !ln.logControls.isEmpty
                            {
                                nodeBlock(ied: ied, ld: ld, ln: ln)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.naraBase)
    }

    private func nodeBlock(ied: SCLIED, ld: SCLLogicalDevice, ln: SCLLogicalNode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(ied.name)\(ld.inst)/\(ln.name)")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
            ForEach(ln.dataSets) { dataSet in
                Text("DataSet \(dataSet.name)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.naraTextSecondary)
                ForEach(Array(dataSet.fcdas.enumerated()), id: \.offset) { _, fcda in
                    Text(fcda.objectText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.naraTextPrimary)
                }
            }
            ForEach(ln.reportControls) { report in
                HStack(spacing: 6) {
                    ProtocolChip(proto: .report)
                    Text("\(report.buffered ? "BRCB" : "URCB") \(report.name)")
                        .font(.system(size: 12, design: .monospaced))
                    Text("datSet \(report.datSet ?? "—")")
                        .font(.caption)
                        .foregroundStyle(Color.naraTextSecondary)
                }
            }
            ForEach(ln.gseControls) { gse in
                HStack(spacing: 6) {
                    ProtocolChip(proto: .goose)
                    Text(gse.name).font(.system(size: 12, design: .monospaced))
                    Text("datSet \(gse.datSet ?? "—")").font(.caption).foregroundStyle(Color.naraTextSecondary)
                }
            }
            ForEach(ln.sampledValueControls) { sv in
                HStack(spacing: 6) {
                    ProtocolChip(proto: .sv)
                    Text(sv.name).font(.system(size: 12, design: .monospaced))
                    Text("datSet \(sv.datSet ?? "—")").font(.caption).foregroundStyle(Color.naraTextSecondary)
                }
            }
            ForEach(ln.logControls) { log in
                Text("Log \(log.name) · \(log.logName ?? "") · datSet \(log.datSet ?? "—")")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color.naraTextPrimary)
            }
        }
        .padding(10)
        .background(Color.naraRaised, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct SCLFindingsView: View {
    let document: SCLDocument
    var onSelect: (SCLFinding) -> Void

    var body: some View {
        if document.findings.isEmpty {
            EmptyStateView(
                title: "No findings",
                detail: "Structural checks found nothing to report. XSD validation runs only when you choose a schema.",
                systemImage: "checkmark.circle"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.naraBase)
        } else {
            List(document.findings) { finding in
                Button {
                    onSelect(finding)
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        StatusChip(
                            label: finding.severity.rawValue,
                            systemImage: symbol(finding.severity),
                            kind: chip(finding.severity)
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.message)
                                .font(.callout)
                                .foregroundStyle(Color.naraTextPrimary)
                                .multilineTextAlignment(.leading)
                            Text("\(finding.location) · line \(finding.line)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Color.naraTextTertiary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(finding.severity.rawValue), \(finding.message), line \(finding.line)")
                .accessibilityHint("Shows this node in the outline")
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .background(Color.naraBase)
        }
    }

    private func symbol(_ severity: SCLFinding.Severity) -> String {
        switch severity {
        case .error: "exclamationmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    private func chip(_ severity: SCLFinding.Severity) -> StatusChip.Kind {
        switch severity {
        case .error: .alarm
        case .warning: .warning
        case .info: .mms
        }
    }
}

// MARK: - Shared detail chrome

@ViewBuilder
func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.naraTextPrimary)
        content()
    }
    .accessibilityElement(children: .contain)
}

@ViewBuilder
func row(_ label: String, _ value: String?) -> some View {
    if let value, !value.isEmpty {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.naraTextTertiary)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

@ViewBuilder
func glossary(_ entry: GlossaryEntry) -> some View {
    let code = IECGlossary.preferredLanguageCode()
    Text(entry.summary(languageCode: code))
        .font(.callout)
        .foregroundStyle(Color.naraTextSecondary)
        .fixedSize(horizontal: false, vertical: true)
    let other = code == "id" ? "en" : "id"
    Text(entry.summary(languageCode: other))
        .font(.caption)
        .foregroundStyle(Color.naraTextTertiary)
        .fixedSize(horizontal: false, vertical: true)
}
