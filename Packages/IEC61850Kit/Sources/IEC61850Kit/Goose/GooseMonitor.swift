// GooseMonitor.swift — one actor per GOOSE capture (SAD §5.2, §6.3).
// The libiec61850 receiver thread only copies a frame into a lock-protected
// inbox and returns. TAL supervision runs on this actor.
//
// Live capture uses the stock BSD HAL, which works once `/dev/bpf*` is
// group-writable (ChmodBPF). Frames can also be injected with
// `GooseReceiver_handleMessage` so tests never touch a plant network.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim
import Foundation

/// The C receiver is not `Sendable`. A box with `nonisolated(unsafe)` storage
/// lets `deinit` stop it; actor jobs are the only other callers.
final class GooseReceiverBox: @unchecked Sendable {
    nonisolated(unsafe) var receiver: OpaquePointer?

    func stopAndDestroy() {
        guard let receiver else { return }
        self.receiver = nil
        GooseReceiver_stop(receiver)
        GooseReceiver_destroy(receiver)
    }
}

/// Lock-protected queue between the GOOSE callback thread and the actor.
final class GooseInbox: @unchecked Sendable {
    private let lock = NSLock()
    private var frames: [GooseFrame] = []

    func append(_ frame: GooseFrame) {
        lock.lock()
        frames.append(frame)
        lock.unlock()
    }

    func drain() -> [GooseFrame] {
        lock.lock()
        defer { lock.unlock() }
        let copy = frames
        frames.removeAll(keepingCapacity: true)
        return copy
    }
}

/// Copies subscriber fields during the callback. The `MmsValue` is only valid
/// for the duration of the call (SAD §5.2).
enum GooseFrameDecoder {
    static func decode(_ subscriber: OpaquePointer) -> GooseFrame {
        var source = [UInt8](repeating: 0, count: 6)
        var destination = [UInt8](repeating: 0, count: 6)
        source.withUnsafeMutableBufferPointer { GooseSubscriber_getSrcMac(subscriber, $0.baseAddress) }
        destination.withUnsafeMutableBufferPointer { GooseSubscriber_getDstMac(subscriber, $0.baseAddress) }

        let vlanSet = GooseSubscriber_isVlanSet(subscriber)
        let values = datasetValues(GooseSubscriber_getDataSetValues(subscriber))
        let appID = GooseSubscriber_getAppId(subscriber)
        return GooseFrame(
            sourceMAC: MACAddress(bytes: source),
            destinationMAC: MACAddress(bytes: destination),
            appID: appID >= 0 ? UInt16(appID) : 0,
            vlanID: vlanSet ? GooseSubscriber_getVlanId(subscriber) : nil,
            vlanPriority: vlanSet ? GooseSubscriber_getVlanPrio(subscriber) : nil,
            goCbRef: copyString(GooseSubscriber_getGoCbRef(subscriber)),
            goID: copyString(GooseSubscriber_getGoId(subscriber)),
            dataSetRef: copyString(GooseSubscriber_getDataSet(subscriber)),
            confRev: GooseSubscriber_getConfRev(subscriber),
            stNum: GooseSubscriber_getStNum(subscriber),
            sqNum: GooseSubscriber_getSqNum(subscriber),
            timeAllowedToLiveMs: GooseSubscriber_getTimeAllowedToLive(subscriber),
            timestampMs: GooseSubscriber_getTimestamp(subscriber),
            test: GooseSubscriber_isTest(subscriber),
            needsCommission: GooseSubscriber_needsCommission(subscriber),
            isValid: GooseSubscriber_isValid(subscriber),
            parseError: mapParseError(GooseSubscriber_getParseError(subscriber)),
            values: values,
            arrivedAt: Date()
        )
    }

    private static func datasetValues(_ value: OpaquePointer?) -> [IECValue] {
        let decoded = MMSValueCodec.decode(value)
        if case .array(let elements) = decoded { return elements }
        if case .structure(let elements) = decoded { return elements }
        if case .empty = decoded { return [] }
        return [decoded]
    }

    private static func copyString(_ pointer: UnsafeMutablePointer<CChar>?) -> String {
        guard let pointer else { return "" }
        return String(cString: pointer)
    }

