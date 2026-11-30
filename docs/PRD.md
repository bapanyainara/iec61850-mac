# Kujang IEC 61850 — Product Requirements Document (PRD)

| | |
|---|---|
| **Product** | Kujang IEC 61850 (repository `bapanyainara/iec61850-mac`) |
| **Owner** | Alli Nur Magribi — Industrial IoT Engineer (GitHub `bapanyainara`) |
| **Brand** | Kujang (kujang.org) — open-source Industrial IoT & Automation apps for macOS |
| **License** | GPL-3.0 (app) · built on libiec61850 by MZ Automation GmbH (GPLv3 / commercial dual license) |
| **Document version** | 0.2 (draft for review) · 30 Nov 2026 — updated with owner decisions on distribution, signing, simulator scope and platform |
| **Status** | Draft — open questions are marked **[OQ-n]** and collected in §12 |

---

## 0. Executive summary

**English.** Kujang IEC 61850 is a native, open-source macOS application (SwiftUI, macOS 14+, universal Apple Silicon + Intel) for working with IEC 61850 substation devices. It wraps MZ Automation's proven C library *libiec61850* in a Swift package (`IEC61850Kit`) and gives Mac users what today usually requires a Windows laptop: connecting to an IED over MMS, browsing its data model, reading and writing values, operating controls (direct and select-before-operate, normal and enhanced security), enabling reports, inspecting datasets, files and logs, monitoring and publishing GOOSE, viewing 9-2LE Sampled Values and opening SCL files. The MVP (v0.1) delivers a solid MMS client — connection profiles, browse, read/write, control, reports, datasets and CSV export — shipped as an ad-hoc-signed DMG on GitHub Releases (the project has no Apple developer account yet). v0.2 adds SCL tools, file/log services, TLS and the GOOSE monitor. v1.0 adds the GOOSE publisher, the Sampled Values scope and Bahasa Indonesia localization. The IED simulator is deferred to a future release. The long-term distribution target is the Mac App Store; because the App Sandbox forbids raw-Ethernet access, an App Store edition would focus on MMS and SCL, while GOOSE/SV stay in the direct-download edition. The project is also Alli's portfolio piece: it must actually build, be tested in CI against libiec61850's own example servers, and comply cleanly with GPLv3.

**Bahasa Indonesia.** Kujang IEC 61850 adalah aplikasi macOS native dan open-source (SwiftUI, macOS 14+, universal Apple Silicon + Intel) untuk bekerja dengan perangkat gardu induk berbasis IEC 61850. Aplikasi ini membungkus library C *libiec61850* dari MZ Automation ke dalam paket Swift (`IEC61850Kit`) dan memberi pengguna Mac kemampuan yang selama ini biasanya butuh laptop Windows: koneksi ke IED via MMS, menjelajah model data, membaca dan menulis nilai, mengoperasikan kontrol (direct dan select-before-operate, normal dan enhanced security), mengaktifkan report, memeriksa dataset, file dan log, memantau dan mengirim GOOSE, melihat Sampled Values 9-2LE, serta membuka file SCL. MVP (v0.1) berfokus pada klien MMS yang solid — profil koneksi, browse, read/write, kontrol, report, dataset, dan ekspor CSV — dirilis sebagai DMG ber-tanda-tangan ad-hoc di GitHub Releases (proyek belum memiliki akun Apple developer). v0.2 menambah alat SCL, layanan file/log, TLS, dan monitor GOOSE. v1.0 menambah publisher GOOSE, scope Sampled Values, dan lokalisasi Bahasa Indonesia. Simulator IED ditunda ke rilis mendatang. Target distribusi jangka panjang adalah Mac App Store; karena App Sandbox melarang akses Ethernet mentah, edisi App Store akan berfokus pada MMS dan SCL, sedangkan GOOSE/SV tetap di edisi unduhan langsung. Proyek ini juga menjadi portofolio Alli: harus benar-benar bisa di-build, diuji di CI terhadap server contoh libiec61850, dan patuh GPLv3.

---

## 1. Vision

> *A calm, trustworthy IEC 61850 workbench that feels at home on a Mac — sharp and precise like the kujang blade it is named after.*

