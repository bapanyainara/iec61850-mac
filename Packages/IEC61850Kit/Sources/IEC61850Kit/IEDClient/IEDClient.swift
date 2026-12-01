// IEDClient.swift — one actor per MMS connection, running on its own serial
// executor (ADR-002). All libiec61850 calls are confined to the executor;
// C handles never escape; every allocated C object is freed.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim
import Foundation

/// Owns the raw IedConnection handle plus the ACSE auth parameter (which the
/// connection parameters reference by pointer, so it must outlive the
/// connection). Pointers are only mutated on the actor's executor; deinit
/// (which runs when the actor is released and no task is executing) destroys
/// the C objects as a last-resort cleanup.
final class ConnectionHandle: @unchecked Sendable {
    nonisolated(unsafe) var connection: OpaquePointer?
    nonisolated(unsafe) var acseAuthParameter: AcseAuthenticationParameter?

    init(_ connection: OpaquePointer?) {
        self.connection = connection
    }

    deinit {
        if let connection {
            IedConnection_destroy(connection)
        }
        if let auth = acseAuthParameter {
            AcseAuthenticationParameter_destroy(auth)
        }
    }
}

/// Async/await client for one IEC 61850 IED (MMS client; SAD §4.2).
public actor IEDClient {
    public nonisolated let executor: ConnectionExecutor
    public nonisolated let profile: ConnectionProfile

    let handle: ConnectionHandle
    private let stateBox: ConnectionStateBox

    /// Set of enabled report control blocks that this client enabled and
    /// should disable again on disconnect (FR-045).
    var enabledRCBs: Set<String> = []

    /// Active report subscriptions keyed by RCB reference.
    var reportSubscriptions: [String: ReportSubscription] = [:]

    /// Active control objects keyed by object reference.
    var controlObjects: [String: ControlObject] = [:]

    var reconnectTask: Task<Void, Never>?
    var reconnectGeneration = 0
    var destroyed = false

    /// Member lists cached so a poll-as-dataset cycle does not repeat
    /// GetDataSetDirectory (FR-025, TC-RW-09).
    var dataSetMemberCache: [String: [String]] = [:]

    let tlsEventBox: TLSEventBox

    // MARK: - Lifecycle

    /// Creates a connection object. No network activity happens here.
    public init(profile: ConnectionProfile) {
        self.profile = profile
        let executor = ConnectionExecutor(label: "iec.conn.\(profile.id.uuidString.prefix(8))")
        self.executor = executor

        let connection = IedConnection_createEx(nil, true) // thread mode
        if let connection {
            IedConnection_setConnectTimeout(connection, profile.connectTimeoutMs)
            IedConnection_setRequestTimeout(connection, profile.requestTimeoutMs)
            if let localAddress = profile.localAddress, !localAddress.isEmpty {
                IedConnection_setLocalAddress(connection, localAddress, -1)
            }
        }
        self.handle = ConnectionHandle(connection)

        let (stream, continuation) = AsyncStream.makeStream(of: ConnectionState.self, bufferingPolicy: .bufferingNewest(4))
        self.stateBox = ConnectionStateBox(continuation: continuation)
        self.stateUpdates = stream

        let (tlsStream, tlsContinuation) = AsyncStream.makeStream(
            of: TLSSecurityEvent.self, bufferingPolicy: .bufferingNewest(64)
        )
        self.tlsEvents = tlsStream
        self.tlsEventBox = TLSEventBox(continuation: tlsContinuation)

        if let connection {
            let box = Unmanaged.passUnretained(stateBox).toOpaque()
            IedConnection_installStateChangedHandler(connection, kujangConnectionStateChangedHandler, box)
            IedConnection_installConnectionClosedHandler(connection, kujangConnectionClosedHandler, box)
        }
    }

    /// AsyncStream of connection states (FR-004). Safe to read from any actor.
    public nonisolated let stateUpdates: AsyncStream<ConnectionState>

    /// TLS security events for this association (FR-111). Messages are
    /// redacted before they are yielded. Safe to read from any actor.
    public nonisolated let tlsEvents: AsyncStream<TLSSecurityEvent>

    /// Current connection state.
    public var state: ConnectionState {
        guard let connection = handle.connection else { return .closed }
        switch IedConnection_getState(connection) {
        case CIEC61850.IED_STATE_CONNECTING: return ConnectionState.connecting
        case CIEC61850.IED_STATE_CONNECTED: return ConnectionState.connected
        case CIEC61850.IED_STATE_CLOSING: return ConnectionState.closing
        default: return ConnectionState.closed
        }
    }

    deinit {
        // Best effort: no task is executing here. Release any RCB and destroy.
        if let connection = handle.connection {
            IedConnection_close(connection)
            handle.connection = nil
        }
        tlsEventBox.continuation.finish()
    }

    // MARK: - Association (FR-004, FR-005, FR-006, FR-007)

    /// Connects to the IED and waits for the result. Blocking C call runs on
    /// this actor's dedicated executor.
    public func connect() async throws {
        guard let connection = handle.connection else {
            throw IECError.notConnected
        }
        if state == .connected {
            throw IECError.alreadyConnected
        }

        // ACSE parameters (password auth, AP-title, selectors) must be set
        // before connect (FR-001, FR-007).
        applyISOConnectionParameters(connection: connection)
        // TLS configuration is applied before the TCP handshake (FR-110).
        try applyTLSConfiguration(connection: connection)

        stateBox.markExpectedClose(false)
        stateBox.continuation.yield(.connecting)

        var error = CIEC61850.IED_ERROR_OK
        profile.host.withCString { host in
            IedConnection_connect(connection, &error, host, Int32(profile.port))
        }
        if error != CIEC61850.IED_ERROR_OK {
            stateBox.continuation.yield(.closed)
            throw IECError.from(error)
        }
        stateBox.continuation.yield(.connected)
        if profile.tls.enabled {
            tlsEventBox.emit(TLSSecurityEvent(
                severity: .info, code: Int(CIEC61850.TLS_EVENT_CODE_INF_SESSION_ESTABLISHED),
                message: "TLS session established"
            ))
        }

        // Auto-reconnect supervision (FR-006).
        if profile.autoReconnect, reconnectTask == nil {
            let generation = reconnectGeneration
            reconnectTask = Task { [weak self] in
                await self?.reconnectLoop(generation: generation)
            }
        }
    }

    /// Releases the association gracefully and destroys the connection.
    public func release() async {
        reconnectGeneration += 1
        reconnectTask?.cancel()
        reconnectTask = nil
        await cleanupAndDestroy()
    }

    /// Aborts the association immediately (FR-005).
    public func abort() async {
        reconnectGeneration += 1
        reconnectTask?.cancel()
        reconnectTask = nil
        guard let connection = handle.connection else { return }
        stateBox.markExpectedClose(true)
        var error = CIEC61850.IED_ERROR_OK
        IedConnection_abort(connection, &error)
        IedConnection_close(connection)
        stateBox.continuation.yield(.closed)
        await cleanupAndDestroy()
    }

    private func applyISOConnectionParameters(connection: OpaquePointer) {
        let mms = IedConnection_getMmsConnection(connection)
        guard let parameters = MmsConnection_getIsoConnectionParameters(mms) else { return }

        if let acse = profile.acse {
            if let remote = acse.remoteAPTitle, !remote.isEmpty {
                // Second argument is the AE qualifier, per libiec61850 API.
                IsoConnectionParameters_setRemoteApTitle(parameters, remote, Int32(acse.aeQualifier ?? 0))
            }
            if let local = acse.localAPTitle, !local.isEmpty {
                IsoConnectionParameters_setLocalApTitle(parameters, local, Int32(acse.aeQualifier ?? 0))
            }
            let localP = Self.makePSelector(acse.presentationSelectorHex)
            let localS = Self.makeSSelector(acse.sessionSelectorHex)
            let localT = Self.makeTSelector(acse.transportSelectorHex)
            IsoConnectionParameters_setLocalAddresses(parameters, localP, localS, localT)
        }

        if let password = profile.password, !password.isEmpty {
            guard let auth = AcseAuthenticationParameter_create() else { return }
            AcseAuthenticationParameter_setAuthMechanism(auth, CIEC61850.ACSE_AUTH_PASSWORD)
            password.withCString { AcseAuthenticationParameter_setPassword(auth, UnsafeMutablePointer(mutating: $0)) }
            IsoConnectionParameters_setAcseAuthenticationParameter(parameters, auth)
            // The connection parameters hold the pointer; keep it alive until
            // the connection is destroyed.
            handle.acseAuthParameter = auth
        }
    }

    private static func makePSelector(_ hex: String?) -> PSelector {
        var selector = PSelector()
        guard let bytes = ACSEParameters.parseHexSelector(hex), bytes.count <= 16, !bytes.isEmpty else {
            return selector
        }
        selector.size = UInt8(bytes.count)
        withUnsafeMutableBytes(of: &selector.value) { $0.copyBytes(from: bytes) }
        return selector
    }

    private static func makeSSelector(_ hex: String?) -> SSelector {
        var selector = SSelector()
        guard let bytes = ACSEParameters.parseHexSelector(hex), bytes.count <= 16, !bytes.isEmpty else {
            return selector
        }
        selector.size = UInt8(bytes.count)
        withUnsafeMutableBytes(of: &selector.value) { $0.copyBytes(from: bytes) }
        return selector
    }

    private static func makeTSelector(_ hex: String?) -> TSelector {
        var selector = TSelector()
        guard let bytes = ACSEParameters.parseHexSelector(hex), bytes.count <= 4, !bytes.isEmpty else {
            return selector
        }
        selector.size = UInt8(bytes.count)
        withUnsafeMutableBytes(of: &selector.value) { $0.copyBytes(from: bytes) }
        return selector
    }

    private func reconnectLoop(generation: Int) async {
        var backoffMs = 1_000
        for await newState in stateUpdates where generation == reconnectGeneration {
            if newState == .lost {
                // Wait before retrying (exponential back-off, 1 s → 30 s).
                try? await Task.sleep(for: .milliseconds(backoffMs))
                if Task.isCancelled || reconnectGeneration != generation { return }
                do {
                    try await connect()
                    backoffMs = 1_000
                } catch {
                    backoffMs = min(backoffMs * 2, 30_000)
                }
            }
        }
    }

    private func cleanupAndDestroy() async {
        guard !destroyed, let connection = handle.connection else { return }
        destroyed = true

        stateBox.markExpectedClose(true)

        // FR-045: disable RCBs this client enabled (default "clean up on disconnect").
        for rcbReference in enabledRCBs {
            disableRCB(rcbReference)
        }
        enabledRCBs.removeAll()

        // Uninstall all report handlers.
        for (rcbReference, subscription) in reportSubscriptions {
            subscription.box.continuation.finish()
            IedConnection_uninstallReportHandler(connection, rcbReference)
        }
        reportSubscriptions.removeAll()

        // Terminate control sessions.
        for control in controlObjects.values {
            control.box.continuation.finish()
            await control.destroyHandle()
        }
        controlObjects.removeAll()

        var error = CIEC61850.IED_ERROR_OK
        IedConnection_release(connection, &error)
        IedConnection_close(connection)
        stateBox.continuation.yield(.closed)

        // Destroy on the executor thread; the lib thread is joined by destroy.
        IedConnection_destroy(connection)
        handle.connection = nil
        dataSetMemberCache.removeAll()
        stateBox.continuation.finish()
        tlsEventBox.continuation.finish()
    }

    // MARK: - Read / write (FR-020 – FR-023)

    /// Reads a data attribute (or whole DO) with the given FC.
    public func read(_ reference: String, fc: FunctionalConstraint) throws -> IECValue {
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        var result: IECValue = .empty
        reference.withCString { ref in
            if let value = IedConnection_readObject(connection, &error, ref, fc.cValue) {
                result = MMSValueCodec.decode(value)
                MmsValue_delete(value)
            }
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return result
    }

    /// Reads a batch of attributes sequentially (watch-list polling, FR-024).
    /// Returns per-entry results in order; errors are per-entry.
    public func readBatch(_ entries: [ReadEntry]) -> [ReadResult] {
        guard let connection = handle.connection else {
            return entries.map { .init(entry: $0, value: nil, error: .notConnected) }
        }
        return entries.map { entry in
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

    /// Type-checked write (FR-022). The attribute's type is fetched from the
    /// server and the value is validated client-side before sending.
    public func write(_ reference: String, fc: FunctionalConstraint, value: IECValue) throws {
        try requireConnected()
        let connection = try requireConnection()

        var error = CIEC61850.IED_ERROR_OK
        let spec = reference.withCString { ref in
            IedConnection_getVariableSpecification(connection, &error, ref, fc.cValue)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }

        let mmsValue = try MMSValueCodec.encode(value, spec: spec)
        defer { MmsValue_delete(mmsValue) }

        reference.withCString { ref in
            IedConnection_writeObject(connection, &error, ref, fc.cValue, mmsValue)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
    }

    /// MMS type of a data attribute (FR-012).
    public func mmsType(of reference: String, fc: FunctionalConstraint) throws -> MMSType {
        try requireConnected()
        let connection = try requireConnection()
        var error = CIEC61850.IED_ERROR_OK
        let spec = reference.withCString { ref in
            IedConnection_getVariableSpecification(connection, &error, ref, fc.cValue)
        }
        if error != CIEC61850.IED_ERROR_OK {
            throw IECError.from(error)
        }
        return MMSValueCodec.decodeSpec(spec)
    }

    // MARK: - Helpers

    func requireConnection() throws -> OpaquePointer {
        guard let connection = handle.connection else {
            throw IECError.notConnected
        }
        return connection
    }

    func requireConnected() throws {
        switch state {
        case .connected: return
        case .connecting: throw IECError.notConnected
        default: throw IECError.notConnected
        }
    }
}

/// One watch-list entry (FR-024).
public struct ReadEntry: Sendable, Hashable, Codable {
    public var reference: String
    public var fc: FunctionalConstraint

    public init(reference: String, fc: FunctionalConstraint) {
        self.reference = reference
        self.fc = fc
    }
}

/// Result of one batched read; `error` and `value` are mutually exclusive
/// (success ⇒ value != nil).
public struct ReadResult: Sendable, Hashable {
    public var entry: ReadEntry
    public var value: IECValue?
    public var error: IECError?

    public init(entry: ReadEntry, value: IECValue?, error: IECError?) {
        self.entry = entry
        self.value = value
        self.error = error
    }
}

/// A live report subscription (FR-043).
public struct ReportSubscription: Sendable {
    public let rcbReference: String
    public let events: AsyncStream<ReportEvent>
    let box: ReportSubscriptionBox
}
