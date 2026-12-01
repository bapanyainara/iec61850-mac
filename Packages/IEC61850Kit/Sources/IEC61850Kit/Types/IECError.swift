// IECError.swift — typed error mapping (FR-023, FR-037, SAD §10).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import CIEC61850
import CIEC61850Shim

/// Result of a failed control operation (FR-037): LastApplError plus AddCause.
public struct ControlFailure: Sendable, Hashable, CustomStringConvertible {
    public var ctlNum: Int
    public var error: ControlLastApplError
    public var addCause: ControlAddCause

    public init(ctlNum: Int, error: ControlLastApplError, addCause: ControlAddCause) {
        self.ctlNum = ctlNum
        self.error = error
        self.addCause = addCause
    }

    public var description: String {
        "\(error.description) — AddCause: \(addCause.plainLanguage) (ctlNum \(ctlNum))"
    }

    /// Plain-language AddCause description (FR-037, TC-CTL-08).
    public var plainLanguage: String {
        "\(error.description) — \(addCause.plainLanguage)"
    }
}

extension ControlLastApplError {
    public var description: String {
        switch self {
        case CIEC61850.CONTROL_ERROR_NO_ERROR: "no-error"
        case CIEC61850.CONTROL_ERROR_UNKNOWN: "unknown"
        case CIEC61850.CONTROL_ERROR_TIMEOUT_TEST: "timeout-test"
        case CIEC61850.CONTROL_ERROR_OPERATOR_TEST: "operator-test"
        default: "control-error(\(rawValue))"
        }
    }
}

extension ControlAddCause {
    public var plainLanguage: String {
        switch self {
        case CIEC61850.ADD_CAUSE_UNKNOWN: "unknown"
        case CIEC61850.ADD_CAUSE_NOT_SUPPORTED: "not supported"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_SWITCHING_HIERARCHY: "blocked by switching hierarchy"
        case CIEC61850.ADD_CAUSE_SELECT_FAILED: "select failed"
        case CIEC61850.ADD_CAUSE_INVALID_POSITION: "invalid position"
        case CIEC61850.ADD_CAUSE_POSITION_REACHED: "position reached"
        case CIEC61850.ADD_CAUSE_PARAMETER_CHANGE_IN_EXECUTION: "parameter change in execution"
        case CIEC61850.ADD_CAUSE_STEP_LIMIT: "step limit"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_MODE: "blocked by mode"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_PROCESS: "blocked by process"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_INTERLOCKING: "blocked by interlocking"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_SYNCHROCHECK: "blocked by synchrocheck"
        case CIEC61850.ADD_CAUSE_COMMAND_ALREADY_IN_EXECUTION: "command already in execution"
        case CIEC61850.ADD_CAUSE_BLOCKED_BY_HEALTH: "blocked by health"
        case CIEC61850.ADD_CAUSE_1_OF_N_CONTROL: "1-of-n control"
        case CIEC61850.ADD_CAUSE_ABORTION_BY_CANCEL: "aborted by cancel"
        case CIEC61850.ADD_CAUSE_TIME_LIMIT_OVER: "time limit over"
        case CIEC61850.ADD_CAUSE_ABORTION_BY_TRIP: "aborted by trip"
        case CIEC61850.ADD_CAUSE_OBJECT_NOT_SELECTED: "object not selected"
        case CIEC61850.ADD_CAUSE_OBJECT_ALREADY_SELECTED: "object already selected"
        case CIEC61850.ADD_CAUSE_NO_ACCESS_AUTHORITY: "no access authority"
        case CIEC61850.ADD_CAUSE_ENDED_WITH_OVERSHOOT: "ended with overshoot"
        case CIEC61850.ADD_CAUSE_ABORTION_DUE_TO_DEVIATION: "aborted due to deviation"
        case CIEC61850.ADD_CAUSE_ABORTION_BY_COMMUNICATION_LOSS: "aborted by communication loss"
        case CIEC61850.ADD_CAUSE_ABORTION_BY_COMMAND: "aborted by command"
        case CIEC61850.ADD_CAUSE_NONE: "none"
        case CIEC61850.ADD_CAUSE_INCONSISTENT_PARAMETERS: "inconsistent parameters"
        case CIEC61850.ADD_CAUSE_LOCKED_BY_OTHER_CLIENT: "locked by other client"
        default: "add-cause(\(rawValue))"
        }
    }
}

