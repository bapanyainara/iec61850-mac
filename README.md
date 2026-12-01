<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/kujang-horizontal-on-dark.png">
    <img src="docs/assets/kujang-horizontal.png" alt="Kujang" width="260">
  </picture>
</p>

<h1 align="center">
  <img src="docs/assets/iec61850-mac-appicon.png" alt="" width="72"><br>
  Kujang IEC 61850
</h1>

<p align="center">
  <b>A native, open-source IEC 61850 client and monitor for macOS.</b><br>
  MMS · Control · Reports · Datasets · Files · Logs · TLS · GOOSE monitor · SCL — built on <a href="https://libiec61850.com">libiec61850</a> by MZ Automation.
</p>

<p align="center">
  <a href="https://github.com/bapanyainara/iec61850-mac/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/bapanyainara/iec61850-mac/ci.yml?branch=main&label=CI&logo=github"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-6F58B8"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-2C6FA0?logo=apple">
  <img alt="Universal" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-1A7A70">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-C05228?logo=swift&logoColor=white">
  <img alt="libiec61850 1.6.2.1" src="https://img.shields.io/badge/libiec61850-1.6.2.1-8A6A10">
  <img alt="Status: alpha, in development" src="https://img.shields.io/badge/status-alpha%20%C2%B7%20in%20development-C05228">
</p>

---

