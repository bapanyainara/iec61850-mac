// CallbackBoxes.swift — the Swift side of libiec61850 callbacks (SAD §5.2:
// copy C data to Sendable Swift values inside the callback, yield into an
// AsyncStream, return immediately).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Foundation
import CIEC61850Shim

/// Decoding helpers for C report objects; only valid during the callback.
public enum ClientReportDecoder {
    public static func decode(_ report: OpaquePointer) -> ReportEvent {
        let rcbReference = copyString(ClientReport_getRcbReference(report))
        let rptID = copyString(ClientReport_getRptId(report))
        let dataSetName = ClientReport_hasDataSetName(report)
            ? copyString(ClientReport_getDataSetName(report)) : nil

        var members: [ReportMember] = []
        if let values = ClientReport_getDataSetValues(report) {
            let count = Int(MmsValue_getArraySize(values))
            for index in 0..<count {
                let reason: ReasonForInclusion? =
                    if ClientReport_hasReasonForInclusion(report) {
                        mapReason(ClientReport_getReasonForInclusion(report, Int32(index)))
                    } else {
                        nil
                    }
                let dataReference: String? =
                    if ClientReport_hasDataReference(report) {
                        copyString(ClientReport_getDataReference(report, Int32(index)))
                    } else {
                        nil
                    }
                members.append(ReportMember(
                    dataReference: dataReference,
                    value: MMSValueCodec.decode(MmsValue_getElement(values, Int32(index))),
                    reasonForInclusion: reason
                ))
            }
        }

        return ReportEvent(
            arrival: Date(),
            rcbReference: rcbReference,
            rptID: rptID,
            dataSetName: dataSetName,
            sequenceNumber: ClientReport_hasSeqNum(report) ? ClientReport_getSeqNum(report) : nil,
            subSequenceNumber: ClientReport_hasSubSeqNum(report) ? ClientReport_getSubSeqNum(report) : nil,
            entryID: decodeEntryID(report),
            timestamp: decodeTimestamp(report),
            confRev: ClientReport_hasConfRev(report) ? ClientReport_getConfRev(report) : nil,
            bufferOverflow: ClientReport_hasBufOvfl(report) ? ClientReport_getBufOvfl(report) : nil,
            members: members,
            moreSegmentsFollow: ClientReport_getMoreSeqmentsFollow(report)
        )
    }

    private static func decodeEntryID(_ report: OpaquePointer) -> Data? {
        guard let entryId = ClientReport_getEntryId(report) else { return nil }
        let value = MMSValueCodec.decode(entryId)
        switch value {
        case .octetString(let data): return data
        default: return nil
        }
    }

    private static func decodeTimestamp(_ report: OpaquePointer) -> IECTimestamp? {
        guard ClientReport_hasTimestamp(report) else { return nil }
        return IECTimestamp(milliseconds: Int64(ClientReport_getTimestamp(report)))
    }

    private static func mapReason(_ reason: Int32) -> ReasonForInclusion {
        // IEC 61850 ReasonForInclusion codes (libiec61850 IEC61850_REASON_* defines).
        switch Int(reason) {
        case 1: .dataChange
        case 2: .qualityChange
        case 4: .dataUpdate
        case 8: .integrity
        case 16: .generalInterrogation
        case 32: .unknown
        default: .unknown
        }
    }

    private static func copyString(_ pointer: UnsafePointer<CChar>?) -> String {
        guard let pointer else { return "" }
        return String(cString: pointer)
    }
}

/// Thread-safe flag (written on the executor, read on libiec61850 threads).
private final class ExpectedCloseFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var expected = false
    func set(_ value: Bool) {
        lock.lock()
        expected = value
        lock.unlock()
    }
    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return expected
    }
}

/// Box for connection state and closed callbacks.
public final class ConnectionStateBox: IECCallbackBox, @unchecked Sendable {
    public let continuation: AsyncStream<ConnectionState>.Continuation
    private let expectedClose = ExpectedCloseFlag()

    public init(continuation: AsyncStream<ConnectionState>.Continuation) {
        self.continuation = continuation
        super.init()
    }

    public func markExpectedClose(_ expected: Bool) {
        expectedClose.set(expected)
    }

