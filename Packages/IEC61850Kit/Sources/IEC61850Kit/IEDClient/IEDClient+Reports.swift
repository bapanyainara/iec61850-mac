// IEDClient+Reports.swift — report control blocks: list attributes, configure,
// enable, GI, live subscription (F-07, FR-040 – FR-045).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim
import Foundation

public extension IEDClient {
    /// Reads the current attribute values of a report control block (FR-040).
    func rcbValues(_ rcbReference: String) async throws -> RCBSettings {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK

        guard let rcb = ClientReportControlBlock_create(rcbReference) else {
            throw IECError.invalidArgument
        }
        defer { ClientReportControlBlock_destroy(rcb) }

        _ = rcbReference.withCString { ref in
            IedConnection_getRCBValues(connection, &error, ref, rcb)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }

        var settings = RCBSettings(reference: rcbReference, isBuffered: ClientReportControlBlock_isBuffered(rcb))
        if let rptId = ClientReportControlBlock_getRptId(rcb) {
            settings.rptID = String(cString: rptId)
        }
        settings.rptEna = ClientReportControlBlock_getRptEna(rcb)
        settings.resv = ClientReportControlBlock_getResv(rcb)
        if let dataSet = ClientReportControlBlock_getDataSetReference(rcb) {
            settings.dataSetReference = String(cString: dataSet)
        }
        settings.confRev = ClientReportControlBlock_getConfRev(rcb)
        settings.optFlds = OptionalFields(rawValue: Int(Int32(ClientReportControlBlock_getOptFlds(rcb))))
        settings.bufTm = ClientReportControlBlock_getBufTm(rcb)
        settings.sqNum = UInt64(ClientReportControlBlock_getSqNum(rcb))
        settings.trgOps = TriggerOptions(rawValue: Int(ClientReportControlBlock_getTrgOps(rcb)))
        settings.intgPd = ClientReportControlBlock_getIntgPd(rcb)
        settings.gi = ClientReportControlBlock_getGI(rcb)
        settings.purgeBuf = ClientReportControlBlock_getPurgeBuf(rcb)
        if ClientReportControlBlock_hasResvTms(rcb) {
            settings.resvTms = Int16(ClientReportControlBlock_getResvTms(rcb))
        }
        if let entryId = ClientReportControlBlock_getEntryId(rcb) {
            switch MMSValueCodec.decode(entryId) {
            case .octetString(let data): settings.entryID = data
            default: break
            }
        }
        if let owner = ClientReportControlBlock_getOwner(rcb) {
            // Owner is returned as an MMS octet string (usually the client's
            // IP address bytes).
            switch MMSValueCodec.decode(owner) {
            case .octetString(let data):
                settings.owner = data.map { String(format: "%02X", $0) }.joined(separator: " ")
            default:
                break
            }
        }
        return settings
    }

    /// Writes only the changed attributes (FR-041: parameter mask; TC-RPT-02).
    /// `singleRequest` is true for most servers; some servers need one request
    /// per attribute.
    func apply(_ settings: RCBSettings, mask: RCBMask, singleRequest: Bool = true) async throws {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK

        guard let rcb = ClientReportControlBlock_create(settings.reference) else {
            throw IECError.invalidArgument
        }
        defer { ClientReportControlBlock_destroy(rcb) }

        var maskBits: UInt32 = 0
        if mask.contains(.rptID), let rptID = settings.rptID {
            ClientReportControlBlock_setRptId(rcb, rptID)
            maskBits |= 1
        }
        if mask.contains(.rptEna), let rptEna = settings.rptEna {
            ClientReportControlBlock_setRptEna(rcb, rptEna)
            maskBits |= 2
        }
        if mask.contains(.resv), let resv = settings.resv {
            ClientReportControlBlock_setResv(rcb, resv)
            maskBits |= 4
        }
        if mask.contains(.dataSet), let dataSet = settings.dataSetReference {
            ClientReportControlBlock_setDataSetReference(rcb, dataSet)
            maskBits |= 8
        }
        if mask.contains(.optFlds), let optFlds = settings.optFlds {
            ClientReportControlBlock_setOptFlds(rcb, Int32(optFlds.rawValue))
            maskBits |= 32
        }
        if mask.contains(.bufTm), let bufTm = settings.bufTm {
            ClientReportControlBlock_setBufTm(rcb, bufTm)
            maskBits |= 64
        }
        if mask.contains(.trgOps), let trgOps = settings.trgOps {
            ClientReportControlBlock_setTrgOps(rcb, Int32(trgOps.rawValue))
            maskBits |= 256
        }
        if mask.contains(.intgPd), let intgPd = settings.intgPd {
            ClientReportControlBlock_setIntgPd(rcb, intgPd)
            maskBits |= 512
        }
        if mask.contains(.gi), let gi = settings.gi {
            ClientReportControlBlock_setGI(rcb, gi)
            maskBits |= 1024
        }
        if mask.contains(.purgeBuf), let purgeBuf = settings.purgeBuf {
            ClientReportControlBlock_setPurgeBuf(rcb, purgeBuf)
            maskBits |= 2048
        }
        if mask.contains(.resvTms), let resvTms = settings.resvTms {
            ClientReportControlBlock_setResvTms(rcb, resvTms)
            maskBits |= 16384
        }
        if mask.contains(.entryID), let entryID = settings.entryID {
            let mmsValue = entryID.withUnsafeBytes { buffer -> OpaquePointer? in
                let value = MmsValue_newOctetString(Int32(entryID.count), Int32(max(entryID.count, 8)))
                buffer.bindMemory(to: UInt8.self).baseAddress.map {
                    MmsValue_setOctetString(value, $0, Int32(entryID.count))
                }
                return value
            }
            if let mmsValue {
                ClientReportControlBlock_setEntryId(rcb, mmsValue)
                MmsValue_delete(mmsValue)
                maskBits |= 4096
            }
        }

        IedConnection_setRCBValues(connection, &error, rcb, maskBits, singleRequest)
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }

