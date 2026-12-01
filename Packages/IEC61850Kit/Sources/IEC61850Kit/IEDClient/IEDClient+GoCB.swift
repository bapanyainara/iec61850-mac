// IEDClient+GoCB.swift — read and write GOOSE control blocks over MMS (FR-076).
// Reference form is the ACSI name without FC, for example
// "simpleIOGenericIO/LLN0.gcbEvents". libiec61850 inserts "$GO$".
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Foundation

public extension IEDClient {
    /// GoCB names of one logical node (FR-014). Names are the control-block
    /// name only; the object reference is `lnReference + "." + name`.
    func gooseControlBlocks(of lnReference: String) async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = lnReference.withCString { ref in
            IedConnection_getLogicalNodeDirectory(connection, &error, ref, CIEC61850.ACSI_CLASS_GoCB)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }

    /// Walks every logical node and returns ACSI references of its GoCBs.
    func discoverGooseControlBlocks() async throws -> [String] {
        var references: [String] = []
        let devices = try await logicalDevices()
        for device in devices {
            let nodes = try await logicalNodes(of: device)
            for node in nodes {
                let lnReference = device + "/" + node
                let names = (try? await gooseControlBlocks(of: lnReference)) ?? []
                references.append(contentsOf: names.map { lnReference + "." + $0 })
            }
        }
        return references
    }

    /// Reads every GoCB attribute in one MMS read (FR-076).
    func readGoCB(_ reference: String) throws -> GooseControlBlock {
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let block = reference.withCString { ref in
            IedConnection_getGoCBValues(connection, &error, ref, nil)
        }
        if error != CIEC61850.IED_ERROR_OK {
            if let block { ClientGooseControlBlock_destroy(block) }
            throw IECError.from(error)
        }
        guard let block else { throw IECError.objectDoesNotExist }
        defer { ClientGooseControlBlock_destroy(block) }
        return Self.decodeGoCB(block, reference: reference)
    }

    /// Writes the attributes selected by `mask`. Only `.writable` bits are sent;
    /// the others have no client setter in libiec61850 (IEC 61850-7-2 read-only).
    func writeGoCB(_ values: GooseControlBlock, mask: GoCBMask) throws {
        try requireConnected()
        let connection = try requireConnection()
        let applied = mask.intersection(.writable)
        guard !applied.isEmpty else {
            throw IECError.invalidArgument
        }
        guard let block = values.reference.withCString({ ClientGooseControlBlock_create($0) }) else {
            throw IECError.serviceNotSupported
        }
        defer { ClientGooseControlBlock_destroy(block) }
        if applied.contains(.goEna) {
            ClientGooseControlBlock_setGoEna(block, values.goEna)
        }
        if applied.contains(.goID) {
            values.goID.withCString { ClientGooseControlBlock_setGoID(block, $0) }
        }
        if applied.contains(.datSet) {
            values.datSet.withCString { ClientGooseControlBlock_setDatSet(block, $0) }
        }
        if applied.contains(.destination) {
            ClientGooseControlBlock_setDstAddress(block, Self.phyComAddress(values.destination))
        }
        var error = CIEC61850.IED_ERROR_OK
        IedConnection_setGoCBValues(connection, &error, block, applied.rawValue, true)
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
    }

    private static func decodeGoCB(_ block: OpaquePointer, reference: String) -> GooseControlBlock {
        let phy = ClientGooseControlBlock_getDstAddress(block)
        let macBytes = withUnsafeBytes(of: phy.dstAddress) { buffer in
            Array(buffer.prefix(6))
        }
        return GooseControlBlock(
            reference: reference,
            goEna: ClientGooseControlBlock_getGoEna(block),
            goID: copyCString(ClientGooseControlBlock_getGoID(block)),
            datSet: copyCString(ClientGooseControlBlock_getDatSet(block)),
            confRev: ClientGooseControlBlock_getConfRev(block),
            needsCommission: ClientGooseControlBlock_getNdsComm(block),
            minTimeMs: ClientGooseControlBlock_getMinTime(block),
            maxTimeMs: ClientGooseControlBlock_getMaxTime(block),
            fixedOffsets: ClientGooseControlBlock_getFixedOffs(block),
            destination: GooseComAddress(
                vlanPriority: phy.vlanPriority,
                vlanID: phy.vlanId,
                appID: phy.appId,
                destinationMAC: MACAddress(bytes: macBytes)
            )
        )
    }

    private static func phyComAddress(_ address: GooseComAddress) -> PhyComAddress {
        var phy = PhyComAddress()
        phy.vlanPriority = address.vlanPriority
        phy.vlanId = address.vlanID
        phy.appId = address.appID
        let bytes = address.destinationMAC.bytes
        withUnsafeMutableBytes(of: &phy.dstAddress) { raw in
            for (index, byte) in bytes.prefix(raw.count).enumerated() {
                raw[index] = byte
            }
        }
        return phy
    }

    private static func copyCString(_ pointer: UnsafePointer<CChar>?) -> String {
        guard let pointer else { return "" }
        return String(cString: pointer)
    }
}
