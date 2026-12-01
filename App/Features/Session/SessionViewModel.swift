// SessionViewModel.swift — one IED session: owns the IEDClient actor, the
// connection state, the activity log, the lazy browser tree and the watch
// list (SAD §3: view models are @MainActor and never touch C).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Observation
import IEC61850Kit

/// Where a watched value came from (watch table source dot, FR-044).
public enum ValueSource: Sendable, Hashable {
    case poll
    case report
}

/// One lazily-expanded node of the IED model tree (FR-011).
@MainActor
@Observable
public final class BrowserNode: Identifiable {
    public let id: String
    public let name: String
    public let reference: String
    public let kind: ModelNode.Kind
    public var functionalConstraint: FunctionalConstraint?
    public var mmsType: MMSType?
    public var children: [BrowserNode]?
    public var isLoading = false
    public var loadFailedMessage: String?
    public var value: IECValue?
    public var quality: QualityValue?
    public var timestamp: IECTimestamp?
    public var lastReadError: String?
    public var isExpanded = false

    public init(model: ModelNode) {
        self.id = model.id
        self.name = model.name
        self.reference = model.reference
        self.kind = model.kind
        self.functionalConstraint = model.functionalConstraint
        self.mmsType = model.mmsType
    }
}

/// One pinned attribute in the watch list (FR-024).
@MainActor
@Observable
public final class WatchEntry: Identifiable {
    public let id = UUID()
    public var reference: String
    public var functionalConstraint: FunctionalConstraint
    /// Display name (e.g. "SPCSO1.stVal").
    public var name: String
    /// Polling interval in seconds (0.1 … 60, default 1; FR-024).
    public var interval: Double = 1.0
    public var value: IECValue?
    public var quality: QualityValue?
    public var timestamp: IECTimestamp?
    public var lastSuccess: Date?
    public var lastError: String?
    public var isStale = false
    public var source: ValueSource = .poll
    /// True when the latest successful poll came from a dataset read (FR-025).
    public var polledAsDataSet = false

    public init(reference: String, functionalConstraint: FunctionalConstraint, name: String) {
        self.reference = reference
        self.functionalConstraint = functionalConstraint
        self.name = name
    }
}

/// View model for one connected IED session.
@MainActor
@Observable
public final class SessionViewModel {
    public let profile: ConnectionProfile
    public let activity: ActivityLog

    public private(set) var client: IEDClient?
    public private(set) var state: ConnectionState = .closed
    public private(set) var connectionError: String?
    public private(set) var browserRoots: [BrowserNode] = []
    public private(set) var watchEntries: [WatchEntry] = []
    public var isPolling = true
    /// When set, attributes that share a dataset are read with one dataset
    /// request per cycle (FR-025).
    public var pollAsDataSet = false
    /// Dataset references used by the current poll-as-dataset plan.
    private var pollDataSetReferences: [String] = []
    /// Association-specific datasets created in this session (`@Name`).
    /// They do not appear in the server directory.
    private var associationDataSetReferences: [String] = []
    /// Labels from a loaded SCL file (FR-096). Nil until the user chooses "Use for labels in session".
    public var sclLabels: SCLLabelIndex?

    /// Open report subscriptions keyed by RCB reference (FR-043).
    public private(set) var reportEvents: [String: [ReportEvent]] = [:]

    private var stateTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var tlsTask: Task<Void, Never>?
    private var serverName = "IED"

    public init(profile: ConnectionProfile, activity: ActivityLog) {
        self.profile = profile
        self.activity = activity
    }

    // MARK: - Association (FR-004, FR-005)

    public func connect() async {
        connectionError = nil
        let client = IEDClient(profile: profile)
        self.client = client
        state = .connecting

        stateTask?.cancel()
        stateTask = Task { [weak self] in
            guard let self else { return }
            for await newState in client.stateUpdates {
                self.state = newState
                if newState == .lost {
                    self.activity.record(
                        level: .warning, service: "connection",
                        message: "connection lost to \(self.profile.endpointDescription)"
                    )
                }
            }
        }
        tlsTask?.cancel()
        tlsTask = Task { [weak self] in
            for await event in client.tlsEvents {
                guard let self else { return }
                let level: ActivityEntry.Level
                switch event.severity {
                case .info: level = .info
                case .warning: level = .warning
                case .alarm: level = .error
                }
                self.activity.record(level: level, service: "tls", message: event.message)
            }
        }
        if profile.tls.enabled && !profile.tls.chainValidation {
            activity.record(
                level: .warning, service: "tls",
                message: "Certificate chain validation is off"
            )
        }

        do {
            try await client.connect()
            activity.record(
                level: .success, service: "connect",
                message: "connected to \(profile.endpointDescription)"
            )
            if pollAsDataSet {
                await refreshPollDataSets()
            }
            await loadRoots()
        } catch let error as IECError {
            connectionError = error.description
            state = .closed
            activity.record(level: .error, service: "connect", message: error.description)
        } catch {
            connectionError = error.localizedDescription
            state = .closed
            activity.record(level: .error, service: "connect", message: error.localizedDescription)
        }
    }