Engineers who commission, test or study IEC 61850 systems should not need a Windows VM to look inside an IED. Kujang IEC 61850 brings a native, keyboard-friendly, dark-mode-aware tool to macOS, built on a library already used in many commercial products, and published openly so others can learn from it and extend it.

## 2. Problem statement

1. **Platform gap.** The widely used IEC 61850 desktop tools we could verify (OMICRON IEDScout, IEDExplorer) run on Windows. Mac-based engineers and students use virtual machines, Boot Camp-era Intel Macs, or borrowed laptops. Raw-Ethernet protocols (GOOSE, SV) are especially awkward through VM network bridges.
2. **Learning barrier.** IEC 61850's object model (LD / LN / DO / DA, functional constraints, control models, report control blocks) is abstract. Students lack a free tool that *shows* the model, explains it, and lets them experiment safely against a simulated IED.
3. **Integration friction.** Integrators often only need to *quickly* verify an IED: is it reachable, what is its model, do reports arrive, does a GOOSE stream exist? Heavyweight suites are overkill and licensed per seat.
4. **No native wrapper.** libiec61850 provides C, C#/.NET and experimental Python APIs, but no Swift API. A well-tested `IEC61850Kit` Swift package is itself valuable to the community.

## 3. Target users and personas

| ID | Persona | Context | Key needs | Frustrations today |
|---|---|---|---|---|
| P1 | **Rani — Protection & SCADA engineer** (utility, 6 years) | Commissions bays, checks protection relays from a MacBook | Fast connect, browse, read `ST`/`MX`, enable reports, verify GOOSE from a relay, export evidence to CSV | Runs a Windows VM; GOOSE through VM bridge is unreliable |
| P2 | **Dimas — Substation automation integrator** | Integrates multi-vendor IEDs with SCADA gateways | Connection profiles for many IEDs, datasets, RCB configuration, SCL communication section (IP / MAC / APPID) | Juggles spreadsheets of IPs and APPIDs; per-seat licences |
| P3 | **Sari — Electrical engineering student** | Learns IEC 61850 at university, has a MacBook Air | Free tool, a safe test IED to practise on (libiec61850 example server now; in-app simulator later), explanations of FC/CDC, safe controls | No IED hardware; Windows-only tools |
| P4 | **Ben — IED / gateway firmware developer** | Develops an IEC 61850 server (often with libiec61850) | Interop testing, file services (COMTRADE), logs, TLS testing, scriptable profiles | Must switch machines to test |
| P5 | **Recruiter / reviewer** (secondary) | Reviews Alli's portfolio | Clear README, screenshots, CI badges, architecture docs | — |

## 4. Goals and non-goals

### 4.1 Goals

- **G1** Provide a native macOS IEC 61850 MMS client covering discovery, data access, control, reporting, datasets, file and log services — backed by libiec61850's real APIs.
- **G2** Provide GOOSE monitoring/publishing and 9-2LE Sampled Values viewing on macOS with an honest, secure solution for raw-Ethernet access (BPF).
- **G3** Provide SCL tooling: open ICD/CID/SCD/IID, view the IED tree and Communication section. (Running a simulated IED from SCL is a future goal.)
- **G4** Be *buildable by anyone*: one documented command builds libiec61850 as an XCFramework and the app; CI proves it on every commit.
- **G5** Look and feel first-class on macOS: SwiftUI, light/dark, Nara Pastel theme, VoiceOver, keyboard navigation, English and Bahasa Indonesia.
- **G6** Comply fully with GPLv3 and credit MZ Automation clearly.
- **G7** Reach the Mac App Store in the long term with a sandboxed edition, without compromising GPL compliance (see §4.3).

### 4.2 Non-goals

- **NG1** Not a full System Configuration Tool (SCT) or SCL *editor* — editing SCD files is out of scope (OpenSCD covers this space).
- **NG2** Not a certified conformance-test tool; results are engineering aids, not UCA conformance evidence.
- **NG3** No IEC 60870-5-104, Modbus or DNP3 — those live in sibling Kujang apps (`iec104-mac`, `modbus-mac`).
- **NG4** No Windows/Linux builds of the app (the `IEC61850Kit` wrapper may be portable later, but that is not a goal).
- **NG5** No Mac App Store release in v0.x/v1.0. The App Store is the long-term target (G7, §4.3); the MVP ships as a DMG on GitHub Releases.
- **NG6** No cloud services, telemetry or accounts. The app works fully offline.
- **NG7** Not a protection-test-set replacement (no secondary injection, no COMTRADE playback through hardware).

