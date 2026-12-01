# Third-Party Notices
#
# Kujang IEC 61850 — GPL-3.0-or-later
# https://github.com/bapanyainara/iec61850-mac

This application links the following third-party components.

## libiec61850

- Copyright (c) 2013–2026 Michael Zillgith / MZ Automation GmbH
- https://github.com/mz-automation/libiec61850 · https://libiec61850.com
- License: GNU General Public License v3 (also available under a commercial
  licence from MZ Automation GmbH)
- Version used: see `Vendor/libiec61850.lock` (v1.6.2.1) and the About window.
- Used unmodified, as a git submodule. Kujang IEC 61850 is an independent
  project and is not affiliated with or endorsed by MZ Automation GmbH.

## SQLite amalgamation (test IED only, not linked into the app)

- https://www.sqlite.org/ · public domain
- `scripts/build-libiec61850.sh` fetches amalgamation 3.46.1
  (`sqlite-amalgamation-3460100`, SHA-256 pinned in that script) so
  libiec61850's `server_example_logging` can be built as a loopback test IED.
  The application does not link SQLite.

## mbedTLS (optional TLS builds, not linked in v0.1)

- Copyright (c) The Mbed TLS Contributors
- https://github.com/Mbed-TLS/mbedtls
- License: Apache-2.0 (or GPL-2.0-or-later dual licensing, depending on
  release); fetched only by `./scripts/bootstrap.sh --with-tls` (SHA-256
  pinned in `Vendor/mbedtls.lock`).

## Fonts (bundled UI/documentation assets)

- Inter, Plus Jakarta Sans, JetBrains Mono — SIL Open Font License 1.1.
- SF Symbols and system fonts are provided by macOS per Apple's terms and
  are not redistributed.

## IEC 61850 standard

IEC 61850 is a standard of the International Electrotechnical Commission
(IEC). References to IEC publications are for identification only.
