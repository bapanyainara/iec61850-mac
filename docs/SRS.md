# Kujang IEC 61850 — Software Requirements Specification (SRS)

*Structured after ISO/IEC/IEEE 29148:2018 (software requirements specification content).*

| | |
|---|---|
| **Product** | Kujang IEC 61850 (`bapanyainara/iec61850-mac`) |
| **Version** | 0.2 draft · 30 Nov 2026 — updated with owner decisions (distribution, signing, simulator deferred, macOS 14) |
| **Author** | Alli Nur Magribi |
| **Related** | PRD.md (features F-xx, stories US-xx), SAD.md, UI-UX-SPEC.md, TEST-PLAN.md |

---

## 0. Executive summary

**English.** This SRS turns the PRD into verifiable requirements. It defines 90+ functional requirements (FR-001 … FR-129, grouped by area: connection, discovery, data access, control, reporting, datasets, files, logs, GOOSE, Sampled Values, SCL, simulator (deferred to a future release), TLS, export and application) and non-functional requirements for performance, reliability, security, accessibility, localization (English and Bahasa Indonesia) and maintainability. Every requirement is grounded in an API that libiec61850 v1.6.2.x actually provides; where Kujang must build something itself (for example a native SCL-to-model loader, or GOOSE retransmission timing) this is stated explicitly. The document also specifies external interfaces (MMS over TCP/TLS, Ethernet via BPF, file formats), macOS constraints (an ad-hoc-signed MVP DMG while the project has no Apple developer account, a future sandboxed Mac App Store edition without raw-Ethernet access, hardened runtime, BPF privileges), GPLv3 compliance obligations arising from linking libiec61850, and a traceability matrix from PRD features to requirements and test cases.

**Bahasa Indonesia.** SRS ini menerjemahkan PRD menjadi kebutuhan yang dapat diverifikasi. Dokumen ini mendefinisikan 90+ kebutuhan fungsional (FR-001 … FR-129, dikelompokkan per area: koneksi, discovery, akses data, kontrol, report, dataset, file, log, GOOSE, Sampled Values, SCL, simulator (ditunda ke rilis mendatang), TLS, ekspor, dan aplikasi) serta kebutuhan non-fungsional untuk performa, keandalan, keamanan, aksesibilitas, lokalisasi (Inggris dan Bahasa Indonesia), dan kemudahan pemeliharaan. Setiap kebutuhan berpijak pada API yang benar-benar disediakan libiec61850 v1.6.2.x; bila Kujang harus membangun sesuatu sendiri (misalnya pemuat model SCL native, atau pengaturan waktu retransmisi GOOSE), hal itu dinyatakan secara eksplisit. Dokumen ini juga menetapkan antarmuka eksternal (MMS via TCP/TLS, Ethernet via BPF, format file), batasan macOS (DMG MVP ber-tanda-tangan ad-hoc selama proyek belum memiliki akun Apple developer, edisi Mac App Store ber-sandbox di masa depan tanpa akses Ethernet mentah, hardened runtime, hak akses BPF), kewajiban kepatuhan GPLv3 akibat menautkan libiec61850, dan matriks keterlacakan dari fitur PRD ke kebutuhan dan kasus uji.

---

## 1. Introduction

### 1.1 Purpose
Specify the externally observable behaviour and quality attributes of Kujang IEC 61850 so that design (SAD), UI (UI-UX-SPEC) and verification (TEST-PLAN) can be derived and traced.

### 1.2 Scope
Kujang IEC 61850 is a macOS desktop application acting as:
- an **IEC 61850 MMS client** (IEC 61850-8-1 mapping) for one or more IEDs;
- a **GOOSE subscriber/monitor and publisher** (IEC 61850-8-1, Layer 2);
- a **Sampled Values subscriber** for IEC 61850-9-2 streams, with a viewer specialised for the UCA 9-2LE profile;
- an **SCL reader** (IEC 61850-6). An **IED simulator** (libiec61850 server) is specified in §3.12 but deferred to a future release.

It is built on libiec61850 (C) through a Swift package, `IEC61850Kit`.

### 1.3 Product perspective
A standalone, offline desktop app. No server components, accounts or telemetry. An optional privileged helper (launchd daemon) provides raw Ethernet access for GOOSE/SV.

### 1.4 Definitions, acronyms, abbreviations

| Term | Meaning |
|---|---|
| ACSI | Abstract Communication Service Interface (IEC 61850-7-2) |
| AddCause | Additional cause diagnosis returned in a control LastApplError |
| BPF | Berkeley Packet Filter; `/dev/bpf*` devices used by libiec61850's BSD Ethernet HAL on macOS |
| BRCB / URCB | Buffered / Unbuffered Report Control Block |
| CDC | Common Data Class (IEC 61850-7-3), e.g. SPS, DPC, MV |
| CID / ICD / IID / SCD / SSD | SCL file types: Configured IED, IED Capability, Instantiated IED, System Configuration, System Specification Description |
| ctlModel | Control model: status-only, direct-with-normal-security, sbo-with-normal-security, direct-with-enhanced-security, sbo-with-enhanced-security |
| DA / DO / LN / LD | Data Attribute / Data Object / Logical Node / Logical Device |
| FC | Functional Constraint (ST, MX, CO, CF, SP, SG, SE, DC, EX, RP, BR, LG, GO, MS, US, SV, …) |
| GoCB / SvCB / LCB / SGCB | GOOSE / Sampled Value / Log / Setting-Group Control Block |
| GOOSE | Generic Object Oriented Substation Event |
| IED | Intelligent Electronic Device |
| MMS | Manufacturing Message Specification (ISO 9506) |
| SBO | Select Before Operate |
| SCL | Substation Configuration Language (IEC 61850-6) |
| SV / SMV | Sampled (Measured) Values (IEC 61850-9-2) |
| 9-2LE | UCA "Implementation Guideline for Digital Interface to Instrument Transformers using IEC 61850-9-2" (light edition): 80 samples/cycle (protection), 4 currents + 4 voltages, INT32 + quality |
| TAL | timeAllowedToLive of a GOOSE message |
| Nara Pastel | Shared Kujang UI color system (`PALETTE.md`) |

