// MMSValueCodec.swift — conversion between C MmsValue and Swift IECValue,
// plus MmsVariableSpecification → MMSType. Values are always deep-copied
// inside the caller's scope; C pointers never outlive the call.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Foundation

public enum MMSValueCodec {
    // MARK: - Decoding (MmsValue → IECValue)

    /// Decodes a libiec61850 MmsValue into a Swift IECValue. Safe to call on
    /// any thread; only reads the value.
    public static func decode(_ value: OpaquePointer?) -> IECValue {
        guard let value else { return .empty }
        switch MmsValue_getType(value) {
        case CIEC61850.MMS_BOOLEAN:
            return .boolean(MmsValue_getBoolean(value))
        case CIEC61850.MMS_INTEGER:
            return .int(MmsValue_toInt64(value))
        case CIEC61850.MMS_UNSIGNED:
            return .uint(UInt64(bitPattern: MmsValue_toInt64(value)))
        case CIEC61850.MMS_FLOAT:
            return .float(MmsValue_toDouble(value))
        case CIEC61850.MMS_BIT_STRING:
            let size = Int(MmsValue_getBitStringSize(value))
            if size == 13 {
                // IEC 61850-8-1 maps Quality to an MMS bitstring of 13 bits.
                var raw: UInt16 = 0
                for index in 0..<size where MmsValue_getBitStringBit(value, Int32(index)) {
                    raw |= UInt16(1) << UInt16(truncatingIfNeeded: 12 - index)
                }
                return .quality(QualityValue(raw: raw))
            }
            var bits: [Bool] = []
            bits.reserveCapacity(size)
            for index in 0..<size {
                bits.append(MmsValue_getBitStringBit(value, Int32(index)))
            }
            return .bitString(BitString(bits: bits))
        case CIEC61850.MMS_OCTET_STRING:
            let size = Int(MmsValue_getOctetStringSize(value))
            guard let buffer = MmsValue_getOctetStringBuffer(value), size > 0 else {
                return .octetString(Data())
            }
            return .octetString(Data(bytes: buffer, count: size))
        case CIEC61850.MMS_VISIBLE_STRING, CIEC61850.MMS_STRING:
            let string = decodeString(value)
            return valueType(value) == CIEC61850.MMS_VISIBLE_STRING
                ? .visibleString(string)
                : .mmsString(string)
        case CIEC61850.MMS_UTC_TIME:
            var usec: UInt32 = 0
            let ms = MmsValue_getUtcTimeInMsWithUs(value, &usec)
            let quality = MmsValue_getUtcTimeQuality(value)
            return .utcTime(IECTimestamp(
                milliseconds: Int64(ms),
                microseconds: Int32(usec),
                leapSecondKnown: quality & 0x80 != 0,
                clockFailure: quality & 0x40 != 0,
                clockNotSynchronized: quality & 0x20 != 0,
                timeAccuracy: quality & 0x1F
            ))
        case CIEC61850.MMS_BINARY_TIME:
            let ms = MmsValue_getBinaryTimeAsUtcMs(value)
            return .binaryTime(IECTimestamp(milliseconds: Int64(ms)))
        case CIEC61850.MMS_STRUCTURE:
            let count = Int(MmsValue_getArraySize(value))
            var elements: [IECValue] = []
            elements.reserveCapacity(count)
            for index in 0..<count {
                elements.append(decode(MmsValue_getElement(value, Int32(index))))
            }
            return .structure(elements)
        case CIEC61850.MMS_ARRAY:
            let count = Int(MmsValue_getArraySize(value))
            var elements: [IECValue] = []
            elements.reserveCapacity(count)
            for index in 0..<count {
                elements.append(decode(MmsValue_getElement(value, Int32(index))))
            }
            return .array(elements)
        case CIEC61850.MMS_DATA_ACCESS_ERROR:
            return .dataAccessError(MMSDataAccessError(code: MmsValue_getDataAccessError(value).rawValue))
        default:
            return .empty
        }
    }