    private static func mapParseError(_ error: GooseParseError) -> GooseParseProblem {
        switch error {
        case CIEC61850.GOOSE_PARSE_ERROR_NO_ERROR: .none
        case CIEC61850.GOOSE_PARSE_ERROR_UNKNOWN_TAG: .unknownTag
        case CIEC61850.GOOSE_PARSE_ERROR_TAGDECODE: .tagDecode
        case CIEC61850.GOOSE_PARSE_ERROR_SUBLEVEL: .sublevel
        case CIEC61850.GOOSE_PARSE_ERROR_OVERFLOW: .overflow
        case CIEC61850.GOOSE_PARSE_ERROR_UNDERFLOW: .underflow
        case CIEC61850.GOOSE_PARSE_ERROR_TYPE_MISMATCH: .typeMismatch
        case CIEC61850.GOOSE_PARSE_ERROR_LENGTH_MISMATCH: .lengthMismatch
        case CIEC61850.GOOSE_PARSE_ERROR_INVALID_PADDING: .invalidPadding
        default: .other
        }
    }
}

final class GooseCallbackBox: IECCallbackBox, @unchecked Sendable {
    let inbox: GooseInbox
    let updates: AsyncStream<Void>.Continuation

    init(inbox: GooseInbox, updates: AsyncStream<Void>.Continuation) {
        self.inbox = inbox
        self.updates = updates
        super.init()
    }

    override func gooseReceived(_ subscriber: OpaquePointer?) {
        guard let subscriber else { return }
        inbox.append(GooseFrameDecoder.decode(subscriber))
        updates.yield(())
    }
}

