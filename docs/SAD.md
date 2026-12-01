# Kujang IEC 61850 — Software Architecture Document (SAD)

| | |
|---|---|
| **Version** | 0.2 draft · 30 Nov 2026 — updated with owner decisions (DMG MVP, no developer account yet, App Store long-term, simulator deferred) |
| **Author** | Alli Nur Magribi |
| **Scope** | macOS app, `IEC61850Kit` Swift package, libiec61850 build, BPF helper, CI/CD |
| **Related** | SRS.md (FR/NFR IDs), UI-UX-SPEC.md, TEST-PLAN.md |

---

## 0. Executive summary

**English.** Kujang IEC 61850 has four layers: (1) the **C core** — libiec61850 v1.6.2.1 (plus its HAL and optional mbedTLS) built with CMake into a universal static **XCFramework** `CIEC61850`; (2) the Swift package **`IEC61850Kit`**, which exposes a safe, `async`/`await` API (`IEDClient`, `ControlObject`, `ReportSubscription`, `GooseMonitor`, `SVMonitor`, `SCLDocument`; `IEDSimulator` is deferred to a future release) and isolates every C handle inside a Swift **actor** running on its own serial executor so blocking C calls never touch the main thread or the cooperative pool; (3) **`@Observable` view models** on the main actor, fed by `AsyncStream`s with back-pressure and coalescing; and (4) **SwiftUI views** themed by Nara Pastel. Raw-Ethernet work (GOOSE/SV) is enabled by an optional, minimal **privileged helper** (`SMAppService` launch daemon) that opens `/dev/bpf*` and hands the descriptor to the app over XPC; until the project has a Kujang-owned Apple developer account the ChmodBPF-style alternative is the supported path, because the helper relies on code-signing checks. MVP releases are ad-hoc-signed DMGs on GitHub Releases (Developer ID signing and notarization come later); a future sandboxed Mac App Store edition is built from the same source with the helper and raw Ethernet compiled out. Everything is built and tested in **GitHub Actions on macOS runners**, where libiec61850's own example servers act as test IEDs.

**Bahasa Indonesia.** Kujang IEC 61850 terdiri dari empat lapisan: (1) **inti C** — libiec61850 v1.6.2.1 (beserta HAL dan mbedTLS opsional) yang di-build dengan CMake menjadi **XCFramework** statis universal `CIEC61850`; (2) paket Swift **`IEC61850Kit`** yang menyediakan API aman berbasis `async`/`await` (`IEDClient`, `ControlObject`, `ReportSubscription`, `GooseMonitor`, `SVMonitor`, `SCLDocument`; `IEDSimulator` ditunda ke rilis mendatang) dan mengisolasi setiap handle C di dalam **actor** Swift dengan executor serial tersendiri, sehingga panggilan C yang blocking tidak pernah menyentuh main thread maupun cooperative pool; (3) **view model `@Observable`** di main actor yang menerima data dari `AsyncStream` dengan back-pressure dan coalescing; serta (4) **tampilan SwiftUI** bertema Nara Pastel. Akses Ethernet mentah (GOOSE/SV) diaktifkan oleh **helper berhak istimewa** yang minimal dan opsional (launch daemon via `SMAppService`) yang membuka `/dev/bpf*` lalu menyerahkan file descriptor ke aplikasi melalui XPC; selama proyek belum memiliki akun Apple developer milik Kujang, alternatif bergaya ChmodBPF menjadi jalur yang didukung karena helper bergantung pada pemeriksaan code-signing. Rilis MVP berupa DMG ber-tanda-tangan ad-hoc di GitHub Releases (tanda tangan Developer ID dan notarisasi menyusul); edisi Mac App Store ber-sandbox di masa depan di-build dari kode yang sama dengan helper dan Ethernet mentah dikeluarkan. Semuanya di-build dan diuji di **GitHub Actions pada runner macOS**, dengan server contoh libiec61850 sebagai IED uji.

---

## 1. Architectural drivers