> **Status: alpha, in development — on `main`, no tagged release yet.** v0.1 "Bilah" (the MMS client core) and the v0.2 "Gagang" work already merged are in this tree: the SCL viewer ([#4](https://github.com/bapanyainara/iec61850-mac/pull/4)), the GOOSE monitor ([#5](https://github.com/bapanyainara/iec61850-mac/pull/5)), file and log services ([#3](https://github.com/bapanyainara/iec61850-mac/pull/3)), and dynamic datasets, dataset write, poll-as-dataset, and TLS ([#2](https://github.com/bapanyainara/iec61850-mac/pull/2)). CI on `main` builds the app and runs the kit and app tests. A GOOSE publisher, a Sampled Values scope, and an IED simulator are not in this tree.

**Ringkasan (Bahasa Indonesia).** Kujang IEC 61850 adalah aplikasi macOS native dan open-source untuk IEC 61850, dibangun di atas libiec61850 dari MZ Automation, berlisensi GPL-3.0. Yang ada di `main` saat ini: klien MMS (browse model, read/write, kontrol direct/SBO, report, dataset termasuk dataset dinamis dan tulis dataset), layanan file dan log, TLS, monitor GOOSE, dan penampil SCL. Publisher GOOSE, scope Sampled Values, dan simulator IED belum ada. Belum ada rilis bertanda. Cocok untuk insinyur proteksi, SCADA, otomasi gardu induk, integrator, dan mahasiswa pengguna Mac.

Most IEC 61850 engineering tools run only on Windows. **Kujang IEC 61850** brings a calm, keyboard-friendly, dark-mode-aware IEC 61850 workbench to the Mac — for substation automation, protection and SCADA engineers, integrators, IED developers and students.

<p align="center"><img src="docs/assets/palette-preview.png" alt="Nara Pastel theme and IEC 61850 browser mock in light and dark mode" width="820"></p>

## Features

| | Feature | In this tree |
|---|---|---|
| 🔌 | **Connection profiles** — host/port, ACSE, password auth, timeouts; secrets in the Keychain | on `main` |
| 🌳 | **IED browser** — logical devices → logical nodes → data objects → attributes, FC/CDC, search | on `main` |
| ✏️ | **Read / write / watch** — typed editors, quality and timestamp decoding, polling | on `main` |
| 🎛️ | **Control** — direct and select-before-operate, normal and enhanced security, AddCause | on `main` |
| 📨 | **Reports** — BRCB/URCB configure, enable, GI, live view | on `main` |
| 🗂️ | **Datasets** — directory and read; dynamic create/delete (persistent `LD/LN.Name` and association `@Name`); dataset write; poll the watch list as one dataset read | on `main` |
| 📄 | **CSV export** and activity log | on `main` |
| 🧾 | **SCL viewer** — ICD/CID/IID/SCD/SSD, structural validation, optional XSD when you supply a schema, Communication section with "Connect to this IED", glossary | on `main` |
| 📁 | **File services** — browse, get, set, delete, rename | on `main` |
| 📜 | **Log service** — LCB, query by time or after an entry | on `main` |
| 🔐 | **TLS** — MMS over TLS (mbedTLS): own certificate, private key from a file or the Keychain, CA certificates, pinned peers, CRLs, chain validation, TLS 1.2/1.3 bounds | on `main` |
| ⚡ | **GOOSE monitor** — observe or subscribe, GoCB via MMS, TAL supervision, CSV. A publisher is not in this tree | on `main` |
| 🌗 | Light and dark mode (Nara Pastel), VoiceOver and keyboard for the primary flows. The UI is English; a complete Bahasa Indonesia UI is not in this tree | on `main` |
| 🧪 | **IED simulator** — a libiec61850 server generated from an SCL file | not in this tree |
| 📈 | **Sampled Values 9-2LE scope** | not in this tree |

See the [roadmap](docs/ROADMAP.md).

## Requirements

- macOS 14 Sonoma or later, Apple Silicon or Intel
- For the GOOSE monitor: a wired Ethernet interface and raw-Ethernet (BPF) access — see below

## Install

DMGs will be published on [GitHub Releases](https://github.com/bapanyainara/iec61850-mac/releases) starting with v0.1.

> **Unsigned build notice.** Release builds are **ad-hoc signed and not notarized**. No release has been tagged yet; when a DMG is published, macOS Gatekeeper will refuse to open the app the first time. Check the SHA-256 checksum from the release notes, then use one of the options below. If you prefer, [build from source](#build-from-source) instead.

1. Verify the download: `shasum -a 256 Kujang-IEC61850-*.dmg` and compare with the release notes.
2. Open the DMG and drag **Kujang IEC 61850** to *Applications*.
3. Open the app once. macOS reports that it cannot verify the app. Click **Done** (or **OK**).
4. Allow it:
   - **macOS 15 Sequoia and later:** open *System Settings › Privacy & Security*, scroll to *Security*, click **Open Anyway** next to the Kujang IEC 61850 message, and confirm with your password. (The old Control-click › Open shortcut no longer works on macOS 15.)
   - **macOS 14 Sonoma:** Control-click the app in *Applications*, choose **Open**, then **Open** again. *Open Anyway* in System Settings also works.
   - **Terminal alternative (any version):**
     ```bash
     xattr -dr com.apple.quarantine "/Applications/Kujang IEC 61850.app"
     ```

You only need to do this once per downloaded version.

## Build from source

Prerequisites: Xcode 16+ (Swift 6), CMake ≥ 3.20 (Ninja recommended).

```bash
brew install cmake ninja
git clone --recurse-submodules https://github.com/bapanyainara/iec61850-mac.git
cd iec61850-mac
./scripts/bootstrap.sh        # builds a universal CIEC61850.xcframework
                              # (arm64 + x86_64) and the example servers,
                              # then generates KujangIEC61850.xcodeproj
make app                      # or: open KujangIEC61850.xcodeproj and run
open .deps/DerivedData/Build/Products/Debug/"Kujang IEC 61850.app"
```

`./scripts/bootstrap.sh` downloads pinned build tools (ninja, XcodeGen) into
`.deps/tools` when they are missing, so only CMake and Xcode are required.
`scripts/build-libiec61850.sh` (run by bootstrap) fetches mbedTLS 3.6 and
links it into the XCFramework, so TLS is available in the app. The SHA-256
is pinned in `Vendor/mbedtls.lock`. `KJ_MBEDTLS=2.28` selects the 2.28 line
instead.

Run the tests (they start libiec61850's example servers on localhost as test IEDs):

```bash
./scripts/run-test-ieds.sh start   # basic :10102, control :10103, auth :10104,
                                   # files :10105, log :10106, TLS :3782, TLS 1.2 fixture :13783
swift test --package-path Packages/IEC61850Kit
./scripts/run-test-ieds.sh stop
```

Package an ad-hoc-signed DMG:

```bash
make app-release
./scripts/package-dmg.sh
```

Architecture: libiec61850 (C) → `IEC61850Kit` (Swift actors, async/await) → view models → SwiftUI. Details in [docs/SAD.md](docs/SAD.md).

## GOOSE on macOS

GOOSE is a raw Ethernet protocol. libiec61850 reads it on macOS through BPF devices (`/dev/bpf*`), which are root-only by default. The app includes a guided ChmodBPF-style setup and detects an existing `access_bpf` group (the same approach Wireshark's macOS installer uses). A privileged helper that opens BPF for the app is not in this tree. MMS, files, logs, TLS, and the SCL viewer do not need raw Ethernet. Sampled Values capture is not in this tree.

## Documentation

| Document | |
|---|---|
| [PRD](docs/PRD.md) | Vision, personas, features (MoSCoW), release plan |
| [SRS](docs/SRS.md) | Functional & non-functional requirements, GPL compliance, traceability |
| [SAD](docs/SAD.md) | Architecture, concurrency, build, helper, CI |
| [UI/UX spec](docs/UI-UX-SPEC.md) | Screens and Nara Pastel tokens |
| [Test plan](docs/TEST-PLAN.md) | Test cases mapped to requirements |
| [Roadmap](docs/ROADMAP.md) | Milestones and later ideas |
| [Specification PDF](docs/Kujang-IEC61850-Specification.pdf) | All of the above in one document |

## Contributing

Contributions are welcome — code, tests, Bahasa Indonesia translations and interop reports with real IEDs. Please read [CONTRIBUTING.md](docs/CONTRIBUTING.md). Safety first: test against libiec61850's example servers or other test IEDs, never live substations.

## License & credits

**Kujang IEC 61850** is free software, licensed under the **GNU General Public License v3.0 or later** — see [LICENSE](LICENSE).

This application is built on **[libiec61850](https://github.com/mz-automation/libiec61850)**, © MZ Automation GmbH, used under the terms of the **GNU GPL v3**. libiec61850 is also available under a commercial licence from MZ Automation (<https://libiec61850.com>). Kujang IEC 61850 is an independent project and is not affiliated with or endorsed by MZ Automation.

Other components: mbedTLS (Apache-2.0) for TLS builds; Inter, Plus Jakarta Sans and JetBrains Mono fonts (SIL OFL 1.1). Full notices: `THIRD_PARTY_NOTICES.md` and the app's *About › Acknowledgements*.

IEC 61850 is a standard of the International Electrotechnical Commission. IEDScout, Wireshark and other names are trademarks of their respective owners.

---

<p align="center">
  Part of <b><a href="https://kujang.org">Kujang</a></b> — open-source Industrial IoT &amp; Automation apps for macOS ·
  <a href="https://github.com/bapanyainara/plc-editor-mac">plc-editor-mac</a> ·
  <a href="https://github.com/bapanyainara/modbus-mac">modbus-mac</a> ·
  <a href="https://github.com/bapanyainara/iec104-mac">iec104-mac</a><br>
  Made by <a href="https://github.com/bapanyainara">Alli Nur Magribi</a>
</p>