        if mask.contains(.rptEna) {
            if settings.rptEna == true {
                enabledRCBs.insert(settings.reference)
            } else {
                enabledRCBs.remove(settings.reference)
            }
        }
    }

    /// Triggers a General Interrogation (FR-042).
    func triggerGI(_ rcbReference: String) async throws {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        rcbReference.withCString { ref in
            IedConnection_triggerGIReport(connection, &error, ref)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
    }

    /// Installs a report handler and returns a live stream of reports
    /// (FR-042, FR-043). Reports are copied inside the C callback.
    /// The server's actual RptID is read first (libiec61850 matches reports
    /// by RptID), unless the caller supplies one.
    func subscribeReports(rcbReference: String, rptID: String? = nil) async throws -> AsyncStream<ReportEvent> {
        let connection = try requireConnection()

        if let existing = reportSubscriptions[rcbReference] {
            return existing.events
        }

        let resolvedRptID: String?
        if let rptID {
            resolvedRptID = rptID
        } else {
            let values = try? await rcbValues(rcbReference)
            resolvedRptID = values?.rptID
        }

        let (stream, continuation) = AsyncStream.makeStream(
            of: ReportEvent.self,
            bufferingPolicy: .bufferingNewest(1024)
        )
        let box = ReportSubscriptionBox(rcbReference: rcbReference, continuation: continuation)
        let subscription = ReportSubscription(rcbReference: rcbReference, events: stream, box: box)

        rcbReference.withCString { ref in
            if let resolvedRptID {
                resolvedRptID.withCString { id in
                    IedConnection_installReportHandler(
                        connection, ref, id, kujangReportCallback,
                        Unmanaged.passUnretained(box).toOpaque()
                    )
                }
            } else {
                IedConnection_installReportHandler(
                    connection, ref, nil, kujangReportCallback,
                    Unmanaged.passUnretained(box).toOpaque()
                )
            }
        }
        reportSubscriptions[rcbReference] = subscription
        return stream
    }

    /// Uninstalls the report handler for one RCB.
    func unsubscribeReports(rcbReference: String) {
        guard let connection = handle.connection,
              let subscription = reportSubscriptions.removeValue(forKey: rcbReference) else {
            return
        }
        subscription.box.continuation.finish()
        IedConnection_uninstallReportHandler(connection, rcbReference)
    }

    /// Disables an RCB (used on cleanup, FR-045).
    func disableRCB(_ rcbReference: String) {
        guard let connection = handle.connection else { return }
        guard let rcb = ClientReportControlBlock_create(rcbReference) else { return }
        defer { ClientReportControlBlock_destroy(rcb) }
        ClientReportControlBlock_setRptEna(rcb, false)
        var error = CIEC61850.IED_ERROR_OK
        IedConnection_setRCBValues(connection, &error, rcb, 2, true) // RCB_ELEMENT_RPT_ENA
    }
}
