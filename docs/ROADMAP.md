# Kujang IEC 61850 — Roadmap

**English.** Three milestones take Kujang IEC 61850 from a solid MMS client (v0.1 "Bilah") through engineering tools — SCL, files, logs, TLS and the GOOSE monitor (v0.2 "Gagang") — to a complete workbench with GOOSE publishing, a Sampled Values scope and Bahasa Indonesia (v1.0 "Kujang"). Releases ship as ad-hoc-signed DMGs on GitHub Releases until the project has its own Apple developer account; notarization follows then, and the Mac App Store is the long-term target. The IED simulator is deferred to a future release. Later ideas (simulator, App Store edition, R-GOOSE/R-SV, PCAP export, setting groups) are listed but not committed.

**Bahasa Indonesia.** Tiga milestone membawa Kujang IEC 61850 dari klien MMS yang solid (v0.1 "Bilah"), lalu alat teknik — SCL, file, log, TLS, dan monitor GOOSE (v0.2 "Gagang") — hingga workbench lengkap dengan publikasi GOOSE, scope Sampled Values, dan Bahasa Indonesia (v1.0 "Kujang"). Rilis berupa DMG ber-tanda-tangan ad-hoc di GitHub Releases sampai proyek memiliki akun Apple developer sendiri; notarisasi menyusul, dan Mac App Store menjadi target jangka panjang. Simulator IED ditunda ke rilis mendatang. Ide lanjutan (simulator, edisi App Store, R-GOOSE/R-SV, ekspor PCAP, setting group) dicatat tetapi belum dijanjikan.

> Milestone names follow the parts of a kujang blade: *bilah* (blade), *gagang* (handle). Dates are deliberately not fixed until Alli confirms capacity (PRD OQ-3).

## v0.1 — "Bilah" · MMS client core (MVP)

- [x] `scripts/build-libiec61850.sh` → universal `CIEC61850.xcframework` (libiec61850 v1.6.2.1)
- [x] `IEC61850Kit`: `IEDClient` actor, value codec, error mapping, model cache
- [x] Connection profiles + Keychain secrets + JSON import/export
- [x] IED browser tree (lazy), inspector, search, copy reference
- [x] Read / typed write / watch list with polling and stale detection
- [x] Control: direct & SBO, normal & enhanced security, cancel, AddCause display
- [x] Reports: BRCB/URCB list, configure, enable, GI, live view
- [x] Datasets: directory + read values
- [x] CSV export (watch, reports) + activity log
- [x] Nara Pastel light/dark, VoiceOver & keyboard for primary flows
- [x] GitHub Actions: build, unit + integration tests against libiec61850 example servers
- [x] Ad-hoc-signed DMG on GitHub Releases + SHA-256; README Gatekeeper bypass steps (no developer account yet)

## v0.2 — "Gagang" · engineering tools

- [x] SCL viewer (ICD/CID/IID/SCD/SSD), structural validation, optional XSD with user schema
- [x] Communication section view, "Connect to this IED"
- [ ] File services (browse, get, set, delete, rename)
- [ ] Log service (LCB, query by time / after entry)
- [ ] Dynamic datasets (create/delete), dataset write, poll-as-dataset
- [ ] TLS (mbedTLS) with certificates, pinning, CRL, version bounds
- [x] BPF access via ChmodBPF-style permissions: guided setup + detection (helper waits for Developer ID)
- [x] GOOSE monitor (observe / subscribe), GoCB via MMS, TAL supervision, CSV
- [x] Glossary / learning aids, bundled sample SCL for the viewer

## v1.0 — "Kujang" · complete workbench

- [ ] GOOSE publisher with retransmission scheduler and safety arming
- [ ] Sampled Values 9-2LE scope, RMS, continuity, capture to CSV; SvCB via MMS
- [ ] Multi-IED windows/tabs
- [ ] Bahasa Indonesia complete; accessibility audit
- [ ] Docs section on kujang.org; demo video

## When a Kujang-owned Apple developer account exists

- Developer ID signing + Hardened Runtime + notarization in `release.yml`
- Privileged BPF helper (SMAppService + XPC), replacing manual ChmodBPF setup
- Optional Homebrew cask

## Later (not committed)

- **Mac App Store edition** (long-term target): sandboxed, MMS + SCL + TLS; no helper or raw BPF, so no L2 GOOSE/SV. Needs the developer account and a licensing solution for libiec61850 (PRD OQ-18/19)
- **IED simulator / server mode** (deferred 2026-11-30): server from SCL or `.cfg`, live values, control behaviours, GOOSE publishing, scenarios, file store, SQLite log, TLS, plus an optional headless CLI

- R-GOOSE / R-SV (libiec61850 R-Session, UDP — no BPF needed)
- PCAP export of observed GOOSE/SV for Wireshark
- Setting-group services (SGCB)
- Shared `NaraPastel` and `KujangKit` packages reused by `modbus-mac`, `iec104-mac`, `plc-editor-mac`

## Explicit non-goals
SCL editing/SCD engineering (use OpenSCD), conformance certification, Windows/Linux UI.
