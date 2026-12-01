// GooseTypes.swift — GOOSE streams, events and GoCB values (FR-070 – FR-076).
// C handles never appear here; frames are copied inside the subscriber callback.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

/// Six-octet Ethernet address, displayed as `01-0C-CD-01-00-01`.
public struct MACAddress: Sendable, Hashable, Codable, CustomStringConvertible {
    public var bytes: [UInt8]

    public init(bytes: [UInt8]) {
        if bytes.count >= 6 {
            self.bytes = Array(bytes.prefix(6))
        } else {
            self.bytes = bytes + Array(repeating: 0, count: 6 - bytes.count)
        }
    }

    public init(parsing text: String) throws {
        let parts = text.split { $0 == "-" || $0 == ":" || $0 == " " }.map(String.init)
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 }) else {
            throw GooseError.invalidMACAddress(text)
        }
        var bytes: [UInt8] = []
        for part in parts {
            guard let byte = UInt8(part, radix: 16) else {
                throw GooseError.invalidMACAddress(text)
            }
            bytes.append(byte)
        }
        self.bytes = bytes
    }

    public var description: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: "-")
    }
}

/// Destination communication address of a GoCB (PhyComAddress, copied).
public struct GooseComAddress: Sendable, Hashable, Codable {
    public var vlanPriority: UInt8
    public var vlanID: UInt16
    public var appID: UInt16
    public var destinationMAC: MACAddress

    public init(vlanPriority: UInt8, vlanID: UInt16, appID: UInt16, destinationMAC: MACAddress) {
        self.vlanPriority = vlanPriority
        self.vlanID = vlanID
        self.appID = appID
        self.destinationMAC = destinationMAC
    }
}

/// Which GoCB attributes a write should touch (libiec61850 `GOCB_ELEMENT_*`).
public struct GoCBMask: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let goEna = GoCBMask(rawValue: 1) // GOCB_ELEMENT_GO_ENA
    public static let goID = GoCBMask(rawValue: 2) // GOCB_ELEMENT_GO_ID
    public static let datSet = GoCBMask(rawValue: 4) // GOCB_ELEMENT_DATSET
    public static let confRev = GoCBMask(rawValue: 8) // read-only in 7-2
    public static let needsCommission = GoCBMask(rawValue: 16) // GOCB_ELEMENT_NDS_COMM
    public static let destination = GoCBMask(rawValue: 32) // GOCB_ELEMENT_DST_ADDRESS
    public static let minTime = GoCBMask(rawValue: 64)
    public static let maxTime = GoCBMask(rawValue: 128)
    public static let fixedOffsets = GoCBMask(rawValue: 256)
    public static let all = GoCBMask(rawValue: 511)

    /// Attributes libiec61850 can actually write. ConfRev, NdsCom, MinTime,
    /// MaxTime and FixedOffs have no client setter (read-only in IEC 61850-7-2).
    public static let writable: GoCBMask = [.goEna, .goID, .datSet, .destination]
}

/// One GOOSE control block read or written over MMS (FR-076).
public struct GooseControlBlock: Sendable, Hashable {
    public var reference: String
    public var goEna: Bool
    public var goID: String
    public var datSet: String
    public var confRev: UInt32
    public var needsCommission: Bool
    public var minTimeMs: UInt32
    public var maxTimeMs: UInt32
    public var fixedOffsets: Bool
    public var destination: GooseComAddress

    public init(
        reference: String,
        goEna: Bool,
        goID: String,
        datSet: String,
        confRev: UInt32,
        needsCommission: Bool,
        minTimeMs: UInt32,
        maxTimeMs: UInt32,
        fixedOffsets: Bool,
        destination: GooseComAddress
    ) {
        self.reference = reference
        self.goEna = goEna
        self.goID = goID
        self.datSet = datSet
        self.confRev = confRev
        self.needsCommission = needsCommission
        self.minTimeMs = minTimeMs
        self.maxTimeMs = maxTimeMs
        self.fixedOffsets = fixedOffsets
        self.destination = destination
    }
}

/// Why a GOOSE APDU failed to decode (`GooseParseError`).
public enum GooseParseProblem: String, Sendable, Hashable, Codable {
    case none
    case unknownTag
    case tagDecode
    case sublevel
    case overflow
    case underflow
    case typeMismatch
    case lengthMismatch
    case invalidPadding
    case other
}

/// One decoded GOOSE message (FR-071, FR-073).
public struct GooseFrame: Sendable, Hashable {
    public var sourceMAC: MACAddress
    public var destinationMAC: MACAddress
    public var appID: UInt16
    public var vlanID: UInt16?
    /// Priority as reported by libiec61850 (`GooseSubscriber_getVlanPrio`).
    public var vlanPriority: UInt8?
    public var goCbRef: String
    public var goID: String
    public var dataSetRef: String
    public var confRev: UInt32
    public var stNum: UInt32
    public var sqNum: UInt32
    public var timeAllowedToLiveMs: UInt32
    /// GOOSE timestamp `t`, milliseconds since the Unix epoch.
    public var timestampMs: UInt64
    /// The simulation/test boolean. libiec61850 1.6 stores tag 0x87 and
    /// exposes it only through `GooseSubscriber_isTest`.
    public var test: Bool
    public var needsCommission: Bool
    public var isValid: Bool
    public var parseError: GooseParseProblem
    public var values: [IECValue]
    /// Wall clock when Kujang copied the frame (CSV timestamps).
    public var arrivedAt: Date
    /// Monotonic milliseconds used for TAL supervision. Filled by the monitor.
    public var arrivedAtMonotonicMs: Int64

