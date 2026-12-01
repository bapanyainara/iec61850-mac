// ControlTypes.swift — control models, parameters, command termination
// (F-06, FR-030 – FR-039).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850

/// ctlModel of a controllable data object (FR-030).
public enum ControlModel: Sendable, Hashable, Codable, CaseIterable {
    case statusOnly
    case directNormal
    case sboNormal
    case directEnhanced
    case sboEnhanced

    public var label: String {
        switch self {
        case .statusOnly: "Status only"
        case .directNormal: "Direct · normal security"
        case .sboNormal: "SBO · normal security"
        case .directEnhanced: "Direct · enhanced security"
        case .sboEnhanced: "SBO · enhanced security"
        }
    }

    public var shortLabel: String {
        switch self {
        case .statusOnly: "status-only"
        case .directNormal: "direct-normal"
        case .sboNormal: "sbo-normal"
        case .directEnhanced: "direct-enhanced"
        case .sboEnhanced: "sbo-enhanced"
        }
    }

    public var isSBO: Bool { self == .sboNormal || self == .sboEnhanced }
    public var isEnhanced: Bool { self == .directEnhanced || self == .sboEnhanced }

    public var cValue: CIEC61850.ControlModel {
        switch self {
        case .statusOnly: CIEC61850.CONTROL_MODEL_STATUS_ONLY
        case .directNormal: CIEC61850.CONTROL_MODEL_DIRECT_NORMAL
        case .sboNormal: CIEC61850.CONTROL_MODEL_SBO_NORMAL
        case .directEnhanced: CIEC61850.CONTROL_MODEL_DIRECT_ENHANCED
        case .sboEnhanced: CIEC61850.CONTROL_MODEL_SBO_ENHANCED
        }
    }

    public init(cValue: CIEC61850.ControlModel) {
        switch cValue {
        case CIEC61850.CONTROL_MODEL_DIRECT_NORMAL: self = .directNormal
        case CIEC61850.CONTROL_MODEL_SBO_NORMAL: self = .sboNormal
        case CIEC61850.CONTROL_MODEL_DIRECT_ENHANCED: self = .directEnhanced
        case CIEC61850.CONTROL_MODEL_SBO_ENHANCED: self = .sboEnhanced
        default: self = .statusOnly
        }
    }
}

/// Originator category (orCat) for control operations (FR-036).
public enum OriginCategory: Int, Sendable, Hashable, Codable, CaseIterable {
    case notSupported = 0
    case bayControl = 1
    case stationControl = 2
    case remoteControl = 3
    case automaticBay = 4
    case automaticStation = 5
    case automaticRemote = 6
    case maintenance = 7
    case process = 8

    public var label: String {
        switch self {
        case .notSupported: "Not supported"
        case .bayControl: "Bay control"
        case .stationControl: "Station control"
        case .remoteControl: "Remote control"
        case .automaticBay: "Automatic bay"
        case .automaticStation: "Automatic station"
        case .automaticRemote: "Automatic remote"
        case .maintenance: "Maintenance"
        case .process: "Process"
        }
    }
}

/// User-editable control parameters (FR-036).
public struct ControlParameters: Sendable, Hashable {
    public var originCategory: OriginCategory
    public var originIdentifier: String
    /// Auto-incremented ctlNum; 0 = let the library pick.
    public var ctlNum: UInt8
    public var test: Bool
    public var interlockCheck: Bool
    public var synchroCheck: Bool
    /// Operate with a fixed time (T); nil = now.
    public var constantT: Bool
    /// Operate time in ms since epoch when constantT is set.
    public var operateTime: UInt64

    public init(
        originCategory: OriginCategory = .bayControl,
        originIdentifier: String = "",
        ctlNum: UInt8 = 0,
        test: Bool = false,
        interlockCheck: Bool = true,
        synchroCheck: Bool = false,
        constantT: Bool = false,
        operateTime: UInt64 = 0
    ) {
        self.originCategory = originCategory
        self.originIdentifier = originIdentifier
        self.ctlNum = ctlNum
        self.test = test
        self.interlockCheck = interlockCheck
        self.synchroCheck = synchroCheck
        self.constantT = constantT
        self.operateTime = operateTime
    }
}

/// Outcome of a CommandTermination service (enhanced security, FR-033/034).
public struct CommandTermination: Sendable, Hashable {
    /// True for positive termination (CommandTermination+).
    public var positive: Bool
    public var failure: ControlFailure?
    /// Operate time reported by the IED (ms since epoch).
    public var operateTime: UInt64?

    public init(positive: Bool, failure: ControlFailure? = nil, operateTime: UInt64? = nil) {
        self.positive = positive
        self.failure = failure
        self.operateTime = operateTime
    }
}
