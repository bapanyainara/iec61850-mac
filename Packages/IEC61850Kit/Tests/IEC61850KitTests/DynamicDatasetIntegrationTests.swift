// DynamicDatasetIntegrationTests.swift — TC-DS-03, TC-DS-04 and TC-RW-09
// against server_example_basic_io (dynamic datasets are enabled there).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("Dynamic datasets (FR-052, FR-053, FR-025)")
struct DynamicDatasetIntegrationTests {
    private let vendor = "simpleIOGenericIO/GGIO1.NamPlt.vendor"
    private let stVal = "simpleIOGenericIO/GGIO1.SPCSO1.stVal"
    private let urcb = "simpleIOGenericIO/LLN0.RP.EventsRCB01"
    private let events = "simpleIOGenericIO/LLN0.Events"

    private func connect() async throws -> IEDClient {
        let endpoint = try TestIEDs.basic()
        let client = IEDClient(profile: .init(
            name: "ds-dyn", host: endpoint.host, port: endpoint.port,
            requestTimeoutMs: 5_000
        ))
        try await client.connect()
        return client
    }

    private func withClient(_ body: (IEDClient) async throws -> Void) async throws {
        await basicServerLock.acquire()
        let client = try await connect()
        do {
            try await body(client)
            await client.release()
            await basicServerLock.release()
        } catch {
            await client.release()
            await basicServerLock.release()
            throw error
        }
    }

    @Test("TC-DS-03 write dataset values: writable member updates, the other reports an error")
    func writeValues() async throws {
        try await withClient { client in
            let original = try await client.read(vendor, fc: .dc)
            let replacement = try replacement(for: original)
            let suffix = String(UUID().uuidString.prefix(4))
            let reference = "simpleIOGenericIO/LLN0.KjWr\(suffix)"
            let members = ["\(vendor)[DC]", "\(stVal)[ST]"]
            fputs("TC-DS-03 create \(reference)\n", stderr)
            fflush(stderr)
            try await client.createDataSet(reference, members: members)
            fputs("TC-DS-03 write\n", stderr)
            fflush(stderr)
            do {
                let results = try await client.writeDataSet(reference, values: [replacement, .boolean(true)])
                #expect(results.count == 2)
                #expect(results[0].succeeded, "vendor write: \(String(describing: results[0].error))")
                #expect(results[1].error != nil, "stVal must be rejected per member")
                let readBack = try await client.read(vendor, fc: .dc)
                #expect(readBack == replacement)
                try await client.write(vendor, fc: .dc, value: original)
                try await client.deleteDataSet(reference)
            } catch {
                try? await client.write(vendor, fc: .dc, value: original)
                try? await client.deleteDataSet(reference)
                throw error
            }
        }
    }