### 4.3 Distribution and signing strategy (decided 2026-11-30)

| Stage | Channel | Signing | Feature set |
|---|---|---|---|
| MVP v0.1 → v1.0 | DMG on GitHub Releases | **Ad-hoc signed, not notarized** — the project has no Apple developer account yet. README documents the Gatekeeper bypass and publishes SHA-256 checksums; building from source is always possible. | Full ("Direct edition"): MMS, SCL, TLS, and GOOSE/SV via ChmodBPF-style BPF permissions |
| When a Kujang-owned Apple Developer Program account exists | DMG, Developer ID signed + notarized; optional Homebrew cask | Developer ID + Hardened Runtime + notarization | Full; the privileged BPF helper (F-19) becomes available, since it relies on code-signing requirements |
| Long-term target | **Mac App Store** ("App Store edition") | Apple distribution signing, App Sandbox | MMS client, reports, control, datasets, files/logs, SCL viewer, TLS, CSV export. **No privileged helper and no raw BPF**, so L2 GOOSE/SV are excluded (R-GOOSE/R-SV over UDP may be possible later). GOOSE/SV remain in the Direct edition. |

Design considerations for the App Store edition:
- **App Sandbox:** network client entitlement; user-selected file access for SCL, certificates, CSV and downloads; security-scoped bookmarks for recent files. Raw `/dev/bpf*` access and `SMAppService` launch daemons are not available to sandboxed App Store apps, so the Ethernet HAL and helper are excluded at build time (`KUJANG_APPSTORE` flag).
- **Licensing:** Apple's App Store terms are widely considered to conflict with GPLv3 (they add restrictions GPLv3 §10 forbids). Kujang code is owned by Alli (plus contributors), but libiec61850 belongs to MZ Automation. An App Store edition will most likely need a **commercial libiec61850 licence** or explicit permission from MZ Automation, and permission for any third-party contributions. See **[OQ-18]** and **[OQ-19]**.
- Homebrew cask is optional and comes later.

## 5. Competitive landscape

Only tools whose existence and platform we could verify from public sources are listed. Pricing is intentionally **not** stated.

| Tool | Publisher / license | Platform | Relevant capabilities (public sources) | Kujang IEC 61850 position |
|---|---|---|---|---|
| **IEDScout** | OMICRON electronics (commercial; 30-day trial offered) | Windows PCs (and OMICRON test sets) | MMS client, reports, GOOSE sniffing/simulation, IED simulation, SCL use; Ed. 1 and Ed. 2 | Reference professional tool. Kujang targets Mac users and learners, free and open source; it does not try to match IEDScout's breadth in v1.0. |
| **IEDExplorer** | Pavel Charvat, GPLv3 (SourceForge) | Windows (.NET; Mono support noted as lost) | Browse MMS variables, read/write, commands incl. SBO, reports, files, GOOSE explore/send, SCL inspection, experimental IED simulation via native libiec61850 | Closest open-source peer. Kujang differentiates with a native macOS UI, a reusable Swift package, tests and CI, TLS, and SV. |
| **Wireshark** | Wireshark Foundation, GPLv2 | macOS, Windows, Linux | Dissects MMS, GOOSE and SV packets passively | A complement, not a competitor: no active client. Kujang reuses Wireshark's well-known **ChmodBPF** idea for BPF access and can export captures for analysis in Wireshark (v1.0+ "Could"). |
| **OpenSCD** | Community / LF Energy CoMPAS, Apache-2.0 | Web browser (any OS) | Create and manipulate SCL files | Complement: Kujang *reads* SCL (simulation from SCL is planned for a future release); editing stays in OpenSCD. |
| **libiec61850 examples & .NET/Python bindings** | MZ Automation, GPLv3 / commercial | Linux, Windows, macOS (CLI) | Full protocol stack, CLI examples | Foundation layer. Kujang adds the UI, Swift API and workflows. |

## 6. User stories