| Driver | Source | Architectural response |
|---|---|---|
| Use libiec61850, don't re-implement protocols | SRS C-2 | Thin Swift wrapper over the C API; no protocol code in Swift |
| Responsive UI under blocking C calls | NFR-PERF-01 | Actor per connection with a custom serial executor on a dedicated thread; async C APIs where available |
| Raw Ethernet needs privilege on macOS | SRS §6.1 | Optional helper + replaceable Ethernet HAL; MMS never needs privilege |
| Buildable by anyone | F-24 | One script builds XCFramework; SPM binary target; CI on every push |
| GPLv3 compliance | SRS §7 | Everything open, pinned upstream, notices in-app |
| High-rate streams (SV 4 000–4 800 fps) | NFR-PERF-07 | Decode on a receiver thread into a lock-free ring buffer; UI samples at display rate |

## 2. System context

```mermaid
flowchart LR
    user([Engineer / student])
    subgraph mac[macOS]
      app[Kujang IEC 61850.app]
      helper[[Kujang BPF helper<br/>launchd daemon, root]]
      kc[(Keychain)]
    end
    ied[IED / IEC 61850 server]
    bus{{Station / process bus<br/>Ethernet}}
    other[Other IEDs<br/>GOOSE / SV publishers & subscribers]
    user --> app
    app -- MMS over TCP 102 / TLS 3782 --> ied
    app -- XPC: request BPF fd --> helper
    helper -- /dev/bpfN --> bus
    app -- GOOSE / SV frames via fd --> bus
    other --- bus
    ied --- bus
    app --- kc
```

## 3. Layered architecture

```mermaid
flowchart TB
    subgraph L4["Layer 4 · SwiftUI views"]
      direction LR
      V1["Welcome ·<br/>Connections"]
      V2["IED browser ·<br/>Watch · Control"]
      V3["Reports · Datasets ·<br/>Files · Logs"]
      V4["GOOSE monitor ·<br/>SV scope"]
      V5["SCL viewer"]
    end
    subgraph L3["Layer 3 · View models (@MainActor, @Observable)"]
      direction LR
      VM1[SessionVM]
      VM2[BrowserVM ·<br/>WatchListVM]
      VM3[ReportsVM]
      VM4[GooseVM · SVVM]
      VM5[SCLVM]
    end
    subgraph L2["Layer 2 · IEC61850Kit (Swift package)"]
      direction LR
      K1[IEDClient actor ·<br/>ControlObject]
      K2[ReportSubscription ·<br/>value codec]
      K3[GooseMonitor ·<br/>SVMonitor · Publisher]
      K4[SCLDocument ·<br/>SCLModelBuilder]
      K5[EthernetAccess ·<br/>edition flag]
    end
    subgraph L1["Layer 1 · C core (CIEC61850.xcframework)"]
      direction LR
      C1[libiec61850 client ·<br/>server · dynamic model]
      C2[GOOSE / SV<br/>receiver · publisher]
      C3[HAL: sockets · threads ·<br/>Ethernet BPF · TLS]
      C4[mbedTLS 3.6<br/>optional]
    end
    V2 --> VM2 --> K1 --> C1
    V4 --> VM4 --> K3 --> C2
    V3 --> VM3 --> K2 --> C1
    V5 --> VM5 --> K4
    K3 --> K5 --> C3
    C1 -.-> C4
```

| Layer | Responsibility | Must not |
|---|---|---|
| L1 C core | Protocol encoding/decoding, sockets, BPF, TLS | Know about Swift |
| L2 IEC61850Kit | Memory-safe wrappers, Swift types, concurrency, errors, SCL parsing, model building | Import SwiftUI/AppKit |
| L3 View models | UI state, user intents, coalescing, persistence of profiles | Call C directly |
| L4 Views | Layout, theming, accessibility | Contain protocol logic |

## 4. Module decomposition

### 4.1 Repository layout

