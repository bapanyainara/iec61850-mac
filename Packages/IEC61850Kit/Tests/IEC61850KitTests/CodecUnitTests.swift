// CodecUnitTests.swift — L1 tests for quality, timestamp flags, and
// client-side write validation (TC-RW-03/04/05, TEST-PLAN §5.3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Testing
import Foundation
import IEC61850Kit
import CIEC61850Shim

@Suite("Value codecs (FR-021, FR-022)")
struct CodecUnitTests {
    @Test("TC-RW-03 quality decoding: all validity + detailQual combinations round-trip")
    func qualityRoundTrip() {
        let samples: [QualityValue] = [
            .init(),
            .init(validity: .invalid),
            .init(validity: .questionable),
            .init(validity: .reserved),
            .init(validity: .good, overflow: true),
            .init(validity: .good, outOfRange: true),
            .init(validity: .good, badReference: true),
            .init(validity: .good, oscillatory: true),
            .init(validity: .good, failure: true),
            .init(validity: .good, oldData: true),
            .init(validity: .good, inconsistent: true),
            .init(validity: .good, inaccurate: true),
            .init(validity: .good, sourceSubstituted: true),
            .init(validity: .good, test: true),
            .init(validity: .good, operatorBlocked: true),
            .init(validity: .good, derived: true),
            .init(validity: .invalid, overflow: true, outOfRange: true, test: true),
        ]
        for sample in samples {
            let decoded = QualityValue(raw: sample.raw)
            #expect(decoded == sample, "round-trip failed for \(sample.summary) (raw \(sample.raw))")
            #expect(decoded.raw == sample.raw)
        }
        // Validity occupies the lowest two bits.
        #expect(QualityValue(raw: 0b10).validity == .invalid)
        #expect(QualityValue(raw: 0b11).validity == .questionable)
    }

    @Test("TC-RW-04 timestamp flags: leapSecondKnown, clockFailure, clockNotSynchronized, accuracy")
    func timestampFlags() {
        var timestamp = IECTimestamp(
            milliseconds: 1_700_000_000_000,
            leapSecondKnown: true,
            clockFailure: false,
            clockNotSynchronized: false,
            timeAccuracy: 10
        )
        #expect(timestamp.leapSecondKnown)
        #expect(!timestamp.clockFailure)
        #expect(!timestamp.clockNotSynchronized)
        #expect(timestamp.timeAccuracy == 10)
        #expect(timestamp.isValid)
        #expect(timestamp.description.contains("2023-11"))

        timestamp.clockFailure = true
        #expect(!timestamp.isValid)

        timestamp.clockFailure = false
        timestamp.clockNotSynchronized = true
        #expect(!timestamp.isValid)
    }

    @Test("TC-RW-05 client-side validation rejects out-of-range integers")
    func integerRangeValidation() throws {
        // INT32 rejects values outside Int32.
        #expect(throws: (any Error).self) {
            _ = try MMSValueCodec.encodeUnspecified(.int(3_000_000_000), type: .int32)
        }
        // INT8 rejects 200.
        #expect(throws: (any Error).self) {
            _ = try MMSValueCodec.encodeUnspecified(.int(200), type: .int8)
        }
        // INT16U rejects negatives.
        #expect(throws: (any Error).self) {
            _ = try MMSValueCodec.encodeUnspecified(.int(-1), type: .uint16)
        }
        // In-range values pass and produce a deletable MmsValue.
        let value = try MMSValueCodec.encodeUnspecified(.int(-42), type: .int32)
        defer { kujangDeleteMmsValue(value) }
        #expect(kujangMmsValueToInt64(value) == -42)

        let uint = try MMSValueCodec.encodeUnspecified(.uint(65_000), type: .uint16)
        defer { kujangDeleteMmsValue(uint) }
        #expect(kujangMmsValueToInt64(uint) == 65_000)
    }

    @Test("TC-RW-05 client-side validation: string length and bit-string size")
    func stringAndBitStringValidation() throws {
        #expect(throws: (any Error).self) {
            _ = try MMSValueCodec.encodeUnspecified(
                .visibleString(String(repeating: "x", count: 60)), type: .visibleString(maxSize: 32)
            )
        }
        #expect(throws: (any Error).self) {
            _ = try MMSValueCodec.encodeUnspecified(
                .bitString(BitString(bits: [true, false])), type: .bitString(size: 6)
            )
        }
        let bits = try MMSValueCodec.encodeUnspecified(
            .bitString(BitString(bits: [true, false, true, false, true, false])),
            type: .bitString(size: 6)
        )
        defer { kujangDeleteMmsValue(bits) }
        #expect(kujangMmsValueBit(bits, 0))
        #expect(!kujangMmsValueBit(bits, 1))
        #expect(kujangMmsValueBit(bits, 4))
    }

    @Test("BitString bit access is big-endian per IEC 61850")
    func bitStringLayout() {
        let bits = BitString(bits: [true, false, false, false, false, false, false, false, true])
        #expect(bits.bitCount == 9)
        #expect(bits.bit(0))
        #expect(!bits.bit(1))
        #expect(bits.bit(8))
        #expect(bits.bytes == Data([0x80, 0x80]))
        #expect(bits.hex == "8080")
    }

    @Test("FunctionalConstraint maps to and from libiec61850")
    func fcMapping() {
        for fc in FunctionalConstraint.allCases {
            let roundTripped = FunctionalConstraint(cValue: fc.cValue)
            #expect(roundTripped == fc)
        }
        #expect(FunctionalConstraint(rawValue: "ST") == .st)
        #expect(FunctionalConstraint(rawValue: "CO") == .co)
        #expect(FunctionalConstraint.st.explanation.contains("Status"))
    }

    @Test("IECValue display strings are stable")
    func displayStrings() {
        #expect(IECValue.boolean(true).displayString == "true")
        #expect(IECValue.int(-5).displayString == "-5")
        #expect(IECValue.float(3.5).displayString == "3.5")
        #expect(IECValue.float(3.0).displayString == "3")
        #expect(IECValue.octetString(Data([0xAB, 0x01])).displayString == "AB01")
        #expect(IECValue.structure([.int(1), .boolean(false)]).displayString == "1, false")
    }
}
