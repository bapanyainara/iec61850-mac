# Kujang IEC 61850 — UI / UX Specification

| | |
|---|---|
| **Version** | 0.2 draft · 30 Nov 2026 — simulator deferred; edition differences added |
| **Design system** | Nara Pastel v1.0.0 (`PALETTE.md`, `palette.json`, `PastelTheme.swift`) · Kujang Brand Guide v1.0 |
| **Platforms** | macOS 14+, light and dark mode |
| **Related** | SRS.md (FR IDs in brackets) |

---

## 0. Executive summary

**English.** The app follows a calm, three-pane macOS layout: a **sidebar** (connections, SCL files, live streams), a **content** area (model tree, tables, scopes) and an **inspector** (attribute details, glossary, control). Lilac-tinted neutral surfaces keep the engineering data calm; color is reserved for meaning — **status** tokens (good, warning, alarm, offline, invalid, selected) and **protocol** tokens (MMS sky, GOOSE peach, Sampled Values teal, Reports butter). Lavender is the single primary accent for focus, selection and primary buttons. Nine screens are specified for v0.1 – v1.0 — welcome, connection manager, IED browser tree, data attribute table, control dialog, reports view, GOOSE monitor, SV scope and SCL viewer — plus a simulator screen kept for a future release; each comes with a wireframe description, token usage, states, keyboard shortcuts and accessibility notes. Safety-relevant actions (operate, GOOSE publishing) always use explicit confirmation and visible, labelled indicators; color is never the only signal.

**Bahasa Indonesia.** Aplikasi mengikuti tata letak macOS tiga panel yang tenang: **sidebar** (koneksi, file SCL, stream langsung), area **konten** (pohon model, tabel, scope), dan **inspector** (detail atribut, glosarium, kontrol). Permukaan netral bernuansa lilac menjaga data teknik tetap tenang; warna hanya dipakai untuk makna — token **status** (good, warning, alarm, offline, invalid, selected) dan token **protokol** (MMS sky, GOOSE peach, Sampled Values teal, Reports butter). Lavender menjadi satu-satunya aksen utama untuk fokus, seleksi, dan tombol utama. Sembilan layar dispesifikasikan untuk v0.1 – v1.0 — welcome, connection manager, pohon IED browser, tabel data attribute, dialog kontrol, tampilan report, monitor GOOSE, scope SV, dan penampil SCL — ditambah layar simulator untuk rilis mendatang; masing-masing dilengkapi deskripsi wireframe, penggunaan token, state, pintasan keyboard, dan catatan aksesibilitas. Aksi yang berkaitan dengan keselamatan (operate, publikasi GOOSE) selalu memakai konfirmasi eksplisit dan indikator berlabel yang terlihat; warna tidak pernah menjadi satu-satunya penanda.

---

## 1. Design principles

1. **Calm by default, loud only for meaning.** Neutral `surface.*` everywhere; `status.*` and `protocol.*` only on chips, dots, bars and banners.
2. **The model is the map.** The IEC 61850 hierarchy (IED › LD › LN › DO › DA) is always visible and addressable by its object reference.
3. **Safe hands.** Anything that changes a real IED's state (write, operate, publish) is deliberate, previewed and reversible where possible.
4. **Teach while working.** Every FC, CDC and control-block attribute has a one-line explanation in the inspector (glossary, FR-017).
5. **Mac-native.** Standard toolbar, sidebar, inspector, menus, ⌘-shortcuts, sheets, `Table`/`OutlineGroup`, SF Symbols, system typography for UI chrome.

## 2. Foundations

### 2.1 Color tokens used