    public func disconnect() async {
        guard let client else { return }
        activity.record(level: .info, service: "disconnect", message: "releasing association")
        stateTask?.cancel()
        stateTask = nil
        tlsTask?.cancel()
        tlsTask = nil
        await client.release()
        self.client = nil
        state = .closed
        browserRoots = []
        reportEvents = [:]
    }

    public func abort() async {
        guard let client else { return }
        stateTask?.cancel()
        await client.abort()
        self.client = nil
        state = .closed
    }

    // MARK: - Measured operations (FR-116)

    /// Runs a Kit call, logs it with duration, and maps errors.
    func perform<T: Sendable>(
        _ service: String,
        reference: String? = nil,
        _ body: () async throws -> T
    ) async throws -> T {
        let start = ContinuousClock.now
        do {
            let result = try await body()
            let duration = Double((ContinuousClock.now - start).components.seconds) * 1000
            activity.record(
                level: .success, service: service, objectReference: reference,
                message: "ok", durationMs: duration
            )
            return result
        } catch let error as IECError {
            let duration = Double((ContinuousClock.now - start).components.seconds) * 1000
            activity.record(
                level: .error, service: service, objectReference: reference,
                message: error.description, durationMs: duration
            )
            throw error
        }
    }

    // MARK: - Browser (FR-010 – FR-013)

    private func loadRoots() async {
        guard let client else { return }
        do {
            let devices = try await perform("directory", reference: "server") {
                try await client.logicalDevices()
            }
            browserRoots = devices.map { name in
                BrowserNode(model: ModelNode(
                    name: name, reference: name, kind: .logicalDevice
                ))
            }
        } catch {
            activity.record(level: .error, service: "directory", message: "failed to list logical devices")
        }
    }

