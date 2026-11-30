// ModelNode.swift — directory entry of the IEC 61850 information model.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

/// One node in the LD → LN → DO → DA hierarchy, or a per-LN control block /
/// dataset entry (FR-010 – FR-014).
public struct ModelNode: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable, Hashable, Codable {
        case logicalDevice
        case logicalNode
        case dataObject
        case dataAttribute
        case dataSet
        case unbufferedRCB // URCB (FC=RP)
        case bufferedRCB // BRCB (FC=BR)
        case logControlBlock // LCB
        case log
        case goCB // GoCB
        case gsCB // GsCB
        case multicastSV // MSVCB
        case unicastSV // USVCB
        case settingGroupControlBlock // SGCB

        public var symbolName: String {
            switch self {
            case .logicalDevice: "cube"
            case .logicalNode: "square.grid.2x2"
            case .dataObject: "doc.text"
            case .dataAttribute: "textformat"
            case .dataSet: "tray.full"
            case .unbufferedRCB: "arrow.up.doc"
            case .bufferedRCB: "archivebox"
            case .logControlBlock: "list.bullet.rectangle"
            case .log: "doc.append"
            case .goCB, .gsCB: "bolt"
            case .multicastSV, .unicastSV: "waveform"
            case .settingGroupControlBlock: "slider.horizontal.3"
            }
        }
    }

    /// Leaf name (last component), e.g. "stVal".
    public var name: String
    /// Full IEC 61850 object reference, e.g. "simpleIOGenericIO/GGIO1.SPCSO1.stVal".
    public var reference: String
    public var kind: Kind
    /// For data attributes: the functional constraint (nil for LD/LN/DO/…).
    public var functionalConstraint: FunctionalConstraint?
    /// MMS type from the variable specification, for data attributes.
    public var mmsType: MMSType?

    public var id: String { reference + "|" + (functionalConstraint?.rawValue ?? "") }

    public init(
        name: String,
        reference: String,
        kind: Kind,
        functionalConstraint: FunctionalConstraint? = nil,
        mmsType: MMSType? = nil
    ) {
        self.name = name
        self.reference = reference
        self.kind = kind
        self.functionalConstraint = functionalConstraint
        self.mmsType = mmsType
    }

    /// Object reference for control-block-like nodes: "<LD>/<LN>.<name>".
    public static func lnChildReference(lnReference: String, name: String) -> String {
        lnReference + "." + name
    }
}