```text
iec61850-mac/
├─ App/                         # Xcode app target "Kujang IEC 61850"
│  ├─ KujangIEC61850App.swift
│  ├─ Features/{Welcome,Connections,Browser,Control,Reports,Datasets,
│  │            Files,Logs,Goose,SampledValues,SCL,Settings}/   (Simulator: future)
│  ├─ Theme/PastelTheme.swift   # copied from shared Nara Pastel package
│  ├─ Resources/{Localizable.xcstrings, Assets.xcassets, SampleSCL/}
│  └─ KujangIEC61850.entitlements
├─ Packages/
│  ├─ IEC61850Kit/              # Swift package (library + tests)
│  │  ├─ Package.swift
│  │  ├─ Sources/CIEC61850Shim/ # module.modulemap + umbrella header + small C helpers
│  │  ├─ Sources/IEC61850Kit/
│  │  └─ Tests/IEC61850KitTests/
│  └─ NaraPastel/               # optional shared theme package for all Kujang apps
├─ Helper/                      # org.kujang.iec61850.bpfhelper (launchd daemon)
├─ Vendor/
│  ├─ libiec61850.lock          # tag v1.6.2.1 + commit SHA
│  ├─ mbedtls.lock              # 3.6.x + SHA-256
│  └─ patches/                  # none planned; any patch documented here
├─ scripts/{bootstrap.sh, build-libiec61850.sh, run-test-ieds.sh, package-dmg.sh, notarize.sh (inactive until a developer account exists)}
├─ Frameworks/CIEC61850.xcframework   # build output (git-ignored, CI cache)
├─ docs/                        # PRD, SRS, SAD, UI-UX, TEST-PLAN, ROADMAP
└─ .github/workflows/{ci.yml, release.yml}
```

### 4.2 IEC61850Kit public API (sketch)

```swift
public actor IEDClient {
    public init(profile: ConnectionProfile, tls: TLSOptions? = nil)
    public var state: ConnectionState { get }
    public nonisolated var stateUpdates: AsyncStream<ConnectionState> { get }
    public func connect() async throws(IECError)
    public func release() async
    public func logicalDevices() async throws(IECError) -> [String]
    public func directory(of ref: ObjectReference, fc: FunctionalConstraint?) async throws(IECError) -> [ModelNode]
    public func read(_ ref: ObjectReference, fc: FunctionalConstraint) async throws(IECError) -> IECValue
    public func write(_ ref: ObjectReference, fc: FunctionalConstraint, value: IECValue) async throws(IECError)
    public func dataSet(_ ref: ObjectReference) async throws(IECError) -> DataSetValues
    public func reportControlBlock(_ ref: ObjectReference) async throws(IECError) -> RCBSettings
    public func apply(_ settings: RCBSettings, mask: RCBMask) async throws(IECError)
    public func subscribeReports(rcb: ObjectReference, rptID: String?) -> AsyncStream<IECReport>
    public func control(_ ref: ObjectReference) async throws(IECError) -> ControlObject
    public func fileDirectory(_ path: String?) async throws(IECError) -> [FileEntry]
    public func download(_ remote: String, to local: URL, progress: @Sendable (Int64) -> Void) async throws(IECError)
    public func queryLog(_ ref: ObjectReference, from: Date, to: Date) async throws(IECError) -> LogPage
}

public enum IECValue: Sendable, Hashable {   // mirrors MmsValue types
    case boolean(Bool), int(Int64), uint(UInt64), float(Double)
    case bitString(BitString), octetString(Data), visibleString(String), mmsString(String)
    case utcTime(IECTimestamp), binaryTime(Date), quality(Quality)
    case structure([IECValue]), array([IECValue]), dataAccessError(MMSDataAccessError)
}
```

Design rules:
- C handles (`IedConnection`, `ClientReportControlBlock`, `LinkedList`, `MmsValue*`) never escape `IEC61850Kit`; values are copied into `IECValue` immediately and the C object is freed in the same scope.
- Every C wrapper class owns its handle and frees it in `deinit` (or an explicit `close()` for ordered shutdown); wrapper classes are `final` and confined to their owning actor.
- Errors map `IedClientError` + MMS data-access errors + control `LastApplError` into `IECError`, a typed `Error` with a localized description and the raw code.

### 4.3 C module map

`Sources/CIEC61850Shim/include/module.modulemap`:

```text
module CIEC61850 [system] {
    umbrella header "CIEC61850.h"
    link "iec61850"
    export *
}
```

`CIEC61850.h` includes `iec61850_client.h`, `iec61850_server.h`, `iec61850_dynamic_model.h`, `iec61850_config_file_parser.h`, `goose_receiver.h`, `goose_subscriber.h`, `goose_publisher.h`, `sv_subscriber.h`, `sv_publisher.h`, `hal_ethernet.h`, `tls_config.h`, plus Kujang C trampolines (`kujang_callbacks.h`) that turn C callbacks with `void* parameter` into calls on an `Unmanaged` Swift box.

## 5. Concurrency model

### 5.1 Threads that exist at runtime

