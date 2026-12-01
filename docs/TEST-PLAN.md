# Kujang IEC 61850 — Test Plan

| | |
|---|---|
| **Version** | 0.2 draft · 30 Nov 2026 — simulator tests deferred; ad-hoc signing and edition tests added |
| **Standard reference** | Structure inspired by IEEE 829 / ISO/IEC/IEEE 29119-3 |
| **Related** | SRS.md (FR / NFR IDs), SAD.md §12 (CI) |

---

## 0. Executive summary

**English.** Testing is built around a simple idea: **libiec61850 tests Kujang**. The same pinned libiec61850 source that the app links is also built into its example servers and publishers (`server_example_basic_io`, `server_example_control`, `server_example_files`, `server_example_logging`, `tls_server_example`, `goose_publisher`, `iec61850_9_2_LE_example`, …), which serve as deterministic **test IEDs** in CI on macOS runners. Four levels are planned: unit tests of `IEC61850Kit` (value codecs, error mapping, SCL parsing, model building), integration tests against the example servers over loopback, interoperability tests against third-party servers and real IEDs (manual, reported in a matrix), and UI/accessibility tests with XCUITest. Each test case has an ID (TC-xxx) mapped to SRS requirements, with entry/exit criteria per release (v0.1, v0.2, v1.0). GOOSE/SV tests need raw Ethernet and run where BPF access is available (privileged CI step or lab Mac), otherwise they are skipped with a visible notice.

**Bahasa Indonesia.** Pengujian dibangun di atas satu ide sederhana: **libiec61850 menguji Kujang**. Sumber libiec61850 yang sama (versi terkunci) yang ditautkan aplikasi juga di-build menjadi server dan publisher contohnya (`server_example_basic_io`, `server_example_control`, `server_example_files`, `server_example_logging`, `tls_server_example`, `goose_publisher`, `iec61850_9_2_LE_example`, …), yang berperan sebagai **IED uji** deterministik di CI pada runner macOS. Ada empat tingkat: unit test `IEC61850Kit` (codec nilai, pemetaan error, parsing SCL, pembangunan model), integration test terhadap server contoh melalui loopback, uji interoperabilitas terhadap server pihak ketiga dan IED nyata (manual, dicatat dalam matriks), serta uji UI/aksesibilitas dengan XCUITest. Setiap kasus uji memiliki ID (TC-xxx) yang dipetakan ke kebutuhan SRS, dengan kriteria masuk/keluar per rilis (v0.1, v0.2, v1.0). Uji GOOSE/SV membutuhkan Ethernet mentah dan dijalankan bila akses BPF tersedia (langkah CI berhak istimewa atau Mac lab); jika tidak, uji dilewati dengan pemberitahuan yang jelas.

---

## 1. Scope

In scope: `IEC61850Kit`, the macOS app, the BPF helper, build scripts, packaging. Out of scope: conformance certification of libiec61850 itself (we rely on upstream), performance of third-party IEDs.

## 2. Test levels and tools

| Level | Tooling | Where | Trigger |
|---|---|---|---|
| L1 Unit | Swift Testing (`import Testing`) + XCTest where needed | CI (`swift test`) | every push/PR |
| L2 Integration | Swift Testing + test-IED launcher (`scripts/run-test-ieds.sh`) | CI macOS runners, loopback | every push/PR |
| L3 Raw Ethernet | Swift Testing, `feth`/loopback-capable interface or lab NIC; needs BPF | CI privileged step (if available **[OQ-17]**) or lab Mac | nightly / pre-release |
| L4 Interop | Manual + scripted checklists | Lab: third-party servers, real IEDs **[OQ-6]** | pre-release |
| L5 UI & a11y | XCUITest, Accessibility Inspector, VoiceOver manual pass | CI (smoke) + manual | PR (smoke), pre-release (full) |
| L6 Non-functional | XCTest `measure`, Instruments (Leaks, Allocations, Time Profiler), soak scripts | lab Mac | pre-release |