    /// Lazily loads the children of a node when first expanded (FR-011).
    public func expand(_ node: BrowserNode) async {
        guard let client else { return }
        if node.children != nil { return }
        node.isLoading = true
        defer { node.isLoading = false }

        do {
            switch node.kind {
            case .logicalDevice:
                let names = try await perform("directory", reference: node.reference) {
                    try await client.logicalNodes(of: node.reference)
                }
                node.children = names.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + "/" + name,
                        kind: .logicalNode
                    ))
                }
            case .logicalNode:
                var children: [BrowserNode] = []
                let dataObjects = try await perform("directory", reference: node.reference) {
                    try await client.dataObjects(of: node.reference)
                }
                children += dataObjects.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + "." + name,
                        kind: .dataObject
                    ))
                }
                let dataSets = (try? await client.dataSets(of: node.reference)) ?? []
                children += dataSets.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + "." + name,
                        kind: .dataSet
                    ))
                }
                let urcbs = (try? await client.urcbs(of: node.reference)) ?? []
                children += urcbs.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + ".RP." + name,
                        kind: .unbufferedRCB
                    ))
                }
                let brcbs = (try? await client.brcbs(of: node.reference)) ?? []
                children += brcbs.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + ".BR." + name,
                        kind: .bufferedRCB
                    ))
                }
                let goCBs = (try? await client.gooseControlBlocks(of: node.reference)) ?? []
                children += goCBs.map { name in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + "." + name,
                        kind: .goCB
                    ))
                }
                node.children = children
            case .dataObject:
                let attributes = try await perform("directory", reference: node.reference) {
                    try await client.dataAttributesWithFC(of: node.reference)
                }
                node.children = attributes.map { name, fc in
                    BrowserNode(model: ModelNode(
                        name: name,
                        reference: node.reference + "." + name,
                        kind: .dataAttribute,
                        functionalConstraint: fc
                    ))
                }
            default:
                break
            }
        } catch let error as IECError {
            node.loadFailedMessage = error.description
        } catch {
            node.loadFailedMessage = error.localizedDescription
        }
    }

    // MARK: - Read (FR-020, FR-021)

    /// Reads the value of a data attribute, trying sibling q/t for the
    /// Value/Quality/Timestamp columns (FR-020, FR-021).
    public func read(_ node: BrowserNode) async {
        guard let client, let fc = node.functionalConstraint else { return }
        node.lastReadError = nil
        do {
            let value = try await perform("read", reference: node.reference) {
                try await client.read(node.reference, fc: fc)
            }
            node.value = value
            node.mmsType = (try? await client.mmsType(of: node.reference, fc: fc)) ?? node.mmsType
            // Sibling q / t share the parent reference.
            if node.kind == .dataAttribute {
                let parent = node.reference.components(separatedBy: ".").dropLast().joined(separator: ".")
                if let qualityValue = try? await client.read(parent + ".q", fc: fc) {
                    if case .quality(let q) = qualityValue { node.quality = q }
                }
                if let timeValue = try? await client.read(parent + ".t", fc: fc) {
                    if case .utcTime(let t) = timeValue { node.timestamp = t }
                }
            }
        } catch let error as IECError {
            node.lastReadError = error.description
            node.value = nil
        } catch {
            node.lastReadError = error.localizedDescription
        }
    }

    /// Read + decode into typed display (used by the inspector).
    public func readValue(_ reference: String, fc: FunctionalConstraint) async -> Result<IECValue, IECError> {
        guard let client else { return .failure(.notConnected) }
        do {
            let value = try await perform("read", reference: reference) {
                try await client.read(reference, fc: fc)
            }
            return .success(value)
        } catch let error as IECError {
            return .failure(error)
        } catch {
            return .failure(.invalidArgument)
        }
    }

    // MARK: - Write (FR-022, FR-023)

    public func write(_ reference: String, fc: FunctionalConstraint, value: IECValue) async throws {
        guard let client else { throw IECError.notConnected }
        try await perform("write", reference: reference) {
            try await client.write(reference, fc: fc, value: value)
        }
    }

    // MARK: - Watch list (FR-024, FR-025, FR-026)

    public func addToWatch(_ reference: String, fc: FunctionalConstraint, name: String? = nil) {
        guard !watchEntries.contains(where: { $0.reference == reference && $0.functionalConstraint == fc }) else {
            return
        }
        let shortName = name ?? reference.components(separatedBy: "/").last ?? reference
        watchEntries.append(WatchEntry(
            reference: reference, functionalConstraint: fc, name: shortName
        ))
        activity.record(level: .info, service: "watch.add", objectReference: reference, message: "added")
    }

    public func removeFromWatch(_ entry: WatchEntry) {
        watchEntries.removeAll { $0.id == entry.id }
    }

    public func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, self.isPolling, let client = self.client else { continue }
                await self.pollOnce(client: client)
            }
        }
    }

    public func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func pollOnce(client: IEDClient) async {
        let now = Date()
        let due = watchEntries.filter { entry in
            entry.lastSuccess.map { now.timeIntervalSince($0) >= entry.interval } ?? true
        }
        guard !due.isEmpty else { return }

        let dueEntries = due.map {
            ReadEntry(reference: $0.reference, fc: $0.functionalConstraint)
        }
        let results: [ReadResult]
        let dataSetIndexes: Set<Int>
        if pollAsDataSet, !pollDataSetReferences.isEmpty {
            let cycle = await client.pollEntries(dueEntries, dataSetReferences: pollDataSetReferences)
            results = cycle.results
            dataSetIndexes = Set(cycle.dataSetEntryIndexes)
        } else {
            results = await client.readBatch(dueEntries)
            dataSetIndexes = []
        }

        for (offset, (entry, result)) in zip(due, results).enumerated() {
            entry.polledAsDataSet = dataSetIndexes.contains(offset)
            if let error = result.error {
                entry.lastError = error.description
            } else {
                entry.value = result.value
                entry.lastError = nil
                entry.lastSuccess = now
                entry.source = .poll
                entry.isStale = false
            }
            // Stale when no successful read within 3 × interval (FR-026).
            entry.isStale = StaleDetector.isStale(
                lastSuccess: entry.lastSuccess, interval: entry.interval, now: now
            )
        }
    }

    /// Feeds report member values into matching watch entries (FR-044).
    public func applyReport(_ report: ReportEvent) {
        let byReference = Dictionary(
            uniqueKeysWithValues: report.members.compactMap { member -> (String, IECValue)? in
                guard let reference = member.dataReference else { return nil }
                return (reference, member.value)
            }
        )
        for entry in watchEntries {
            if let value = byReference[entry.reference] {
                entry.value = value
                entry.source = .report
                entry.lastSuccess = Date()
                entry.isStale = false
            }
        }
    }

    // MARK: - Reports (FR-042 – FR-044)

    public func subscribe(rcbReference: String) async {
        guard let client else { return }
        do {
            let stream = try await perform("report.subscribe", reference: rcbReference) {
                try await client.subscribeReports(rcbReference: rcbReference)
            }
            reportEvents[rcbReference] = []
            let listener = Task { [weak self] in
                for await event in stream {
                    guard let self else { return }
                    self.reportEvents[rcbReference, default: []].insert(event, at: 0)
                    if self.reportEvents[rcbReference, default: []].count > 200 {
                        self.reportEvents[rcbReference]?.removeLast()
                    }
                    self.applyReport(event)
                }
            }
            reportListeners[rcbReference] = listener
        } catch let error as IECError {
            activity.record(level: .error, service: "report.subscribe", objectReference: rcbReference, message: error.description)
        } catch {
            activity.record(level: .error, service: "report.subscribe", objectReference: rcbReference, message: error.localizedDescription)
        }
    }

    public func unsubscribe(rcbReference: String) {
        reportListeners[rcbReference]?.cancel()
        reportListeners[rcbReference] = nil
        reportEvents[rcbReference] = nil
        Task {
            await client?.unsubscribeReports(rcbReference: rcbReference)
        }
    }

    private var reportListeners: [String: Task<Void, Never>] = [:]
}