    // MARK: - Encoding (IECValue → MmsValue)

    /// Overwrites an existing MmsValue, such as one element of a dataset the
    /// server just returned.
    public static func overwrite(
        _ target: OpaquePointer,
        with value: IECValue,
        spec: UnsafeMutablePointer<MmsVariableSpecification>?
    ) throws {
        try encode(value, into: target, spec: spec)
    }

    /// Builds a fresh MmsValue from the variable specification of the target
    /// attribute and encodes `value` into it, validating ranges client-side
    /// (FR-022). The caller owns the returned MmsValue and must call
    /// MmsValue_delete.
    public static func encode(
        _ value: IECValue,
        spec: UnsafeMutablePointer<MmsVariableSpecification>?
    ) throws -> OpaquePointer {
        guard let spec else {
            throw IECError.invalidValue("no type information available for this attribute")
        }
        guard let mmsValue = MmsValue_newDefaultValue(spec) else {
            throw IECError.serviceNotSupported
        }
        do {
            try encode(value, into: mmsValue, spec: spec)
            return mmsValue
        } catch {
            MmsValue_delete(mmsValue)
            throw error
        }
    }

    private static func encode(
        _ value: IECValue,
        into mmsValue: OpaquePointer,
        spec: UnsafeMutablePointer<MmsVariableSpecification>?,
        type: MMSType? = nil
    ) throws {
        let specType = spec?.pointee.type ?? MmsValue_getType(mmsValue)
        switch specType {
        case CIEC61850.MMS_BOOLEAN:
            guard case .boolean(let bool) = value else {
                throw typeMismatch(expected: "BOOLEAN", got: value)
            }
            MmsValue_setBoolean(mmsValue, bool)
        case CIEC61850.MMS_INTEGER:
            let width: Int = if let spec { Int(spec.pointee.typeSpec.integer) } else { type.map(Self.intWidth) ?? 64 }
            guard case .int(let int) = value else {
                throw typeMismatch(expected: "INT\(width)", got: value)
            }
            let type = MMSType(width: width, unsigned: false)
            if let range = type.integerRange, !range.contains(int) {
                throw IECError.invalidValue(
                    "\(int) is out of range for INT\(width) (\(range.lowerBound)…\(range.upperBound))"
                )
            }
            switch width {
            case 8: MmsValue_setInt8(mmsValue, Int8(truncatingIfNeeded: int))
            case 16: MmsValue_setInt16(mmsValue, Int16(truncatingIfNeeded: int))
            case 32: MmsValue_setInt32(mmsValue, Int32(truncatingIfNeeded: int))
            default: MmsValue_setInt64(mmsValue, int)
            }
        case CIEC61850.MMS_UNSIGNED:
            let width: Int = if let spec { Int(spec.pointee.typeSpec.unsignedInteger) } else { type.map(Self.uintWidth) ?? 32 }
            guard case .uint(let uint) = value else {
                throw typeMismatch(expected: "INT\(width)U", got: value)
            }
            let type = MMSType(width: width, unsigned: true)
            if let range = type.integerRange, !range.contains(Int64(bitPattern: uint)) {
                throw IECError.invalidValue(
                    "\(uint) is out of range for INT\(width)U (0…\(range.upperBound))"
                )
            }
            switch width {
            case 8: MmsValue_setUint8(mmsValue, UInt8(truncatingIfNeeded: uint))
            case 16: MmsValue_setUint16(mmsValue, UInt16(truncatingIfNeeded: uint))
            case 32: MmsValue_setUint32(mmsValue, UInt32(truncatingIfNeeded: uint))
            default: MmsValue_setInt64(mmsValue, Int64(bitPattern: uint))
            }
        case CIEC61850.MMS_FLOAT:
            guard case .float(let double) = value else {
                throw typeMismatch(expected: "FLOAT", got: value)
            }
            if double.isNaN || double.isInfinite {
                throw IECError.invalidValue("NaN and infinity cannot be written to an IED")
            }
            let formatWidth = Int(spec?.pointee.typeSpec.floatingpoint.formatWidth ?? (type == .float64 ? 11 : 8))
            if formatWidth == 11 {
                MmsValue_setDouble(mmsValue, double)
            } else {
                let asFloat = Float(double)
                if double != 0, Double(asFloat) == 0 {
                    throw IECError.invalidValue("\(double) underflows FLOAT32")
                }
                MmsValue_setFloat(mmsValue, asFloat)
            }
        case CIEC61850.MMS_BIT_STRING:
            // A negative specification size is libiec61850's fixed length
            // (TrgOps is -6). The number of significant bits is the absolute value.
            let size = abs(
                spec.map { Int($0.pointee.typeSpec.bitString) }
                    ?? type.map(Self.bitStringSize)
                    ?? Int(MmsValue_getBitStringSize(mmsValue))
            )
            guard case .bitString(let bits) = value else {
                throw typeMismatch(expected: "BIT-STRING(\(size))", got: value)
            }
            guard bits.bitCount == size else {
                throw IECError.invalidValue("bit string must have exactly \(size) bits")
            }
            MmsValue_deleteAllBitStringBits(mmsValue)
            for index in 0..<size where bits.bit(index) {
                MmsValue_setBitStringBit(mmsValue, Int32(index), true)
            }
        case CIEC61850.MMS_OCTET_STRING:
            let maxSize = spec.map { abs(Int($0.pointee.typeSpec.octetString)) }
                ?? type.map(Self.octetStringSize)
                ?? Int(MmsValue_getOctetStringMaxSize(mmsValue))
            let data: Data
            switch value {
            case .octetString(let bytes):
                data = bytes
            case .visibleString(let string):
                data = Data(string.utf8)
            default:
                throw typeMismatch(expected: "OCTET-STRING(\(maxSize))", got: value)
            }
            guard data.count <= maxSize else {
                throw IECError.invalidValue("octet string is \(data.count) bytes, maximum is \(maxSize)")
            }
            data.withUnsafeBytes { buffer in
                MmsValue_setOctetString(mmsValue, buffer.bindMemory(to: UInt8.self).baseAddress, Int32(data.count))
            }
        case CIEC61850.MMS_VISIBLE_STRING, CIEC61850.MMS_STRING:
            let maxSize = spec.map { abs(Int($0.pointee.typeSpec.visibleString)) }
                ?? spec.map { abs(Int($0.pointee.typeSpec.mmsString)) }
                ?? type.map(Self.stringSize)
                ?? 255
            let string: String
            switch value {
            case .visibleString(let text), .mmsString(let text):
                string = text
            default:
                throw typeMismatch(expected: "VISIBLE-STRING(\(maxSize))", got: value)
            }
            guard string.utf8.count <= maxSize else {
                throw IECError.invalidValue("string is \(string.utf8.count) bytes, maximum is \(maxSize)")
            }
            MmsValue_setVisibleString(mmsValue, string)
        case CIEC61850.MMS_UTC_TIME:
            guard case .utcTime(let timestamp) = value else {
                throw typeMismatch(expected: "TIMESTAMP", got: value)
            }
            var quality: UInt8 = timestamp.timeAccuracy & 0x1F
            if timestamp.leapSecondKnown { quality |= 0x80 }
            if timestamp.clockFailure { quality |= 0x40 }
            if timestamp.clockNotSynchronized { quality |= 0x20 }
            _ = MmsValue_setUtcTimeMsEx(mmsValue, UInt64(timestamp.milliseconds), quality)
        case CIEC61850.MMS_BINARY_TIME:
            guard case .binaryTime(let timestamp) = value else {
                throw typeMismatch(expected: "BINARY-TIME", got: value)
            }
            MmsValue_setBinaryTime(mmsValue, UInt64(timestamp.milliseconds))
        case CIEC61850.MMS_STRUCTURE:
            guard case .structure(let elements) = value else {
                throw typeMismatch(expected: "STRUCTURE", got: value)
            }
            let count = Int(MmsValue_getArraySize(mmsValue))
            guard elements.count == count else {
                throw IECError.invalidValue("structure must have exactly \(count) elements")
            }
            let elementSpecs = spec?.pointee.typeSpec.structure.elements
            for index in 0..<count {
                guard let element = MmsValue_getElement(mmsValue, Int32(index)) else { continue }
                let elementSpec: UnsafeMutablePointer<MmsVariableSpecification>?
                if let elementSpecs, let pointer = elementSpecs[Int(index)] {
                    elementSpec = pointer
                } else {
                    elementSpec = nil
                }
                try encode(elements[index], into: element, spec: elementSpec)
            }
        case CIEC61850.MMS_ARRAY:
            // Array writes are not supported by the current codec (no public
            // array constructor in libiec61850's client API).
            throw IECError.serviceNotSupported
        default:
            throw IECError.serviceNotSupported
        }
    }