| Role | Token(s) | Swift |
|---|---|---|
| Window background | `surface.canvas` | `naraCanvas` |
| Tables, editors, content panes | `surface.base` | `naraBase` |
| Sidebar, status bar, inset wells | `surface.sunken` | `naraSunken` |
| Cards, popovers | `surface.raised` | `naraRaised` |
| Sheets, inspector overlay | `surface.overlay` | `naraOverlay` |
| Zebra rows | `surface.rowAlt` | `naraRowAlt` |
| Hover / pressed | `surface.hover` / `surface.pressed` | `naraHover` / `naraPressed` |
| Dividers / outlines / emphasis | `border.subtle` / `border.default` / `border.strong` | `naraBorder*` |
| Focus ring | `border.focus` | `naraBorderFocus` |
| Text | `text.primary`, `text.secondary`, `text.tertiary`, `text.disabled`, `text.link`, `text.onAccent` | `naraText*` |
| Primary accent | `brand.lavender.{fill,mid,ink,solid}` | `naraLavender*` |
| Selection | `status.selected.{fill,mid,ink}` | `naraSelected*` |
| Shadows | `shadow.color` at 12 % (light) / 48 % (dark) | `naraShadow` |

**Status mapping** (from Nara Pastel "Semantic mapping for industrial data"):

| Meaning | Token family | Chip label + SF Symbol |
|---|---|---|
| Online / quality good | `status.good` | "Online" / "Good" · `checkmark.circle.fill` |
| Questionable / warning / TAL near expiry | `status.warning` | "Questionable" · `exclamationmark.triangle.fill` |
| Alarm / trip / negative termination / control failed | `status.alarm` | "Alarm" / "Trip" / "Failed" · `xmark.octagon.fill` |
| Offline / stale / TAL expired | `status.offline` | "Offline" / "Stale" · `wifi.slash` |
| Quality invalid / substituted / overflow | `status.invalid` | "Invalid" / "Substituted" · `questionmark.diamond.fill` |
| Selected row / IED | `status.selected` | — |

**Protocol mapping:** MMS → `protocol.mms`; GOOSE → `protocol.goose`; Sampled Values → `protocol.sv`; Reports (BRCB/URCB) → `protocol.report`. Rules from PALETTE.md apply: text on a `.fill` uses the matching `.ink` (or `text.primary`); white (`text.onAccent`) only on `.solid`; Butter/Report solids are deepened golds by design.

### 2.2 Typography
- UI chrome: system font (SF Pro) for native feel; documentation, website and marketing use the brand faces (Plus Jakarta Sans for headings, Inter for body).
- **Data values, object references, MAC addresses, hex:** JetBrains Mono (bundled, SIL OFL) or SF Mono fallback, 12 pt in tables (compact 11 pt).
- Scale (UI): Title 20/600, Section 13/600 uppercase tracking +6 % in `text.secondary`, Body 13/400, Caption 11/500 in `text.tertiary`.

### 2.3 Layout and spacing
- 4-pt grid; standard paddings 8/12/16/24.
- Corner radius: chips 999 (pill), cards 10, sheets system default.
- Sidebar 220–300 pt; inspector 280–360 pt; minimum window 1100 × 700 pt.
- Table row heights: regular 26 pt, compact 22 pt.

### 2.4 Iconography
SF Symbols for actions; the Kujang IEC 61850 app icon (`icons/iec61850-mac-appicon.png`) in About and the welcome window. Protocol chips use a small filled dot in the `.mid` color plus the protocol label.

### 2.5 Motion
Subtle (≤ 200 ms) transitions; stNum change flashes a row with `protocol.goose.fill` for 600 ms; disabled under Reduce Motion (static marker instead).

## 3. Information architecture

```mermaid
flowchart TB
    W[Welcome window] --> CM[Connection manager]
    W --> SCL[SCL viewer]
    SCL --> CM
    CM --> B
    subgraph S[Session window · one IED]
      B[IED browser tree + inspector] --> T[Watch list / data table]
      B --> CTL[Control sheet]
      B --> R[Reports · Datasets]
      B --> F[Files · Logs]
    end
    B --> G[GOOSE monitor window]
    B --> SV[SV scope window]
```

