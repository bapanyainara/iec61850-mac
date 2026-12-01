#!/usr/bin/env bash
# Build the pinned libiec61850 (Vendor/libiec61850.lock) into:
#   1. Frameworks/CIEC61850.xcframework  — universal (arm64 + x86_64) static library
#   2. .deps/examples/                   — libiec61850 example servers (test IEDs)
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 The Kujang IEC 61850 contributors

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPS="$ROOT/.deps"
BUILD="$DEPS/build"
INSTALL="$DEPS/install"
EXAMPLES_OUT="$DEPS/examples"
XCF_OUT="$ROOT/Frameworks"
MERGED_LIB="$DEPS/libCIEC61850.a"
XCF_HEADERS="$DEPS/xcf-headers"

LOCK_FILE="$ROOT/Vendor/libiec61850.lock"
LIB_TAG="$(awk 'NR==1{print $1}' "$LOCK_FILE")"
LIB_SHA="$(awk 'NR==2{print $1}' "$LOCK_FILE")"
SUBMODULE="$ROOT/Vendor/libiec61850"
SHIM_INCLUDE="$ROOT/Packages/IEC61850Kit/Sources/CIEC61850Shim/include"

DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
ARCHS="${KJ_ARCHS:-arm64;x86_64}"
JOBS="${KJ_JOBS:-$(sysctl -n hw.ncpu)}"

log() { printf '\033[1;34m[build-libiec61850]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[build-libiec61850] error:\033[0m %s\n' "$*" >&2; exit 1; }

# --- tools ---------------------------------------------------------------
if command -v ninja >/dev/null 2>&1; then
    CMAKE_GENERATOR="Ninja"
elif [ -x "$DEPS/tools/bin/ninja" ]; then
    export PATH="$DEPS/tools/bin:$PATH"
    CMAKE_GENERATOR="Ninja"
else
    CMAKE_GENERATOR="Unix Makefiles"
    log "ninja not found; falling back to 'Unix Makefiles'"
fi

# --- submodule check -----------------------------------------------------
if [ ! -e "$SUBMODULE/.git" ] && [ ! -f "$SUBMODULE/CMakeLists.txt" ]; then
    fail "Vendor/libiec61850 submodule is not checked out. Run: git submodule update --init"
fi

# CI clones (e.g. actions/checkout submodules) fetch only the pinned commit
# and no tags, so pin by SHA with a tag/commit fetch fallback.
if ! (cd "$SUBMODULE" && git checkout --quiet "$LIB_SHA" 2>/dev/null); then
    if ! (cd "$SUBMODULE" && git fetch --depth 1 origin "$LIB_SHA" 2>/dev/null \
            && git checkout --quiet "$LIB_SHA"); then
        (cd "$SUBMODULE" && git fetch --depth 1 origin tag "$LIB_TAG" 2>/dev/null \
            && git checkout --quiet "$LIB_TAG") || true
    fi
fi
ACTUAL_SHA="$(cd "$SUBMODULE" && git rev-parse HEAD)"
if [ "$ACTUAL_SHA" != "$LIB_SHA" ]; then
    fail "expected libiec61850 $LIB_TAG at $LIB_SHA, but submodule is at $ACTUAL_SHA"
fi
log "libiec61850 $LIB_TAG ($ACTUAL_SHA)"

# --- mbedTLS (FR-113) ----------------------------------------------------
# Release builds use mbedTLS 3.6 (TLS 1.2 and 1.3). KJ_MBEDTLS=2.28 builds
# the 2.28 LTS line instead (TLS 1.2 only). KJ_MBEDTLS=off leaves TLS out of
# the archive; the app expects the TLS symbols, so that switch is only for
# inspecting a non-TLS library. The unpacked tree lives under .deps so the
# CI cache (keyed on the lock files and this script) keeps it.
ensure_mbedtls() {
    local variant="${KJ_MBEDTLS:-3.6}"
    local dest_parent="$SUBMODULE/third_party/mbedtls"
    mkdir -p "$dest_parent"
    case "$variant" in
        off)
            rm -rf "$dest_parent/mbedtls-3.6.0" "$dest_parent/mbedtls-2.28"
            log "TLS disabled (KJ_MBEDTLS=off)"
            ;;
        2.28)
            rm -rf "$dest_parent/mbedtls-3.6.0"
            install_mbedtls "$ROOT/Vendor/mbedtls-2.28.lock" "mbedtls-2.28" "$dest_parent/mbedtls-2.28"
            ;;
        *)
            rm -rf "$dest_parent/mbedtls-2.28"
            install_mbedtls "$ROOT/Vendor/mbedtls.lock" "mbedtls-3.6.0" "$dest_parent/mbedtls-3.6.0"
            ;;
    esac
}