## 3. Test environment

### 3.1 Test IEDs (built from pinned libiec61850)

| Alias | Binary (examples/) | Model highlights | Start (CI) |
|---|---|---|---|
| **IED-BASIC** | `server_example_basic_io` | `simpleIOGenericIO`: GGIO1 SPCSO1–4, AnIn, datasets `Events`/`Measurements`, URCB/BRCB incl. indexed and pre-configured RCBs | `server_example_basic_io 10102 &` |
| **IED-CTRL** | `server_example_control` | GGIO1.SPCSO1 direct-normal, SPCSO2 sbo-normal, SPCSO3 direct-enhanced, SPCSO4 sbo-enhanced (per `simpleIO_control_tests.cid`) | `server_example_control 10103 &` |
| **IED-FILES** | `server_example_files` | MMS file services, file store | `server_example_files 10104 &` |
| **IED-LOG** | `server_example_logging` | Log service with SQLite driver | port per example (patch-free; run as given) |
| **IED-TLS** | `tls_server_example` | TLS with example certificates | per example |
| **IED-AUTH** | `server_example_password_auth` | ACSE password authentication | per example |
| **IED-DYN** | `server_example_dynamic` | Dynamic model API | per example |
| **IED-CFG** | `server_example_config_file` | Model from `.cfg` | per example |
| **GOOSE-PUB** | `goose_publisher` / `server_example_goose` | GOOSE frames on given interface | `sudo goose_publisher <if>` |
| **SV-PUB** | `iec61850_9_2_LE_example` / `sv_publisher` | 9-2LE / generic SV stream | `sudo iec61850_9_2_LE_example <if>` |
| **SIM-SELF** | Kujang `IEDSimulator` (**future** — deferred 2026-11-30) | built from bundled sample SCL | in-process |

Ports/arguments of examples that are not configurable on the command line are used as provided; where an example hard-codes port 102, the CI step uses `sudo` or the test is marked lab-only. (OQ-14, binding the future simulator to port 102, is deferred with the simulator.)

### 3.2 Machines
- CI: GitHub-hosted `macos-15` runners (`macos-14` retired by GitHub in Nov 2026).
- Lab: one Apple Silicon Mac (M-series, macOS 15) and one Intel Mac (macOS 14) with USB/Thunderbolt Ethernet adapters; managed switch with VLAN support and port mirroring.

### 3.3 Test data
- SCL fixtures: libiec61850 `tools/model_generator/*.icd/.scd` (`sampleModel.icd`, `sampleModel_with_dataset.icd`, `complexModel.icd`, `simpleIO_direct_control_goose.scd`, `sampleModel_errors.icd`), example `.cid` files, and Kujang-authored negative fixtures.
- Oracle: `.cfg` produced by libiec61850's `genconfig.jar` for each fixture (generated once, committed under `Tests/Fixtures/oracle/`).

## 4. Entry / exit criteria

| Release | Entry | Exit |
|---|---|---|
| v0.1 | XCFramework builds in CI; IED-BASIC and IED-CTRL start | 100 % of v0.1 TCs pass; no open P1/P2 bugs; `IEC61850Kit` coverage ≥ 70 % |
| v0.2 | v0.1 exit met; lab Mac has ChmodBPF-style BPF access | 100 % v0.1–v0.2 TCs; GOOSE TCs pass on lab Mac; coverage ≥ 75 % |
| v1.0 | v0.2 exit met | All TCs pass; soak (TC-NFR-05) and a11y audit passed; interop matrix ≥ 3 targets; coverage ≥ 80 % |

Severity: P1 crash / data corruption / unsafe control; P2 feature broken, no workaround; P3 workaround exists; P4 cosmetic.

## 5. Test cases

Legend — **Lvl**: L1–L6; **Rel**: release where the TC becomes mandatory.

### 5.1 Connection & profiles