Format: *As a ⟨persona⟩, I want ⟨capability⟩ so that ⟨value⟩.* Each story maps to features in §7.

| ID | Story | Feature(s) |
|---|---|---|
| US-01 | As Rani, I want to save a connection profile per IED (IP, port, AP title, auth, TLS) so that I can reconnect in one click during commissioning. | F-01 |
| US-02 | As Rani, I want to connect and see the IED's logical devices, logical nodes, data objects and attributes as a tree so that I understand what the relay offers. | F-02, F-03 |
| US-03 | As Sari, I want each node to show its FC, CDC and type with a short explanation so that I learn the model. | F-03, F-23 |
| US-04 | As Rani, I want to read and periodically refresh selected attributes (value, quality, timestamp) in a watch table so that I can observe a breaker position. | F-04, F-05 |
| US-05 | As Dimas, I want to write a setting or a configuration attribute with type-checked input so that I don't send malformed values. | F-04 |
| US-06 | As Rani, I want to operate a CSWI/XCBR control with the correct control model (direct or SBO, normal or enhanced) and see AddCause on failure so that I can test switching safely. | F-06 |
| US-07 | As Dimas, I want to list URCB/BRCB, configure TrgOps/OptFlds/IntgPd, enable them, trigger GI and watch reports live so that I can verify SCADA reporting. | F-07 |
| US-08 | As Dimas, I want to see dataset members and read all their values in one request so that I can check what a report or GOOSE carries. | F-08 |
| US-09 | As Rani, I want to export watch-table values, reports and GOOSE events to CSV so that I have commissioning evidence. | F-09 |
| US-10 | As Ben, I want to browse the IED file system and download COMTRADE files so that I can analyse disturbance records. | F-10 |
| US-11 | As Ben, I want to query an IED log by time range so that I can verify my server's log service. | F-11 |
| US-12 | As Rani, I want to see all GOOSE messages on my Ethernet port, with stNum/sqNum, TAL and values, and be warned when a stream stops, so that I can verify trip signals. | F-12 |
| US-13 | As Ben, I want to publish a configurable GOOSE message so that I can test a subscribing IED. | F-13 |
| US-14 | As Rani, I want to view a 9-2LE SV stream as waveforms and RMS values so that I can verify a merging unit. | F-14 |
| US-15 | As Dimas, I want to open an SCD and see IEDs, access points, IP addresses, GOOSE/SV MAC/APPID/VLAN so that I can cross-check engineering. | F-15, F-16 |
| US-16 | As Sari, I want to start a simulated IED from an ICD/CID file and connect to it from the same app so that I can practise without hardware. *(Future release.)* | F-17 |
| US-17 | As Ben, I want to connect using TLS with my own certificates so that I can test IEC 62351 secured MMS. | F-18 |
| US-18 | As any user, I want the app to follow macOS light/dark mode and be fully usable with keyboard and VoiceOver. | F-20, F-21 |
| US-19 | As an Indonesian student, I want the UI in Bahasa Indonesia. | F-22 |
| US-20 | As a reviewer, I want to build the project from a clean clone with one script and see green CI. | F-24 |

## 7. Feature list (MoSCoW)

Priorities are per the overall product; the release column shows when a feature is planned.

