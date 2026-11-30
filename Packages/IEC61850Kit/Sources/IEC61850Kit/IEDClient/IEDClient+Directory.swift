// IEDClient+Directory.swift — lazy model discovery (FR-010 – FR-014).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850

public extension IEDClient {
    /// Lists the server's logical devices (FR-010, TC-BRW-01).
    func logicalDevices() async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = IedConnection_getLogicalDeviceList(connection, &error)
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }

    /// Lists the logical nodes of a logical device.
    func logicalNodes(of logicalDevice: String) async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = logicalDevice.withCString { ref in
            IedConnection_getLogicalDeviceDirectory(connection, &error, ref)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }

    /// Lists the data objects of a logical node (ACSI_CLASS_DATA_OBJECT).
    func dataObjects(of lnReference: String) async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = lnReference.withCString { ref in
            IedConnection_getLogicalNodeDirectory(connection, &error, ref, CIEC61850.ACSI_CLASS_DATA_OBJECT)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }

    /// Lists datasets of a logical node (FR-014).
    func dataSets(of lnReference: String) async throws -> [String] {
        try await lnDirectory(lnReference, acsiClass: CIEC61850.ACSI_CLASS_DATA_SET)
    }

    /// Lists unbuffered RCBs of a logical node (FR-040).
    func urcbs(of lnReference: String) async throws -> [String] {
        try await lnDirectory(lnReference, acsiClass: CIEC61850.ACSI_CLASS_URCB)
    }

    /// Lists buffered RCBs of a logical node (FR-040).
    func brcbs(of lnReference: String) async throws -> [String] {
        try await lnDirectory(lnReference, acsiClass: CIEC61850.ACSI_CLASS_BRCB)
    }

    private func lnDirectory(_ lnReference: String, acsiClass: ACSIClass) async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = lnReference.withCString { ref in
            IedConnection_getLogicalNodeDirectory(connection, &error, ref, acsiClass)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list)
    }

    /// Lists the data attributes (and sub-DOs) of a data object with FC info
    /// (FR-011, FR-012). The returned names are plain attribute names.
    func dataAttributes(of doReference: String) async throws -> [String] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = doReference.withCString { ref in
            IedConnection_getDataDirectoryFC(connection, &error, ref)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        // Names arrive as "name[FC]" (e.g. "stVal[ST]"); split them.
        return LinkedListUtil.strings(list).map { name in
            if let open = name.firstIndex(of: "["), name.hasSuffix("]") {
                return String(name[..<open])
            }
            return name
        }
    }

    /// Lists the data attributes of a data object together with their
    /// functional constraints (FR-012).
    func dataAttributesWithFC(of doReference: String) async throws -> [(name: String, fc: FunctionalConstraint?)] {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let list = doReference.withCString { ref in
            IedConnection_getDataDirectoryFC(connection, &error, ref)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return LinkedListUtil.strings(list).map { name in
            if let open = name.firstIndex(of: "["), name.hasSuffix("]") {
                let bare = String(name[..<open])
                let fcText = String(name[name.index(after: open)..<name.index(before: name.endIndex)])
                return (bare, FunctionalConstraint(rawValue: fcText))
            }
            return (name, nil)
        }
    }
}