Main menu additions: **Connection** (Connect ⌘↩, Disconnect ⌘⇧↩, Edit Profile…), **Data** (Read ⌘R, Write… ⌘E, Add to Watch ⌘D, Copy Reference ⌘⇧C), **Control** (Operate… ⌘⇧O), **Streams** (GOOSE Monitor ⌘1, SV Scope ⌘2), **Window**, **Help** (Glossary, libiec61850 docs, Report an Issue).

## 4. Screens

Each screen lists: purpose · wireframe description · tokens · states · interactions · accessibility.

### 4.1 Welcome (FR-121)
- **Purpose:** first-run and launchpad.
- **Wireframe:** 720 × 460 pt window, `surface.canvas` with a soft lavender-to-sky gradient echo of the brand cover at the left edge. Left column (280 pt): app icon 96 pt, title "Kujang IEC 61850" (Title), version caption, two large buttons — **New Connection** (`brand.lavender.solid`, `text.onAccent`) and **Open SCL File…** (bordered, `border.default`). (A **Start Simulator…** button is added when the simulator ships.) Below: links "Documentation", "kujang.org", "Source on GitHub" in `text.link`. Right column: "Recent" list of profiles (name, host:port, last used, color tag dot) on `surface.base`; double-click connects. Footer caption: "Built on libiec61850 by MZ Automation · GPL-3.0" (`text.tertiary`).
- **States:** empty recents → illustration-free text "No connections yet — start a test IED with `scripts/run-test-ieds.sh` or connect to your own."
- **A11y:** buttons in logical tab order; recents list is a VoiceOver table with "Connect" action.

### 4.2 Connection manager (FR-001 – FR-007, FR-110)
- **Wireframe:** sheet or window with a split view. Left: profile list (sidebar style on `surface.sunken`, search field on top, "+", "–", duplicate). Right: form on `surface.base` grouped in sections:
  1. **General** — Name, Color tag (six brand accents), Tag "Production" toggle (shows `status.alarm` chip "Production").
  2. **Endpoint** — Host, Port (stepper; hint "102 MMS · 3782 TLS"), Local address (optional).
  3. **Timeouts** — Connect timeout, Request timeout, Auto-reconnect toggle.
  4. **ACSE** (disclosure, collapsed) — AP-title, AE-qualifier, P/S/T selectors, Password (Keychain).
  5. **TLS** (disclosure) — Enable toggle, Own certificate, Private key, CA certificates (list), Allowed peer certificates, "Allow only known certificates", CRLs, Chain validation, Min/Max TLS version.
  6. **Notes**.
  Bottom bar: **Test Connection** (bordered; result inline as chip), **Connect** (primary).
- **States:** validation errors inline in `status.alarm.ink` on `status.alarm.fill` hint row; TLS validation off → persistent `status.warning` banner "Certificate chain validation is off".
- **A11y:** every field labelled; errors announced.

### 4.3 Session window — IED browser tree (FR-010 – FR-017)
- **Wireframe (matches `palette-preview.png` mock):**
  - **Toolbar:** connection chip (dot `status.good.mid` + "Connected · 192.168.10.41:102"), protocol filter chips **All** (`brand.lavender.solid`), **MMS**, **GOOSE**, **SV**, **Reports** (each with its protocol `.fill` / `.ink`), search field "Search data objects", Read / Write / Watch buttons, Inspector toggle.
  - **Sidebar** (`surface.sunken`): sections "SUBSTATION A / B" (from SCL if loaded, else "CONNECTIONS"), rows per IED with trailing status chip (Online / Warn / Off / Alarm / Inv). Below: "STREAMS" (GOOSE, SV entries; hidden in the App Store edition), "SCL FILES". (A "SIMULATORS" section arrives with the future simulator.)
  - **Content** (`surface.base`): outline tree with columns **Name**, **FC**, **Type/CDC**, **Value**, **Quality**, **Timestamp**. Nodes: LD (`cube` icon), LN (`square.grid.2x2`), DO, DA. FC rendered as small monospace tag (`text.secondary` on `surface.rowAlt`). Lazy-load spinner on expand.
  - **Inspector** (`surface.raised`): selected node's full reference (mono, copy button), FC explanation, CDC explanation, MMS type, last read value tree, actions (Read, Write…, Add to Watch, Operate… if controllable).
  - **Status bar** (`surface.sunken`, 24 pt): "Connected · MMS 192.168.10.41:102", latency, open report subscriptions count (`protocol.report` dot), GOOSE/SV rates when active.
