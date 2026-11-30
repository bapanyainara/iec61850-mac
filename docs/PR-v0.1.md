# MVP v0.1 "Bilah" — MMS client core

Closes the v0.1 milestone (docs/PRD.md §9). Open this PR with:
`git push -u origin feat/mvp-v0.1` then create the PR here on GitHub
(target: `main`). Description below is ready to paste.

---

## Summary

Kujang IEC 61850 MVP v0.1: a native macOS (SwiftUI, macOS 14+, universal
arm64 + x86_64) IEC 61850 MMS client built on libiec61850 v1.6.2.1
(submodule `Vendor/libiec61850`). Layers per docs/SAD.md:
libiec61850 (C, static XCFramework) → IEC61850Kit (Swift actors,
async/await) → @Observable view models → Nara Pastel SwiftUI views.

## Implemented requirements (docs/SRS.md)

| Area | FR IDs | Tests |
|---|---|---|
| Profiles | FR-001, FR-002, FR-003, FR-007 | TC-CON-01, TC-CON-02, TC-CON-03, TC-CON-04 |
| Association | FR-004, FR-005, FR-006 | TC-CON-05, TC-CON-06, TC-CON-07, TC-CON-08 |
| Browser | FR-010, FR-011, FR-012, FR-014, FR-015, FR-016 | TC-BRW-01, TC-BRW-02, TC-BRW-03, TC-BRW-05 |
| Read/write | FR-020, FR-021, FR-022, FR-023 | TC-RW-01 … TC-RW-06 |
| Watch list | FR-024, FR-026 | TC-RW-07 (reduced CI variant), TC-RW-08 (app-level stale logic) |
| Control | FR-030 … FR-038 | TC-CTL-01 … TC-CTL-08 |
| Reports | FR-040 … FR-045 | TC-RPT-01, TC-RPT-03, TC-RPT-04, TC-RPT-07 |
| Datasets | FR-050, FR-051 | TC-DS-01, TC-DS-02 |
| Export/log | FR-115, FR-116, FR-117 | TC-EXP-01, TC-EXP-02, TC-EXP-03 |
| Appearance/a11y | FR-120, FR-121, FR-122, NFR-ACC-01/02/03 (labels, chips, keyboard map) | TC-LIC-01 |
| Build/CI | NFR-MNT-01 … 04, TC-BLD-01/02/03/05 | CI workflow |

## Test results (this branch, local run)

- `swift test --package-path Packages/IEC61850Kit` against
  `server_example_basic_io` (10102), `server_example_control` (10103),
  `server_example_password_auth` (10104): **35 tests, 8 suites, 0 failures**
  (run twice back-to-back).
- App unit tests (`xcodebuild build-for-testing` + `xcrun xctest`):
  **13 tests, 0 failures** (CSVWriter, ProfileStore incl. "JSON never
  contains the password", report-model helpers).
- Universal Release build: `lipo -info` → `x86_64 arm64` ✓.
- Ad-hoc-signed DMG built locally (`Signature=adhoc`):
  `Kujang-IEC61850-0.1.0.dmg` (4.7 MB),
  SHA-256 `13a23998b84cf9a821924bb065447c28ec966bb748f72d4a564df05505a74e90`.
- CI (`ci.yml`) + tag release (`release.yml` + DMG + SHA-256 + Corresponding
  Source archive) added; they run on push — see Actions once this PR lands.

## Screenshots

Not captured in this build environment (no display access). Please add
light/dark screenshots of the welcome window and a connected session
against IED-BASIC before merging:
`./scripts/run-test-ieds.sh start`, then run the app and connect to
`127.0.0.1:10102`.

## Deviations from the docs

- **ADR-009** (SAD.md): libiec61850 callbacks are bridged with Swift
  `@_cdecl` trampolines in `CIEC61850Shim` instead of the C helper file
  sketched in SAD §4.3 (SPM cannot expose a binary target's Clang module to
  a dependent C target cleanly). Same §5.2 copy-inside-callback invariant.
- **ADR-010** (SAD.md): the Xcode app target does not use SPM integration;
  `Packages/IEC61850Kit` stays a normal SPM package, and the Xcode project
  compiles the same sources as static framework targets linking
  `Frameworks/CIEC61850.xcframework` directly.
- String Catalog seeded with core strings (English); all user-facing text
  is English, but view-local strings are not yet keyed into
  `Localizable.xcstrings` (documented gap for v0.1 polish).
- Recents list has no "last used" column (profile schema has no such
  field; noted for v0.2).
- TC-RW-07 (200 attr @ 1 s) runs as a reduced CI variant; the full 2-min
  soak stays a lab test (L6).
- Keyboard arrow-key tree navigation is limited (SwiftUI outline); all
  other UI-UX-SPEC §6 shortcuts are wired (⌘R/⌘E/⌘D/⌘⇧C/⌘⇧O/⌘⌥I/⌘F).
- SCL viewer, TLS, GOOSE/SV, files/logs are v0.2+ by design (PRD scope).

## Notes for reviewers

- GPL-3.0 headers on new files; libiec61850 credited in About,
  `THIRD_PARTY_NOTICES.md` and README.
- Every libiec61850 object allocated is freed (`MmsValue_delete`,
  `ClientReportControlBlock_destroy`, `ControlObjectClient_destroy`,
  `LinkedList_destroyDeep`); no force-unwraps on C pointers; all blocking
  C calls run on per-connection serial executors.
- Test IEDs are the pinned libiec61850 example servers; ports and known
  passwords live in `scripts/run-test-ieds.sh` / TEST-PLAN §3.1.

Signed-off-by: Alli Nur Magribi <allinurmagribi@gmail.com>