| ID | Title | Steps (abridged) | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|---|
| TC-CON-01 | Create/edit/delete profile | Create profile, edit port, duplicate, delete | Persisted atomically; list updates | FR-001 | L1/L5 | 0.1 |
| TC-CON-02 | Secrets in Keychain | Save password; inspect profiles.json | JSON has no secret; Keychain item exists | FR-002, NFR-SEC-04 | L2 | 0.1 |
| TC-CON-03 | Export/import JSON | Export 3 profiles; import on clean user | Identical non-secret fields | FR-003 | L1 | 0.1 |
| TC-CON-04 | ACSE password auth | Connect to IED-AUTH with right/wrong password | Right → connected; wrong → auth error message | FR-007 | L2 | 0.1 |
| TC-CON-05 | Connect / state updates | Connect to IED-BASIC | States connecting → connected emitted in order | FR-004 | L2 | 0.1 |
| TC-CON-06 | Release and abort | Release; reconnect; abort | Server sees close; no leaks | FR-005 | L2 | 0.1 |
| TC-CON-07 | Connection loss | Kill IED-BASIC while connected | Banner, values stale ≤ request timeout; reconnect back-off when enabled | FR-006, NFR-REL-03 | L2 | 0.1 |
| TC-CON-08 | Timeouts | Connect to blackhole IP | Fails within connect timeout ±10 % | FR-001 | L2 | 0.1 |
| TC-CON-09 | Server identity | Connect to IED-BASIC; Identify | Vendor/model/revision shown or "not provided" | FR-008 | L2 | 0.2 |
| TC-CON-10 | Two concurrent sessions | Connect IED-BASIC and IED-CTRL in two windows | Independent operation, no cross-talk | FR-126 | L2 | 1.0 |

### 5.2 Browse

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-BRW-01 | List LDs | `simpleIOGenericIO` listed for IED-BASIC | FR-010 | L2 | 0.1 |
| TC-BRW-02 | Lazy expand LN/DO/DA | Children match server directory; no request until expand | FR-011 | L2 | 0.1 |
| TC-BRW-03 | FC and type | `GGIO1.SPCSO1.stVal` FC=ST BOOLEAN; `ctlModel` FC=CF | FR-012 | L2 | 0.1 |
| TC-BRW-04 | Full discovery + cancel | Completes; cancel stops ≤ 500 ms | FR-013, NFR-PERF-03 | L2 | 0.1 |
| TC-BRW-05 | Datasets & RCBs per LN | `LLN0` lists `Events`, `Measurements`, RCBs | FR-014 | L2 | 0.1 |
| TC-BRW-06 | Search/filter | Filter "SPCSO" + FC=ST returns expected rows | FR-015 | L1/L5 | 0.1 |
| TC-BRW-07 | Copy reference | Clipboard = `simpleIOGenericIO/GGIO1.SPCSO1.stVal` | FR-016 | L5 | 0.1 |
| TC-BRW-08 | Glossary | Selecting FC=CO shows explanation in en and id | FR-017 | L5 | 0.2 |

### 5.3 Read / write / watch

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-RW-01 | Read basic types | BOOLEAN, INT, FLOAT, VisString, Quality, Timestamp decoded correctly (cross-check with libiec61850 `iec61850_client_example1` output) | FR-020, FR-021 | L2 | 0.1 |
| TC-RW-02 | Read structure | Reading DO returns structure tree in model order | FR-020 | L2 | 0.1 |
| TC-RW-03 | Quality decoding | Unit: all validity + detailQual bit combos round-trip | FR-021 | L1 | 0.1 |
| TC-RW-04 | Timestamp flags | Unit: leapSecondKnown, clockFailure, clockNotSynchronized, accuracy | FR-021 | L1 | 0.1 |
| TC-RW-05 | Write with validation | Out-of-range INT rejected client-side; valid write succeeds and reads back | FR-022 | L1/L2 | 0.1 |
| TC-RW-06 | Write error mapping | Write to read-only attribute → human-readable "access denied" + raw code | FR-023 | L2 | 0.1 |
| TC-RW-07 | Watch polling | 50 attributes @ 1 s for 2 min: no missed cycles | FR-024, NFR-PERF-04 | L2 | 0.1 |
| TC-RW-08 | Stale detection | Stop server; row stale after 3 × interval | FR-026 | L2 | 0.1 |
| TC-RW-09 | Poll as dataset | One MMS request per cycle for `Events` | FR-025 | L2 | 0.2 |