install_mbedtls() {
    local lock="$1" folder_name="$2" dest="$3"
    if [ -e "$dest/include/mbedtls/build_info.h" ] || [ -e "$dest/include/mbedtls/version.h" ]; then
        log "mbedTLS present at $dest"
        return 0
    fi
    local tag sha url cache tarball extract unpacked
    tag="$(awk 'NR==1{print $1}' "$lock")"
    sha="$(awk 'NR==2{print $1}' "$lock")"
    url="$(awk 'NR==3{print $1}' "$lock")"
    cache="$DEPS/mbedtls-cache"
    mkdir -p "$cache"
    tarball="$cache/${folder_name}.tar.gz"
    if [ ! -f "$tarball" ] || ! (cd "$cache" && echo "$sha  ${folder_name}.tar.gz" | shasum -a 256 -c - >/dev/null 2>&1); then
        log "downloading mbedTLS $tag"
        curl -fsSL "$url" -o "$tarball"
        (cd "$cache" && echo "$sha  ${folder_name}.tar.gz" | shasum -a 256 -c -)
    fi
    extract="$cache/extract-$folder_name"
    rm -rf "$extract"
    mkdir -p "$extract"
    tar -xzf "$tarball" -C "$extract"
    unpacked=""
    for dir in "$extract"/*; do
        if [ -d "$dir" ]; then
            unpacked="$dir"
            break
        fi
    done
    [ -n "$unpacked" ] || fail "unexpected mbedTLS archive layout for $tag"
    rm -rf "$cache/$folder_name"
    mv "$unpacked" "$cache/$folder_name"
    rm -rf "$extract" "$dest"
    ln -sfn "$cache/$folder_name" "$dest"
    log "mbedTLS $tag ready at $dest"
}

ensure_mbedtls

# server_example_logging is compiled only when the SQLite amalgamation is
# present (examples/server_example_logging/CMakeLists.txt). Upstream does not
# vendor those files. Fetch the public-domain amalgamation so IED-LOG exists
# for tests. It is not linked into the app.
SQLITE_AMALGAMATION="3460100"
SQLITE_SHA256="77823cb110929c2bcb0f5d48e4833b5c59a8a6e40cdea3936b99e199dbbe5784"
SQLITE_URL="https://www.sqlite.org/2024/sqlite-amalgamation-${SQLITE_AMALGAMATION}.zip"
SQLITE_DEST="$SUBMODULE/third_party/sqlite"
if [ ! -f "$SQLITE_DEST/sqlite3.c" ] || [ ! -f "$SQLITE_DEST/sqlite3.h" ]; then
    log "fetching SQLite amalgamation $SQLITE_AMALGAMATION for server_example_logging"
    mkdir -p "$DEPS/sqlite-src/unpack"
    SQLITE_ZIP="$DEPS/sqlite-src/sqlite-amalgamation-${SQLITE_AMALGAMATION}.zip"
    if [ ! -f "$SQLITE_ZIP" ]; then
        curl -fsSL -o "$SQLITE_ZIP" "$SQLITE_URL"
    fi
    if command -v sha256sum >/dev/null 2>&1; then
        echo "$SQLITE_SHA256  $SQLITE_ZIP" | sha256sum -c -
    else
        echo "$SQLITE_SHA256  $SQLITE_ZIP" | shasum -a 256 -c -
    fi
    unzip -q -o "$SQLITE_ZIP" -d "$DEPS/sqlite-src/unpack"
    mkdir -p "$SQLITE_DEST"
    cp "$DEPS/sqlite-src/unpack/sqlite-amalgamation-${SQLITE_AMALGAMATION}/sqlite3.c" "$SQLITE_DEST/sqlite3.c"
    cp "$DEPS/sqlite-src/unpack/sqlite-amalgamation-${SQLITE_AMALGAMATION}/sqlite3.h" "$SQLITE_DEST/sqlite3.h"
fi

# --- configure + build ---------------------------------------------------
mkdir -p "$DEPS"

# libiec61850's hal/CMakeLists.txt links -lrt unconditionally on UNIX, but
# macOS has clock_gettime in libSystem and no librt. An empty stub archive
# satisfies the linker without patching upstream sources (SRS §7).
RT_STUB="$DEPS/rt-stub"
if [ ! -f "$RT_STUB/librt.a" ]; then
    mkdir -p "$RT_STUB"
    printf '' | cc -x c -c -o "$RT_STUB/empty.o" -
    ar rcs "$RT_STUB/librt.a" "$RT_STUB/empty.o"
fi

cmake -S "$SUBMODULE" -B "$BUILD" -G "$CMAKE_GENERATOR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES="$ARCHS" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
    -DCMAKE_EXE_LINKER_FLAGS="-L$RT_STUB" \
    -DBUILD_EXAMPLES=ON \
    -DBUILD_TESTS=OFF \
    -DBUILD_PYTHON_BINDINGS=OFF \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"

cmake --build "$BUILD" --config Release --parallel "$JOBS"
cmake --install "$BUILD" --config Release

# --- merge static archives ----------------------------------------------
# Canonical archives: libiec61850.a (stack) + libhal.a (platform HAL).
# libhal-shared.a contains the same objects and must NOT be merged (duplicate
# symbols). Tolerate other layouts with a glob fallback.
mkdir -p "$(dirname "$MERGED_LIB")"
ARCHIVES=()
for a in libiec61850.a libhal.a; do
    if [ -f "$INSTALL/lib/$a" ]; then
        ARCHIVES+=("$INSTALL/lib/$a")
    fi
done
if [ "${#ARCHIVES[@]}" -eq 0 ]; then
    for a in "$INSTALL"/lib/*.a; do
        [ -f "$a" ] && ARCHIVES+=("$a")
    done
fi
if [ "${#ARCHIVES[@]}" -eq 0 ]; then
    fail "no static archives found in $INSTALL/lib"
fi
rm -f "$MERGED_LIB"
if [ "${#ARCHIVES[@]}" -eq 1 ]; then
    cp "${ARCHIVES[0]}" "$MERGED_LIB"
else
    libtool -static -o "$MERGED_LIB" "${ARCHIVES[@]}"
fi
log "merged archives -> $MERGED_LIB"
if [ "${KJ_MBEDTLS:-3.6}" != "off" ]; then
    # grep -q exits at the first hit. On this fat archive that closes nm's
    # pipe early, and pipefail then reports a failure even though the symbol
    # is present. Read one match with the pipeline allowed to be signaled.
    set +o pipefail
    tls_symbol="$(nm "$MERGED_LIB" 2>/dev/null | grep -m 1 "TLSConfiguration_create" || true)"
    set -o pipefail
    if [ -z "$tls_symbol" ]; then
        fail "mbedTLS was not compiled into the library (TLSConfiguration_create missing)"
    fi
    log "TLS symbols present (mbedTLS ${KJ_MBEDTLS:-3.6})"
fi

# --- assemble headers + module map --------------------------------------
rm -rf "$XCF_HEADERS"
mkdir -p "$XCF_HEADERS"
cp "$SHIM_INCLUDE/module.modulemap" "$XCF_HEADERS/module.modulemap"
cp "$SHIM_INCLUDE/CIEC61850.h" "$XCF_HEADERS/CIEC61850.h"
if [ -d "$INSTALL/include/libiec61850" ]; then
    cp -R "$INSTALL/include/libiec61850" "$XCF_HEADERS/libiec61850"
else
    # Fallback: headers installed directly under include/
    cp -R "$INSTALL/include" "$XCF_HEADERS/libiec61850"
fi

# --- XCFramework ---------------------------------------------------------
rm -rf "$XCF_OUT"
mkdir -p "$XCF_OUT"
xcodebuild -create-xcframework \
    -library "$MERGED_LIB" \
    -headers "$XCF_HEADERS" \
    -output "$XCF_OUT/CIEC61850.xcframework"
log "created $XCF_OUT/CIEC61850.xcframework"

# --- line-unbuffering shim for example server logs -----------------------
UNBUFFER_DYLIB="$DEPS/unbuffer.dylib"
# GitHub macos-15 runners execute user processes as arm64e (pointer-auth
# ABI), so the shim must contain that slice too or dyld refuses to load it.
cc -dynamiclib -O2 -arch arm64 -arch arm64e -o "$UNBUFFER_DYLIB" "$ROOT/scripts/test-ieds-unbuffer.c"
log "built $UNBUFFER_DYLIB"

# --- example servers -----------------------------------------------------
rm -rf "$EXAMPLES_OUT"
mkdir -p "$EXAMPLES_OUT"
find "$BUILD/examples" -type f -perm -u+x -mindepth 2 -maxdepth 2 \
    -exec cp {} "$EXAMPLES_OUT/" \;
log "example binaries: $(ls "$EXAMPLES_OUT" | wc -l | tr -d ' ') in $EXAMPLES_OUT"

# TLS 1.2-only fixture for TC-TLS-05. The stock tls_server_example does not
# take a port or a version cap. Compiled universal, same deployment target.
if [ "${KJ_MBEDTLS:-3.6}" != "off" ]; then
    ARCH_FLAGS=()
    IFS=';' read -ra ARCH_PARTS <<< "$ARCHS"
    for arch in "${ARCH_PARTS[@]}"; do
        [ -n "$arch" ] || continue
        ARCH_FLAGS+=(-arch "$arch")
    done
    cc "${ARCH_FLAGS[@]}" -O2 \
        -mmacosx-version-min="$DEPLOYMENT_TARGET" \
        -I "$INSTALL/include/libiec61850" \
        -o "$EXAMPLES_OUT/kujang_tls_fixture_server" \
        "$ROOT/scripts/kujang_tls_fixture_server.c" \
        "$MERGED_LIB" \
        -lsqlite3 -lpthread
    log "built kujang_tls_fixture_server"
fi

echo "OK: CIEC61850.xcframework and example servers built."