| ID | Feature | Description | MoSCoW | Release |
|---|---|---|---|---|
| F-01 | Connection profiles | Create/edit/duplicate/delete profiles: host, port (default 102), ACSE AP-title/AE-qualifier, optional password authentication, timeouts, TLS settings, notes. Stored locally; secrets in Keychain. Import/export JSON. | Must | v0.1 |
| F-02 | MMS association | Connect/disconnect, connection state, auto-reconnect option, request timeout, server identity (vendor/model/revision) when available. | Must | v0.1 |
| F-03 | Model browser | Lazy discovery of LDs → LNs → DOs → DAs with FC grouping; search/filter; copy object reference; data sets and control blocks listed per LN. | Must | v0.1 |
| F-04 | Read / write | Read any DO/DA (with FC); typed editor for write (BOOLEAN, INTn, INTnU, FLOAT32/64, Enum, VisString, OctetString, BitString, Timestamp); show MMS data access errors. | Must | v0.1 |
| F-05 | Watch list & polling | Pin attributes; periodic read with configurable interval; value/quality/timestamp columns; quality decoding. | Must | v0.1 |
| F-06 | Control | Detect `ctlModel`; Direct and SBO with normal and enhanced security; select, select-with-value, operate, cancel; ctlNum, origin (orCat/orIdent), test, interlock/synchro check flags; CommandTermination and LastApplError/AddCause display; confirmation sheet. | Must | v0.1 |
| F-07 | Reports | List BRCB/URCB; read & set RptID, DatSet, TrgOps, OptFlds, IntgPd, BufTm, GI, Resv/ResvTms, PurgeBuf, EntryID; enable/disable; live report view with reason-for-inclusion. | Must | v0.1 |
| F-08 | Datasets | List LD datasets and members; read/write dataset values; create/delete dynamic (non-persistent and association-specific) datasets. | Must (read) / Should (create) | v0.1 / v0.2 |
| F-09 | CSV export & activity log | Export watch list, report events, GOOSE/SV events to CSV (UTF-8, RFC 4180); per-session activity log of services and errors. | Must | v0.1 |
| F-10 | File services | Browse directories, download (get), upload (set), delete and rename files. | Should | v0.2 |
| F-11 | Log service | List LCBs, enable via LCB attributes, query log by time range or after an entry; table view and CSV export. | Should | v0.2 |
| F-12 | GOOSE monitor | Observe all GOOSE frames on a chosen interface or subscribe to selected gocbRef/APPID; stNum/sqNum/TAL/confRev/test/ndsCom/timestamp; decode values; TAL-expiry and stNum-change highlighting; GoCB read/enable via MMS. | Should | v0.2 |
| F-13 | GOOSE publisher | Configure dstMAC, APPID, VLAN ID/priority, gocbRef, datSet, goID, confRev, values; send state change (stNum++) and retransmissions. | Should | v1.0 |
| F-14 | SV viewer (9-2LE) | Subscribe to an SV stream; show smpCnt, confRev, smpSynch; waveform scope for 4 I + 4 U channels; RMS and frame rate; SvCB read via MMS. | Should | v1.0 |
| F-15 | SCL viewer | Open ICD/CID/SCD/IID/SSD; tree of IEDs/AccessPoints/LDevice/LN/DataTypeTemplates; structural validation with line-numbered findings; optional XSD validation with user-supplied schema. **[OQ-4]** | Should | v0.2 |
| F-16 | Communication section view | SubNetworks, ConnectedAPs, IP/mask/gateway, GSE and SMV addresses (MAC, APPID, VLAN), MinTime/MaxTime; "connect to this IED" shortcut that pre-fills a profile. | Should | v0.2 |
| F-17 | IED simulator | Create a libiec61850 server from an SCL IED (dynamic model API), start on a chosen port/interface, edit values live, handle controls with configurable behaviour, serve reports; optional GOOSE publishing of configured GoCBs. | Could | Future (deferred 2026-11-30) |
| F-18 | TLS | MMS over TLS (IEC 62351-3/4 per libiec61850) with own cert/key, CA certificates, allowed peer certificates, TLS version bounds, chain validation toggle. | Should | v0.2 |
| F-19 | Privileged network helper | Optional helper for raw-Ethernet access (BPF) used by GOOSE/SV; clear install/uninstall, status, least privilege. Needs a Developer ID-signed build; until then GOOSE/SV use ChmodBPF-style permissions. Never part of the App Store edition. | Should | when developer account exists |
| F-20 | Appearance | Light/dark/system via Nara Pastel tokens; status & protocol colors; adjustable table density. | Must | v0.1 |
| F-21 | Accessibility | VoiceOver labels, full keyboard navigation, Dynamic Type-like text scaling where SwiftUI permits, color never the only signal. | Must | v0.1 |
| F-22 | Localization | English (base) and Bahasa Indonesia via String Catalogs. | Should (id) | strings ready v0.1, id complete v1.0 |
| F-23 | Learning aids | Inline glossary for FC, CDC, TrgOps, OptFlds, control models; sample SCL files bundled for the SCL viewer. | Could | v0.2 |
| F-24 | Reproducible build & CI | `scripts/build-libiec61850.sh` → XCFramework; SPM package; GitHub Actions on macOS runners; tests against libiec61850 example servers. | Must | v0.1 |
| F-25 | Multi-IED workspace | Several concurrent connections in tabs/windows. | Could | v1.0 |
| F-26 | R-GOOSE / R-SV | Routable GOOSE/SV over UDP (libiec61850 R-Session support). | Could | post-1.0 |
| F-27 | PCAP export of GOOSE/SV | Save observed frames as pcap for Wireshark. | Could | post-1.0 |
| F-28 | Setting-group services | Read SGCB, select active / edit SG, confirm edit. | Could | post-1.0 |
| F-29 | SCL editing, SCD engineering | — | Won't (this release line) | — |
| F-30 | Mac App Store edition | Sandboxed edition without helper/raw BPF (no L2 GOOSE/SV); requires a Kujang-owned developer account and a licensing solution (§4.3) | Could (long-term target) | Future |
| F-31 | Notarized Developer ID release + Homebrew cask | Signed/notarized DMG; optional cask | Should | when developer account exists |