| Thread | Owner | Purpose |
|---|---|---|
| Main | AppKit/SwiftUI | UI, view models |
| `iec.conn.<id>` | Kujang (custom executor) | All synchronous libiec61850 client calls for one connection |
| libiec61850 connection thread | libiec61850 (`IedConnection` thread mode) | Receives MMS PDUs, invokes report / state / CommandTermination callbacks |
| `iec.goose.<if>` / `iec.sv.<if>` | libiec61850 receiver (`GooseReceiver_start`, `SVReceiver_start`) or Kujang reader thread | Frame reception and decoding |
| `iec.sim.<id>` | libiec61850 `IedServer` | Server threads (per `CONFIG_MMS_*` build options) |

### 5.2 Actors and executors

- `IEDClient` is an `actor` whose `unownedExecutor` is a `SerialExecutor` backed by a dedicated `Thread` (or a serial `DispatchQueue`). Rationale: libiec61850's synchronous calls block for up to the request timeout; running them on Swift's cooperative pool could starve other tasks. Where the library offers `*Async` variants (`IedConnection_readObjectAsync`, `_getFileAsync`, `ControlObjectClient_operateAsync`, …) Kujang may bridge them with `withCheckedThrowingContinuation` to free the executor while waiting; adoption is per call after profiling (v0.2).
- `GooseMonitor`, `SVMonitor` (and the future `IEDSimulator`) are actors with the same pattern.
- C callbacks (reports, state changes, GOOSE/SV listeners) run on library threads. Trampolines **must not** hop to the actor synchronously; they convert data to `Sendable` Swift values inside the callback (the `ClientReport`/`MmsValue` is only valid during the callback) and `yield` into an `AsyncStream.Continuation` (bufferingPolicy `.bufferingNewest(n)`), then return immediately.
- View models consume streams in a `Task` on the `@MainActor` and **coalesce** updates (e.g. 30 Hz) before mutating observable state.

```mermaid
sequenceDiagram
    autonumber
    participant UI as ReportsView (Main)
    participant VM as ReportsViewModel (@MainActor)
    participant C as IEDClient (actor, iec.conn)
    participant L as libiec61850
    participant IED as IED
    UI->>VM: Enable BRCB01
    VM->>C: apply(settings, mask)  (await)
    C->>L: IedConnection_setRCBValues(...)
    L->>IED: MMS Write (RptEna=true, ...)
    IED-->>L: Write response
    L-->>C: IED_ERROR_OK
    C-->>VM: success
    IED-)L: InformationReport
    L-)C: reportHandler callback (lib thread)
    Note over L,C: copy ClientReport → IECReport (Sendable),<br/>continuation.yield(), return
    C-)VM: AsyncStream<IECReport>
    VM->>UI: coalesced @Observable update (≤30 Hz)
```

### 5.3 Shutdown ordering
1. The view model cancels its consumer tasks.
2. `IEDClient.release()` disables RCBs it enabled (FR-045), uninstalls handlers, calls `IedConnection_release` then `_destroy`.
3. Callback boxes are released only after `_destroy` returns, guaranteeing no callback touches freed memory.

## 6. Data flow

### 6.1 Discovery and read
`BrowserViewModel` requests children of a node → `IEDClient.directory` → `IedConnection_getLogicalNodeDirectory` / `_getDataDirectoryFC` → names copied into `[ModelNode]` → cached in a per-connection `ModelCache` (keyed by object reference + FC) → outline view. Reads use `_readObject` → `MmsValue` → `IECValue` via `MMSValueCodec`; type metadata comes from `_getVariableSpecification` (cached), or from SCL when loaded (FR-096).

### 6.2 Control
`ControlObject` wraps `ControlObjectClient`. Flow by `ctlModel`:

```mermaid
stateDiagram-v2
    [*] --> ReadModel: ControlObjectClient_create
    ReadModel --> Direct: direct-with-*-security
    ReadModel --> Select: sbo-with-normal-security
    ReadModel --> SelectWithValue: sbo-with-enhanced-security
    Select --> Selected: select() ok
    SelectWithValue --> Selected: selectWithValue() ok
    Selected --> Operate: user confirms
    Selected --> Cancelled: cancel() / timeout
    Direct --> Operate: user confirms
    Operate --> AwaitTermination: enhanced security
    Operate --> Done: normal security
    AwaitTermination --> Done: CommandTermination+
    AwaitTermination --> Failed: CommandTermination- (AddCause)
    Operate --> Failed: LastApplError
    Done --> [*]
    Failed --> [*]
    Cancelled --> [*]
```