    // MARK: - Variable specification → MMSType

    /// Copies a MmsVariableSpecification into a Swift MMSType. The C
    /// specification is only valid until the next client call, so everything
    /// is copied here.
    public static func decodeSpec(_ spec: UnsafeMutablePointer<MmsVariableSpecification>?) -> MMSType {
        guard let spec else { return .noResponse }
        switch spec.pointee.type {
        case CIEC61850.MMS_BOOLEAN:
            return .boolean
        case CIEC61850.MMS_INTEGER:
            return MMSType(width: Int(spec.pointee.typeSpec.integer), unsigned: false)
        case CIEC61850.MMS_UNSIGNED:
            return MMSType(width: Int(spec.pointee.typeSpec.unsignedInteger), unsigned: true)
        case CIEC61850.MMS_FLOAT:
            return spec.pointee.typeSpec.floatingpoint.formatWidth == 11 ? .float64 : .float32
        case CIEC61850.MMS_BIT_STRING:
            let bitSize = Int(spec.pointee.typeSpec.bitString)
            // Quality is encoded as an MMS bitstring of 13 bits.
            return bitSize == 13 ? .quality : .bitString(size: abs(bitSize))
        case CIEC61850.MMS_OCTET_STRING:
            return .octetString(maxSize: abs(Int(spec.pointee.typeSpec.octetString)))
        case CIEC61850.MMS_VISIBLE_STRING:
            return .visibleString(maxSize: abs(Int(spec.pointee.typeSpec.visibleString)))
        case CIEC61850.MMS_STRING:
            return .mmsString(maxSize: abs(Int(spec.pointee.typeSpec.mmsString)))
        case CIEC61850.MMS_UTC_TIME:
            return .utcTime
        case CIEC61850.MMS_BINARY_TIME:
            return .binaryTime(size: Int(spec.pointee.typeSpec.binaryTime))
        case CIEC61850.MMS_STRUCTURE:
            let count = Int(spec.pointee.typeSpec.structure.elementCount)
            guard let elements = spec.pointee.typeSpec.structure.elements else {
                return .structure([])
            }
            var types: [MMSType] = []
            types.reserveCapacity(count)
            for index in 0..<count {
                types.append(decodeSpec(elements[Int(index)]))
            }
            return .structure(types)
        case CIEC61850.MMS_ARRAY:
            let count = Int(spec.pointee.typeSpec.array.elementCount)
            let element = decodeSpec(spec.pointee.typeSpec.array.elementTypeSpec)
            return .array(element: element, count: count)
        case CIEC61850.MMS_DATA_ACCESS_ERROR:
            return .dataAccessError
        default:
            return .noResponse
        }
    }