## 8. Success metrics

| Metric | Target | How measured |
|---|---|---|
| Build reproducibility | Clean clone → app built with one script on macOS 14/15 runners; CI green ≥ 95 % of main-branch runs | GitHub Actions history |
| Interop coverage | v0.1: all MMS test cases pass against libiec61850 example servers; v1.0: ≥ 3 vendor IEDs or third-party servers verified (reported by community) **[OQ-6]** | TEST-PLAN interop matrix |
| Performance | Browse of a 5 000-attribute model in ≤ 5 s on LAN; 9-2LE stream (4 000 frames/s at 50 Hz) displayed without frame loss in the decoder for 10 min | Benchmarks in CI (loopback) + manual |
| Stability | 0 known crash bugs at release; 8-hour soak with reports + GOOSE without memory growth > 50 MB | Soak test TC-NFR |
| Adoption (portfolio) | 100 GitHub stars and 10 external issues/PRs within 6 months after v1.0 | GitHub insights |
| Learning value | With libiec61850's example server started via `scripts/run-test-ieds.sh`, a new user performs connect → browse → control in ≤ 5 minutes | Hallway test with 3 students |
| Accessibility | All primary flows completable with VoiceOver and keyboard only | Manual audit checklist |

## 9. Release plan

### MVP — v0.1 "Bilah" (MMS client core)

Scope: F-01 – F-07, F-08 (read), F-09, F-20, F-21, F-24; English UI with all strings in a String Catalog.

Exit criteria: all v0.1 test cases in TEST-PLAN pass in CI against `server_example_basic_io`, `server_example_control` and the reporting examples; universal binary; **ad-hoc signed, non-notarized DMG** on GitHub Releases with SHA-256 checksum and Gatekeeper bypass instructions in the README (no Apple developer account yet — OQ-2 resolved).

### v0.2 "Gagang" (engineering tools)

Scope: F-08 (create/delete), F-10, F-11, F-12, F-15, F-16, F-18, F-23 (F-19 helper only if a developer account exists by then).

Exit criteria: SCL viewer parses all fixtures; GOOSE monitor receives libiec61850 `goose_publisher` example frames (ChmodBPF-style permissions on the lab Mac); TLS connects to `tls_server_example`.

### v1.0 "Kujang" (complete workbench)

Scope: F-13, F-14, F-22 complete, F-25; documentation site section on kujang.org. Still distributed as an ad-hoc-signed DMG unless a Kujang-owned developer account exists (then F-31).

Exit criteria: full regression suite green; soak test passed; Bahasa Indonesia complete; accessibility audit passed.

### Future (not scheduled)

F-17 IED simulator / server mode (deferred 2026-11-30), F-19 privileged helper and F-31 notarized releases (need a Kujang-owned developer account), F-30 Mac App Store edition, F-26 – F-28.