/// Typed errors thrown by IEC61850Kit.
public enum IECError: Error, Sendable, Hashable, LocalizedError, CustomStringConvertible {
    case notConnected
    case alreadyConnected
    case connectionLost
    case connectionRejected
    case timeout
    case accessDenied
    case objectDoesNotExist
    case objectAccessUnsupported
    case temporarilyUnavailable
    case typeInconsistent
    case serviceNotSupported
    case invalidArgument
    /// The server returned an unexpected/empty value.
    case unexpectedValueReceived
    /// Client-side write validation failed (FR-022).
    case invalidValue(String)
    /// A read returned a data access error from the server.
    case dataAccess(MMSDataAccessError)
    /// A control service failed with LastApplError/AddCause (FR-037).
    case control(ControlFailure)
    /// A specific MMS/IED client error with its raw code.
    case clientError(code: Int32, name: String)
    /// The connection is closing or closed; the operation was not performed.
    case cancelled
    /// TLS configuration or a security event surfaced as a failed call (FR-110, FR-111).
    case tls(TLSSecurityEvent)
    /// A local file could not be created, written, or replaced (FR-061).
    case fileIO(String)
    /// Structural or schema findings from an SCL file (FR-092, FR-093, SAD §10).
    case scl([SCLFinding])

    public var description: String {
        switch self {
        case .notConnected: "Not connected to the IED."
        case .alreadyConnected: "Already connected."
        case .connectionLost: "The connection to the IED was lost."
        case .connectionRejected: "The IED rejected the connection."
        case .timeout: "The request timed out."
        case .accessDenied: "Access denied by the IED."
        case .objectDoesNotExist: "The object does not exist on the IED."
        case .objectAccessUnsupported: "The IED does not support this access."
        case .temporarilyUnavailable: "The service is temporarily unavailable."
        case .typeInconsistent: "The value type is inconsistent with the object."
        case .serviceNotSupported: "The service is not supported."
        case .invalidArgument: "Invalid argument."
        case .unexpectedValueReceived: "Received an unexpected value from the IED."
        case .invalidValue(let message): "Invalid value: \(message)"
        case .dataAccess(let error): "Read failed — \(error.description)"
        case .control(let failure): "Operate failed — \(failure.description)"
        case .clientError(let code, let name): "\(name) (code \(code))"
        case .cancelled: "The operation was cancelled."
        case .tls(let event): event.message
        case .fileIO(let message): "File error: \(message)"
        case .scl(let findings):
            "SCL: \(findings.count) finding\(findings.count == 1 ? "" : "s")"
        }
    }

    public var errorDescription: String? { description }

    /// Maps a libiec61850 IedClientError to a typed error (FR-023).
    public static func from(_ error: IedClientError) -> IECError {
        switch error {
        case CIEC61850.IED_ERROR_OK: .invalidArgument // not an error; caller bug
        case CIEC61850.IED_ERROR_NOT_CONNECTED: .notConnected
        case CIEC61850.IED_ERROR_ALREADY_CONNECTED: .alreadyConnected
        case CIEC61850.IED_ERROR_CONNECTION_LOST: .connectionLost
        case CIEC61850.IED_ERROR_SERVICE_NOT_SUPPORTED: .serviceNotSupported
        case CIEC61850.IED_ERROR_CONNECTION_REJECTED: .connectionRejected
        case CIEC61850.IED_ERROR_OUTSTANDING_CALL_LIMIT_REACHED: .temporarilyUnavailable
        case CIEC61850.IED_ERROR_USER_PROVIDED_INVALID_ARGUMENT: .invalidArgument
        case CIEC61850.IED_ERROR_ENABLE_REPORT_FAILED_DATASET_MISMATCH: .invalidArgument
        case CIEC61850.IED_ERROR_OBJECT_REFERENCE_INVALID: .invalidArgument
        case CIEC61850.IED_ERROR_UNEXPECTED_VALUE_RECEIVED: .typeInconsistent
        case CIEC61850.IED_ERROR_TIMEOUT: .timeout
        case CIEC61850.IED_ERROR_ACCESS_DENIED: .accessDenied
        case CIEC61850.IED_ERROR_OBJECT_DOES_NOT_EXIST: .objectDoesNotExist
        case CIEC61850.IED_ERROR_OBJECT_EXISTS: .invalidArgument
        case CIEC61850.IED_ERROR_OBJECT_ACCESS_UNSUPPORTED: .objectAccessUnsupported
        case CIEC61850.IED_ERROR_TYPE_INCONSISTENT: .typeInconsistent
        case CIEC61850.IED_ERROR_TEMPORARILY_UNAVAILABLE: .temporarilyUnavailable
        case CIEC61850.IED_ERROR_OBJECT_UNDEFINED: .objectDoesNotExist
        case CIEC61850.IED_ERROR_INVALID_ADDRESS: .invalidArgument
        case CIEC61850.IED_ERROR_HARDWARE_FAULT: .temporarilyUnavailable
        case CIEC61850.IED_ERROR_TYPE_UNSUPPORTED: .typeInconsistent
        case CIEC61850.IED_ERROR_OBJECT_ATTRIBUTE_INCONSISTENT: .typeInconsistent
        case CIEC61850.IED_ERROR_OBJECT_VALUE_INVALID: .invalidValue("server rejected the value")
        case CIEC61850.IED_ERROR_OBJECT_INVALIDATED: .temporarilyUnavailable
        case CIEC61850.IED_ERROR_MALFORMED_MESSAGE: .connectionLost
        case CIEC61850.IED_ERROR_OBJECT_CONSTRAINT_CONFLICT: .temporarilyUnavailable
        case CIEC61850.IED_ERROR_SERVICE_NOT_IMPLEMENTED: .serviceNotSupported
        default: .clientError(code: Int32(error.rawValue), name: errorName(error))
        }
    }