- **States:** connecting (indeterminate bar under toolbar), lost connection (`status.offline` banner with "Reconnect"), loading node, empty LN.
- **Interactions:** ← → expand/collapse, ⌘F search, ⌘R read selected, ⌘D add to watch, context menu (Copy Reference, Copy MMS Name, Read, Write…, Operate…, Show in Dataset).
- **A11y:** outline rows expose "level", "expanded" state and value; FC and quality read as text.

### 4.4 Data attribute table / watch list (FR-020 – FR-026, FR-115)
- **Wireframe:** tab "Watch" in the content area. `Table` with columns: ● (source dot: MMS poll `protocol.mms.mid` or report `protocol.report.mid`), **LN**, **Data object** (mono), **Value** (mono, right-aligned for numbers, unit suffix in `text.tertiary`), **Quality** chip, **Timestamp** (local time, tooltip UTC), **Interval**, **Protocol** chip. Zebra rows `surface.rowAlt`; selection `status.selected.fill` with a 3-pt left bar `status.selected.mid`.
- **Header bar:** Poll ▶/⏸, global interval, "Poll as dataset" toggle (v0.2), Export CSV…
- **Value change:** cell background briefly `brand.lavender.fill` (Reduce Motion: none; a "changed" dot).
- **Stale:** row text `text.tertiary`, quality chip replaced by `status.offline` "Stale".
- **Write editor (⌘E):** popover on `surface.overlay` with type-specific control — toggle (BOOLEAN), stepper+field with range hint (INTn), field with locale-aware decimal (FLOAT), menu (Enum, from SCL when available), hex field (OctetString), checkbox grid (BitString/TrgOps/OptFlds). Primary "Write" button (`brand.lavender.solid`), result chip.

### 4.5 Control dialog (FR-030 – FR-039)
- **Wireframe:** modal sheet 520 pt wide on `surface.overlay`.
  - Header: object reference (mono), CDC (e.g. DPC), **control model chip** ("SBO · enhanced security") in `brand.lavender.fill`/`.ink`.
  - Current state row: stVal with quality chip and timestamp.
  - **ctlVal** control (e.g. segmented "Open | Close" for DPC; toggle for SPC; numeric for APC/INC).
  - Disclosure "Parameters": orCat menu, orIdent field, ctlNum (auto-increment), Test, Interlock check, Synchro check.
  - **Step indicator** (for SBO): ① Select → ② Operate → ③ Termination (enhanced only). Current step in `brand.lavender.mid`; done steps `status.good.mid` with checkmark; failed `status.alarm.mid` with cross.
  - SBO countdown (if sboTimeout known): "Selected · 27 s remaining".
  - Result area: success chip `status.good`; failure card `status.alarm.fill` with LastApplError: "Operate failed — AddCause: Blocked-by-interlocking (ctlNum 4)".
  - Buttons: **Cancel** (bordered), **Select** / **Operate** primary. For Production-tagged profiles the Operate button is `status.alarm.solid` labelled "Operate on Production IED" and requires typing or confirming the object name (FR-038, NFR-SEC-01).
- **A11y:** step changes announced; Operate never default button (Return does not operate).