```mermaid
gantt
    title Kujang IEC 61850 release plan (indicative)
    dateFormat  YYYY-MM-DD
    todayMarker off
    axisFormat  %b %Y
    section v0.1 MMS core
    IEC61850Kit + XCFramework build   :a1, 2026-12-07, 21d
    Browser, read/write, watch        :a2, after a1, 21d
    Control + reports + CSV           :a3, after a2, 21d
    section v0.2 Tools
    SCL viewer + validation           :b1, after a3, 28d
    Files, logs, TLS                  :b2, after a3, 21d
    BPF access + GOOSE monitor        :b3, after b2, 28d
    section v1.0
    GOOSE publisher + SV scope        :c1, after b3, 28d
    Localization id + a11y            :c2, after c1, 21d
```

Dates are indicative for planning only; Alli to confirm capacity. **[OQ-3]**

## 10. Assumptions and dependencies

- libiec61850 **v1.6.2.1** (latest tag at time of writing) is used, pinned by tag/commit; upgrades are deliberate.
- mbedTLS (2.28 LTS or 3.6) is fetched into `third_party/mbedtls` at build time, as libiec61850's README describes; required for TLS and R-Session.
- GOOSE/SV require access to `/dev/bpf*`; on macOS this needs root or relaxed device permissions (ChmodBPF-style). See SAD §8.
- Users have Ethernet adapters (USB-C/Thunderbolt) for station-bus work; Wi-Fi is acceptable for MMS only.

## 11. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| BPF access requires privilege; users distrust helpers | GOOSE/SV unusable | Offer two documented options (helper daemon or ChmodBPF-style group permission); open-source helper; minimal XPC surface; MMS features never require it |
| GPL obligations misunderstood | Legal / reputation | Licensing section in SRS; source offer; acknowledgements screen; no proprietary plugins |
| libiec61850 behaviour differs on macOS (BSD HAL less exercised than Linux) | Bugs in GOOSE/SV | Integration tests on macOS runners; report upstream via MZ Automation's channels (GitHub repo is a read-only archive, PRs not accepted) |
| Blocking C calls freeze the UI | Poor UX | Actor-isolated wrapper on dedicated executors; async libiec61850 APIs where available (SAD §5) |
| Real-IED test access limited | Interop gaps | Use libiec61850 example servers in CI; community interop reports template |
| Unsigned MVP DMG is blocked by Gatekeeper | Users give up at first launch | Clear bypass steps and checksums in README; build-from-source path; notarize once a Kujang developer account exists |
| App Store terms vs GPLv3 | App Store edition blocked | Decide licensing early (OQ-18/19), before external contributions grow; commercial libiec61850 licence if needed |
| Scope creep toward an SCL editor | Delay | Non-goal NG1; link to OpenSCD |

## 12. Open questions for Alli

| ID | Question |
|---|---|
| OQ-1 | **Resolved 2026-11-30.** Long-term target is the Mac App Store; the MVP ships as a DMG on GitHub Releases. Homebrew cask is optional/later. See §4.3. |
| OQ-2 | **Resolved 2026-11-30.** No developer account yet. MVP DMGs are ad-hoc signed with Gatekeeper bypass instructions; notarization, the privileged helper and the App Store wait for a Kujang-owned Apple Developer Program account. |
| OQ-3 | Available weekly capacity and target date for v0.1 (the Gantt dates are placeholders). |
| OQ-4 | IEC 61850-6 XSD files are IEC copyright; may we bundle them, or should XSD validation require a user-supplied schema? (Default in this spec: user-supplied.) |
| OQ-5 | Preferred BPF approach for v0.2: SMAppService privileged daemon passing BPF descriptors over XPC (recommended), or ChmodBPF-style launch daemon + group, or both? |
| OQ-6 | Open — not decided. Which real IEDs can be used for interop testing, and can results be published? |
| OQ-7 | **Resolved 2026-11-30.** Bundle identifier `org.kujang.iec61850`, display name "Kujang IEC 61850". |
| OQ-8 | **Resolved 2026-11-30 (deferred).** The simulator is moved to a future release; a CLI will be considered together with it. |
| OQ-9 | **Resolved 2026-11-30.** Minimum macOS 14 Sonoma confirmed. |
| OQ-18 | App Store edition licensing: obtain a commercial libiec61850 licence or permission from MZ Automation for App Store distribution? |
| OQ-19 | Should Kujang add a GPLv3 §7 additional permission (App Store exception) to its own code now, and ask contributors to accept it (CLA or DCO + notice), so a future App Store edition is possible? |
