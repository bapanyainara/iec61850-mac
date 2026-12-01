// CIEC61850Trampolines.swift — plain @convention(c) trampolines handed to
// libiec61850 as callback function pointers.
//
// Every trampoline only does three things, in order (SAD §5.2):
//   1. unwrap the Unmanaged box passed as `parameter`,
//   2. forward to the box protocol method (the box copies C data into
//      Sendable Swift values inside the callback, then returns),
//   3. return immediately — never block a libiec61850 thread.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850

/// Receives libiec61850 callbacks. Concrete boxes are confined to the owning
/// connection actor; trampolines call them on libiec61850 threads, so
/// implementations must only convert data and yield to continuations.
/// (A class, not a protocol: trampolines wrap boxes in `Unmanaged`.)
open class IECCallbackBox {
    public init() {}

    open func connectionStateChanged(_ connection: OpaquePointer?, newState: IedConnectionState) {}
    open func connectionClosed(_ connection: OpaquePointer?) {}
    open func reportReceived(_ report: OpaquePointer?) {}
    open func commandTerminationReceived(_ control: OpaquePointer?) {}
    open func genericServiceCompleted(invokeId: UInt32, error: IedClientError) {}
    open func tlsEvent(level: TLSEventLevel, code: Int32, message: String) {}
    open func gooseReceived(_ subscriber: OpaquePointer?) {}
}

// MARK: - Connection state changed

@_cdecl("kujang_connection_state_changed")
public func kujangConnectionStateChanged(
    _ parameter: UnsafeMutableRawPointer?,
    _ connection: OpaquePointer?,
    _ newState: IedConnectionState
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .connectionStateChanged(connection, newState: newState)
}

/// C function-pointer type for IedConnection_installStateChangedHandler.
public let kujangConnectionStateChangedHandler: IedConnection_StateChangedHandler = kujangConnectionStateChanged

// MARK: - Connection closed (unexpected loss)

@_cdecl("kujang_connection_closed")
public func kujangConnectionClosed(
    _ parameter: UnsafeMutableRawPointer?,
    _ connection: OpaquePointer?
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .connectionClosed(connection)
}

/// C function-pointer type for IedConnection_installConnectionClosedHandler.
public let kujangConnectionClosedHandler: IedConnectionClosedHandler = kujangConnectionClosed

// MARK: - Report (InformationReport received)

@_cdecl("kujang_report_received")
public func kujangReportReceived(
    _ parameter: UnsafeMutableRawPointer?,
    _ report: OpaquePointer?
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .reportReceived(report)
}

/// C function-pointer type for IedConnection_installReportHandler.
public let kujangReportCallback: ReportCallbackFunction = kujangReportReceived

// MARK: - CommandTermination (enhanced-security controls)

@_cdecl("kujang_command_termination")
public func kujangCommandTermination(
    _ parameter: UnsafeMutableRawPointer?,
    _ control: OpaquePointer?
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .commandTerminationReceived(control)
}

/// C function-pointer type for ControlObjectClient_setCommandTerminationHandler.
public let kujangCommandTerminationHandler: CommandTerminationHandler = kujangCommandTermination

// MARK: - Generic service (async completion)

@_cdecl("kujang_generic_service")
public func kujangGenericService(
    _ invokeId: UInt32,
    _ parameter: UnsafeMutableRawPointer?,
    _ error: IedClientError
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .genericServiceCompleted(invokeId: invokeId, error: error)
}

/// C function-pointer type for the generic service handler.
public let kujangGenericServiceHandler: IedConnection_GenericServiceHandler = kujangGenericService

// MARK: - TLS security event (FR-111)

@_cdecl("kujang_tls_event")
public func kujangTLSEvent(
    _ parameter: UnsafeMutableRawPointer?,
    _ eventLevel: TLSEventLevel,
    _ eventCode: Int32,
    _ message: UnsafePointer<CChar>?,
    _ connection: OpaquePointer?
) {
    _ = connection
    guard let parameter else { return }
    let text = message.map { String(cString: $0) } ?? ""
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .tlsEvent(level: eventLevel, code: eventCode, message: text)
}

/// C function-pointer type for TLSConfiguration_setEventHandler.
public let kujangTLSEventHandler: TLSConfiguration_EventHandler = kujangTLSEvent

// MARK: - GOOSE listener (receiver thread)

@_cdecl("kujang_goose_listener")
public func kujangGooseListener(
    _ subscriber: OpaquePointer?,
    _ parameter: UnsafeMutableRawPointer?
) {
    guard let parameter else { return }
    Unmanaged<IECCallbackBox>.fromOpaque(parameter).takeUnretainedValue()
        .gooseReceived(subscriber)
}

/// C function-pointer type for GooseSubscriber_setListener.
public let kujangGooseListenerHandler: GooseListener = kujangGooseListener
