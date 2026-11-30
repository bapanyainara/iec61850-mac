// IECValue.swift — Swift value model mirroring MmsValue types (SAD §4.2).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// A bit string value (IEC 61850 BitString / TrgOps / OptFlds …).
public struct BitString: Sendable, Hashable, Codable {
    /// Number of significant bits.
    public var bitCount: Int
    /// Big-endian packed bytes (bit 0 = MSB of byte 0).
    public var bytes: Data

    public init(bitCount: Int, bytes: Data) {
        self.bitCount = bitCount
        self.bytes = bytes
    }

    public func bit(_ index: Int) -> Bool {
        guard index >= 0, index < bitCount, index / 8 < bytes.count else { return false }
        return (bytes[index / 8] & (UInt8(0x80) >> UInt8(truncatingIfNeeded: index % 8))) != 0
    }

    public mutating func setBit(_ index: Int, _ value: Bool) {
        guard index >= 0, index < bitCount else { return }
        let byteIndex = index / 8
        let mask = UInt8(0x80) >> UInt8(truncatingIfNeeded: index % 8)
        if value {
            bytes[byteIndex] |= mask
        } else {
            bytes[byteIndex] &= ~mask
        }
    }

    public var bitValues: [Bool] {
        (0..<bitCount).map { bit($0) }
    }

    public init(bits: [Bool]) {
        bitCount = bits.count
        let byteCount = (bits.count + 7) / 8
        var data = Data(repeating: 0, count: byteCount)
        for (index, value) in bits.enumerated() where value {
            data[index / 8] |= UInt8(0x80) >> UInt8(truncatingIfNeeded: index % 8)
        }
        bytes = data
    }

    public var hex: String {
        bytes.map { String(format: "%02X", $0) }.joined()
    }
}

/// Decoded MMS data access error returned by the server for a read (FR-023).
public struct MMSDataAccessError: Sendable, Hashable, Codable, CustomStringConvertible {
    public var code: Int32

    public init(code: Int32) {
        self.code = code
    }

    public var description: String {
        switch code {
        case 0: "object-invalidated"
        case 1: "hardware-fault"
        case 2: "temporarily-unavailable"
        case 3: "object-access-denied"
        case 4: "object-undefined"
        case 5: "invalid-address"
        case 6: "type-unsupported"
        case 7: "type-inconsistent"
        case 8: "object-attribute-inconsistent"
        case 9: "object-access-unsupported"
        case 10: "object-none-existent"
        case 11: "object-value-invalid"
        default: "data-access-error(\(code))"
        }
    }
}

/// A decoded IEC 61850 value (MMS value): the unit returned by reads and
/// reports and accepted by writes (SAD §4.2 design rule: C handles never
/// leave IEC61850Kit; values are copied immediately).
public indirect enum IECValue: Sendable, Hashable, Codable {
    case boolean(Bool)
    case int(Int64)
    case uint(UInt64)
    /// MMS_FLOAT (32-bit) widened to Double for storage.
    case float(Double)
    case bitString(BitString)
    case octetString(Data)
    case visibleString(String)
    case mmsString(String)
    case utcTime(IECTimestamp)
    case binaryTime(IECTimestamp)
    case quality(QualityValue)
    case structure([IECValue])
    case array([IECValue])
    case dataAccessError(MMSDataAccessError)
    /// MMS_VALUE_NO_RESPONSE / uninitialized.
    case empty

    /// Stable display string (monospace-friendly); not localized.
    public var displayString: String {
        switch self {
        case .boolean(let value): value ? "true" : "false"
        case .int(let value): String(value)
        case .uint(let value): String(value)
        case .float(let value): IECValue.formatFloat(value)
        case .bitString(let value): value.hex
        case .octetString(let data): data.map { String(format: "%02X", $0) }.joined()
        case .visibleString(let value), .mmsString(let value): value
        case .utcTime(let timestamp), .binaryTime(let timestamp): timestamp.description
        case .quality(let quality): quality.summary
        case .structure(let values): values.map(\.displayString).joined(separator: ", ")
        case .array(let values): "[" + values.map(\.displayString).joined(separator: ", ") + "]"
        case .dataAccessError(let error): error.description
        case .empty: ""
        }
    }

    private static func formatFloat(_ value: Double) -> String {
        // Locale-independent engineering display; CSV uses `.` decimals.
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value > 0 ? "Inf" : "-Inf" }
        if value == value.rounded(), abs(value) < 1e15 {
            return String(format: "%.0f", value)
        }
        return String(format: "%.10g", value)
    }

    public var isNumeric: Bool {
        switch self {
        case .int, .uint, .float: true
        default: false
        }
    }
}
