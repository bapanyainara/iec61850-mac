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

@_exported import CIEC61850