/// GOOSE monitor actor (`iec.goose.<if>`). Blocking HAL calls stay on its executor.
public actor GooseMonitor {
    public nonisolated let executor: ConnectionExecutor
    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        executor.asUnownedSerialExecutor()
    }

    /// Wakes the UI. Buffered to the newest ping so a burst cannot grow memory.
    public nonisolated let updates: AsyncStream<Void>

    private let updatesContinuation: AsyncStream<Void>.Continuation
    /// Owned by `callbackBox`. The GOOSE thread appends; this actor drains.
    private let callbackBox: GooseCallbackBox
    private let receiverBox = GooseReceiverBox()
    private var supervisor = GooseTALSupervisor()
    private var pumpTask: Task<Void, Never>?
    private var capturing = false
    private var mode: GooseCaptureMode = .observeAll
    /// When set, TAL uses this clock instead of the machine uptime (tests).
    private var simulatedNowMs: Int64?
    private var interfaceName: String?

    public init() {
        let executor = ConnectionExecutor(label: "iec.goose.monitor")
        self.executor = executor
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        self.updates = stream
        self.updatesContinuation = continuation
        self.callbackBox = GooseCallbackBox(inbox: GooseInbox(), updates: continuation)
    }

    deinit {
        pumpTask?.cancel()
        updatesContinuation.finish()
        // Stop joins the receiver thread while `callbackBox` is still alive.
        receiverBox.stopAndDestroy()
    }

    // MARK: - Access (FR-070, FR-124)

    public func networkInterfaces() -> [NetworkInterfaceInfo] {
        NetworkInterfaces.current()
    }

    public func rawEthernetAccess() -> RawEthernetAccess {
        RawEthernetAccess.classify(.current())
    }

    public var isCapturing: Bool { capturing }

    public var captureMode: GooseCaptureMode { mode }

    public var captureInterface: String? { interfaceName }

    // MARK: - Arm / capture

    /// Installs subscribers without opening a BPF socket. Safe for injected
    /// frames (`GooseReceiver_handleMessage`).
    public func arm(mode: GooseCaptureMode, subscriptions: [GooseSubscription]) throws {
        ensurePump()
        if capturing {
            stopCapture()
        }
        destroyReceiver()
        try installReceiver(mode: mode, subscriptions: subscriptions)
        self.mode = mode
    }

    /// Opens the interface and starts the libiec61850 receiver thread.
    public func startCapture(on interfaceName: String) throws {
        let trimmed = interfaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GooseError.emptyInterface }
        guard let receiver = receiverBox.receiver else { throw GooseError.notArmed }
        if capturing { throw GooseError.alreadyCapturing }
        simulatedNowMs = nil
        trimmed.withCString { GooseReceiver_setInterfaceId(receiver, $0) }
        GooseReceiver_start(receiver)
        guard GooseReceiver_isRunning(receiver) else {
            let access = RawEthernetAccess.classify(.current())
            GooseReceiver_stop(receiver)
            throw GooseError.rawAccessUnavailable(
                "Could not capture on \(trimmed) (\(access.kind.rawValue)). Set up BPF access and try again."
            )
        }
        self.interfaceName = trimmed
        capturing = true
        updatesContinuation.yield(())
    }

    public func stopCapture() {
        guard let receiver = receiverBox.receiver else {
            capturing = false
            return
        }
        if capturing || GooseReceiver_isRunning(receiver) {
            GooseReceiver_stop(receiver)
        }
        capturing = false
        interfaceName = nil
        updatesContinuation.yield(())
    }

    /// Parses one complete Ethernet frame on this actor. `nowMs` is the TAL clock.
    public func inject(_ packet: Data, nowMs: Int64) throws {
        guard let receiver = receiverBox.receiver else { throw GooseError.notArmed }
        ensurePump()
        simulatedNowMs = nowMs
        var bytes = [UInt8](packet)
        bytes.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress {
                GooseReceiver_handleMessage(receiver, base, Int32(buffer.count))
            }
        }
        apply(nowMs: nowMs)
    }

    /// Advances TAL supervision without a new frame.
    public func pollSupervision(nowMs: Int64) {
        simulatedNowMs = nowMs
        apply(nowMs: nowMs)
    }

    public func resetHistory() {
        supervisor.reset()
        updatesContinuation.yield(())
    }

    // MARK: - Snapshots

    public func streams(nowMs: Int64? = nil) -> [GooseStream] {
        supervisor.snapshot(nowMs: nowMs ?? currentNow())
    }

    public func events(streamID: String) -> [GooseEvent] {
        supervisor.events(streamID: streamID)
    }

    public func allEvents() -> [GooseEvent] {
        supervisor.allEvents()
    }

    // MARK: - Private

    private func ensurePump() {
        guard pumpTask == nil else { return }
        pumpTask = Task { [weak self] in
            await self?.pump()
        }
    }

    private func pump() async {
        while !Task.isCancelled {
            apply(nowMs: currentNow())
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    private func currentNow() -> Int64 {
        simulatedNowMs ?? GooseClock.monotonicMillis()
    }

    private func apply(nowMs: Int64) {
        var changed = false
        for frame in callbackBox.inbox.drain() {
            _ = supervisor.observe(frame, nowMs: nowMs)
            changed = true
        }
        if !supervisor.poll(nowMs: nowMs).isEmpty {
            changed = true
        }
        if changed {
            updatesContinuation.yield(())
        }
    }

    private func installReceiver(mode: GooseCaptureMode, subscriptions: [GooseSubscription]) throws {
        guard let created = GooseReceiver_createEx(nil) else {
            throw GooseError.receiverFailed("GooseReceiver_createEx returned nil")
        }
        receiverBox.receiver = created
        let parameter = Unmanaged.passUnretained(callbackBox).toOpaque()
        switch mode {
        case .observeAll:
            guard let subscriber = Self.makeSubscriber("") else {
                destroyReceiver()
                throw GooseError.receiverFailed("could not create the observer")
            }
            GooseSubscriber_setObserver(subscriber)
            GooseSubscriber_setListener(subscriber, kujangGooseListenerHandler, parameter)
            GooseReceiver_addSubscriber(created, subscriber)
        case .subscribed:
            if subscriptions.isEmpty {
                destroyReceiver()
                throw GooseError.invalidSubscription("Add at least one gocbRef or APPID subscription.")
            }
            for subscription in subscriptions {
                let ref = subscription.goCbRef.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !ref.isEmpty, ref.utf8.count <= 129 else {
                    destroyReceiver()
                    throw GooseError.invalidSubscription(
                        "gocbRef must be 1…129 bytes (MMS notation, for example simpleIOGenericIO/LLN0$GO$gcbEvents)."
                    )
                }
                guard let subscriber = Self.makeSubscriber(ref) else {
                    destroyReceiver()
                    throw GooseError.receiverFailed("could not create a subscriber for \(ref)")
                }
                if let appID = subscription.appID {
                    GooseSubscriber_setAppId(subscriber, appID)
                }
                if let mac = subscription.destinationMAC {
                    var bytes = mac.bytes
                    bytes.withUnsafeMutableBufferPointer { buffer in
                        if let base = buffer.baseAddress {
                            GooseSubscriber_setDstMac(subscriber, base)
                        }
                    }
                }
                GooseSubscriber_setListener(subscriber, kujangGooseListenerHandler, parameter)
                GooseReceiver_addSubscriber(created, subscriber)
            }
        }
    }

    private func destroyReceiver() {
        receiverBox.stopAndDestroy()
        capturing = false
    }

    /// `GooseSubscriber_create` copies `goCbRef` before it returns.
    private static func makeSubscriber(_ goCbRef: String) -> OpaquePointer? {
        goCbRef.withCString { pointer in
            GooseSubscriber_create(UnsafeMutablePointer(mutating: pointer), nil)
        }
    }
}
