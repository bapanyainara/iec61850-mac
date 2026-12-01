// IEC61850Kit — safe async/await Swift wrapper around libiec61850
// (MZ Automation GmbH, GPLv3). See docs/SAD.md §4 for the layer contract.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import CIEC61850Shim

/// Version of the linked libiec61850 C library (e.g. "1.6.2.1").
public var libIEC61850Version: String {
    String(cString: LibIEC61850_getVersionString())
}