    public init(
        sourceMAC: MACAddress,
        destinationMAC: MACAddress,
        appID: UInt16,
        vlanID: UInt16?,
        vlanPriority: UInt8?,
        goCbRef: String,
        goID: String,
        dataSetRef: String,
        confRev: UInt32,
        stNum: UInt32,
        sqNum: UInt32,
        timeAllowedToLiveMs: UInt32,
        timestampMs: UInt64,
        test: Bool,
        needsCommission: Bool,
        isValid: Bool,
        parseError: GooseParseProblem,
        values: [IECValue],
        arrivedAt: Date = Date(),
        arrivedAtMonotonicMs: Int64 = 0
    ) {
        self.sourceMAC = sourceMAC
        self.destinationMAC = destinationMAC
        self.appID = appID
        self.vlanID = vlanID
        self.vlanPriority = vlanPriority
        self.goCbRef = goCbRef
        self.goID = goID
        self.dataSetRef = dataSetRef
        self.confRev = confRev
        self.stNum = stNum
        self.sqNum = sqNum
        self.timeAllowedToLiveMs = timeAllowedToLiveMs
        self.timestampMs = timestampMs
        self.test = test
        self.needsCommission = needsCommission
        self.isValid = isValid
        self.parseError = parseError
        self.values = values
        self.arrivedAt = arrivedAt
        self.arrivedAtMonotonicMs = arrivedAtMonotonicMs
    }

    /// Distinct stream: APPID + gocbRef + source MAC (FR-071).
    public var streamID: String {
        "\(appID)|\(goCbRef)|\(sourceMAC.description)"
    }
}

/// Something worth keeping in the per-stream history (FR-074, FR-075).
public struct GooseEvent: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable, Hashable, Codable {
        case received
        case stateChange
        case talExpired
        case invalid
    }

    public var id: UUID
    public var kind: Kind
    public var streamID: String
    public var at: Date
    public var frame: GooseFrame

    public init(id: UUID = UUID(), kind: Kind, at: Date, frame: GooseFrame) {
        self.id = id
        self.kind = kind
        self.streamID = frame.streamID
        self.at = at
        self.frame = frame
    }
}

/// Live view of one GOOSE stream (FR-071, FR-074).
public struct GooseStream: Sendable, Hashable, Identifiable {
    public enum Status: String, Sendable, Hashable {
        case live
        case expired
        case invalid
    }

    public var id: String
    public var latest: GooseFrame
    public var status: Status
    public var lastStateChangeAt: Date?
    public var eventCount: Int
    /// Age of the latest frame against the clock used for TAL, in milliseconds.
    public var ageMs: Int64

    public init(
        id: String,
        latest: GooseFrame,
        status: Status,
        lastStateChangeAt: Date?,
        eventCount: Int,
        ageMs: Int64
    ) {
        self.id = id
        self.latest = latest
        self.status = status
        self.lastStateChangeAt = lastStateChangeAt
        self.eventCount = eventCount
        self.ageMs = ageMs
    }
}

/// Observe every GOOSE frame, or only installed subscriptions (FR-071, FR-072).
public enum GooseCaptureMode: String, Sendable, Hashable, Codable {
    case observeAll
    case subscribed
}

/// One subscribe-mode filter. `appID` and `destinationMAC` are optional;
/// libiec61850 then does not filter on that field (FR-072).
public struct GooseSubscription: Sendable, Hashable, Identifiable {
    public var goCbRef: String
    public var appID: UInt16?
    public var destinationMAC: MACAddress?

    public var id: String {
        "\(goCbRef)|\(appID.map(String.init) ?? "*")|\(destinationMAC?.description ?? "*")"
    }

    public init(goCbRef: String, appID: UInt16? = nil, destinationMAC: MACAddress? = nil) {
        self.goCbRef = goCbRef
        self.appID = appID
        self.destinationMAC = destinationMAC
    }
}

/// A network interface the user can pick for GOOSE (FR-070).
public struct NetworkInterfaceInfo: Sendable, Hashable, Identifiable {
    public var name: String
    public var isUp: Bool
    public var isLoopback: Bool
    public var macAddress: MACAddress?

    public var id: String { name }

    public init(name: String, isUp: Bool, isLoopback: Bool, macAddress: MACAddress? = nil) {
        self.name = name
        self.isUp = isUp
        self.isLoopback = isLoopback
        self.macAddress = macAddress
    }

    public var menuLabel: String {
        var label = name
        if isLoopback { label += " (loopback)" }
        if !isUp { label += " · down" }
        if let macAddress { label += " · \(macAddress.description)" }
        return label
    }
}

public enum GooseError: Error, Sendable, Hashable, CustomStringConvertible, LocalizedError {
    case invalidMACAddress(String)
    case invalidSubscription(String)
    case notArmed
    case alreadyCapturing
    case emptyInterface
    case rawAccessUnavailable(String)
    case receiverFailed(String)

    public var description: String {
        switch self {
        case .invalidMACAddress(let text):
            "Invalid MAC address “\(text)”. Use 01-0C-CD-01-00-01."
        case .invalidSubscription(let message):
            message
        case .notArmed:
            "The GOOSE monitor is not armed."
        case .alreadyCapturing:
            "The GOOSE monitor is already capturing."
        case .emptyInterface:
            "Choose a network interface."
        case .rawAccessUnavailable(let detail):
            "Raw Ethernet access is not available. \(detail)"
        case .receiverFailed(let detail):
            "The GOOSE receiver failed. \(detail)"
        }
    }

    public var errorDescription: String? { description }
}