### 4.6 Reports view (FR-040 – FR-046)
- **Wireframe:** split content. **Top:** RCB list table — Name, Type chip (**BRCB** / **URCB** in `protocol.report.fill`), RptID, DatSet, Enabled toggle, Owner/Resv, ConfRev. **Bottom-left:** RCB editor form — RptID, DatSet (picker), TrgOps checkbox group (dchg, qchg, dupd, period, GI), OptFlds checkbox group (seq-num, time-stamp, reason-for-inclusion, data-set, data-reference, buffer-overflow, entryID, conf-rev, segmentation), IntgPd (ms), BufTm (ms), Resv/ResvTms, PurgeBuf (BRCB), EntryID; buttons **Apply changes**, **Enable**, **GI**. Changed fields marked with a lavender dot until applied. **Bottom-right:** live report stream — newest on top, each report a card on `surface.raised` with header (time, RptID, SeqNum, EntryID, BufOvfl chip `status.warning` if set) and member rows: reference, value, reason chip (dchg/qchg/dupd/period/GI). Pause, clear, Export CSV.
- **Rate:** "37 reports/min" in status bar with `protocol.report.mid` dot.

### 4.7 GOOSE monitor (FR-070 – FR-079)
- **Wireframe:** separate window (⌘1). Toolbar: interface picker (`en7 — USB 10/100/1000 LAN`), raw-access status chip (`status.good` "BPF ready" / `status.offline` "No raw access — Enable…"), mode segmented **Observe all | Subscribed**, filter field, **Publish…** (v1.0).
  - **Stream table:** columns Status dot, APPID (hex), gocbRef (mono), goID, Src MAC, Dst MAC, VLAN/prio, confRev, stNum, sqNum, TAL (ms), Age (ms) with mini bar showing age vs TAL, Test chip, ndsCom chip. Row tint: TAL expired → `status.offline.fill`; stNum just changed → flash `protocol.goose.fill`; test flag → `status.warning` chip "Test"; parse error → `status.invalid` chip.
  - **Detail pane:** dataset values (decoded tree, mono), and **timeline** of stNum changes (marks in `protocol.goose.mid`, time axis in `text.tertiary`).
  - **Publisher sheet (v1.0):** fields per FR-077, value list editor, retransmission curve preview (MinTime → MaxTime), **Arm** toggle then **Start publishing**; while active, a persistent banner in `protocol.goose.solid` with `text.onAccent`: "Publishing GOOSE on en7 — Stop".
- **Helper onboarding:** if no raw access, an empty-state card explains BPF in two sentences, shows **Set up BPF access…** (primary; opens step-by-step ChmodBPF-style instructions in ad-hoc-signed builds) and **I use Wireshark's ChmodBPF** (link). In Developer ID-signed builds the primary button becomes **Install helper…**, with a "What does this install?" disclosure listing exactly what the helper can do. In the **App Store edition** the GOOSE monitor and SV scope are not present; Help explains they are available in the Direct (GitHub) edition.

### 4.8 SV scope (FR-080 – FR-085)
- **Wireframe:** window (⌘2). Left list of streams (svID, APPID, smpSynch chip: "Global"/"Local"/"None", rate). Main area: **oscilloscope** on `surface.base` with grid lines `border.subtle`; channel traces — currents in shades of `protocol.sv.mid` / `brand.sky.mid` / `brand.peach.mid` / `text.secondary` (Ia, Ib, Ic, In) and voltages in `brand.lavender.mid` / `brand.mint.mid` / `brand.rose.mid` / `brand.butter.mid` (Va, Vb, Vc, Vn) — each with a toggleable legend chip showing name + RMS value (so identity never depends on color). Controls: time/div, auto-scale, nominal frequency 50/60 Hz, **Freeze**, **Capture → CSV**. Status strip: frames/s, smpCnt continuity ("0 missing / 0 duplicate" — non-zero → `status.warning`), quality summary (`status.invalid` chip if any channel invalid).
- **Reduce Motion:** scope refreshes in discrete frames, no sweep animation.