### 6.3 GOOSE / SV
Frames arrive either (a) through libiec61850's receiver using the Ethernet HAL (ChmodBPF mode, or Kujang's XPC-fd HAL), or (b) through a Kujang reader that reads BPF buffers and calls `GooseReceiver_handleMessage` / `SVReceiver_handleL2Message`. Listener callbacks extract header fields and values into Swift structs and push them into per-stream **ring buffers** (`ManagedBuffer`, single producer / single consumer). The UI pulls snapshots at display rate. SV: 8 × INT32 + quality per ASDU are stored as `Int32` arrays; RMS and scope decimation run on a background task with Accelerate (vDSP).

### 6.4 SCL loading (and the future simulator)

> The SCL parser and validator ship in v0.2 for the SCL viewer. The `SCLModelBuilder` → `IedServer` path below belongs to the simulator, which was **deferred on 2026-11-30** to a future release; it is kept as the intended design.

```mermaid
flowchart LR
    scl[(ICD / CID / SCD)] --> parser[SCLParser<br/>streaming XML]
    parser --> dom[SCLDocument<br/>Swift value types]
    dom --> val[SCLValidator<br/>structural rules]
    dom --> builder[SCLModelBuilder]
    builder -->|dynamic-model API| model[IedModel*]
    cfg[(libiec61850 .cfg)] -->|ConfigFileParser| model
    model --> srv[IedServer<br/>create / start]
    srv --> sim[IEDSimulator<br/>actor · future]
```

The builder uses libiec61850's dynamic-model API (`IedModel_create`, `LogicalDevice_create`, `LogicalNode_create`, `DataObject_create`, `DataAttribute_create`, `DataSet_create`, `ReportControlBlock_create`, `GSEControlBlock_create`, `SVControlBlock_create`, `LogControlBlock_create`); the `.cfg` path uses `ConfigFileParser_createModelFromConfigFileEx`.

Important: libiec61850 itself does **not** parse SCL at runtime. Its SCL tooling is the Java `genmodel` (static C model) / `genconfig` (`.cfg`) generators and a .NET model generator in `tools/`. Kujang therefore implements its own Swift `SCLModelBuilder` that walks DataTypeTemplates and calls the dynamic-model API. The `.cfg` path (FR-101) is supported for users who already use `genconfig`, and `genconfig` output for the bundled sample files will be used as a **test oracle** (TEST-PLAN TC-SIM-02, future).

## 7. Build system

### 7.1 libiec61850 → XCFramework

`scripts/build-libiec61850.sh` (summary):

```bash
#!/usr/bin/env bash
set -euo pipefail
LIB_TAG=$(cut -d' ' -f1 Vendor/libiec61850.lock)       # v1.6.2.1
git clone --depth 1 --branch "$LIB_TAG" https://github.com/mz-automation/libiec61850 .deps/libiec61850
# optional TLS: unpack mbedTLS 3.6.x into .deps/libiec61850/third_party/mbedtls/mbedtls-3.6.0 (verified SHA-256)
cmake -S .deps/libiec61850 -B .deps/build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DBUILD_EXAMPLES=ON -DBUILD_TESTS=OFF \
  -DCMAKE_INSTALL_PREFIX="$PWD/.deps/install"
cmake --build .deps/build && cmake --install .deps/build
# merge static libs (libiec61850 + hal [+ mbedtls]) into one archive
libtool -static -o .deps/libCIEC61850.a .deps/install/lib/*.a
cp Packages/IEC61850Kit/Sources/CIEC61850Shim/include/module.modulemap .deps/install/include/
xcodebuild -create-xcframework \
  -library .deps/libCIEC61850.a -headers .deps/install/include \
  -output Frameworks/CIEC61850.xcframework
```

Notes:
- Exact installed library names and header layout are checked by the script (e.g. whether the HAL is installed as a separate archive) rather than assumed; the merge step tolerates either. **[OQ-16: confirm `cmake --install` output on macOS in first CI run]**
- `BUILD_EXAMPLES=ON` is used in CI to produce the **test IEDs** (`server_example_basic_io`, `server_example_control`, `server_example_files`, `server_example_logging`, `goose_publisher`, `sv_publisher`, `tls_server_example`, …) from the same pinned source.
- A single universal static library (`lipo`-fat via `CMAKE_OSX_ARCHITECTURES`) inside one `macos-arm64_x86_64` XCFramework slice.
- Build flags of interest: `CONFIG_IEC61850_L2_GOOSE`, `CONFIG_IEC61850_L2_SMV`, `CONFIG_IEC61850_R_GOOSE/R_SMV` (need mbedTLS), `CONFIG_IEC61850_LOG_SERVICE`, `CONFIG_ACTIVATE_TCP_KEEPALIVE` (all ON by default upstream).