    public override func connectionStateChanged(_ connection: OpaquePointer?, newState: IedConnectionState) {
        let state: ConnectionState
        switch newState {
        case CIEC61850.IED_STATE_CONNECTED: state = .connected
        case CIEC61850.IED_STATE_CONNECTING: state = .connecting
        case CIEC61850.IED_STATE_CLOSING: state = .closing
        default: state = .closed
        }
        continuation.yield(state)
    }

    public override func connectionClosed(_ connection: OpaquePointer?) {
        // With a closed handler installed, this fires for *unexpected* loss.
        // An expected close is signalled via connectionStateChanged(closing→closed).
        continuation.yield(expectedClose.get() ? .closed : .lost)
    }

    public override func reportReceived(_ report: OpaquePointer?) {}
    public override func commandTerminationReceived(_ control: OpaquePointer?) {}
    public override func genericServiceCompleted(invokeId: UInt32, error: IedClientError) {}
}

/// Box for one report subscription (rcbReference → report stream).
public final class ReportSubscriptionBox: IECCallbackBox, @unchecked Sendable {
    public let continuation: AsyncStream<ReportEvent>.Continuation
    public let rcbReference: String

    public init(rcbReference: String, continuation: AsyncStream<ReportEvent>.Continuation) {
        self.rcbReference = rcbReference
        self.continuation = continuation
        super.init()
    }

    public override func reportReceived(_ report: OpaquePointer?) {
        guard let report else { return }
        continuation.yield(ClientReportDecoder.decode(report))
    }

    public override func connectionStateChanged(_ connection: OpaquePointer?, newState: IedConnectionState) {}
    public override func connectionClosed(_ connection: OpaquePointer?) {}
    public override func commandTerminationReceived(_ control: OpaquePointer?) {}
    public override func genericServiceCompleted(invokeId: UInt32, error: IedClientError) {}
}

/// Box for one control object's CommandTermination service.
public final class ControlBox: IECCallbackBox, @unchecked Sendable {
    public let continuation: AsyncStream<CommandTermination>.Continuation

    public init(continuation: AsyncStream<CommandTermination>.Continuation) {
        self.continuation = continuation
        super.init()
    }

    public override func commandTerminationReceived(_ control: OpaquePointer?) {
        guard let control else { return }
        let lastApplError = ControlObjectClient_getLastApplError(control)
        if lastApplError.error == CIEC61850.CONTROL_ERROR_NO_ERROR {
            continuation.yield(CommandTermination(positive: true))
        } else {
            continuation.yield(CommandTermination(
                positive: false,
                failure: ControlFailure(
                    ctlNum: Int(lastApplError.ctlNum),
                    error: lastApplError.error,
                    addCause: lastApplError.addCause
                )
            ))
        }
    }

    public override func connectionStateChanged(_ connection: OpaquePointer?, newState: IedConnectionState) {}
    public override func connectionClosed(_ connection: OpaquePointer?) {}
    public override func reportReceived(_ report: OpaquePointer?) {}
    public override func genericServiceCompleted(invokeId: UInt32, error: IedClientError) {}
}

/// Receives TLS security events on a libiec61850 thread and yields redacted
/// copies (FR-111, FR-112). The continuation is thread-safe.
public final class TLSEventBox: IECCallbackBox, @unchecked Sendable {
    public let continuation: AsyncStream<TLSSecurityEvent>.Continuation

    public init(continuation: AsyncStream<TLSSecurityEvent>.Continuation) {
        self.continuation = continuation
        super.init()
    }

    public func emit(_ event: TLSSecurityEvent) {
        continuation.yield(TLSSecurityEvent(
            severity: event.severity,
            code: event.code,
            message: TLSLogRedactor.redact(event.message)
        ))
    }

    public override func tlsEvent(level: TLSEventLevel, code: Int32, message: String) {
        let severity: TLSSecurityEvent.Severity
        switch level {
        case CIEC61850.TLS_SEC_EVT_INFO: severity = .info
        case CIEC61850.TLS_SEC_EVT_WARNING: severity = .warning
        default: severity = .alarm
        }
        emit(TLSSecurityEvent(severity: severity, code: Int(code), message: message))
    }
}
