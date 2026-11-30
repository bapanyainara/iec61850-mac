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
if [ ! -d "$SUBMODULE/.git" ]; then
    fail "Vendor/libiec61850 submodule is not checked out. Run: git submodule update --init"
fi

(cd "$SUBMODULE" && git checkout --quiet "$LIB_TAG")
ACTUAL_SHA="$(cd "$SUBMODULE" && git rev-parse HEAD)"
if [ "$ACTUAL_SHA" != "$LIB_SHA" ]; then
    fail "expected libiec61850 $LIB_TAG at $LIB_SHA, but submodule is at $ACTUAL_SHA"
fi
log "libiec61850 $LIB_TAG ($ACTUAL_SHA)"

# --- configure + build ---------------------------------------------------
mkdir -p "$DEPS"

cmake -S "$SUBMODULE" -B "$BUILD" -G "$CMAKE_GENERATOR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES="$ARCHS" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
    -DBUILD_EXAMPLES=ON \
    -DBUILD_TESTS=OFF \
    -DBUILD_PYTHON_BINDINGS=OFF \
    -DCMAKE_INSTALL_PREFIX="$INSTALL"

cmake --build "$BUILD" --config Release --parallel "$JOBS"
cmake --install "$BUILD" --config Release

# --- merge static archives ----------------------------------------------
# Layout varies across versions: tolerate either libiec61850.a + libhal.a
# or a single archive. Everything else in the lib dir is merged as well.
mkdir -p "$(dirname "$MERGED_LIB")"
ARCHIVES=( "$INSTALL"/lib/*.a )
if [ "${#ARCHIVES[@]}" -eq 0 ]; then
    fail "no static archives found in $INSTALL/lib"
fi
rm -f "$MERGED_LIB"
if [ "${#ARCHIVES[@]}" -eq 1 ]; then
    cp "${ARCHIVES[0]}" "$MERGED_LIB"
else
    # shellcheck disable=SC2068
    libtool -static -o "$MERGED_LIB" ${ARCHIVES[@]}
fi
log "merged archives -> $MERGED_LIB"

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

# --- example servers -----------------------------------------------------
rm -rf "$EXAMPLES_OUT"
mkdir -p "$EXAMPLES_OUT"
find "$BUILD/examples" -type f -perm -u+x -mindepth 2 -maxdepth 2 \
    -exec cp {} "$EXAMPLES_OUT/" \;
log "example binaries: $(ls "$EXAMPLES_OUT" | wc -l | tr -d ' ') in $EXAMPLES_OUT"

echo "OK: CIEC61850.xcframework and example servers built."