### 7.2 Swift Package

```swift
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
  name: "IEC61850Kit",
  platforms: [.macOS(.v14)],
  products: [.library(name: "IEC61850Kit", targets: ["IEC61850Kit"])],
  targets: [
    .binaryTarget(name: "CIEC61850Binary", path: "../../Frameworks/CIEC61850.xcframework"),
    .target(name: "CIEC61850Shim", dependencies: ["CIEC61850Binary"],
            linkerSettings: [.linkedLibrary("sqlite3")]),
    .target(name: "IEC61850Kit", dependencies: ["CIEC61850Shim"],
            swiftSettings: [.swiftLanguageMode(.v6)]),
    .testTarget(name: "IEC61850KitTests", dependencies: ["IEC61850Kit"],
                resources: [.copy("Fixtures")])
  ]
)
```

For releases the XCFramework can be published as a zipped artifact with checksum (`.binaryTarget(url:checksum:)`) so the package is consumable by other Kujang apps without CMake; source builds stay the default for GPL Corresponding Source.

### 7.3 Xcode project
Generated or maintained `KujangIEC61850.xcodeproj` with targets: app, helper, `IEC61850Kit` (local package), UI tests. Build settings: `MACOSX_DEPLOYMENT_TARGET = 14.0`, `ARCHS = arm64 x86_64` for Release, `ENABLE_HARDENED_RUNTIME = YES`, Swift 6 mode, strict concurrency complete.

## 8. Privileged helper for GOOSE / SV

### 8.0 Edition and signing constraints
The helper (Option A) relies on `SMAppService` and on XPC code-signing requirements, which need a real Developer ID identity; ad-hoc signatures carry no team identifier to check. Until a Kujang-owned developer account exists, **Option B is the supported path** for GOOSE/SV in ad-hoc-signed DMGs (OQ-20 tracks whether `SMAppService` works at all ad-hoc). The **App Store edition** ships neither option: the App Sandbox forbids `/dev/bpf*` and launch daemons, so L2 GOOSE/SV are compiled out (`KUJANG_APPSTORE`) and remain a Direct-edition feature.

### 8.1 Problem
libiec61850's BSD Ethernet HAL opens `/dev/bpfN` in-process. On macOS these nodes are root-owned (`crw------- root wheel` by default), so a normal user process gets `EACCES`.

### 8.2 Option A — helper passes BPF descriptors (recommended)

```mermaid
sequenceDiagram
    participant App as Kujang app (user)
    participant SM as SMAppService
    participant H as bpfhelper (root)
    participant K as /dev/bpfN
    App->>SM: SMAppService.daemon(...).register()
    SM-->>App: user approves in Login Items
    App->>H: XPC openBPF(en7, GOOSE+SV)
    H->>H: verify caller signature
    H->>K: open /dev/bpfN, BIOCSETIF, BIOCSETF
    H-->>App: FileHandle (fd over XPC)
    App->>K: read/write frames (no root)
```

- Helper: ~300 lines Swift, `NSXPCListener(machServiceName:)`; checks the connecting client with `NSXPCConnection.setCodeSigningRequirement` (macOS 13+). API: `status()`, `interfaces()`, `openBPF(interface:filter:) → FileHandle`. No shell execution, no file writes.
- App side: a Kujang **Ethernet HAL** (`ethernet_kujang.c`) implements the `hal_ethernet.h` functions (`Ethernet_createSocket`, `_receivePacket`, `_sendPacket`, `_setProtocolFilter`, `_addMulticastAddress`, `_getInterfaceMACAddress`, …) by asking a registered provider callback for a pre-opened descriptor. The XCFramework is built with this file in place of `hal/ethernet/bsd/ethernet_bsd.c` (one CMake source-list substitution in our build script; libiec61850 sources themselves stay unmodified). GOOSE/SV receivers, publishers and `IedServer` GOOSE then work unchanged.
- Fallback inside Option A: Kujang reads frames itself and calls `GooseReceiver_handleMessage` / `SVReceiver_handleL2Message`, which libiec61850 documents as an alternative "to avoid implementing the Ethernet HAL" (receive only).