    @Test("TC-DS-04 create persistent and association-specific datasets, use one from a URCB, delete both")
    func createDeleteAndUse() async throws {
        try await withClient { client in
            let suffix = String(UUID().uuidString.prefix(4))
            let persistent = "simpleIOGenericIO/LLN0.KjDs\(suffix)"
            let association = "@Kj\(suffix)"
            let (eventMembers, _) = try await client.dataSetDirectory(events)
            let sample = Array(eventMembers.prefix(2))
            #expect(sample.count == 2, "Events dataset must have members to copy")

            let before = try await client.rcbValues(urcb)
            fputs("TC-DS-04 create \(persistent)\n", stderr)
            fflush(stderr)
            try await client.createDataSet(persistent, members: sample)
            fputs("TC-DS-04 create \(association)\n", stderr)
            fflush(stderr)
            try await client.createDataSet(association, members: sample)
            do {
                let (persistentMembers, persistentDeletable) = try await client.dataSetDirectory(persistent)
                #expect(persistentDeletable)
                #expect(persistentMembers.count == sample.count)
                let (associationMembers, associationDeletable) = try await client.dataSetDirectory(association)
                #expect(associationDeletable)
                #expect(associationMembers.count == sample.count)

                var reserved = before
                reserved.resv = true
                reserved.rptEna = false
                try await client.apply(reserved, mask: [.resv, .rptEna])
                try await assign(client, dataset: persistent, like: before.dataSetReference, onto: reserved)
                let readBack = try await client.rcbValues(urcb)
                #expect(
                    readBack.dataSetReference?.contains("KjDs\(suffix)") == true,
                    "URCB DatSet is \(String(describing: readBack.dataSetReference))"
                )
                var enabled = reserved
                enabled.rptEna = true
                enabled.dataSetReference = readBack.dataSetReference
                try await client.apply(enabled, mask: [.rptEna])
                enabled.rptEna = false
                try await client.apply(enabled, mask: [.rptEna])

                try await assign(client, dataset: association, like: before.dataSetReference, onto: reserved)
                let associationRead = try await client.rcbValues(urcb)
                #expect(
                    associationRead.dataSetReference?.contains("Kj\(suffix)") == true,
                    "URCB DatSet is \(String(describing: associationRead.dataSetReference))"
                )

                try await restore(client, to: before)
                try await client.deleteDataSet(persistent)
                try await client.deleteDataSet(association)
                await #expect(throws: IECError.self) {
                    _ = try await client.dataSetDirectory(persistent)
                }
                await #expect(throws: IECError.self) {
                    _ = try await client.dataSetDirectory(association)
                }
            } catch {
                try? await restore(client, to: before)
                try? await client.deleteDataSet(persistent)
                try? await client.deleteDataSet(association)
                throw error
            }
        }
    }

    @Test("TC-RW-09 poll as dataset: one dataset read covers the Events members")
    func pollAsDataset() async throws {
        try await withClient { client in
            let (members, _) = try await client.dataSetDirectory(events)
            let entries = members.compactMap { member -> ReadEntry? in
                guard let parsed = FCDAReference.parse(member) else { return nil }
                return ReadEntry(reference: parsed.objectReference, fc: parsed.functionalConstraint)
            }
            #expect(entries.count == members.count, "every Events member must parse: \(members)")
            let cycle = await client.pollEntries(entries, dataSetReferences: [events])
            #expect(cycle.dataSetReads == 1)
            #expect(cycle.individualReads == 0)
            #expect(cycle.results.count == entries.count)
            for result in cycle.results {
                #expect(result.error == nil, "\(result.entry.reference): \(String(describing: result.error))")
                #expect(result.value != nil)
            }
            let again = await client.pollEntries(entries, dataSetReferences: [events])
            #expect(again.dataSetReads == 1)
            #expect(again.individualReads == 0)
        }
    }

    private func replacement(for original: IECValue) throws -> IECValue {
        switch original {
        case .visibleString(let text):
            return .visibleString(text == "Kujang" ? "Kujang2" : "Kujang")
        case .mmsString(let text):
            return .mmsString(text == "Kujang" ? "Kujang2" : "Kujang")
        default:
            throw TestFailure("NamPlt.vendor is \(original), expected a string")
        }
    }

    /// The server may store DatSet as `LD/LN$Name` or `LD/LN.Name`. Try the
    /// form that matches the RCB's current reference first.
    private func assign(
        _ client: IEDClient,
        dataset: String,
        like current: String?,
        onto settings: RCBSettings
    ) async throws {
        var forms = [dataset]
        if !dataset.hasPrefix("@"),
           let slash = dataset.firstIndex(of: "/"),
           let dot = dataset[dataset.index(after: slash)...].firstIndex(of: ".") {
            var mms = dataset
            mms.replaceSubrange(dot...dot, with: "$")
            forms.append(mms)
        }
        if let current, current.contains("$") {
            forms.reverse()
        }
        var last: Error = TestFailure("could not assign \(dataset)")
        for form in forms {
            var updated = settings
            updated.dataSetReference = form
            do {
                try await client.apply(updated, mask: [.dataSet])
                return
            } catch {
                last = error
            }
        }
        throw last
    }

    private func restore(_ client: IEDClient, to before: RCBSettings) async throws {
        var restored = before
        restored.rptEna = false
        restored.resv = false
        try await client.apply(restored, mask: [.rptEna, .dataSet, .resv])
    }
}