    // MARK: - Encoding without a C spec (control ctlVal)

    /// Builds a fresh MmsValue from a Swift MMSType and encodes `value` into
    /// it. Used for control ctlVal values where only the copied Swift type is
    /// available. Caller owns the result and must call MmsValue_delete.
    public static func encodeUnspecified(
        _ value: IECValue,
        type: MMSType
    ) throws -> OpaquePointer {
        let mmsValue: OpaquePointer?
        switch type {
        case .boolean:
            mmsValue = MmsValue_newBoolean(false)
        case .int8: mmsValue = MmsValue_newInteger(8)
        case .int16: mmsValue = MmsValue_newInteger(16)
        case .int32: mmsValue = MmsValue_newInteger(32)
        case .int64: mmsValue = MmsValue_newInteger(64)
        case .uint8: mmsValue = MmsValue_newUnsigned(8)
        case .uint16: mmsValue = MmsValue_newUnsigned(16)
        case .uint32: mmsValue = MmsValue_newUnsigned(32)
        case .uint64: mmsValue = MmsValue_newUnsigned(64)
        case .float32: mmsValue = MmsValue_newFloat(0)
        case .float64: mmsValue = MmsValue_newDouble(0)
        case .visibleString(let maxSize): mmsValue = MmsValue_newVisibleStringWithSize(Int32(maxSize))
        case .mmsString(let maxSize): mmsValue = MmsValue_newVisibleStringWithSize(Int32(maxSize))
        case .bitString(let size): mmsValue = MmsValue_newBitString(Int32(size))
        case .octetString(let maxSize): mmsValue = MmsValue_newOctetString(Int32(maxSize), Int32(maxSize))
        default: mmsValue = nil
        }
        guard let mmsValue else {
            throw IECError.invalidValue("unsupported value type \(type.label)")
        }
        do {
            try encode(value, into: mmsValue, spec: nil, type: type)
            return mmsValue
        } catch {
            MmsValue_delete(mmsValue)
            throw error
        }
    }

