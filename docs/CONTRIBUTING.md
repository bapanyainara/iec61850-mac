# Contributing to Kujang IEC 61850

**English.** Thank you for helping! Kujang IEC 61850 is GPL-3.0-or-later software built on libiec61850. Contributions of code, tests, translations (especially Bahasa Indonesia), documentation and interoperability reports are welcome. Please open an issue before large changes, sign off your commits (DCO), keep protocol logic in `IEC61850Kit`, use Nara Pastel tokens instead of raw colors, and make sure CI is green.

**Bahasa Indonesia.** Terima kasih sudah ingin berkontribusi! Kujang IEC 61850 adalah perangkat lunak GPL-3.0-or-later yang dibangun di atas libiec61850. Kontribusi berupa kode, test, terjemahan (terutama Bahasa Indonesia), dokumentasi, dan laporan interoperabilitas sangat diterima. Buka issue dulu sebelum perubahan besar, tandatangani commit Anda (DCO), letakkan logika protokol di `IEC61850Kit`, gunakan token Nara Pastel alih-alih warna mentah, dan pastikan CI hijau.

## Ground rules

- Be kind and constructive; we follow the [Contributor Covenant](https://www.contributor-covenant.org/) v2.1.
- **Safety first.** This tool can operate real switchgear and publish GOOSE. Never weaken confirmation dialogs, arming steps or visible indicators. Test against libiec61850's example servers or other test IEDs, never live substations.
- **Security issues**: do not open a public issue; email the maintainer (address in `SECURITY.md`) **[OQ: maintainer security contact]**.

## Licensing of contributions

- All contributions are licensed under **GPL-3.0-or-later** (inbound = outbound).
- Sign off every commit with the [Developer Certificate of Origin](https://developercertificate.org/): `git commit -s` adds `Signed-off-by: Your Name <email>`.
- New source files start with:
  ```swift
  // SPDX-License-Identifier: GPL-3.0-or-later
  // Copyright (c) 2026 The Kujang IEC 61850 contributors
  ```
- Do not add dependencies with licences incompatible with GPLv3. Ask first for any new dependency.
- **libiec61850 is upstream, not ours.** Its GitHub repository is a read-only archive and does not accept pull requests. Report library bugs to MZ Automation (see the libiec61850 README). We do not carry local patches unless unavoidable; if so, they live in `Vendor/patches/` with an explanation.
- **Future App Store edition.** The Mac App Store is the project's long-term distribution target. App Store terms are widely considered incompatible with plain GPLv3, so a future App Store edition may need extra permission from contributors (for example a GPLv3 §7 additional permission). Nothing changes for today's contributions; if this is adopted it will be announced and asked for openly (PRD OQ-19).

## Getting started

Requirements: macOS 14+, Xcode 16+ (Swift 6), CMake ≥ 3.20, Ninja (`brew install cmake ninja`).

```bash
git clone https://github.com/bapanyainara/iec61850-mac.git
cd iec61850-mac
./scripts/bootstrap.sh            # fetch pinned libiec61850 (+ mbedTLS), build XCFramework + example servers
swift test --package-path Packages/IEC61850Kit
./scripts/run-test-ieds.sh start  # start example servers on 127.0.0.1:10102…
open KujangIEC61850.xcodeproj
```

> The scripts above are part of the v0.1 work; until they land, see SAD.md §7 for the build design.

## Project structure

See SAD.md §4.1. In short: `App/` (SwiftUI), `Packages/IEC61850Kit` (Swift wrapper, no UI), `Helper/` (BPF helper), `scripts/`, `docs/`.

## Coding guidelines

- Swift 6 language mode, strict concurrency; no new warnings.
- `IEC61850Kit` must not import SwiftUI/AppKit. C handles never leave the package.
- No blocking libiec61850 calls on the main actor. Use the connection actor.
- Copy C data (`MmsValue`, `ClientReport`) into Swift values *inside* callbacks; never retain C pointers.
- Formatting: `swiftformat` + `swiftlint` (configs in repo); run `make lint`.
- UI: use `PastelTheme.swift` tokens (`naraBase`, `naraGoodFill`, …). No hard-coded colors — CI checks this.
- Every user-facing string goes into `Localizable.xcstrings` with a comment for translators. Never translate IEC 61850 identifiers.
- Accessibility labels for all interactive elements; never use color as the only signal.

## Tests

- Add or update tests for every change (Swift Testing). Requirement IDs (`FR-xxx`) and test IDs (`TC-xxx`) from `docs/` go in the test name or a tag.
- Integration tests use the libiec61850 example servers; don't depend on external hosts.
- Raw-Ethernet tests are tagged `rawEthernet` and skipped unless `KUJANG_RAW_ETHERNET=1`.

## Commits and pull requests

- Conventional Commits: `feat(reports): add BRCB EntryID resync`, `fix(control): map AddCause 9`, `docs: …`, `test: …`, `l10n(id): …`.
- One topic per PR; link the issue; describe how you tested (which test IED / real IED).
- Screenshots for UI changes in light **and** dark mode.
- CI must be green; a maintainer review is required.

## Translations

- Bahasa Indonesia is the first non-English language. Use the glossary in UI-UX-SPEC.md §8.
- Other languages are welcome after v1.0.

## Interoperability reports

Tested Kujang against a real IED? Open an issue with the *Interop report* template: vendor, model, firmware, SCL edition, services tested, results, sanitised pcap if possible. Never share confidential SCD files.

## Design and brand

Follow the Kujang Brand Guide and Nara Pastel. The Kujang name and logo are brand assets; please don't use them for forks' distributions without permission.