### 4.9 SCL viewer (FR-090 – FR-097)
- **Wireframe:** document window per file. Sidebar outline: Header, Substation, Communication, IEDs (each › AccessPoint › Server › LDevice › LN), DataTypeTemplates. Content tabs: **Tree** (with DOI/DAI values), **Communication** (tables: SubNetwork, IED, AP, IP, Subnet, Gateway; GSE: cbName, MAC, APPID, VLAN-ID, VLAN-PRIORITY, MinTime, MaxTime; SMV similar) with protocol chips GOOSE/SV, **Datasets & control blocks**, **Findings** (validator results: severity chip — error `status.alarm`, warning `status.warning`, info `brand.sky` — message, XPath-like location, line number; double-click jumps to the node).
- **Actions:** "Connect to this IED" (creates profile), "Validate with XSD…" (choose schema folder), "Use for labels in session".

### 4.10 Simulator (FR-100 – FR-109) — deferred

> **Deferred 2026-11-30** to a future release. The design below is kept for reference; no simulator UI appears in v0.1 – v1.0.

- **Wireframe:** window or sidebar section "SIMULATORS". Header card: IED name, source file, chip **Running** (`status.good`) / **Stopped** (`status.offline`), endpoint "0.0.0.0:10102", **Start/Stop** (primary), "Connect a client to it" shortcut.
  - Tabs: **Model** (tree with editable values; editing a value calls server update → triggers reports), **Controls** (per controllable object: behaviour menu Accept & mirror / Reject with AddCause ▾ / Delay n ms; last command log), **Clients** (connected clients with address and connect time), **Reports** (RCB states driven by clients), **Scenarios** (v1.0: ramp, toggle, random walk on selected DAs), **GOOSE** (v1.0: GoCBs and publishing state).
- **Safety:** a visible caption "Simulator listens on all interfaces" with an option to bind to 127.0.0.1 only (default for new simulators).

## 5. Cross-cutting patterns

| Pattern | Spec |
|---|---|
| Chips | Pill, 18 pt high, 8 pt horizontal padding, `.fill` background + `.ink` label + 6-pt `.mid` dot |
| Banners | Full-width under toolbar; `.fill` background, `.ink` text, leading symbol, trailing action |
| Empty states | Short sentence + one primary action; no stock illustrations |
| Errors | Inline near the cause; activity log keeps the raw code (e.g. `IED_ERROR_ACCESS_DENIED`) |
| Confirmation | Sheets naming the object, value and consequence; destructive/state-changing primary button never default |
| Copyable identifiers | Mono text with hover copy button |
| Density | View › Density: Regular / Compact |

## 6. Keyboard map (excerpt)

| Shortcut | Action |
|---|---|
| ⌘N | New connection profile |
| ⌘O | Open SCL file |
| ⌘↩ / ⌘⇧↩ | Connect / Disconnect |
| ⌘R / ⌘E | Read / Write selected |
| ⌘D | Add to watch list |
| ⌘⇧O | Operate… |
| ⌘1 / ⌘2 | GOOSE monitor / SV scope |
| ⌘F | Search |
| ⌘K | Command palette (v1.0) |
| ⌘⌥I | Toggle inspector |

## 7. Accessibility checklist
- All tokens pairs are pre-certified AA in `palette.json` (230 pairs, 0 failures); do not invent new pairs without certifying.
- Status = color + text + symbol.
- VoiceOver: custom rotor for "Alarms" and "Stale values" in tables.
- Increase Contrast: swap `border.subtle` → `border.default`, `border.default` → `border.strong`.
- Scope offers a data-table alternative (RMS + last values) for non-visual users.

## 8. Localization (en / id)
- String Catalog keys in English; Indonesian glossary decisions: keep IEC terms (Logical Node, Data Object, Report, GOOSE, Sampled Values, Select-Before-Operate) untranslated; translate actions ("Hubungkan", "Putuskan", "Baca", "Tulis", "Operasikan", "Ekspor CSV").
- Example: "Operate failed — Blocked by interlocking" → "Operasi gagal — Diblokir oleh interlock".

## 9. Reference
The IEC 61850 Browser mock in `palette-preview.png` (light and dark) is the visual reference for §4.3/§4.4: sidebar of IEDs with status chips, protocol filter chips, monospace data-object column, quality and protocol chips per row, and the status bar showing MMS endpoint and GOOSE/SV rates.