    /// Maps one dataset-write access result. Success codes yield nil (FR-052).
    public static func from(dataAccess error: MmsDataAccessError) -> IECError? {
        if error == CIEC61850.DATA_ACCESS_ERROR_SUCCESS
            || error == CIEC61850.DATA_ACCESS_ERROR_SUCCESS_NO_UPDATE {
            return nil
        }
        return .dataAccess(MMSDataAccessError(code: Int32(error.rawValue)))
    }

    /// Raw libiec61850 name for logging (e.g. "IED_ERROR_ACCESS_DENIED").
    public static func errorName(_ error: IedClientError) -> String {
        kujangErrorToString(error)
    }

    /// Maps an MMS file/journal error (rename and obtainFile report `MmsError`
    /// directly) onto the same typed errors as `IedClientError`.
    static func from(mmsError: MmsError) -> IECError {
        switch mmsError {
        case CIEC61850.MMS_ERROR_NONE:
            .invalidArgument
        case CIEC61850.MMS_ERROR_CONNECTION_REJECTED:
            .connectionRejected
        case CIEC61850.MMS_ERROR_CONNECTION_LOST:
            .connectionLost
        case CIEC61850.MMS_ERROR_SERVICE_TIMEOUT:
            .timeout
        case CIEC61850.MMS_ERROR_OUTSTANDING_CALL_LIMIT:
            .temporarilyUnavailable
        case CIEC61850.MMS_ERROR_INVALID_ARGUMENTS:
            .invalidArgument
        case CIEC61850.MMS_ERROR_ACCESS_OBJECT_ACCESS_DENIED,
             CIEC61850.MMS_ERROR_FILE_FILE_ACCESS_DENIED:
            .accessDenied
        case CIEC61850.MMS_ERROR_ACCESS_OBJECT_NON_EXISTENT,
             CIEC61850.MMS_ERROR_DEFINITION_OBJECT_UNDEFINED,
             CIEC61850.MMS_ERROR_FILE_FILE_NON_EXISTENT:
            .objectDoesNotExist
        case CIEC61850.MMS_ERROR_ACCESS_OBJECT_ACCESS_UNSUPPORTED:
            .objectAccessUnsupported
        case CIEC61850.MMS_ERROR_ACCESS_TEMPORARILY_UNAVAILABLE,
             CIEC61850.MMS_ERROR_FILE_FILE_BUSY:
            .temporarilyUnavailable
        case CIEC61850.MMS_ERROR_ACCESS_OBJECT_VALUE_INVALID,
             CIEC61850.MMS_ERROR_FILE_FILENAME_SYNTAX_ERROR,
             CIEC61850.MMS_ERROR_FILE_FILENAME_AMBIGUOUS,
             CIEC61850.MMS_ERROR_FILE_DUPLICATE_FILENAME,
             CIEC61850.MMS_ERROR_FILE_POSITION_INVALID:
            .invalidArgument
        case CIEC61850.MMS_ERROR_REJECT_UNRECOGNIZED_SERVICE,
             CIEC61850.MMS_ERROR_OTHER,
             CIEC61850.MMS_ERROR_SERVICE_OTHER:
            .serviceNotSupported
        default:
            .clientError(code: Int32(mmsError.rawValue), name: "MMS_ERROR_\(mmsError.rawValue)")
        }
    }
}
