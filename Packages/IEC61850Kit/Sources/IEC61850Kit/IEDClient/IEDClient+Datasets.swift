// IEDClient+Datasets.swift — dataset directory and reads (F-08 read scope,
// FR-050, FR-051).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850

/// Member references and values of one dataset read (FR-051).
public struct DataSetValues: Sendable, Hashable {
    public var reference: String
    public var memberReferences: [String]
    public var values: [IECValue]
}

public extension IEDClient {
    /// Lists the FCDA member references of a dataset (FR-050, TC-DS-01).
    func dataSetDirectory(_ dataSetReference: String) async throws -> (members: [String], deletable: Bool) {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        var isDeletable = false
        let list = dataSetReference.withCString { ref in
            IedConnection_getDataSetDirectory(connection, &error, ref, &isDeletable)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return (LinkedListUtil.strings(list), isDeletable)
    }

    /// Reads all dataset values in one request (FR-051, TC-DS-02).
    func dataSetValues(_ dataSetReference: String) async throws -> DataSetValues {
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK

        let dataSet = dataSetReference.withCString { ref in
            IedConnection_readDataSetValues(connection, &error, ref, nil)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        guard let dataSet else {
            throw IECError.unexpectedValueReceived
        }
        defer { ClientDataSet_destroy(dataSet) }

        var values: [IECValue] = []
        var memberReferences: [String] = []

        if let rawValues = ClientDataSet_getValues(dataSet) {
            let count = Int(MmsValue_getArraySize(rawValues))
            for index in 0..<count {
                values.append(MMSValueCodec.decode(MmsValue_getElement(rawValues, Int32(index))))
            }
            // The values array itself is owned by the ClientDataSet; decode
            // copies everything, so no free needed here.
        }

        // Member references from the dataset directory (one extra request).
        var dirError = CIEC61850.IED_ERROR_OK
        var isDeletable = false
        let list = dataSetReference.withCString { ref in
            IedConnection_getDataSetDirectory(connection, &dirError, ref, &isDeletable)
        }
        if dirError == CIEC61850.IED_ERROR_OK {
            memberReferences = LinkedListUtil.strings(list)
        }

        return DataSetValues(
            reference: dataSetReference,
            memberReferences: memberReferences,
            values: values
        )
    }
}
