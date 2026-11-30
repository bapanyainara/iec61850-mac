// FunctionalConstraint.swift — IEC 61850 functional constraints (FC).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim

/// libiec61850's C enum, referred to by module name to avoid clashing with
/// the Swift `FunctionalConstraint` below.
public typealias CFC = CIEC61850.FunctionalConstraint

/// Functional constraint (IEC 61850-7-2) of a data attribute or control block.
public enum FunctionalConstraint: String, CaseIterable, Sendable, Hashable, Codable, Comparable {
    case st = "ST" // Status information
    case mx = "MX" // Measurands — analog values
    case sp = "SP" // Setpoint
    case sv = "SV" // Substitution
    case cf = "CF" // Configuration
    case dc = "DC" // Description
    case sg = "SG" // Setting group
    case se = "SE" // Setting group editable
    case sr = "SR" // Service response / service tracking
    case or = "OR" // Operate received
    case bl = "BL" // Blocking
    case ex = "EX" // Extended definition
    case co = "CO" // Control
    case us = "US" // Unicast Sampled Values
    case ms = "MS" // Multicast Sampled Values
    case rp = "RP" // Unbuffered report control block
    case br = "BR" // Buffered report control block
    case lg = "LG" // Log control blocks
    case go = "GO" // GOOSE control blocks

    /// One-line explanation, shown in the inspector (FR-017, glossary).
    public var explanation: String {
        switch self {
        case .st: "Status — process state information (positions, indications)"
        case .mx: "Measurands — analog measurement values"
        case .sp: "Setpoint — setpoint values writable by clients"
        case .sv: "Substitution — substitute values used when the process value is invalid"
        case .cf: "Configuration — device configuration parameters"
        case .dc: "Description — human-readable descriptions"
        case .sg: "Setting group — active setting values"
        case .se: "Setting group editable — editable setting values"
        case .sr: "Service response — service tracking responses"
        case .or: "Operate received — last operated control"
        case .bl: "Blocking — block/quality behavior of the object"
        case .ex: "Extended definition — nameplate and extended attributes"
        case .co: "Control — control service attributes (Oper, SBO, SBOw, Cancel)"
        case .us: "Unicast Sampled Values control"
        case .ms: "Multicast Sampled Values control"
        case .rp: "Unbuffered report control blocks (URCB)"
        case .br: "Buffered report control blocks (BRCB)"
        case .lg: "Log control blocks (LCB)"
        case .go: "GOOSE control blocks (GoCB)"
        }
    }

    /// Mapped libiec61850 enum value.
    public var cValue: CFC {
        switch self {
        case .st: CIEC61850.IEC61850_FC_ST
        case .mx: CIEC61850.IEC61850_FC_MX
        case .sp: CIEC61850.IEC61850_FC_SP
        case .sv: CIEC61850.IEC61850_FC_SV
        case .cf: CIEC61850.IEC61850_FC_CF
        case .dc: CIEC61850.IEC61850_FC_DC
        case .sg: CIEC61850.IEC61850_FC_SG
        case .se: CIEC61850.IEC61850_FC_SE
        case .sr: CIEC61850.IEC61850_FC_SR
        case .or: CIEC61850.IEC61850_FC_OR
        case .bl: CIEC61850.IEC61850_FC_BL
        case .ex: CIEC61850.IEC61850_FC_EX
        case .co: CIEC61850.IEC61850_FC_CO
        case .us: CIEC61850.IEC61850_FC_US
        case .ms: CIEC61850.IEC61850_FC_MS
        case .rp: CIEC61850.IEC61850_FC_RP
        case .br: CIEC61850.IEC61850_FC_BR
        case .lg: CIEC61850.IEC61850_FC_LG
        case .go: CIEC61850.IEC61850_FC_GO
        }
    }

    public init?(cValue: CFC) {
        switch cValue {
        case CIEC61850.IEC61850_FC_ST: self = .st
        case CIEC61850.IEC61850_FC_MX: self = .mx
        case CIEC61850.IEC61850_FC_SP: self = .sp
        case CIEC61850.IEC61850_FC_SV: self = .sv
        case CIEC61850.IEC61850_FC_CF: self = .cf
        case CIEC61850.IEC61850_FC_DC: self = .dc
        case CIEC61850.IEC61850_FC_SG: self = .sg
        case CIEC61850.IEC61850_FC_SE: self = .se
        case CIEC61850.IEC61850_FC_SR: self = .sr
        case CIEC61850.IEC61850_FC_OR: self = .or
        case CIEC61850.IEC61850_FC_BL: self = .bl
        case CIEC61850.IEC61850_FC_EX: self = .ex
        case CIEC61850.IEC61850_FC_CO: self = .co
        case CIEC61850.IEC61850_FC_US: self = .us
        case CIEC61850.IEC61850_FC_MS: self = .ms
        case CIEC61850.IEC61850_FC_RP: self = .rp
        case CIEC61850.IEC61850_FC_BR: self = .br
        case CIEC61850.IEC61850_FC_LG: self = .lg
        case CIEC61850.IEC61850_FC_GO: self = .go
        default: return nil
        }
    }

    public static func < (lhs: FunctionalConstraint, rhs: FunctionalConstraint) -> Bool {
        lhs.cValue.rawValue < rhs.cValue.rawValue
    }
}
