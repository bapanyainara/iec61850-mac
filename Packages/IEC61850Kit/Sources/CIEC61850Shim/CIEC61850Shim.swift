// CIEC61850Shim — C-interop layer between IEC61850Kit and the CIEC61850
// Clang module (libiec61850, MZ Automation GmbH, GPLv3).
//
// The shim exists so that every C function pointer handed to libiec61850 is
// a plain @convention(c) trampoline defined in one file (CIEC61850Trampolines.swift),
// and every other C call goes through IEC61850Kit's actor-isolated wrapper types.
// No C type ever crosses into the app layer.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850


/// Non-deprecated access to ControlObjectClient_setCtlNum (the imported
/// declaration is deprecated in libiec61850 1.6.2 without a replacement;
/// the zero-warnings policy forbids calling it directly).
@_silgen_name("ControlObjectClient_setCtlNum")
public func kujangControlSetCtlNum(_ control: OpaquePointer?, _ ctlNum: UInt8)

/// Non-throwing access to IedClientError_toString (import signature probe).
public func kujangErrorToString(_ error: IedClientError) -> String {
    guard let cString = IedClientError_toString(error) else { return "IED_ERROR_UNKNOWN" }
    return String(cString: cString)
}
