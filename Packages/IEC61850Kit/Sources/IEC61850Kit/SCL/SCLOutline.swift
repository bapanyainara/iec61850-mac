// SCLOutline.swift — sidebar outline for the SCL viewer (UI-UX-SPEC §4.9).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public enum SCLOutline {
    public static func items(for document: SCLDocument) -> [SCLOutlineItem] {
        var items: [SCLOutlineItem] = []
        if let header = document.header {
            let title = header.id.isEmpty ? "Header" : "Header \(header.id)"
            items.append(SCLOutlineItem(id: header.nodeID, title: title, kind: .header, line: header.line))
        }
        for substation in document.substations {
            let title = substation.name.isEmpty ? "Substation" : "Substation \(substation.name)"
            items.append(SCLOutlineItem(
                id: substation.nodeID,
                title: title,
                kind: .substation,
                line: substation.line,
                children: substation.nodes.map(outlineNode)
            ))
        }
        if !document.communication.subNetworks.isEmpty || document.communication.line > 0 {
            let networks = document.communication.subNetworks.map { network in
                SCLOutlineItem(
                    id: network.nodeID,
                    title: network.name.isEmpty ? "SubNetwork" : network.name,
                    kind: .subNetwork,
                    line: network.line,
                    children: network.connectedAPs.map { ap in
                        SCLOutlineItem(
                            id: ap.nodeID,
                            title: "\(ap.iedName)/\(ap.apName)",
                            kind: .connectedAP,
                            line: ap.line
                        )
                    }
                )
            }
            items.append(SCLOutlineItem(
                id: document.communication.nodeID,
                title: "Communication",
                kind: .communication,
                line: document.communication.line,
                children: networks
            ))
        }
        for ied in document.ieds {
            let title = ied.name.isEmpty ? "IED" : ied.name
            items.append(SCLOutlineItem(
                id: ied.nodeID,
                title: title,
                kind: .ied,
                line: ied.line,
                children: ied.accessPoints.map { ap in
                    SCLOutlineItem(
                        id: ap.nodeID,
                        title: ap.name.isEmpty ? "AccessPoint" : ap.name,
                        kind: .accessPoint,
                        line: ap.line,
                        children: ap.logicalDevices.map { ld in
                            SCLOutlineItem(
                                id: ld.nodeID,
                                title: ld.inst.isEmpty ? "LDevice" : ld.inst,
                                kind: .logicalDevice,
                                line: ld.line,
                                children: ld.logicalNodes.map { ln in
                                    SCLOutlineItem(
                                        id: ln.nodeID,
                                        title: ln.name.isEmpty ? (ln.isLN0 ? "LN0" : "LN") : ln.name,
                                        kind: .logicalNode,
                                        line: ln.line
                                    )
                                }
                            )
                        }
                    )
                }
            ))
        }
        let templates = document.dataTypeTemplates
        if !templates.logicalNodeTypes.isEmpty || !templates.dataObjectTypes.isEmpty
            || !templates.dataAttributeTypes.isEmpty || !templates.enumTypes.isEmpty
        {
            var children: [SCLOutlineItem] = []
            children += templates.logicalNodeTypes.map {
                SCLOutlineItem(id: $0.nodeID, title: $0.id, kind: .lNodeType, line: $0.line)
            }
            children += templates.dataObjectTypes.map {
                SCLOutlineItem(id: $0.nodeID, title: "\($0.id) \($0.cdc)", kind: .doType, line: $0.line)
            }
            children += templates.dataAttributeTypes.map {
                SCLOutlineItem(id: $0.nodeID, title: $0.id, kind: .daType, line: $0.line)
            }
            children += templates.enumTypes.map {
                SCLOutlineItem(id: $0.nodeID, title: $0.id, kind: .enumType, line: $0.line)
            }
            items.append(SCLOutlineItem(
                id: templates.nodeID,
                title: "DataTypeTemplates",
                kind: .templates,
                line: templates.line,
                children: children
            ))
        }
        return items
    }

    private static func outlineNode(_ node: SCLNamedNode) -> SCLOutlineItem {
        SCLOutlineItem(
            id: node.nodeID,
            title: node.title,
            kind: .substationNode,
            line: node.line,
            children: node.children.map(outlineNode)
        )
    }
}