### 5.4 Control (IED-CTRL)

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-CTL-01 | Detect ctlModel | SPCSO1..4 show direct-normal, sbo-normal, direct-enhanced, sbo-enhanced | FR-030 | L2 | 0.1 |
| TC-CTL-02 | Direct normal operate | SPCSO1 true → stVal true | FR-031 | L2 | 0.1 |
| TC-CTL-03 | SBO normal | Select then operate SPCSO2 → success; operate without select → failure with LastApplError | FR-032, FR-037 | L2 | 0.1 |
| TC-CTL-04 | Direct enhanced + CommandTermination | SPCSO3 operate → positive termination shown | FR-033 | L2 | 0.1 |
| TC-CTL-05 | SBO enhanced | selectWithValue + operate SPCSO4 → termination | FR-034 | L2 | 0.1 |
| TC-CTL-06 | Cancel | Select SPCSO2, cancel, operate → rejected | FR-035 | L2 | 0.1 |
| TC-CTL-07 | Parameters | orCat/orIdent/ctlNum/test passed (verified via the `ctlNum` / client address printed by `server_example_control`'s check and control handlers, captured from its stdout) | FR-036 | L2 | 0.1 |
| TC-CTL-08 | Negative + AddCause | Operate SPCSO4 (sbo-enhanced) on IED-CTRL without a prior select → command refused; LastApplError / AddCause shown in plain language (record the exact AddCause returned) | FR-037 | L2 | 0.1 |
| TC-CTL-09 | Confirmation not bypassable | UI test: Return key does not operate; sheet required | FR-038, NFR-SEC-01 | L5 | 0.1 |
| TC-CTL-10 | SBO timeout countdown | Countdown equals sboTimeout; expiry → operate rejected | FR-039 | L2/L5 | 0.2 |

### 5.5 Reports (IED-BASIC)

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-RPT-01 | List RCBs | EventsRCB (URCB), EventsBRCB (BRCB), indexed and pre-configured RCBs listed with attributes | FR-040 | L2 | 0.1 |
| TC-RPT-02 | Set attributes with mask | Only changed attributes written (verify server RCB event log) | FR-041 | L2 | 0.1 |
| TC-RPT-03 | Enable + dchg reports | Change value on server → report with reason dchg | FR-042, FR-043 | L2 | 0.1 |
| TC-RPT-04 | GI | Trigger GI → report with reason GI for all members | FR-042 | L2 | 0.1 |
| TC-RPT-05 | Integrity period | IntgPd 1000 ms → periodic reports ±10 % | FR-041, FR-043 | L2 | 0.1 |
| TC-RPT-06 | Reports update watch list | Watched member shows source "report" | FR-044 | L2 | 0.1 |
| TC-RPT-07 | Cleanup on disconnect | RCB disabled after disconnect (read via second client) | FR-045 | L2 | 0.1 |
| TC-RPT-08 | BRCB resync by EntryID | Disconnect, change values, reconnect with stored EntryID → buffered reports received | FR-046 | L2 | 0.2 |

### 5.6 Datasets

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-DS-01 | Dataset directory | `Events` members match SCL FCDAs | FR-050 | L2 | 0.1 |
| TC-DS-02 | Read dataset values | Values equal individual reads | FR-051 | L2 | 0.1 |
| TC-DS-03 | Write dataset values | Writable members updated; error per member shown | FR-052 | L2 | 0.2 |
| TC-DS-04 | Create/delete dynamic dataset | Persistent and `@` association-specific datasets created, used by URCB, deleted | FR-053 | L2 | 0.2 |

### 5.7 Files and logs

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-FILE-01 | Directory listing | Matches server file store; continuation handled | FR-060 | L2 | 0.2 |
| TC-FILE-02 | Download | SHA-256 of downloaded file equals source | FR-061 | L2 | 0.2 |
| TC-FILE-03 | Upload | File appears on server (if example supports set file) | FR-062 | L2 | 0.2 |
| TC-FILE-04 | Delete / rename | Confirmed; server state updated | FR-063 | L2 | 0.2 |
| TC-FILE-05 | Large file progress & cancel | 50 MB file: progress monotonic; cancel leaves no partial file | FR-061 | L2 | 0.2 |
| TC-LOG-01 | LCB read/enable | LogEna toggled via FC=LG writes | FR-065 | L2 | 0.2 |
| TC-LOG-02 | Query by time | Entries within range; ordered; paged | FR-066 | L2 | 0.2 |
| TC-LOG-03 | Query after entry | Returns only newer entries | FR-066 | L2 | 0.2 |

### 5.8 GOOSE (L3 — needs BPF)

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-GOOSE-01 | Interface list & raw status | Interfaces listed; status reflects helper/ChmodBPF/none | FR-070, FR-124 | L3 | 0.2 |
| TC-GOOSE-02 | Observe all | Frames from GOOSE-PUB listed with correct APPID, gocbRef, datSet, confRev | FR-071 | L3 | 0.2 |
| TC-GOOSE-03 | Subscribe filter | Only selected gocbRef shown; validity true | FR-072 | L3 | 0.2 |
| TC-GOOSE-04 | Header fields | stNum/sqNum/TAL/test/ndsCom/timestamp equal Wireshark dissection of same capture | FR-073 | L3 | 0.2 |
| TC-GOOSE-05 | stNum change highlight | Value change on publisher → highlight and event | FR-074 | L3 | 0.2 |
| TC-GOOSE-06 | TAL expiry | Stop publisher → stream offline after TAL | FR-074 | L3 | 0.2 |
| TC-GOOSE-07 | Event export | CSV rows = events; RFC 4180 | FR-075, FR-115 | L1/L3 | 0.2 |
| TC-GOOSE-08 | GoCB via MMS | Read/enable GoCB on `server_example_goose` | FR-076 | L2 | 0.2 |
| TC-GOOSE-09 | Publish frame | Kujang publisher → libiec61850 `goose_subscriber` example decodes values | FR-077 | L3 | 1.0 |
| TC-GOOSE-10 | Retransmission curve | Intervals follow MinTime→MaxTime curve ±2 ms (lab) | FR-078 | L3 | 1.0 |
| TC-GOOSE-11 | Stop on sleep/quit | Publishing stops on quit, sleep, interface down | FR-079 | L3 | 1.0 |
| TC-GOOSE-12 | VLAN tagged | VLAN ID/prio set; observed on mirrored port | FR-077 | L4 | 1.0 |

### 5.9 Sampled Values (L3)

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-SV-01 | Stream list | SV-PUB stream listed with svID, APPID, confRev, smpSynch | FR-080 | L3 | 1.0 |
| TC-SV-02 | 9-2LE scaling | Unit: INT32 → A (×0.001) / V (×0.01); quality decoded | FR-081 | L1 | 1.0 |
| TC-SV-03 | Scope rendering | 8 channels shown, ≥ 30 fps, legend RMS values | FR-082 | L3/L5 | 1.0 |
| TC-SV-04 | RMS accuracy | Unit: synthetic sine 80 smp/cycle → RMS error < 0.1 % | FR-082 | L1 | 1.0 |
| TC-SV-05 | smpCnt continuity | Injected gaps/duplicates (synthetic frames via `SVReceiver_handleL2Message`) counted correctly | FR-082 | L1 | 1.0 |
| TC-SV-06 | Capture to CSV | N samples exported with smpCnt and channel values | FR-084 | L1/L3 | 1.0 |
| TC-SV-07 | Throughput | 4 800 frames/s for 10 min: zero decoder drops | NFR-PERF-07 | L6 | 1.0 |

### 5.10 SCL

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-SCL-01 | Open file types | `.icd .cid .iid .scd .ssd` open via menu, drag-drop, Finder | FR-090 | L5 | 0.2 |
| TC-SCL-02 | Parse fixtures | All §3.3 fixtures parse; counts of LD/LN/DO/DA match oracle `.cfg` | FR-091 | L1 | 0.2 |
| TC-SCL-03 | Error fixture | `sampleModel_errors.icd` produces findings with line numbers | FR-092 | L1 | 0.2 |
| TC-SCL-04 | Negative rules | Missing DOType, duplicate LN, dangling FCDA, RCB → missing dataset each detected | FR-092 | L1 | 0.2 |
| TC-SCL-05 | XSD validation | With user-supplied schema folder: valid file passes, broken file fails | FR-093 | L2 | 0.2 |
| TC-SCL-06 | Large SCD performance | 20 MB synthetic SCD parses within NFR-PERF-08 | NFR-PERF-08 | L6 | 0.2 |
| TC-SCL-07 | Labels in session | Loaded SCL adds CDC/desc to live tree | FR-096 | L2 | 0.2 |
| TC-SCL-08 | Communication section | `simpleIO_direct_control_goose.scd`: IP, GSE MAC/APPID/VLAN/MinTime/MaxTime displayed | FR-094 | L1/L5 | 0.2 |
| TC-SCL-09 | Connect to this IED | Profile pre-filled with IP from ConnectedAP | FR-095 | L5 | 0.2 |
| TC-SCL-10 | Subscriber from SCL | GSE entry pre-configures subscriber | FR-097 | L3 | 1.0 |

### 5.11 Simulator — future

> Deferred 2026-11-30 with the simulator (F-17). Kept for reference; not part of v0.1 – v1.0 exit criteria.

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-SIM-01 | Build model from SCL | Model built for each fixture without error | FR-100 | L1 | Future |
| TC-SIM-02 | Model equivalence | Kujang-built model vs `.cfg`-loaded model: identical directory tree & types (compared via MMS browse of both servers) | FR-100, FR-101 | L2 | Future |
| TC-SIM-03 | Load .cfg | `server_example_config_file` model loads and serves | FR-101 | L2 | Future |
| TC-SIM-04 | Start/stop & port | Starts on 10102; stop frees port | FR-102 | L2 | Future |
| TC-SIM-05 | Client indication | Connect from Kujang client → client listed | FR-103 | L2 | Future |
| TC-SIM-06 | Live value → report | Edit value → client receives dchg report | FR-104 | L2 | Future |
| TC-SIM-07 | Port 102 binding | Bind to 102 as normal user on macOS 14 and 15 (record result) | FR-102 **[OQ-14]** | L4 | Future |
| TC-SIM-08 | Control behaviours | Accept/mirror, reject with AddCause, delay → client sees expected outcomes | FR-105 | L2 | Future |
| TC-SIM-09 | Self-test suite | Run TC-BRW/RW/CTL/RPT subsets against SIM-SELF | FR-100 – FR-105 | L2 | Future |
| TC-SIM-10 | GOOSE from simulator | GoCB enabled → frames seen by libiec61850 `goose_subscriber` | FR-107 | L3 | Future |

### 5.12 TLS

| ID | Title | Expected | FR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-TLS-01 | TLS connect | Connect to IED-TLS with example certs | FR-110 | L2 | 0.2 |
| TC-TLS-02 | Wrong CA | Chain validation fails with clear message | FR-110, NFR-SEC-05 | L2 | 0.2 |
| TC-TLS-03 | Pinned certificate | "Allow only known" accepts pinned, rejects other | FR-110 | L2 | 0.2 |
| TC-TLS-04 | TLS events logged | Handshake events in activity log; no key material | FR-111, FR-112 | L2 | 0.2 |
| TC-TLS-05 | Version bounds | min TLS 1.3 against 1.2-only server fails as expected (mbedTLS 3.6 build) | FR-110, FR-113 | L2 | 0.2 |

### 5.13 Helper

> "Later" = once releases are Developer ID signed (needs a Kujang-owned developer account). Ad-hoc builds use ChmodBPF-style access, covered by TC-HLP-04/05.

| ID | Title | Expected | FR / NFR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-HLP-01 | Install / approve / uninstall | SMAppService registration, approval flow, clean removal | FR-123 | L4 | Later |
| TC-HLP-02 | Caller verification | XPC call from unsigned test binary rejected | NFR-SEC-03 | L3 | Later |
| TC-HLP-03 | Minimal API | Fuzz XPC inputs (bad interface names, filters) → errors, no crash | NFR-SEC-03 | L3 | Later |
| TC-HLP-04 | Graceful degradation | Without helper, MMS fully works; GOOSE shows onboarding | FR-124 | L5 | 0.2 |
| TC-HLP-05 | ChmodBPF detection | With access_bpf permissions set, app uses stock HAL | FR-124 | L4 | 0.2 |

### 5.14 Export, UI, localization, build, licence

| ID | Title | Expected | FR / NFR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-EXP-01 | Watch list CSV | Header, ISO 8601 UTC ms, `.` decimals, RFC 4180 quoting | FR-115, NFR-L10N-03 | L1 | 0.1 |
| TC-EXP-02 | Report CSV | One row per member per report | FR-115 | L1 | 0.1 |
| TC-EXP-03 | Activity log | Each service call logged with duration/result | FR-116 | L2 | 0.1 |
| TC-EXP-04 | No secrets in logs | Grep os_log/CSV for test password → none | FR-117, NFR-SEC-04 | L2 | 0.1 |
| TC-UI-01 | Light/dark/system | Snapshot tests for key screens in both modes | FR-120 | L5 | 0.1 |
| TC-UI-02 | Token usage | Lint: no hard-coded colors outside PastelTheme.swift | NFR-ACC-01 | L1 | 0.1 |
| TC-UI-03 | VoiceOver primary flows | Connect → browse → read → operate completable | NFR-ACC-03 | L5 | 0.1 |
| TC-UI-04 | Keyboard-only | Same flows without mouse | NFR-ACC-03 | L5 | 0.1 |
| TC-UI-05 | Reduce Motion / Increase Contrast | Settings respected | NFR-ACC-04 | L5 | 0.2 |
| TC-UI-06 | Indonesian complete | 0 untranslated strings in `id` | FR-125, NFR-L10N-01 | L1 | 1.0 |
| TC-UI-07 | Pseudo-localization | +40 % expansion: no truncation in key screens | NFR-L10N-04 | L5 | 0.2 |
| TC-UI-08 | Welcome window | Recents, actions, links work | FR-121 | L5 | 0.1 |
| TC-BLD-01 | Clean build | Fresh clone → `scripts/bootstrap.sh` → app builds | F-24 | CI | 0.1 |
| TC-BLD-02 | Universal binary | `lipo -info` shows arm64 x86_64 for the app (and helper, when present) | NFR-MNT-04 | CI | 0.1 |
| TC-BLD-03 | Strict concurrency | Swift 6 mode, zero warnings | NFR-MNT-02 | CI | 0.1 |
| TC-BLD-04 | Notarization | `spctl -a -vv` accepts DMG app; stapler validate ok (once a Kujang-owned developer account exists) | NFR-SEC-06 | CI | Later |
| TC-BLD-05 | Ad-hoc signed DMG | `codesign -dv` reports `Signature=adhoc`; arm64 and x86_64 slices launch; SHA-256 in release notes matches the asset | NFR-SEC-06 | CI | 0.1 |
| TC-BLD-06 | Gatekeeper bypass docs | On clean macOS 14 and 15 VMs, the README steps (Open Anyway; `xattr -dr com.apple.quarantine`) open the downloaded app | NFR-SEC-06 | L5 | 0.1 |
| TC-BLD-07 | App Store edition build | `KUJANG_APPSTORE` scheme builds with App Sandbox; `codesign -d --entitlements -` shows only sandbox, network.client and user-selected files; no `bpfhelper`, no `Ethernet_*` symbols (`nm`) | NFR-SEC-07 | CI | Future |
| TC-LIC-01 | Acknowledgements | About lists libiec61850 version string (from `LibIEC61850_getVersionString`), MZ Automation, GPLv3, mbedTLS, fonts | FR-122, SRS §7 | L5 | 0.1 |

### 5.15 Non-functional

| ID | Title | Expected | NFR | Lvl | Rel |
|---|---|---|---|---|---|
| TC-NFR-01 | Main-thread hitches | Time Profiler: no hitch > 100 ms during discovery/report storm | NFR-PERF-01 | L6 | 0.1 |
| TC-NFR-02 | LN expand latency | ≤ 1 s for 500 attributes (with 5 ms delay added via macOS Network Link Conditioner / `dnctl` on the loopback path to IED-BASIC) | NFR-PERF-02 | L6 | 0.1 |
| TC-NFR-03 | Report storm | 500 reports/s for 60 s: none dropped | NFR-PERF-05 | L6 | 0.1 |
| TC-NFR-04 | GOOSE rate | 2 000 frames/s aggregate processed | NFR-PERF-06 | L6 | 0.2 |
| TC-NFR-05 | 8-hour soak | Reports + polling + GOOSE: memory growth < 50 MB; Leaks clean | NFR-REL-02 | L6 | 1.0 |
| TC-NFR-06 | Malformed responses | Fuzzed server responses (corpus from libiec61850 `fuzz/` targets where applicable) → no crash | NFR-REL-01 | L6 | 1.0 |
| TC-NFR-07 | Cold launch | ≤ 2 s on M1 | NFR-PERF-09 | L6 | 0.1 |

## 6. Interoperability matrix (L4)

| Target | Type | MMS | Control | Reports | Files | GOOSE | SV | TLS | Result / date |
|---|---|---|---|---|---|---|---|---|---|
| libiec61850 examples (v1.6.2.1) | reference | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | CI |
| Kujang client ↔ IEDScout simulated IED (trial licence) | commercial | planned | planned | planned | — | planned | — | — | — |
| Real IED #1 (vendor/model TBD) | relay | planned | planned | planned | planned | planned | — | — | **[OQ-6]** |
| Real IED #2 / merging unit (TBD) | MU | planned | — | planned | — | — | planned | — | **[OQ-6]** |
| Wireshark dissection | analyser | cross-check frames for TC-GOOSE-04 / TC-SV-01 | | | | ✓ | ✓ | — | lab |

Interop reports use an issue template capturing IED vendor/model/firmware, SCL edition, tested services, pcap (sanitised).

## 7. Automation and CI mapping

- `swift test --package-path Packages/IEC61850Kit` → L1.
- `scripts/run-test-ieds.sh start` launches IED-BASIC/CTRL/FILES/TLS in background, writes PIDs; tests read ports from env (`KUJANG_IED_BASIC=127.0.0.1:10102`); `stop` in an `always()` step.
- L3 tests tagged `.tags(.rawEthernet)`; enabled when `KUJANG_RAW_ETHERNET=1` and the runner grants BPF access.
- Results: `.xcresult` bundles and coverage (llvm-cov) uploaded as artifacts; README badges for CI and coverage.

## 8. Risks for testing

| Risk | Mitigation |
|---|---|
| Hosted runners may not allow BPF / multicast as needed | Lab Mac nightly job (self-hosted runner) **[OQ-17]** |
| Example servers hard-code ports or need root | Run with sudo in CI or mark lab-only; never patch upstream examples |
| Real-IED access limited | libiec61850 example servers + community interop reports |
| Timing tests flaky on shared runners | Generous tolerances in CI; strict tolerances only in lab |
