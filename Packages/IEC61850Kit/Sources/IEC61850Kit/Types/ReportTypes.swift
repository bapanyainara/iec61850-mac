// ReportTypes.swift — report control block settings and received reports
// (F-07, FR-040 – FR-046).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Trigger options (TrgOps) of a report control block.
public struct TriggerOptions: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let dataChanged = TriggerOptions(rawValue: 1 << 0) // dchg
    public static let qualityChanged = TriggerOptions(rawValue: 1 << 1) // qchg
    public static let dataUpdate = TriggerOptions(rawValue: 1 << 2) // dupd
    public static let integrity = TriggerOptions(rawValue: 1 << 3) // period
    public static let generalInterrogation = TriggerOptions(rawValue: 1 << 4) // GI
    public static let transient = TriggerOptions(rawValue: 1 << 7)

    public static let all: TriggerOptions = [
        .dataChanged, .qualityChanged, .dataUpdate, .integrity,
        .generalInterrogation, .transient,
    ]

    /// Ordered display pairs: (flag, short code, label).
    public static let displayOrder: [(TriggerOptions, String, String)] = [
        (.dataChanged, "dchg", "Data change"),
        (.qualityChanged, "qchg", "Quality change"),
        (.dataUpdate, "dupd", "Data update"),
        (.integrity, "period", "Integrity period"),
        (.generalInterrogation, "GI", "General interrogation"),
    ]
}

/// Optional fields (OptFlds) of a report control block.
public struct OptionalFields: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let sequenceNumber = OptionalFields(rawValue: 1 << 0)
    public static let reportTimestamp = OptionalFields(rawValue: 1 << 1)
    public static let reasonForInclusion = OptionalFields(rawValue: 1 << 2)
    public static let dataSetName = OptionalFields(rawValue: 1 << 3)
    public static let dataReference = OptionalFields(rawValue: 1 << 4)
    public static let bufferOverflow = OptionalFields(rawValue: 1 << 5)
    public static let entryID = OptionalFields(rawValue: 1 << 6)
    public static let configurationRevision = OptionalFields(rawValue: 1 << 7)

    public static let all: OptionalFields = [
        .sequenceNumber, .reportTimestamp, .reasonForInclusion, .dataSetName,
        .dataReference, .bufferOverflow, .entryID, .configurationRevision,
    ]

    public static let displayOrder: [(OptionalFields, String, String)] = [
        (.sequenceNumber, "seq-num", "Sequence number"),
        (.reportTimestamp, "time-stamp", "Report timestamp"),
        (.reasonForInclusion, "reason", "Reason for inclusion"),
        (.dataSetName, "data-set", "Dataset name"),
        (.dataReference, "data-ref", "Data reference"),
        (.bufferOverflow, "buf-ovfl", "Buffer overflow"),
        (.entryID, "entryID", "Entry ID"),
        (.configurationRevision, "conf-rev", "Configuration revision"),
    ]
}

/// Which RCB attributes changed and shall be written (FR-041: parameter mask).
public struct RCBMask: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let rptID = RCBMask(rawValue: 1 << 0)
    public static let rptEna = RCBMask(rawValue: 1 << 1)
    public static let resv = RCBMask(rawValue: 1 << 2)
    public static let dataSet = RCBMask(rawValue: 1 << 3)
    public static let optFlds = RCBMask(rawValue: 1 << 4)
    public static let bufTm = RCBMask(rawValue: 1 << 5)
    public static let trgOps = RCBMask(rawValue: 1 << 6)
    public static let intgPd = RCBMask(rawValue: 1 << 7)
    public static let gi = RCBMask(rawValue: 1 << 8)
    public static let purgeBuf = RCBMask(rawValue: 1 << 9)
    public static let resvTms = RCBMask(rawValue: 1 << 10)
    public static let entryID = RCBMask(rawValue: 1 << 11)
}

/// Current attribute values of a report control block (BRCB or URCB).
public struct RCBSettings: Sendable, Hashable {
    /// Object reference, e.g. "simpleIOGenericIO/LLN0.EventsRCB".
    public var reference: String
    /// True for BRCB, false for URCB.
    public var isBuffered: Bool
    public var rptID: String?
    public var rptEna: Bool?
    public var resv: Bool?
    public var dataSetReference: String?
    public var confRev: UInt32?
    public var optFlds: OptionalFields?
    public var bufTm: UInt32?
    public var sqNum: UInt64?
    public var trgOps: TriggerOptions?
    public var intgPd: UInt32?
    public var gi: Bool?
    public var purgeBuf: Bool?
    public var resvTms: Int16?
    public var entryID: Data?
    public var owner: String?

    public init(reference: String, isBuffered: Bool) {
        self.reference = reference
        self.isBuffered = isBuffered
    }
}

/// Reason for inclusion of one dataset member in a report.
public enum ReasonForInclusion: String, Sendable, Hashable, Codable, CaseIterable {
    case dataChange = "dchg"
    case qualityChange = "qchg"
    case dataUpdate = "dupd"
    case integrity = "period"
    case generalInterrogation = "GI"
    case applicationTrigger
    case unknown

    public var label: String {
        switch self {
        case .dataChange: "Data change"
        case .qualityChange: "Quality change"
        case .dataUpdate: "Data update"
        case .integrity: "Integrity period"
        case .generalInterrogation: "General interrogation"
        case .applicationTrigger: "Application trigger"
        case .unknown: "Unknown"
        }
    }
}

/// One member value inside a received report.
public struct ReportMember: Sendable, Hashable {
    /// Data reference when the server includes it (OptFlds data-reference).
    public var dataReference: String?
    public var value: IECValue
    public var reasonForInclusion: ReasonForInclusion?
}

/// A received report (FR-043): copied from the C ClientReport inside the
/// libiec61850 callback — safe to keep after the callback returns.
public struct ReportEvent: Sendable, Hashable, Identifiable {
    /// Local arrival time (wall clock of this Mac).
    public var arrival: Date
    public var rcbReference: String
    public var rptID: String?
    public var dataSetName: String?
    public var sequenceNumber: UInt16?
    public var subSequenceNumber: UInt16?
    public var entryID: Data?
    public var timestamp: IECTimestamp?
    public var confRev: UInt32?
    public var bufferOverflow: Bool?
    public var members: [ReportMember]
    public var moreSegmentsFollow: Bool

    public var id: String {
        let seq = sequenceNumber.map(String.init) ?? "?"
        return "\(rcbReference)#\(seq)#\(arrival.timeIntervalSince1970)"
    }
}
