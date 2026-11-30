// ControlObject.swift — one controllable DO: all four control models with
// normal and enhanced security (F-06, FR-030 – FR-037). Confined to the
// owning connection's executor.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim

/// Raw control handle holder; destroyed on deinit (last-resort).
final class ControlHandle: @unchecked Sendable {
    nonisolated(unsafe) var control: OpaquePointer?

    init(_ control: OpaquePointer?) {
        self.control = control
    }

    deinit {
        if let control {
            ControlObjectClient_destroy(control)
        }
    }
}

/// One control session on a controllable data object. Created through
/// `IEDClient.control(_:)`; all operations run on the connection executor.
public actor ControlObject {
    private let handle: ControlHandle
    public nonisolated let objectReference: String
    public nonisolated let connectionExecutor: ConnectionExecutor
    nonisolated let box: ControlBox
    /// Swift copy of the ctlVal variable specification type (copied at
    /// creation; the C spec is only valid until the next client call).
    nonisolated let ctlValType: MMSType

    /// CommandTermination events (enhanced security only).
    public nonisolated let terminations: AsyncStream<CommandTermination>

    private var testMode = false
    private var interlockCheck = true
    private var synchroCheck = false
    private var constantT = false
    private var operateTime: UInt64 = 0

    init(objectReference: String, handle: ControlHandle, executor: ConnectionExecutor, ctlValType: MMSType) {
        self.objectReference = objectReference
        self.handle = handle
        self.connectionExecutor = executor
        self.ctlValType = ctlValType

        let (stream, continuation) = AsyncStream.makeStream(
            of: CommandTermination.self,
            bufferingPolicy: .bufferingNewest(32)
        )
        self.box = ControlBox(continuation: continuation)
        self.terminations = stream

        if let control = handle.control {
            ControlObjectClient_setCommandTerminationHandler(
                control, kujangCommandTerminationHandler,
                Unmanaged.passUnretained(box).toOpaque()
            )
        }
    }

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        connectionExecutor.asUnownedSerialExecutor()
    }

    /// Destroys the underlying C handle (called by IEDClient on shutdown).
    public func destroyHandle() {
        if let control = handle.control {
            handle.control = nil
            ControlObjectClient_destroy(control)
        }
    }

    /// Detected control model (FR-030). Read when the object is created.
    public var controlModel: ControlModel {
        guard let control = handle.control else { return .statusOnly }
        return ControlModel(cValue: ControlObjectClient_getControlModel(control))
    }

    /// Applies user parameters (orCat/orIdent/ctlNum/test/checks) (FR-036).
    public func apply(_ parameters: ControlParameters) {
        guard let control = handle.control else { return }
        testMode = parameters.test
        interlockCheck = parameters.interlockCheck
        synchroCheck = parameters.synchroCheck
        constantT = parameters.constantT
        operateTime = parameters.operateTime

        ControlObjectClient_setOrigin(control, parameters.originIdentifier, Int32(parameters.originCategory.rawValue))
        if parameters.ctlNum > 0 {
            kujangControlSetCtlNum(control, parameters.ctlNum)
        }
        ControlObjectClient_setTestMode(control, parameters.test)
        ControlObjectClient_setInterlockCheck(control, parameters.interlockCheck)
        ControlObjectClient_setSynchroCheck(control, parameters.synchroCheck)
        ControlObjectClient_useConstantT(control, parameters.constantT)
    }

    // MARK: - Control services

    /// Operate (direct models; step 2 of SBO) — FR-031/033/034.
    public func operate(_ ctlVal: IECValue) throws {
        guard let control = handle.control else { throw IECError.notConnected }
        let mmsValue = try MMSValueCodec.encodeUnspecified(ctlVal, type: ctlValType)
        defer { MmsValue_delete(mmsValue) }
        guard ControlObjectClient_operate(control, mmsValue, constantT ? operateTime : 0) else {
            throw controlFailure(control)
        }
    }

    /// Select (SBO normal security) — FR-032.
    public func select() throws {
        guard let control = handle.control else { throw IECError.notConnected }
        guard ControlObjectClient_select(control) else {
            throw controlFailure(control)
        }
    }

    /// SelectWithValue (SBO enhanced security) — FR-034.
    public func selectWithValue(_ ctlVal: IECValue) throws {
        guard let control = handle.control else { throw IECError.notConnected }
        let mmsValue = try MMSValueCodec.encodeUnspecified(ctlVal, type: ctlValType)
        defer { MmsValue_delete(mmsValue) }
        guard ControlObjectClient_selectWithValue(control, mmsValue) else {
            throw controlFailure(control)
        }
    }

    /// Cancel a selection — FR-035.
    public func cancel() throws {
        guard let control = handle.control else { throw IECError.notConnected }
        guard ControlObjectClient_cancel(control) else {
            throw controlFailure(control)
        }
    }

    /// Last error as typed IECError (FR-037).
    public var lastError: IECError {
        guard let control = handle.control else { return .notConnected }
        return controlFailure(control)
    }

    private func controlFailure(_ control: OpaquePointer) -> IECError {
        let lastApplError = ControlObjectClient_getLastApplError(control)
        if lastApplError.addCause != CIEC61850.ADD_CAUSE_NONE
            || lastApplError.error != CIEC61850.CONTROL_ERROR_NO_ERROR {
            return .control(ControlFailure(
                ctlNum: Int(lastApplError.ctlNum),
                error: lastApplError.error,
                addCause: lastApplError.addCause
            ))
        }
        return IECError.from(ControlObjectClient_getLastError(control))
    }
}

public extension IEDClient {
    /// Creates a control session for a controllable object (FR-030). The
    /// ctlModel is read from the IED during creation.
    func control(_ objectReference: String) throws -> ControlObject {
        if let existing = controlObjects[objectReference] {
            return existing
        }
        let connection = try requireConnection()
        guard let control = objectReference.withCString({ ref in
            ControlObjectClient_create(ref, connection)
        }) else {
            throw IECError.objectDoesNotExist
        }
        // Copy the ctlVal type now (the C spec is only valid until the next
        // client call on this connection). The FC=CO spec describes the
        // Oper/SBO structure; the ctlVal child holds the actual value type.
        var specError = CIEC61850.IED_ERROR_OK
        let spec = objectReference.withCString { ref in
            IedConnection_getVariableSpecification(connection, &specError, ref, CIEC61850.IEC61850_FC_CO)
        }
        var ctlValType: MMSType = .noResponse
        if specError == CIEC61850.IED_ERROR_OK {
            // The FC=CO spec is the Oper/SBO structure; descend to
            // Oper$ctlVal (path separator '$').
            if let ctlValSpec = "Oper$ctlVal".withCString({
                MmsVariableSpecification_getNamedVariableRecursive(spec, $0)
            }) {
                ctlValType = MMSValueCodec.decodeSpec(ctlValSpec)
            }
        }
        let session = ControlObject(
            objectReference: objectReference,
            handle: ControlHandle(control),
            executor: executor,
            ctlValType: ctlValType
        )
        controlObjects[objectReference] = session
        return session
    }
}