    // MARK: - MMSType width accessors (used when no C spec is available)

    private static func intWidth(_ type: MMSType) -> Int {
        switch type {
        case .int8: 8
        case .int16: 16
        case .int32: 32
        default: 64
        }
    }

    private static func uintWidth(_ type: MMSType) -> Int {
        switch type {
        case .uint8: 8
        case .uint16: 16
        case .uint64: 64
        default: 32
        }
    }

    private static func bitStringSize(_ type: MMSType) -> Int {
        if case .bitString(let size) = type { return size }
        return 0
    }

    private static func octetStringSize(_ type: MMSType) -> Int {
        if case .octetString(let maxSize) = type { return maxSize }
        return 0
    }

    private static func stringSize(_ type: MMSType) -> Int {
        switch type {
        case .visibleString(let maxSize), .mmsString(let maxSize): maxSize
        default: 255
        }
    }

    // MARK: - Helpers

    private static func valueType(_ value: OpaquePointer) -> CIEC61850.MmsType {
        MmsValue_getType(value)
    }

    private static func decodeString(_ value: OpaquePointer) -> String {
        // NOTE: MmsValue_toString returns the value's internal buffer — it
        // must be copied, never freed.
        guard let cString = MmsValue_toString(value) else { return "" }
        return String(cString: cString)
    }

    private static func typeMismatch(expected: String, got: IECValue) -> IECError {
        IECError.typeInconsistent
    }
}

private extension MMSType {
    init(width: Int, unsigned: Bool) {
        if unsigned {
            switch width {
            case 8: self = .uint8
            case 16: self = .uint16
            case 32: self = .uint32
            case 64: self = .uint64
            default: self = .uint32 // unknown width: treat as the common 32-bit
            }
        } else {
            switch width {
            case 8: self = .int8
            case 16: self = .int16
            case 32: self = .int32
            case 64: self = .int64
            default: self = .int32
            }
        }
    }
}
