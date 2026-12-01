// QualityValue.swift — decoded IEC 61850 quality attribute (FR-021, TC-RW-03).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850

/// Decoded IEC 61850 quality (13 bits: validity, detailQual, source, test,
/// operatorBlocked).
public struct QualityValue: Sendable, Hashable, Codable, CustomStringConvertible {
    public enum Validity: UInt16, Sendable, Hashable, Codable, CaseIterable {
        case good = 0
        case reserved = 1
        case invalid = 2
        case questionable = 3

        public var description: String {
            switch self {
            case .good: "good"
            case .reserved: "reserved"
            case .invalid: "invalid"
            case .questionable: "questionable"
            }
        }
    }

    public var validity: Validity
    public var overflow: Bool
    public var outOfRange: Bool
    public var badReference: Bool
    public var oscillatory: Bool
    public var failure: Bool
    public var oldData: Bool
    public var inconsistent: Bool
    public var inaccurate: Bool
    public var sourceSubstituted: Bool
    public var test: Bool
    public var operatorBlocked: Bool
    public var derived: Bool

    public init(
        validity: Validity = .good,
        overflow: Bool = false,
        outOfRange: Bool = false,
        badReference: Bool = false,
        oscillatory: Bool = false,
        failure: Bool = false,
        oldData: Bool = false,
        inconsistent: Bool = false,
        inaccurate: Bool = false,
        sourceSubstituted: Bool = false,
        test: Bool = false,
        operatorBlocked: Bool = false,
        derived: Bool = false
    ) {
        self.validity = validity
        self.overflow = overflow
        self.outOfRange = outOfRange
        self.badReference = badReference
        self.oscillatory = oscillatory
        self.failure = failure
        self.oldData = oldData
        self.inconsistent = inconsistent
        self.inaccurate = inaccurate
        self.sourceSubstituted = sourceSubstituted
        self.test = test
        self.operatorBlocked = operatorBlocked
        self.derived = derived
    }

    /// True when the value is considered healthy ("quality good").
    public var isGood: Bool {
        validity == .good
            && !overflow && !outOfRange && !badReference && !oscillatory
            && !failure && !oldData && !inconsistent && !inaccurate
    }

    /// Short human-readable summary ("good", "invalid", "questionable, substituted", …).
    public var summary: String {
        var parts: [String] = [validity.description]
        if sourceSubstituted { parts.append("substituted") }
        if test { parts.append("test") }
        if operatorBlocked { parts.append("operatorBlocked") }
        if overflow { parts.append("overflow") }
        if outOfRange { parts.append("outOfRange") }
        if badReference { parts.append("badReference") }
        if oscillatory { parts.append("oscillatory") }
        if failure { parts.append("failure") }
        if oldData { parts.append("oldData") }
        if inconsistent { parts.append("inconsistent") }
        if inaccurate { parts.append("inaccurate") }
        if derived { parts.append("derived") }
        return parts.joined(separator: ", ")
    }

    public var description: String { summary }

    /// Rebuild from the raw libiec61850 16-bit quality word.
    public init(raw: UInt16) {
        func hasFlag(_ flag: Int32) -> Bool {
            raw & UInt16(truncatingIfNeeded: flag) != 0
        }
        self.init(
            validity: Validity(rawValue: raw & 0x3) ?? .good,
            overflow: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_OVERFLOW)),
            outOfRange: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_OUT_OF_RANGE)),
            badReference: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_BAD_REFERENCE)),
            oscillatory: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_OSCILLATORY)),
            failure: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_FAILURE)),
            oldData: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_OLD_DATA)),
            inconsistent: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_INCONSISTENT)),
            inaccurate: hasFlag(Int32(CIEC61850.QUALITY_DETAIL_INACCURATE)),
            sourceSubstituted: hasFlag(Int32(CIEC61850.QUALITY_SOURCE_SUBSTITUTED)),
            test: hasFlag(Int32(CIEC61850.QUALITY_TEST)),
            operatorBlocked: hasFlag(Int32(CIEC61850.QUALITY_OPERATOR_BLOCKED)),
            derived: hasFlag(Int32(CIEC61850.QUALITY_DERIVED))
        )
    }

    /// Raw 16-bit quality word (libiec61850 encoding).
    public var raw: UInt16 {
        var value: UInt16 = validity.rawValue
        func set(_ flag: Int32, _ on: Bool) {
            let bits = UInt16(truncatingIfNeeded: flag)
            if on { value |= bits } else { value &= ~bits }
        }
        set(Int32(CIEC61850.QUALITY_DETAIL_OVERFLOW), overflow)
        set(Int32(CIEC61850.QUALITY_DETAIL_OUT_OF_RANGE), outOfRange)
        set(Int32(CIEC61850.QUALITY_DETAIL_BAD_REFERENCE), badReference)
        set(Int32(CIEC61850.QUALITY_DETAIL_OSCILLATORY), oscillatory)
        set(Int32(CIEC61850.QUALITY_DETAIL_FAILURE), failure)
        set(Int32(CIEC61850.QUALITY_DETAIL_OLD_DATA), oldData)
        set(Int32(CIEC61850.QUALITY_DETAIL_INCONSISTENT), inconsistent)
        set(Int32(CIEC61850.QUALITY_DETAIL_INACCURATE), inaccurate)
        set(Int32(CIEC61850.QUALITY_SOURCE_SUBSTITUTED), sourceSubstituted)
        set(Int32(CIEC61850.QUALITY_TEST), test)
        set(Int32(CIEC61850.QUALITY_OPERATOR_BLOCKED), operatorBlocked)
        set(Int32(CIEC61850.QUALITY_DERIVED), derived)
        return value
    }
}
