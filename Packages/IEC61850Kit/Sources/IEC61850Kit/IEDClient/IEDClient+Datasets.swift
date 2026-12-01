// IEDClient+Datasets.swift — dataset directory, reads, writes, and dynamic
// create/delete (F-08, FR-050 – FR-053, FR-025).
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
        let members = LinkedListUtil.strings(list)
        dataSetMemberCache[dataSetReference] = members
        return (members, isDeletable)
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

        if !memberReferences.isEmpty {
            dataSetMemberCache[dataSetReference] = memberReferences
        }
        return DataSetValues(
            reference: dataSetReference,
            memberReferences: memberReferences,
            values: values
        )
    }

    /// Creates a dynamic dataset (FR-053). Persistent references look like
    /// `LD/LN.Name`; association-specific references look like `@Name`.
    public func createDataSet(_ reference: String, members: [String]) async throws {
        if let problem = DataSetReferenceRules.validate(reference) {
            throw IECError.invalidValue(problem)
        }
        guard !members.isEmpty else {
            throw IECError.invalidValue("A dataset needs at least one member.")
        }
        for member in members where FCDAReference.parse(member) == nil {
            throw IECError.invalidValue("Member “\(member)” must look like LD/LN.DO.DA[FC].")
        }
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        LinkedListUtil.withCStringList(members) { list in
            reference.withCString { ref in
                IedConnection_createDataSet(connection, &error, ref, list)
            }
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        dataSetMemberCache[reference] = members
    }

    /// Deletes a dynamic dataset (FR-053). Static datasets are rejected by the server.
    public func deleteDataSet(_ reference: String) async throws {
        if let problem = DataSetReferenceRules.validate(reference) {
            throw IECError.invalidValue(problem)
        }
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let deleted = reference.withCString { ref in
            IedConnection_deleteDataSet(connection, &error, ref)
        }
        dataSetMemberCache[reference] = nil
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        if !deleted {
            throw IECError.objectAccessUnsupported
        }
    }

    /// Writes every member of a dataset. The returned array lines up with the
    /// dataset directory; a nil error means that member was written (FR-052).
    public func writeDataSet(_ reference: String, values: [IECValue]) async throws -> [DataSetMemberResult] {
        let connection = try requireConnection()
        let (members, _) = try await dataSetDirectory(reference)
        guard values.count == members.count else {
            throw IECError.invalidValue(
                "This dataset has \(members.count) members; \(values.count) values were provided."
            )
        }
        let parsed = try members.map { member -> FCDAReference in
            guard let parsed = FCDAReference.parse(member) else {
                throw IECError.invalidValue("Member “\(member)” has no functional constraint.")
            }
            return parsed
        }

        // Update the values the server just returned, then write those
        // elements. Fresh MmsValues from the codec are not what this service
        // expects, and freeing them after the call aborts the process.
        var readError = CIEC61850.IED_ERROR_OK
        let dataSet = reference.withCString { ref in
            IedConnection_readDataSetValues(connection, &readError, ref, nil)
        }
        if readError != CIEC61850.IED_ERROR_OK {
            throw IECError.from(readError)
        }
        guard let dataSet else {
            throw IECError.unexpectedValueReceived
        }
        defer { ClientDataSet_destroy(dataSet) }
        guard let array = ClientDataSet_getValues(dataSet) else {
            throw IECError.unexpectedValueReceived
        }
        let count = Int(MmsValue_getArraySize(array))
        guard count == values.count else {
            throw IECError.invalidValue("The dataset returned \(count) values for \(values.count) members.")
        }
        for (index, pair) in zip(values, parsed).enumerated() {
            let (value, member) = pair
            guard let element = MmsValue_getElement(array, Int32(index)) else {
                throw IECError.unexpectedValueReceived
            }
            var specError = CIEC61850.IED_ERROR_OK
            let spec = member.objectReference.withCString { ref in
                IedConnection_getVariableSpecification(
                    connection, &specError, ref, member.functionalConstraint.cValue
                )
            }
            if specError != CIEC61850.IED_ERROR_OK {
                throw IECError.from(specError)
            }
            try MMSValueCodec.overwrite(element, with: value, spec: spec)
        }

        guard let list = LinkedList_create() else {
            throw IECError.invalidArgument
        }
        defer { LinkedList_destroyStatic(list) }
        for index in 0..<count {
            guard let element = MmsValue_getElement(array, Int32(index)) else { continue }
            LinkedList_add(list, UnsafeMutableRawPointer(element))
        }

        var error = CIEC61850.IED_ERROR_OK
        var accessResults: LinkedList?
        reference.withCString { ref in
            IedConnection_writeDataSetValues(connection, &error, ref, list, &accessResults)
        }
        let codes = LinkedListUtil.dataAccessErrors(accessResults)
        if codes.isEmpty && error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return members.enumerated().map { index, member in
            let memberError: IECError?
            if index < codes.count {
                memberError = IECError.from(dataAccess: codes[index])
            } else if error != CIEC61850.IED_ERROR_OK {
                memberError = IECError.from(error)
            } else {
                memberError = nil
            }
            return DataSetMemberResult(reference: member, error: memberError)
        }
    }

    /// One watch-list cycle. Attributes that belong to a known dataset are
    /// read with a single `readDataSetValues`; the rest are read one by one
    /// (FR-025). Directory lookups are cached on this client.
    public func pollEntries(_ entries: [ReadEntry], dataSetReferences: [String]) async -> PollCycle {
        guard handle.connection != nil else {
            return PollCycle(
                results: entries.map { ReadResult(entry: $0, value: nil, error: .notConnected) },
                dataSetReads: 0,
                individualReads: 0,
                dataSetEntryIndexes: []
            )
        }
        var memberships: [DataSetMembership] = []
        memberships.reserveCapacity(dataSetReferences.count)
        for reference in dataSetReferences {
            let members: [String]
            if let cached = dataSetMemberCache[reference] {
                members = cached
            } else if let fetched = try? await dataSetDirectory(reference).members {
                members = fetched
            } else {
                continue
            }
            memberships.append(DataSetMembership(reference: reference, members: members))
        }

        let plan = DatasetPollPlanner.plan(entries: entries, memberships: memberships)
        var slots: [ReadResult?] = Array(repeating: nil, count: entries.count)
        var dataSetReads = 0
        var dataSetIndexes: [Int] = []

        for group in plan.groups {
            do {
                let values = try readDataSetValueArray(group.dataSetReference)
                dataSetReads += 1
                let members = dataSetMemberCache[group.dataSetReference] ?? []
                for index in group.entryIndexes {
                    let entry = entries[index]
                    guard let memberIndex = members.firstIndex(where: { member in
                        FCDAReference.parse(member)?.matches(entry) == true
                    }), memberIndex < values.count else {
                        continue
                    }
                    let value = values[memberIndex]
                    if case .dataAccessError(let accessError) = value {
                        slots[index] = ReadResult(entry: entry, value: nil, error: .dataAccess(accessError))
                    } else {
                        slots[index] = ReadResult(entry: entry, value: value, error: nil)
                        dataSetIndexes.append(index)
                    }
                }
            } catch {
                dataSetMemberCache[group.dataSetReference] = nil
            }
        }

        var individualReads = 0
        for index in entries.indices where slots[index] == nil {
            slots[index] = readOne(entries[index])
            individualReads += 1
        }
        return PollCycle(
            results: slots.map { $0 ?? ReadResult(entry: entries[0], value: nil, error: .unexpectedValueReceived) },
            dataSetReads: dataSetReads,
            individualReads: individualReads,
            dataSetEntryIndexes: dataSetIndexes.sorted()
        )
    }

    /// Every dataset reference currently visible in the server directory,
    /// as `LD/LN.Name` (FR-050, FR-025). Association-specific `@` datasets
    /// are not part of the directory.
    public func allDataSetReferences() async throws -> [String] {
        var references: [String] = []
        for device in try await logicalDevices() {
            for node in try await logicalNodes(of: device) {
                let logicalNode = "\(device)/\(node)"
                let names = try await dataSets(of: logicalNode)
                references.append(contentsOf: names.map { "\(logicalNode).\($0)" })
            }
        }
        return references
    }

    private func readDataSetValueArray(_ dataSetReference: String) throws -> [IECValue] {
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
        guard let rawValues = ClientDataSet_getValues(dataSet) else { return [] }
        let count = Int(MmsValue_getArraySize(rawValues))
        return (0..<count).map { index in
            MMSValueCodec.decode(MmsValue_getElement(rawValues, Int32(index)))
        }
    }

    private func readOne(_ entry: ReadEntry) -> ReadResult {
        guard let connection = handle.connection else {
            return ReadResult(entry: entry, value: nil, error: .notConnected)
        }
        var error = CIEC61850.IED_ERROR_OK
        var value: IECValue?
        entry.reference.withCString { ref in
            if let raw = IedConnection_readObject(connection, &error, ref, entry.fc.cValue) {
                value = MMSValueCodec.decode(raw)
                MmsValue_delete(raw)
            }
        }
        return ReadResult(
            entry: entry,
            value: error == CIEC61850.IED_ERROR_OK ? value : nil,
            error: error == CIEC61850.IED_ERROR_OK ? nil : IECError.from(error)
        )
    }
}