### 8.3 Option B — ChmodBPF-style permissions
A launch daemon (the approach Wireshark's macOS installer uses) runs at boot, ensures enough `/dev/bpf*` nodes exist, sets group `access_bpf` with `rw` permission, and the user is added to `access_bpf`. The stock libiec61850 BSD HAL then works in-process. Simpler, but grants *every* process of that user BPF access; documented for users who already installed Wireshark's ChmodBPF. Kujang detects this state and uses it automatically.

### 8.4 Decision
Ad-hoc builds (v0.2 onward until a developer account exists): Option B, with in-app setup instructions and detection. Once Developer ID signing is available: ship Option A and keep detecting Option B. Final choice **[OQ-5]**.

## 9. Persistence

| Data | Location | Format |
|---|---|---|
| Profiles | `~/Library/Application Support/org.kujang.iec61850/profiles.json` | versioned JSON, atomic write |
| Secrets | Keychain (generic password, service `org.kujang.iec61850`) | — |
| Recent SCL files | security-scoped bookmarks (future-proof for sandbox) | — |
| Settings | `UserDefaults` | — |
| Exports | user-chosen | CSV |

## 10. Error handling and logging
- `IECError` cases: `.connection(IedClientError)`, `.dataAccess(MMSDataAccessError)`, `.control(LastApplError)`, `.tls(TLSEvent)`, `.timeout`, `.cancelled`, `.helperUnavailable`, `.scl([SCLFinding])`.
- `os.Logger` categories: `mms`, `control`, `report`, `goose`, `sv`, `scl`, `helper` (`simulator` added with the future simulator). Privacy: object references `.public`, values `.private` by default.

## 11. Packaging, signing and distribution

Bundle ID `org.kujang.iec61850` and minimum macOS 14 are confirmed (2026-11-30). Three pipelines, enabled in stages:

**Stage 1 — MVP (now): ad-hoc-signed DMG on GitHub Releases.** The project has no Apple developer account yet.
1. `xcodebuild archive` (Release, universal), `CODE_SIGN_IDENTITY=-` (ad-hoc; required for arm64 code to run).
2. `codesign --force --deep -s - "Kujang IEC 61850.app"`; verify with `codesign -dv` (`Signature=adhoc`). No helper embedded.
3. `create-dmg`/`hdiutil` → DMG with background in Nara Pastel, `LICENSE`, `THIRD_PARTY_NOTICES.md` and a short "First launch on macOS" note.
4. Publish SHA-256, source tarball (GPL §6) and release notes; README explains the Gatekeeper bypass (Open Anyway, or `xattr -dr com.apple.quarantine`).

**Stage 2 — once a Kujang-owned developer account exists: Developer ID + notarization.**
Sign app, embedded helper and launchd plist with **Developer ID Application**; Hardened Runtime on; helper embedded per `SMAppService` conventions (`Contents/Library/LaunchDaemons/org.kujang.iec61850.bpfhelper.plist`, `BundleProgram` pointing inside the bundle); `xcrun notarytool submit --wait` → `xcrun stapler staple`. A Homebrew cask is optional at this stage.

**Stage 3 — long-term: Mac App Store edition.** Separate scheme/target built with `KUJANG_APPSTORE`: App Sandbox (network client, user-selected files), no helper, Ethernet HAL excluded from the XCFramework slice, GOOSE/SV UI hidden. Submitted via App Store Connect. Blocked on the developer account and on licensing (PRD OQ-18/19).

## 12. CI/CD (GitHub Actions)

```mermaid
flowchart LR
    push[push / PR] --> lint[swiftformat + swiftlint]
    push --> lib[build libiec61850<br/>XCFramework + examples<br/>cache by lock hash]
    lib --> unit[IEC61850Kit unit tests<br/>swift test]
    lib --> integ[integration tests<br/>start example servers on loopback<br/>run client suite]
    lib --> app[xcodebuild build + UI smoke tests]
    unit --> art[artifacts: xcresult, coverage]
    integ --> art
    app --> art
    tag[tag v*] --> rel[release.yml: archive, ad-hoc sign,<br/>DMG, SHA-256, GitHub Release]
```

- Runners: `macos-15` (`macos-14` was retired by GitHub in Nov 2026 — runs were cancelled with "configuration not supported"). The deployment target stays macOS 14; universal build verified with `lipo -info`.
- Cache: `.deps/` keyed on `Vendor/*.lock` + script hash.
- Integration tests run example servers on high ports (e.g. `server_example_basic_io 10102`) in background steps; GOOSE/SV tests that need BPF run only where the runner permits `sudo` (GitHub-hosted macOS runners allow passwordless sudo) and otherwise are skipped with a visible notice. **[OQ-17: confirm BPF behaviour on hosted runners in first CI iteration]**
- `release.yml` needs no secrets in Stage 1. Developer ID / notarization steps are present but disabled until a Kujang-owned account exists; their secrets will live only in a protected, tag-triggered environment.

## 13. Security architecture summary
- Principle of least privilege: only the helper is privileged; it does one thing.
- Code-signing requirement on XPC; helper refuses unsigned/ad-hoc clients (debug builds allow a developer requirement). This is why the helper is unavailable in ad-hoc-signed MVP builds.
- Ad-hoc-signed DMGs cannot prove publisher identity; SHA-256 checksums and reproducible build instructions compensate until notarization.
- No network listeners in v0.1 – v1.0 (the app is client-only; the deferred simulator would add one, started explicitly by the user).
- Upstream security fixes: libiec61850 1.6.2 fixed multiple OOB/NULL-deref issues (see CHANGELOG/GHSA); the lock file is bumped promptly on new releases.

## 14. Architecture decisions (ADR log)

| ADR | Decision | Status |
|---|---|---|
| ADR-001 | Wrap libiec61850 via static XCFramework + SPM binary target | Accepted |
| ADR-002 | One actor + dedicated serial executor per connection | Accepted |
| ADR-003 | Native Swift SCL → dynamic model builder (no Java at runtime) | Accepted (builder deferred with the simulator) |
| ADR-004 | Privileged helper passing BPF fd over XPC; ChmodBPF detected. ChmodBPF only until Developer ID signing exists | Proposed **[OQ-5]** |
| ADR-005 | MVP: non-sandboxed, ad-hoc-signed DMG on GitHub Releases; Developer ID + notarization once a Kujang-owned account exists; Mac App Store as long-term target (OQ-1, OQ-2 resolved 2026-11-30) | Accepted |
| ADR-008 | Two editions from one source tree: Direct (DMG, full features) and App Store (sandboxed, no helper/BPF, no L2 GOOSE/SV), selected by `KUJANG_APPSTORE` | Accepted (App Store edition future) |
| ADR-006 | mbedTLS 3.6.0 for release builds (TLS 1.2 and 1.3). `KJ_MBEDTLS=2.28` still builds the 2.28 LTS line for older peers. | Accepted (OQ-10: ship 3.6, keep 2.28 as a build switch) |
| ADR-007 | Shared `NaraPastel` Swift package across Kujang apps | Proposed |
| ADR-009 | C callbacks are bridged with Swift `@_cdecl` trampolines in `CIEC61850Shim` instead of a C helper file: SPM cannot cleanly expose a binary target's Clang module to a dependent C target in the same package, and `@_cdecl` functions with C-compatible signatures are assignable to libiec61850 handler typedefs directly. Trampolines only unwrap the box, forward, and return (SAD §5.2 invariant preserved). | Accepted (implemented; replaces the "Kujang C trampolines" sketch in §4.3) |
| ADR-010 | The Xcode app target does **not** use Xcode's SPM integration. `Packages/IEC61850Kit` stays a normal SPM package (tests run via `swift test`), while the Xcode project compiles the same sources as two static framework targets (`CIEC61850Shim`, `IEC61850Kit`) that link `Frameworks/CIEC61850.xcframework` directly. Rationale: one deterministic `xcodebuild` path for CI/DMG, and local-package SPM resolution proved fragile across Xcode versions. | Accepted (implemented) |

## 15. Open questions
OQ-16 (installed artefact layout on macOS), OQ-17 (BPF on hosted runners), OQ-20 (`SMAppService` with ad-hoc signing), plus OQ-5, OQ-10 referenced above and PRD OQ-18/19 (App Store licensing). OQ-1 and OQ-2 were resolved on 2026-11-30.