// MARK: - Control & report passthroughs (used by Control/Reports/Datasets views)

public extension SessionViewModel {
    /// Creates a control session for a controllable object (FR-030).
    func control(_ reference: String) async throws -> ControlObject {
        guard let client else { throw IECError.notConnected }
        return try await perform("control", reference: reference) {
            try await client.control(reference)
        }
    }

    func rcbValues(_ reference: String) async throws -> RCBSettings {
        guard let client else { throw IECError.notConnected }
        return try await perform("report.read", reference: reference) {
            try await client.rcbValues(reference)
        }
    }

    func apply(_ settings: RCBSettings, mask: RCBMask) async throws {
        guard let client else { throw IECError.notConnected }
        try await perform("report.write", reference: settings.reference) {
            try await client.apply(settings, mask: mask)
        }
    }

    func triggerGI(_ reference: String) async throws {
        guard let client else { throw IECError.notConnected }
        try await perform("report.gi", reference: reference) {
            try await client.triggerGI(reference)
        }
    }

    func dataSetValues(_ reference: String) async throws -> DataSetValues {
        guard let client else { throw IECError.notConnected }
        return try await perform("dataset.read", reference: reference) {
            try await client.dataSetValues(reference)
        }
    }

    func dataSetDirectory(_ reference: String) async throws -> (members: [String], deletable: Bool) {
        guard let client else { throw IECError.notConnected }
        return try await perform("dataset.directory", reference: reference) {
            try await client.dataSetDirectory(reference)
        }
    }

    func createDataSet(_ reference: String, members: [String]) async throws {
        guard let client else { throw IECError.notConnected }
        try await perform("dataset.create", reference: reference) {
            try await client.createDataSet(reference, members: members)
        }
        if reference.hasPrefix("@") {
            associationDataSetReferences.append(reference)
        }
        await refreshPollDataSets()
    }

    func deleteDataSet(_ reference: String) async throws {
        guard let client else { throw IECError.notConnected }
        try await perform("dataset.delete", reference: reference) {
            try await client.deleteDataSet(reference)
        }
        associationDataSetReferences.removeAll { $0 == reference }
        await refreshPollDataSets()
    }

    func writeDataSet(_ reference: String, values: [IECValue]) async throws -> [DataSetMemberResult] {
        guard let client else { throw IECError.notConnected }
        return try await perform("dataset.write", reference: reference) {
            try await client.writeDataSet(reference, values: values)
        }
    }

    /// Reloads the dataset references used by "Poll as dataset" (FR-025).
    func refreshPollDataSets() async {
        guard let client else {
            pollDataSetReferences = associationDataSetReferences
            return
        }
        let discovered = (try? await client.allDataSetReferences()) ?? []
        var seen = Set<String>()
        pollDataSetReferences = (discovered + associationDataSetReferences).filter { seen.insert($0).inserted }
    }

    func setPollAsDataSet(_ enabled: Bool) {
        pollAsDataSet = enabled
        guard enabled else { return }
        Task { await refreshPollDataSets() }
    }
}
