#!/usr/bin/env bash
# One-command bootstrap for a clean clone:
#   submodules → build tools → CIEC61850.xcframework + example servers → Xcode project
#
# Usage:
#   ./scripts/bootstrap.sh [--with-tls]
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 The Kujang IEC 61850 contributors

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPS="$ROOT/.deps"
TOOLS="$DEPS/tools"
WITH_TLS=0

while [ $# -gt 0 ]; do
    case "$1" in
        --with-tls) WITH_TLS=1 ;;
        *) echo "unknown argument: $1" >&2; exit 1 ;;
    esac
    shift
done

log() { printf '\033[1;34m[bootstrap]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[bootstrap] error:\033[0m %s\n' "$*" >&2; exit 1; }

# --- submodule -----------------------------------------------------------
log "initializing submodules"
git -C "$ROOT" submodule update --init

# --- build tools (pinned; downloaded only when missing) ------------------
NINJA_VER="1.12.1"
XCODEGEN_VER="2.42.0"

mkdir -p "$TOOLS/bin"

have_tool() { command -v "$1" >/dev/null 2>&1 || [ -x "$TOOLS/bin/$1" ]; }

if ! have_tool ninja; then
    log "downloading ninja $NINJA_VER"
    curl -fsSL "https://github.com/ninja-build/ninja/releases/download/v${NINJA_VER}/ninja-mac.zip" \
        -o "$TOOLS/ninja-mac.zip"
    (cd "$TOOLS" && unzip -o -q ninja-mac.zip -d bin && rm ninja-mac.zip)
    chmod +x "$TOOLS/bin/ninja"
fi

if ! have_tool xcodegen; then
    log "downloading XcodeGen $XCODEGEN_VER"
    curl -fsSL "https://github.com/yonaskolb/XcodeGen/releases/download/${XCODEGEN_VER}/xcodegen.zip" \
        -o "$TOOLS/xcodegen.zip"
    (cd "$TOOLS" && unzip -o -q xcodegen.zip && mv xcodegen/bin/xcodegen bin/ && rm -rf xcodegen xcodegen.zip)
    chmod +x "$TOOLS/bin/xcodegen"
fi

# --- optional TLS (mbedTLS 3.6) ------------------------------------------
if [ "$WITH_TLS" = 1 ]; then
    MBED_TAG="$(awk 'NR==1{print $1}' "$ROOT/Vendor/mbedtls.lock")"
    MBED_SHA="$(awk 'NR==2{print $1}' "$ROOT/Vendor/mbedtls.lock")"
    MBED_DIR="$ROOT/Vendor/libiec61850/third_party/mbedtls"
    MBED_TARGET="$MBED_DIR/mbedtls-$MBED_TAG"
    if [ ! -d "$MBED_TARGET" ]; then
        log "downloading mbedTLS $MBED_TAG"
        mkdir -p "$MBED_DIR"
        curl -fsSL "https://github.com/Mbed-TLS/mbedtls/archive/refs/tags/v${MBED_TAG}.tar.gz" \
            -o "$MBED_DIR/mbedtls.tar.gz"
        ACTUAL_SHA="$(shasum -a 256 "$MBED_DIR/mbedtls.tar.gz" | awk '{print $1}')"
        if [ "$ACTUAL_SHA" != "$MBED_SHA" ]; then
            rm -f "$MBED_DIR/mbedtls.tar.gz"
            fail "mbedTLS SHA-256 mismatch: expected $MBED_SHA, got $ACTUAL_SHA"
        fi
        tar -xzf "$MBED_DIR/mbedtls.tar.gz" -C "$MBED_DIR"
        rm -f "$MBED_DIR/mbedtls.tar.gz"
        [ -d "$MBED_TARGET" ] || fail "unexpected mbedTLS archive layout"
    fi
    log "mbedTLS $MBED_TAG ready at $MBED_TARGET"
fi

# --- XCFramework + example servers ----------------------------------------
log "building CIEC61850.xcframework and example servers (this takes a while)"
"$ROOT/scripts/build-libiec61850.sh"

# --- Xcode project --------------------------------------------------------
if [ -f "$ROOT/project.yml" ] && have_tool xcodegen; then
    log "generating KujangIEC61850.xcodeproj"
    if command -v xcodegen >/dev/null 2>&1; then
        XCODEGEN_BIN="$(command -v xcodegen)"
    else
        XCODEGEN_BIN="$TOOLS/bin/xcodegen"
    fi
    (cd "$ROOT" && "$XCODEGEN_BIN" generate)
fi

cat <<'EOF'

Bootstrap complete. Next steps:
  open KujangIEC61850.xcodeproj          # build & run the "Kujang IEC 61850" scheme
  make test                              # unit + integration tests (starts test IEDs)
  make dmg                               # ad-hoc-signed DMG (release packaging)

EOF
