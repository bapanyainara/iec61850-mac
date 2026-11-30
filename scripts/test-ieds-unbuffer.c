/* test-ieds-unbuffer.c — force line-buffered stdout/stderr in the example
 * servers, so CI tests can parse their logs (e.g. TC-CTL-07 greps for the
 * ctlNum printed by server_example_control's handlers).
 *
 * Loaded via DYLD_INSERT_LIBRARIES by scripts/run-test-ieds.sh.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Copyright (c) 2026 The Kujang IEC 61850 contributors
 */

#include <stdio.h>

__attribute__((constructor)) static void kujang_unbuffer_io(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);
}
