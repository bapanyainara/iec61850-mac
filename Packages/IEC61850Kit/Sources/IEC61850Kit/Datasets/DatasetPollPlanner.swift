// DatasetPollPlanner.swift — group watched attributes into dataset reads
// (FR-025). Pure value logic: no C calls, so the grouping can be tested
// without an IED.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

/// One FCDA as libiec61850 prints it: `LD/LN.DO.DA[FC]`.
public struct FCDAReference: Sendable, Hashable {
    public var objectReference: String
    public var functionalConstraint: FunctionalConstraint

    public init(objectReference: String, functionalConstraint: FunctionalConstraint) {
        self.objectReference = objectReference
        self.functionalConstraint = functionalConstraint
    }

    /// Parses a dataset member. Returns nil when the `[FC]` suffix is missing
    /// or unknown.
    public static func parse(_ member: String) -> FCDAReference? {
        guard let open = member.lastIndex(of: "["), member.hasSuffix("]"), open > member.startIndex else {
            return nil
        }
        let fcStart = member.index(after: open)
        let fcEnd = member.index(before: member.endIndex)
        guard fcStart < fcEnd else { return nil }
        let fcText = String(member[fcStart..<fcEnd])
        guard let fc = FunctionalConstraint(rawValue: fcText) else { return nil }
        let object = String(member[..<open])
        guard !object.isEmpty else { return nil }
        return FCDAReference(objectReference: object, functionalConstraint: fc)
    }

    public var memberText: String {
        "\(objectReference)[\(functionalConstraint.rawValue)]"
    }

    public func matches(_ entry: ReadEntry) -> Bool {
        entry.reference == objectReference && entry.fc == functionalConstraint
    }
}

/// Dataset reference plus the FCDA member strings returned by the server.
public struct DataSetMembership: Sendable, Hashable {
    public var reference: String
    public var members: [String]

    public init(reference: String, members: [String]) {
        self.reference = reference
        self.members = members
    }
}

/// How one poll cycle should be split (FR-025).
public struct PollPlan: Sendable, Hashable {
    public struct Group: Sendable, Hashable {
        public var dataSetReference: String
        public var entryIndexes: [Int]

        public init(dataSetReference: String, entryIndexes: [Int]) {
            self.dataSetReference = dataSetReference
            self.entryIndexes = entryIndexes
        }
    }

    public var groups: [Group]
    public var individualIndexes: [Int]

    public init(groups: [Group], individualIndexes: [Int]) {
        self.groups = groups
        self.individualIndexes = individualIndexes
    }
}

/// Outcome of one watch-list poll cycle (FR-025, TC-RW-09).
public struct PollCycle: Sendable {
    public var results: [ReadResult]
    /// How many `readDataSetValues` calls this cycle performed.
    public var dataSetReads: Int
    /// How many single-attribute reads this cycle performed.
    public var individualReads: Int
    /// Indexes into `results` whose value came from a dataset read.
    public var dataSetEntryIndexes: [Int]

    public init(
        results: [ReadResult],
        dataSetReads: Int,
        individualReads: Int,
        dataSetEntryIndexes: [Int]
    ) {
        self.results = results
        self.dataSetReads = dataSetReads
        self.individualReads = individualReads
        self.dataSetEntryIndexes = dataSetEntryIndexes
    }
}

/// Per-member result of a dataset write (FR-052). `error == nil` means the
/// server accepted that member.
public struct DataSetMemberResult: Sendable, Hashable {
    public var reference: String
    public var error: IECError?

    public init(reference: String, error: IECError?) {
        self.reference = reference
        self.error = error
    }

    public var succeeded: Bool { error == nil }
}

public enum DatasetPollPlanner {
    /// Assigns each entry to at most one dataset. Datasets that cover more
    /// still-unassigned entries win; ties break by reference so the plan is
    /// stable. Entries that match nothing stay individual reads.
    public static func plan(entries: [ReadEntry], memberships: [DataSetMembership]) -> PollPlan {
        var uncovered = Set(entries.indices)
        let parsed: [(reference: String, members: [FCDAReference])] = memberships.map { membership in
            (membership.reference, membership.members.compactMap(FCDAReference.parse))
        }
        var groups: [PollPlan.Group] = []
        while !uncovered.isEmpty {
            let ranked = parsed.compactMap { dataset -> (String, [Int])? in
                let indexes = entries.indices.filter { index in
                    uncovered.contains(index) && dataset.members.contains { $0.matches(entries[index]) }
                }
                guard !indexes.isEmpty else { return nil }
                return (dataset.reference, indexes)
            }
            guard let best = ranked.sorted(by: { lhs, rhs in
                if lhs.1.count != rhs.1.count { return lhs.1.count > rhs.1.count }
                return lhs.0 < rhs.0
            }).first else {
                break
            }
            let taken = best.1.sorted()
            taken.forEach { uncovered.remove($0) }
            groups.append(PollPlan.Group(dataSetReference: best.0, entryIndexes: taken))
        }
        return PollPlan(groups: groups, individualIndexes: uncovered.sorted())
    }
}

public enum DataSetReferenceRules {
    /// Persistent references are `LD/LN.Name` (the name libiec61850 accepts;
    /// the MMS form is `LD/LN$Name`). Association-specific references are
    /// `@Name` (FR-053). Returns a human-readable problem, or nil.
    public static func validate(_ reference: String) -> String? {
        if reference.hasPrefix("@") {
            let name = String(reference.dropFirst())
            if name.isEmpty || name.contains(where: { "/.$[]".contains($0) }) {
                return "An association-specific dataset is @Name, with no dots or slashes."
            }
            if name.count > 32 {
                return "Dataset name must be 32 characters or fewer."
            }
            return nil
        }
        guard let slash = reference.firstIndex(of: "/") else {
            return "A persistent dataset reference looks like LD/LN.Name."
        }
        let logicalDevice = reference[..<slash]
        let rest = reference[reference.index(after: slash)...]
        guard !logicalDevice.isEmpty, let dot = rest.firstIndex(of: ".") else {
            return "A persistent dataset reference looks like LD/LN.Name."
        }
        let logicalNode = rest[..<dot]
        let name = rest[rest.index(after: dot)...]
        if logicalNode.isEmpty || name.isEmpty || name.contains(".") || name.contains("/") || name.contains("$") {
            return "A persistent dataset reference looks like LD/LN.Name."
        }
        // libiec61850 rejects the define when "LN.Name" is longer than 32.
        if rest.count > 32 {
            return "The logical node and dataset name together must be 32 characters or fewer."
        }
        return nil
    }
}