### 1.5 References
- libiec61850 v1.6.2.x README, API headers and CHANGELOG — https://github.com/mz-automation/libiec61850 · https://libiec61850.com · C API docs https://support.mz-automation.de/doc/libiec61850/c/latest/
- IEC 61850-6, -7-1, -7-2, -7-3, -7-4, -8-1, -9-2; IEC 62351-3/-4 (as implemented by libiec61850's TLS)
- ISO/IEC/IEEE 29148:2018
- GNU GPL v3 — https://www.gnu.org/licenses/gpl-3.0.html
- Apple: Hardened Runtime, Notarization, `SMAppService`, App Sandbox documentation
- Kujang Brand Guide v1.0; Nara Pastel PALETTE.md v1.0.0

### 1.6 Requirement conventions
- **Shall** = mandatory for the stated release; **should** = desirable.
- ID format `FR-nnn` (functional) and `NFR-xxx-nn` (non-functional). Gaps in numbering are intentional (reserved).
- **Rel.** column: release in which the requirement must be met (0.1, 0.2, 1.0).
- **Lib** column: the libiec61850 API family that backs the requirement, or **Kujang** where the app implements it itself.

## 2. Overall description

### 2.1 User classes
Protection/SCADA engineers, substation automation integrators, IED developers, students (see PRD §3). All users are assumed to be technical; none are assumed to be administrators of their Mac, except when installing the BPF helper.

### 2.2 Operating environment
- macOS 14 Sonoma or later; Apple Silicon and Intel (universal binary). (Confirmed 2026-11-30, PRD OQ-9.)
- Wired Ethernet recommended for GOOSE/SV; any IP network for MMS.
- libiec61850 v1.6.2.1 statically linked; optional mbedTLS 2.28 or 3.6 for TLS/R-Session.

### 2.3 Design and implementation constraints
- **C-1** UI shall be SwiftUI (AppKit interop allowed where SwiftUI lacks a control, e.g. large outline tables).
- **C-2** All protocol functionality shall go through libiec61850; Kujang shall not re-implement MMS/GOOSE/SV encoders or decoders.
- **C-3** v0.x/v1.0 releases are distributed as a DMG on GitHub Releases. The project has no Apple developer account yet, so release builds are **ad-hoc signed and not notarized**; the README documents the Gatekeeper bypass. Developer ID signing, Hardened Runtime enforcement and notarization follow once a Kujang-owned account exists (see §6.4). Bundle ID: `org.kujang.iec61850`.
- **C-4** App Sandbox is **not** enabled for the Direct (DMG) edition, because BPF access and helper integration are incompatible with it. The long-term Mac App Store edition (PRD §4.3) is sandboxed and therefore excludes the helper and raw Ethernet (no L2 GOOSE/SV). The code base shall keep the Ethernet HAL, helper client and GOOSE/SV UI behind a compile-time flag (`KUJANG_APPSTORE`) so both editions build from one source tree.
- **C-5** License: GPL-3.0-or-later for Kujang code (see §7).

### 2.4 Assumptions and dependencies
See PRD §10. libiec61850's GitHub repository is a read-only archive; upstream fixes come through MZ Automation's releases.

## 3. Functional requirements

### 3.1 Connection profiles and association (F-01, F-02)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-001 | The system shall let the user create, edit, duplicate, rename and delete connection profiles containing: name, host (IPv4/IPv6/DNS), TCP port (default 102; 3782 suggested when TLS is enabled), optional local bind address, connect timeout, request timeout, optional ACSE parameters (remote/local AP-title, AE-qualifier, P/S/T selectors), optional password authentication, TLS settings (FR-110), notes and color tag. | 0.1 | Kujang + `IedConnection_setConnectTimeout`, `_setRequestTimeout`, `_setLocalAddress`, `IsoConnectionParameters_*` |
| FR-002 | Profile secrets (passwords, private-key passphrases) shall be stored in the macOS Keychain; non-secret fields in the app's Application Support directory as JSON. | 0.1 | Kujang |
| FR-003 | The system shall import and export profiles as JSON without secrets. | 0.1 | Kujang |
| FR-004 | The system shall connect to an IED using the selected profile and display state (idle, connecting, connected, closing, closed/error) driven by connection state callbacks. | 0.1 | `IedConnection_create(Ex)`, `_connect(Async)`, `_installStateChangedHandler` |
| FR-005 | The system shall disconnect gracefully (release) and support abort. | 0.1 | `IedConnection_release`, `_abort`, `_close` |
| FR-006 | On unexpected connection loss the system shall notify the user, mark all live values stale (`status.offline`) and, if enabled in the profile, retry with exponential back-off (1 s → 30 s max). | 0.1 | `_installConnectionClosedHandler` + Kujang |
| FR-007 | The system shall support ACSE password authentication when configured. | 0.1 | `AcseAuthenticationParameter_*` via `IsoConnectionParameters` |
| FR-008 | The system should display server identity (vendor, model, revision) when the server provides MMS Identify. | 0.2 | `IedConnection_getMmsConnection` → `MmsConnection_identify` |

### 3.2 Model discovery and browsing (F-03, F-23)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-010 | The system shall list the server's logical devices after connecting. | 0.1 | `IedConnection_getLogicalDeviceList` / `_getServerDirectory` |
| FR-011 | The system shall lazily expand LDs into LNs, LNs into DOs, and DOs into DAs (including nested structures and arrays), retrieving the directory only when a node is expanded. | 0.1 | `_getLogicalDeviceDirectory`, `_getLogicalNodeDirectory`, `_getDataDirectory(FC/ByFC)` |
| FR-012 | For each DA the system shall show FC and MMS type; for each DO the system shall show the CDC when it can be inferred (from SCL if loaded, otherwise from attribute structure heuristics, marked "inferred"). | 0.1 | `_getVariableSpecification` + Kujang |
| FR-013 | The system shall offer an optional "full discovery" that reads the complete model in the background with progress and cancel. | 0.1 | `_getLogicalDeviceVariables` (MMS name list) + Kujang |
| FR-014 | The system shall list datasets, report control blocks, GoCBs, SvCBs and LCBs per LN (from directory class ACSI_CLASS_*). | 0.1 (DS, RCB) / 0.2 (others) | `_getLogicalNodeDirectory` with ACSI class |
| FR-015 | The system shall provide search/filter by name, FC and CDC across discovered nodes. | 0.1 | Kujang |
| FR-016 | The system shall copy an object reference (e.g. `simpleIOGenericIO/GGIO1.SPCSO1.stVal`) and MMS-style name to the clipboard. | 0.1 | Kujang |
| FR-017 | The system should show glossary explanations for FCs, common CDCs and LN classes in an inspector panel. | 0.2 | Kujang (content) |

### 3.3 Data access (F-04, F-05)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-020 | The system shall read any DO/DA with a given FC and display the decoded value, including structures and arrays, as a tree. | 0.1 | `IedConnection_readObject(Async)` → `MmsValue` |
| FR-021 | The system shall decode quality (validity, detailQual bits, source, test, operatorBlocked) and timestamps (UTC, leap-second/clock-failure/not-synchronized flags, time accuracy). | 0.1 | `Quality_*`, `Timestamp_*` |
| FR-022 | The system shall write a DA using a type-specific editor that validates input against the MMS type (range for INTn/INTnU, enumerations, string length, bit-string size). | 0.1 | `_writeObject(Async)` |
| FR-023 | The system shall show write results, mapping `IedClientError`/MMS data access errors to human-readable messages (e.g. "object-access-denied", "temporarily-unavailable"). | 0.1 | `IedClientError` |
| FR-024 | The system shall maintain a watch list of pinned attributes, each with its own polling interval (100 ms – 60 s; default 1 s), and pause/resume. | 0.1 | Kujang + reads |
| FR-025 | The system shall batch polled attributes belonging to the same dataset into a single dataset read when the user selects "poll as dataset". | 0.2 | `_readDataSetValues` |
| FR-026 | The system shall flag a watched value as stale when no successful read occurred within 3 × interval. | 0.1 | Kujang |

### 3.4 Control (F-06)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-030 | The system shall detect a controllable DO (presence of `Oper` in FC=CO) and read its `ctlModel` (FC=CF) before offering control. | 0.1 | `ControlObjectClient_create(Ex)`, `_getControlModel` |
| FR-031 | The system shall support **direct-with-normal-security** (operate). | 0.1 | `ControlObjectClient_operate` |
| FR-032 | The system shall support **sbo-with-normal-security** (select by reading SBO, then operate). | 0.1 | `ControlObjectClient_select`, `_operate` |
| FR-033 | The system shall support **direct-with-enhanced-security** and show CommandTermination (positive/negative). | 0.1 | `_operate`, `_setCommandTerminationHandler` |
| FR-034 | The system shall support **sbo-with-enhanced-security** (SelectWithValue, operate, CommandTermination). | 0.1 | `_selectWithValue`, `_operate` |
| FR-035 | The system shall support cancel of a selected control. | 0.1 | `ControlObjectClient_cancel` |
| FR-036 | The control dialog shall let the user set ctlVal (typed per `ctlVal` type), origin (orCat, orIdent), ctlNum, test flag, interlock-check and synchro-check, and operate time (`T`) handling. | 0.1 | `_setOrigin`, `_setCtlNum`, `_setTestMode`, `_setInterlockCheck`, `_setSynchroCheck`, `_useConstantT` |
| FR-037 | On failure the system shall display LastApplError (error, AddCause, ctlNum) in plain language. | 0.1 | `_getLastApplError`, `_getLastError` |
| FR-038 | Every operate shall require explicit confirmation in a sheet that names the object reference, control model and value; the confirmation step shall not be bypassable by default (an "expert mode" may skip it per session). | 0.1 | Kujang |
| FR-039 | The SBO dialog shall show the select timeout countdown if `sboTimeout` (FC=CF) is readable. | 0.2 | read CF + Kujang |

### 3.5 Reporting (F-07)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-040 | The system shall list BRCBs and URCBs with their current attributes. | 0.1 | `IedConnection_getRCBValues` → `ClientReportControlBlock_*` |
| FR-041 | The system shall let the user set RptID, DatSet, TrgOps (dchg, qchg, dupd, period, GI), OptFlds, BufTm, IntgPd, Resv (URCB), ResvTms (BRCB, Ed2), PurgeBuf and EntryID, writing only changed attributes. | 0.1 | `ClientReportControlBlock_set*`, `IedConnection_setRCBValues` with parameter mask |
| FR-042 | The system shall enable/disable an RCB and trigger a General Interrogation. | 0.1 | `_setRptEna`, `_setGI`, `IedConnection_triggerGIReport` |
| FR-043 | The system shall receive reports and show each report with time of arrival, RptID, SeqNum, EntryID, timestamp, dataset, and per-member value with reason for inclusion. | 0.1 | `IedConnection_installReportHandler`, `ClientReport_*` |
| FR-044 | Report events shall be available to the watch list (a watched attribute updated by a report shows source "report"). | 0.1 | Kujang |
| FR-045 | The system shall uninstall report handlers and disable RCBs it enabled when disconnecting, if the user chose "clean up on disconnect" (default on). | 0.1 | `_uninstallReportHandler`, `_setRCBValues` |
| FR-046 | For BRCBs the system should allow resynchronisation from a stored EntryID after reconnect. | 0.2 | `_setEntryId` |

### 3.6 Datasets (F-08)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-050 | The system shall list datasets per LN/LD and show member references (FCDA). | 0.1 | `_getLogicalDeviceDataSets`, `_getDataSetDirectory` |
| FR-051 | The system shall read all dataset values in one request. | 0.1 | `_readDataSetValues` → `ClientDataSet_*` |
| FR-052 | The system shall write dataset values where the server allows. | 0.2 | `_writeDataSetValues` |
| FR-053 | The system shall create and delete dynamic datasets (persistent `LD/LN$Name` and association-specific `@Name`) from selected FCDAs. | 0.2 | `_createDataSet`, `_deleteDataSet` |

### 3.7 File services (F-10)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-060 | The system shall list a directory (name, size, last modified), with continuation when the server returns `moreFollows`. | 0.2 | `IedConnection_getFileDirectoryEx` |
| FR-061 | The system shall download a file to a user-selected location with progress and cancel. | 0.2 | `IedConnection_getFile(Async)` |
| FR-062 | The system shall upload a local file to the server. | 0.2 | `IedConnection_setFile(Async)` (uses MMS obtainFile; requires server-side support) |
| FR-063 | The system shall delete and rename server files after confirmation. | 0.2 | `_deleteFile`; rename via `MmsConnection_fileRename` |

### 3.8 Log service (F-11)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-065 | The system shall list LCBs and show/modify LogEna, DatSet, TrgOps, IntgPd and LogRef by reading/writing LCB attributes (FC=LG). | 0.2 | read/write (no dedicated client LCB object) |
| FR-066 | The system shall query a log by time range and "after entry", display journal entries (EntryID, time, variable, value, reason) and page with `moreFollows`. | 0.2 | `IedConnection_queryLogByTime`, `_queryLogAfter` → `MmsJournalEntry` |

### 3.9 GOOSE (F-12, F-13)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-070 | The system shall let the user pick a network interface (BSD name, e.g. `en7`) for GOOSE/SV and show whether raw access is available. | 0.2 | `Ethernet_isSupported` + Kujang helper status |
| FR-071 | **Monitor mode**: the system shall capture all GOOSE messages on the interface and list each distinct stream (src MAC, dst MAC, APPID, VLAN ID/prio, gocbRef, goID, datSet, confRev). | 0.2 | `GooseSubscriber_setObserver` (debug/testing mode per libiec61850 docs), `GooseReceiver_*` |
| FR-072 | **Subscribe mode**: the system shall subscribe to selected gocbRef/APPID/dst MAC with validation. | 0.2 | `GooseSubscriber_create`, `_setAppId`, `_setDstMac` |
| FR-073 | For each stream the system shall show stNum, sqNum, TAL, timestamp (T), test, ndsCom, simulation (if present), validity, parse errors and decoded dataset values. | 0.2 | `GooseSubscriber_get*`, `_isValid`, `_getParseError` |
| FR-074 | The system shall highlight stNum changes (state change, `protocol.goose`) and TAL expiry (no frame within TAL → `status.offline` + event). | 0.2 | Kujang (timers) |
| FR-075 | The system shall keep a per-stream event history (bounded ring buffer, default 10 000 events) exportable to CSV. | 0.2 | Kujang |
| FR-076 | The system shall read and write GoCB attributes (GoEna, GoID, DatSet, DstAddress, MinTime, MaxTime, ConfRev, NdsCom, FixedOffs) via MMS. | 0.2 | `IedConnection_getGoCBValues`, `_setGoCBValues`, `ClientGooseControlBlock_*` |
| FR-077 | **Publisher**: the system shall publish GOOSE with configurable dst MAC (01-0C-CD-01-xx-xx range suggested), APPID, VLAN ID/priority, gocbRef, datSet, goID, confRev, TAL, test, ndsCom and typed dataset values. | 1.0 | `GoosePublisher_create(Ex)`, `_set*`, `_publish` |
| FR-078 | The publisher shall send a state change (stNum++, sqNum=0) on value change and retransmit with a configurable curve from MinTime to MaxTime (Kujang-implemented scheduler; the standalone libiec61850 publisher sends one frame per `publish` call). | 1.0 | `_increaseStNum`, `_publish` + Kujang |
| FR-079 | The publisher shall display a prominent "Publishing on enX" banner and stop all publication on app quit, sleep, or interface loss. | 1.0 | Kujang |

### 3.10 Sampled Values (F-14)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-080 | The system shall list SV streams on the interface (APPID, svID, datSet, confRev, smpSynch, noASDU, sample rate if present). | 1.0 | `SVReceiver_*`, `SVSubscriber_ASDU_getSvId/_getConfRev/_getSmpSynch/_getSmpRate` |
| FR-081 | For a selected 9-2LE stream the system shall decode 8 channels (Ia, Ib, Ic, In, Va, Vb, Vc, Vn) as INT32 + quality and scale per 9-2LE (current 1 mA/LSB, voltage 10 mV/LSB). | 1.0 | `SVSubscriber_ASDU_getINT32`, `_getQuality` |
| FR-082 | The system shall display a scrolling waveform scope (selectable channels, time/div, auto-scale), RMS per channel (computed over one nominal cycle), frequency setting (50/60 Hz), frame rate and smpCnt continuity (missing/duplicate samples). | 1.0 | Kujang (DSP) |
| FR-083 | The system shall support a generic (non-9-2LE) view listing raw ASDU data size and a user-defined layout (offset → type). | 1.0 | `SVSubscriber_ASDU_get*` |
| FR-084 | The system shall freeze/capture a window of samples and export it to CSV. | 1.0 | Kujang |
| FR-085 | The system shall read/enable SvCBs via MMS. | 1.0 | `ClientSVControlBlock_*` |

### 3.11 SCL tools (F-15, F-16)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-090 | The system shall open `.icd`, `.cid`, `.iid`, `.scd`, `.ssd` (and `.xml`) files via File › Open, drag-and-drop and Finder "Open With". | 0.2 | Kujang (XML parser) |
| FR-091 | The system shall parse Header, Communication, IED (Services, AccessPoint, Server, LDevice, LN0/LN, DataSet, ReportControl, GSEControl, SampledValueControl, LogControl, DOI/DAI values) and DataTypeTemplates (LNodeType, DOType, DAType, EnumType). | 0.2 | Kujang |
| FR-092 | The system shall perform structural validation and report findings with severity and line numbers: unresolved type references, duplicate names, dataset FCDA pointing to non-existent data, control blocks referencing missing datasets, missing Communication addresses for control blocks. | 0.2 | Kujang |
| FR-093 | The system should validate against the IEC 61850-6 XSD when the user points to a schema folder (schemas are not bundled pending licence clarification). | 0.2 | Kujang (libxml2 schema validation) **[OQ-4]** |
| FR-094 | The system shall display the Communication section: SubNetworks, ConnectedAPs, IP/IP-SUBNET/IP-GATEWAY, OSI selectors, GSE (MAC-Address, APPID, VLAN-ID, VLAN-PRIORITY, MinTime, MaxTime) and SMV addresses. | 0.2 | Kujang |
| FR-095 | The system shall create a connection profile from a ConnectedAP ("Connect to this IED"). | 0.2 | Kujang |
| FR-096 | The system shall use a loaded SCL to label a live connection's tree with CDC, descriptions (`desc`, `dU`) and enumerations. | 0.2 | Kujang |
| FR-097 | The system shall pre-configure the GOOSE/SV subscriber from SCL GSE/SMV entries. | 1.0 | Kujang |

### 3.12 IED simulator (F-17) — deferred

> **Deferred 2026-11-30.** The simulator / IED server mode has moved out of v0.2 to a future release. The requirements below are kept for reference and are not part of v0.1 – v1.0 acceptance.

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-100 | The system shall build a server data model from a selected IED (and access point) in an SCL file by translating it into libiec61850 dynamic-model calls (IedModel/LogicalDevice/LogicalNode/DataObject/DataAttribute, DataSet, ReportControlBlock, GSEControlBlock, SVControlBlock, LogControlBlock, SettingGroupControlBlock), applying initial values from DAI/Val. | Future | `iec61850_dynamic_model.h` + Kujang SCL loader |
| FR-101 | As an alternative path, the system shall load a libiec61850 `.cfg` model file (as produced by the libiec61850 `genconfig` tool). | Future | `ConfigFileParser_createModelFromConfigFileEx` |
| FR-102 | The system shall start/stop the server on a user-selected TCP port (default 102, suggested 10102 for tests) and local IP. | Future | `IedServer_create(WithConfig)`, `_setLocalIpAddress`, `_start`, `_stop` |
| FR-103 | The system shall show connected clients and server events (association, RCB enable). | Future | `IedServer_setConnectionIndicationHandler`, `_setRCBEventHandler` |
| FR-104 | The system shall let the user edit DA values live; changes trigger reports per TrgOps. | Future | `IedServer_lockDataModel`, `_updateAttributeValue`/typed updates, `_unlockDataModel` |
| FR-105 | The system shall handle controls with per-object behaviour: accept and mirror ctlVal to stVal (default), reject with chosen AddCause, or delay (to test enhanced security / CommandTermination). | Future | `IedServer_setControlHandler`, `_setPerformCheckHandler`, `_setWaitForExecutionHandler` |
| FR-106 | The system should run scripted value changes (ramp, toggle, random walk) on selected attributes. | Future | Kujang |
| FR-107 | The system shall publish GOOSE for GoCBs in the model when raw access is available. | Future | `IedServer_setGooseInterfaceId`, `_enableGoosePublishing` |
| FR-108 | The simulator should serve files from a user-chosen directory and provide a log service backed by SQLite. | Future | `IedServer_setFilestoreBasepath`; `log_storage_sqlite.c` |
| FR-109 | The simulator should support TLS with user-provided certificates. | Future | `IedServer_createWithTlsSupport` / `_setTLSConfiguration` |

### 3.13 TLS (F-18)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-110 | The system shall connect with TLS when enabled in a profile, using: own certificate and private key (PEM/DER), CA certificates, optional allowed (pinned) peer certificates with "allow only known certificates", optional CRLs, chain validation on/off, min/max TLS version. | 0.2 | `TLSConfiguration_*`, `IedConnection_createWithTlsSupport` / `_setTLSConfiguration` |
| FR-111 | The system shall surface TLS events/alarms from libiec61850 in the activity log. | 0.2 | `TLSConfiguration_setEventHandler` |
| FR-112 | Private keys shall be read from user-selected files or Keychain and never copied into profile JSON. | 0.2 | Kujang |
| FR-113 | The build shall support mbedTLS 2.28 or 3.6 (as libiec61850 supports); release builds use 3.6. **[OQ-10]** | 0.2 | build |

### 3.14 Export and activity log (F-09)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-115 | The system shall export the watch list, a report session, GOOSE events, SV captures and log query results to CSV (UTF-8, comma, RFC 4180 quoting, ISO 8601 UTC timestamps with milliseconds, header row). | 0.1 (watch, reports) / later per feature | Kujang |
| FR-116 | The system shall keep a per-session activity log (timestamp, service, object reference, result, duration) viewable in a panel and exportable. | 0.1 | Kujang |
| FR-117 | The system shall write diagnostic logs via `os.Logger` (subsystem `org.kujang.iec61850`) without secrets. | 0.1 | Kujang |

### 3.15 Application (F-19 – F-22, F-24)

| ID | Requirement | Rel. | Lib |
|---|---|---|---|
| FR-120 | The system shall follow the system appearance and offer an override (Light / Dark / System) using Nara Pastel tokens. | 0.1 | Kujang |
| FR-121 | The system shall show a welcome window with recent profiles, "Open SCL…" and links to docs (a "Start simulator…" entry is added when the simulator ships). | 0.1 | Kujang |
| FR-122 | The system shall provide an About / Acknowledgements window listing libiec61850 (MZ Automation, GPLv3), mbedTLS, fonts and other components with their licences, the Kujang source URL and the exact libiec61850 version/commit. | 0.1 | Kujang + `LibIEC61850_getVersionString` |
| FR-123 | The system shall install, report status of, and uninstall the BPF helper on explicit user request only. | Developer ID builds (not ad-hoc, not App Store) | Kujang (`SMAppService`) |
| FR-124 | The system shall run MMS features without the helper and degrade GOOSE/SV gracefully ("Raw Ethernet access not available — how to enable"), including guided ChmodBPF-style setup in ad-hoc-signed builds. | 0.2 | Kujang |
| FR-125 | The system shall be localizable; English shall be the base; Bahasa Indonesia shall be complete for v1.0. | 0.1 / 1.0 | String Catalogs |
| FR-126 | The system shall support multiple windows/tabs, each with its own connection. | 1.0 | Kujang |

## 4. Non-functional requirements

### 4.1 Performance

| ID | Requirement |
|---|---|
| NFR-PERF-01 | UI shall remain responsive (main-thread hitch < 100 ms) during any network operation; no libiec61850 blocking call runs on the main actor. |
| NFR-PERF-02 | Expanding one LN with ≤ 500 attributes shall complete in ≤ 1 s on a LAN with ≤ 5 ms RTT. |
| NFR-PERF-03 | Full discovery of a 5 000-attribute model shall complete in ≤ 5 s (LAN) and be cancellable within 500 ms. |
| NFR-PERF-04 | The watch list shall sustain 200 attributes at 1 s interval without falling behind. |
| NFR-PERF-05 | Report handling shall process ≥ 500 reports/s without dropping (UI may coalesce redraws to 30 Hz). |
| NFR-PERF-06 | GOOSE monitor shall process ≥ 2 000 frames/s aggregated across streams. |
| NFR-PERF-07 | SV decoder shall keep up with one 9-2LE stream at 4 000 frames/s (50 Hz) or 4 800 frames/s (60 Hz) for ≥ 10 min with zero decoder drops (BPF buffer drops reported separately); scope renders at ≥ 30 fps. |
| NFR-PERF-08 | Opening a 20 MB SCD shall complete parsing in ≤ 5 s on Apple M1 / ≤ 10 s on a 2019 Intel MacBook Pro. |
| NFR-PERF-09 | Cold launch to welcome window ≤ 2 s on Apple M1. |

### 4.2 Reliability and availability

| ID | Requirement |
|---|---|
| NFR-REL-01 | Malformed or hostile server responses shall never crash the app; libiec61850 errors propagate as Swift errors. Fuzz-derived regressions from upstream are tracked by pinning the latest patched release. |
| NFR-REL-02 | All C resources (`IedConnection`, `MmsValue`, `LinkedList`, receivers) shall be released deterministically; no leaks in an 8-hour soak (Instruments/`leaks` clean). |
| NFR-REL-03 | Connection loss shall be detected within the request timeout or TCP keep-alive (libiec61850 `CONFIG_ACTIVATE_TCP_KEEPALIVE`). |
| NFR-REL-04 | Profiles and settings shall be written atomically; a crash shall not corrupt them. |
| NFR-REL-05 | Ring buffers shall bound memory: GOOSE events 10 000/stream, reports 50 000/session, SV capture ≤ 60 s by default. |

### 4.3 Security and safety

| ID | Requirement |
|---|---|
| NFR-SEC-01 | Control operations require explicit confirmation (FR-038). The control `test` flag defaults to off. Profiles tagged "Production" show a persistent `status.alarm` banner and require a second confirmation for operate. **[OQ-11]** |
| NFR-SEC-02 | GOOSE publishing requires an explicit, per-session arming action and visible indicator (FR-079). |
| NFR-SEC-03 | The BPF helper shall: run as a launchd daemon registered with `SMAppService`; accept XPC connections only from clients matching the app's code-signing requirement (team ID + bundle ID); expose only "open a configured BPF descriptor for interface X" and "status"; never execute arbitrary commands; log every request. |
| NFR-SEC-04 | Secrets live in the Keychain; no secrets in logs, CSV or crash reports. |
| NFR-SEC-05 | TLS defaults: TLS 1.2 minimum, chain validation on; disabling validation shows a persistent warning. |
| NFR-SEC-06 | Release artifacts publish SHA-256 checksums. MVP DMGs are ad-hoc signed (`codesign -s -`, required for Apple Silicon); once a Kujang-owned developer account exists they shall be Developer ID signed, notarized and stapled. |
| NFR-SEC-07 | The App Store edition shall run in the App Sandbox with only the network-client and user-selected-file entitlements, and shall contain no privileged helper or BPF code. |
| NFR-SEC-07 | Dependencies (libiec61850, mbedTLS) are pinned by version and hash; a security-update policy tracks upstream advisories (libiec61850 publishes GHSA advisories in its CHANGELOG). |

### 4.4 Usability and accessibility

| ID | Requirement |
|---|---|
| NFR-ACC-01 | All text/background pairs use Nara Pastel tokens certified WCAG 2.1 AA (4.5:1 text, 3:1 UI). |
| NFR-ACC-02 | Status is never conveyed by color alone: chips carry text labels and SF Symbols. |
| NFR-ACC-03 | Every interactive element has an accessibility label; tree and tables are navigable with VoiceOver and keyboard (arrow keys, ⌘F, ⌘R read, ⌘E write, ⌘K command palette). |
| NFR-ACC-04 | Respect "Reduce Motion" (no animated scope sweep; discrete updates) and "Increase Contrast" (use `border.strong`). |
| NFR-ACC-05 | Minimum hit target 24 × 24 pt; table density options (compact / regular). |

### 4.5 Localization

| ID | Requirement |
|---|---|
| NFR-L10N-01 | Languages: English (`en`, base) and Bahasa Indonesia (`id`). |
| NFR-L10N-02 | IEC 61850 identifiers (LN names, FC, CDC, object references, MMS error names) are never translated. |
| NFR-L10N-03 | Numbers, dates and times use the user's locale in the UI; CSV export always uses ISO 8601 and `.` decimal separator. |
| NFR-L10N-04 | Layouts tolerate +40 % text expansion. |

### 4.6 Maintainability and portability

| ID | Requirement |
|---|---|
| NFR-MNT-01 | `IEC61850Kit` has no SwiftUI dependency and ≥ 80 % line coverage of its Swift code. |
| NFR-MNT-02 | Swift 6 language mode with strict concurrency checking enabled; zero warnings policy in CI. |
| NFR-MNT-03 | libiec61850 upgrade = change one pinned version + run CI. |
| NFR-MNT-04 | Universal binary (arm64 + x86_64), deployment target macOS 14.0. |

## 5. External interface requirements

### 5.1 User interfaces
Defined in UI-UX-SPEC.md (screens, Nara Pastel tokens, keyboard map).

### 5.2 Hardware interfaces
- Any macOS network interface for MMS (TCP).
- Wired Ethernet (built-in, USB, Thunderbolt) for GOOSE/SV via `/dev/bpf*`. VLAN-tagged frames are received as delivered by the adapter/driver; tag stripping by some adapters is a known risk to document. **[OQ-12]**

### 5.3 Software interfaces

| Interface | Description |
|---|---|
| libiec61850 C API | Client (`iec61850_client.h`), server (`iec61850_server.h`, `iec61850_dynamic_model.h`, `iec61850_config_file_parser.h`), GOOSE (`goose_receiver.h`, `goose_subscriber.h`, `goose_publisher.h`), SV (`sv_subscriber.h`, `sv_publisher.h`), HAL (`hal_ethernet.h`, `tls_config.h`) |
| mbedTLS | Through libiec61850's TLS HAL only |
| macOS | Security.framework (Keychain), ServiceManagement (`SMAppService`), XPC/Foundation (`NSXPCConnection`), Network/SystemConfiguration (interface list), UniformTypeIdentifiers, os.log |
| SQLite (system `libsqlite3`) | Log storage for the future simulator (libiec61850 `log_storage_sqlite.c`); not linked before then |

### 5.4 Communications interfaces

| Protocol | Transport | Default |
|---|---|---|
| MMS (IEC 61850-8-1) | TCP, ISO-on-TCP (RFC 1006) | port 102 |
| MMS over TLS (IEC 62351-3/4) | TLS over TCP | port 3782 (configurable) |
| GOOSE | Ethernet II, EtherType 0x88B8, optional 802.1Q | dst MAC 01-0C-CD-01-xx-xx |
| SV | Ethernet II, EtherType 0x88BA, optional 802.1Q | dst MAC 01-0C-CD-04-xx-xx |
| Helper IPC | XPC (Mach service) with code-signing requirement | — |

### 5.5 File formats

| Format | Direction | Notes |
|---|---|---|
| SCL (`.icd .cid .iid .scd .ssd`) | read | IEC 61850-6 Ed. 1/2/2.1 |
| libiec61850 `.cfg` | read | generated by libiec61850 `genconfig` |
| Profiles `.kujang61850.json` | read/write | versioned schema, no secrets |
| CSV | write | FR-115 |
| PEM/DER certificates and keys | read | TLS |

## 6. macOS platform constraints

### 6.1 Raw Ethernet (BPF)
libiec61850's macOS build uses `hal/ethernet/bsd/ethernet_bsd.c`, which opens `/dev/bpfN` read/write. On macOS these device nodes are owned by root and not accessible to normal users by default. Options (SAD §8):
1. **Privileged helper daemon** (recommended): `SMAppService.daemon` helper opens and configures BPF and passes the file descriptor to the app over XPC; the app uses a Kujang Ethernet HAL that adopts the descriptor.
2. **ChmodBPF-style**: a launch daemon at boot changes `/dev/bpf*` group to `access_bpf` with group read/write and the user is added to that group (the approach Wireshark's macOS installer uses). Then libiec61850's stock BSD HAL works in-process.
3. Running the app as root — **not supported**.

### 6.2 App Sandbox and the Mac App Store edition
The Direct (DMG) edition is not sandboxed (C-4). The Mac App Store is the long-term distribution target (PRD §4.3). The App Store edition:

- shall enable App Sandbox with `com.apple.security.network.client` and `com.apple.security.files.user-selected.read-write`, using security-scoped bookmarks for recent SCL/certificate files;
- shall exclude the privileged helper, `SMAppService` daemon registration and the libiec61850 Ethernet HAL (`/dev/bpf*`), so L2 GOOSE/SV monitor/publisher are not available; the UI shall explain that these live in the Direct edition;
- may later offer R-GOOSE/R-SV over UDP if they work within the sandbox (to verify);
- requires a Kujang-owned Apple Developer Program account and a licensing solution for libiec61850 and contributor code (§7, PRD OQ-18/OQ-19).

### 6.3 Local network privacy
Recent macOS versions may prompt the user before an app accesses devices on the local network; the app shall include an `NSLocalNetworkUsageDescription` string and handle denial gracefully. **[OQ-13: verify behaviour for the non-sandboxed ad-hoc-signed app on macOS 15+ during v0.1]**

### 6.4 Signing, Hardened Runtime and notarization
MVP release builds are ad-hoc signed and not notarized, because the project has no Apple developer account yet. Users bypass Gatekeeper once (macOS 15+: System Settings › Privacy & Security › Open Anyway; or `xattr -dr com.apple.quarantine` on the app), as documented in the README. Once a Kujang-owned account exists, release builds enable Hardened Runtime and are Developer ID signed and notarized; no JIT or unsigned-library exceptions are needed (libiec61850 is statically linked). The privileged helper depends on that step: its XPC code-signing requirement cannot be enforced with ad-hoc signatures, so ad-hoc builds use ChmodBPF-style permissions for GOOSE/SV. **[OQ-20: verify whether `SMAppService` daemon registration works at all for ad-hoc-signed apps]** When enabled, the helper is signed with the same team and embedded at `Contents/Library/LaunchDaemons` (plist) and `Contents/MacOS` or `Contents/Library/HelperTools` (binary).

### 6.5 Privileged ports
Applies only to the future simulator: it defaults to a high port (10102) to avoid conflicts; binding to 102 is offered. (OQ-14 deferred with the simulator.)

## 7. Licensing compliance (GPLv3)

libiec61850 is dual-licensed (GPLv3 or commercial from MZ Automation). Kujang uses the **GPLv3** option and statically links it, so the combined work is distributed under GPLv3. Obligations and how the project meets them:

| Obligation (GPLv3) | Implementation |
|---|---|
| License the whole combined work under GPLv3 (§5c) | Kujang code is GPL-3.0-or-later; `LICENSE` contains the full GPLv3 text; every source file carries an SPDX header `GPL-3.0-or-later`. |
| Provide Corresponding Source for every binary distributed (§6) | Each GitHub Release links to the exact tagged source, plus a source archive that includes the build scripts, the pinned libiec61850 version (tag + commit) and mbedTLS version, so the DMG can be rebuilt. |
| Keep copyright and license notices intact (§4, §5a) | libiec61850 headers/notices unmodified; Acknowledgements window (FR-122) and `THIRD_PARTY_NOTICES.md` list MZ Automation GmbH copyright and GPLv3. |
| Mark modifications (§5a) | Any patch to libiec61850 is kept as a separate, dated patch file under `Vendor/patches/` with a description; none planned. |
| No additional restrictions (§7, §10) | No EULA and no store terms that restrict redistribution in the Direct edition. App Store terms are widely considered to add such restrictions, so the future App Store edition needs a separate licensing basis: a commercial libiec61850 licence or MZ Automation's permission, plus permission (or a GPLv3 §7 additional permission) for Kujang and contributor code (PRD OQ-18/19). |
| Installation Information (§6, "User Products") | Not expected to apply to a desktop app, but users can rebuild and run their own signed or ad-hoc-signed build; build docs explain how. |
| Compatible third-party licences | mbedTLS (Apache-2.0, or dual Apache-2.0 / GPL-2.0-or-later depending on the release — verify the pinned version's `LICENSE`) — Apache-2.0 is GPLv3-compatible; fonts (SIL OFL 1.1) bundled as separate resources; SF Symbols used per Apple's terms (system-provided, not redistributed). |
| Contributions | Inbound = outbound (GPL-3.0-or-later) with DCO sign-off (CONTRIBUTING.md). |
| Upstream contributions | Changes to libiec61850 itself cannot be merged via GitHub PR (read-only archive); larger contributions require MZ Automation's CLA. |
| Trademarks | "Kujang" name/logo are brand assets, not licensed under GPL; usage rules in the brand guide. **[OQ-15: confirm trademark policy wording]** |
| Commercial use | If a third party wants a proprietary derivative, they need a commercial libiec61850 licence from MZ Automation and permission for Kujang code. |

This section is engineering guidance, not legal advice.

## 8. Traceability matrix (PRD → SRS → Test)

| PRD feature | User stories | Functional requirements | Test cases (TEST-PLAN) |
|---|---|---|---|
| F-01 Profiles | US-01 | FR-001 – FR-003, FR-007 | TC-CON-01 – 04 |
| F-02 Association | US-02 | FR-004 – FR-008 | TC-CON-05 – 09 |
| F-03 Browser | US-02, US-03 | FR-010 – FR-016 | TC-BRW-01 – 07 |
| F-04 Read/write | US-04, US-05 | FR-020 – FR-023 | TC-RW-01 – 06 |
| F-05 Watch list | US-04 | FR-024 – FR-026 | TC-RW-07 – 09 |
| F-06 Control | US-06 | FR-030 – FR-039 | TC-CTL-01 – 10 |
| F-07 Reports | US-07 | FR-040 – FR-046 | TC-RPT-01 – 08 |
| F-08 Datasets | US-08 | FR-050 – FR-053 | TC-DS-01 – 04 |
| F-09 Export/log | US-09 | FR-115 – FR-117 | TC-EXP-01 – 04 |
| F-10 Files | US-10 | FR-060 – FR-063 | TC-FILE-01 – 05 |
| F-11 Logs | US-11 | FR-065 – FR-066 | TC-LOG-01 – 03 |
| F-12 GOOSE monitor | US-12 | FR-070 – FR-076 | TC-GOOSE-01 – 08 |
| F-13 GOOSE publisher | US-13 | FR-077 – FR-079 | TC-GOOSE-09 – 12 |
| F-14 SV viewer | US-14 | FR-080 – FR-085 | TC-SV-01 – 07 |
| F-15 SCL viewer | US-15 | FR-090 – FR-093, FR-096 | TC-SCL-01 – 07 |
| F-16 Communication view | US-15 | FR-094, FR-095, FR-097 | TC-SCL-08 – 10 |
| F-17 Simulator (future) | US-16 | FR-100 – FR-109 | TC-SIM-01 – 10 (future) |
| F-18 TLS | US-17 | FR-110 – FR-113 | TC-TLS-01 – 05 |
| F-19 Helper | US-12, US-14 | FR-123, FR-124, NFR-SEC-03 | TC-HLP-01 – 05 |
| F-30 App Store edition (future) | — | C-4, §6.2, NFR-SEC-07 | TC-BLD-07 (future) |
| F-31 Notarized release | — | C-3, NFR-SEC-06 | TC-BLD-04 – 06 |
| F-20 Appearance | US-18 | FR-120, NFR-ACC-01 | TC-UI-01 – 02 |
| F-21 Accessibility | US-18 | NFR-ACC-01 – 05 | TC-UI-03 – 05 |
| F-22 Localization | US-19 | FR-125, NFR-L10N-01 – 04 | TC-UI-06 – 07 |
| F-23 Learning aids | US-03 | FR-017 | TC-BRW-08 |
| F-24 Build & CI | US-20 | NFR-MNT-01 – 04, §7 | TC-BLD-01 – 04 |
| F-25 Multi-IED | — | FR-126 | TC-CON-10 |
| Welcome/About | — | FR-121, FR-122 | TC-UI-08, TC-LIC-01 |

## 9. Open questions (in addition to PRD OQ-1 … OQ-9 and OQ-18/19)

| ID | Question |
|---|---|
| OQ-10 | mbedTLS 3.6 (TLS 1.2/1.3 only) for releases vs 2.28 LTS (TLS ≤ 1.2) for compatibility with older IEDs — ship 3.6 only, or offer a build flag? |
| OQ-11 | Should a profile be taggable "Production" with stricter safeguards (red banner, double confirmation for controls)? |
| OQ-12 | Which USB/Thunderbolt Ethernet adapters will be in the reference test set (VLAN tag handling varies)? |
| OQ-13 | Local Network privacy prompt behaviour for the non-sandboxed app on macOS 15+ (verify in v0.1). |
| OQ-14 | Deferred 2026-11-30 with the simulator: binding to port 102 without root on macOS 14/15 (verify when the simulator is scheduled). |
| OQ-15 | Trademark policy wording for "Kujang". |
| OQ-20 | Does `SMAppService` daemon registration work for ad-hoc-signed apps, and can the helper be used at all before a Developer ID exists? (Assumed no; ad-hoc builds use ChmodBPF-style permissions.) |
