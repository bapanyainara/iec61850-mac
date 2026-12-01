// MMSType.swift — MMS type tree copied from MmsVariableSpecification.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

/// MMS value type with sizing information (FR-012: FC and MMS type display).
public indirect enum MMSType: Sendable, Hashable, Codable {
    case boolean
    case int8, int16, int32, int64
    case uint8, uint16, uint32, uint64
    case float32, float64
    case bitString(size: Int)
    case octetString(maxSize: Int)
    case visibleString(maxSize: Int)
    case mmsString(maxSize: Int)
    case utcTime
    case binaryTime(size: Int)
    /// IEC 61850 quality (MMS bitstring of 13 bits).
    case quality
    case structure([MMSType])
    case array(element: MMSType, count: Int)
    case dataAccessError
    case noResponse

    /// Short MMS type label for UI ("BOOLEAN", "INT32", "FLOAT32", "STRUCT[3]", …).
    public var label: String {
        switch self {
        case .boolean: "BOOLEAN"
        case .int8: "INT8"
        case .int16: "INT16"
        case .int32: "INT32"
        case .int64: "INT64"
        case .uint8: "INT8U"
        case .uint16: "INT16U"
        case .uint32: "INT32U"
        case .uint64: "INT64U"
        case .float32: "FLOAT32"
        case .float64: "FLOAT64"
        case .bitString(let size): "BITSTRING(\(size))"
        case .octetString(let max): "OCTET-STRING(\(max))"
        case .visibleString(let max): "VISIBLE-STRING(\(max))"
        case .mmsString(let max): "MMS-STRING(\(max))"
        case .utcTime: "TIMESTAMP"
        case .binaryTime(let size): "BINARY-TIME(\(size))"
        case .quality: "QUALITY"
        case .structure(let elements): "STRUCT[\(elements.count)]"
        case .array(let element, let count): "ARRAY[\(count)] of \(element.label)"
        case .dataAccessError: "DATA-ACCESS-ERROR"
        case .noResponse: "NO-RESPONSE"
        }
    }

    /// Valid numeric input range for integers, when applicable (FR-022).
    public var integerRange: ClosedRange<Int64>? {
        switch self {
        case .int8: Int64(Int8.min)...Int64(Int8.max)
        case .int16: Int64(Int16.min)...Int64(Int16.max)
        case .int32: Int64(Int32.min)...Int64(Int32.max)
        case .int64: Int64.min...Int64.max
        case .uint8: 0...Int64(UInt8.max)
        case .uint16: 0...Int64(UInt16.max)
        case .uint32: 0...Int64(UInt32.max)
        case .uint64: 0...Int64.max
        default: nil
        }
    }
}
