#!/usr/bin/env bash
# Package a Release build as an ad-hoc-signed DMG (SAD §11 Stage 1).
# No Apple developer account: CODE_SIGN_IDENTITY=-, not notarized.
#
# Usage: ./scripts/package-dmg.sh [path/to/app]
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 The Kujang IEC 61850 contributors

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="${1:-$ROOT/.deps/DerivedData/Build/Products/Release/Kujang IEC 61850.app}"
VERSION="${KUJANG_VERSION:-0.1.0}"
STAGING="$ROOT/.deps/dmg-staging"
OUT_DIR="$ROOT/dist"
DMG="$OUT_DIR/Kujang-IEC61850-${VERSION}.dmg"

log() { printf '\033[1;34m[package-dmg]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[package-dmg] error:\033[0m %s\n' "$*" >&2; exit 1; }

if [ ! -d "$APP_PATH" ]; then
    fail "app bundle not found at $APP_PATH (build Release first)"
fi

# Ad-hoc sign (required for arm64 code to run) — NFR-SEC-06.
log "ad-hoc signing: $APP_PATH"
codesign --force --deep -s - "$APP_PATH"
codesign --verify -v "$APP_PATH"
SIGNATURE="$(codesign -dv "$APP_PATH" 2>&1 | grep '^Signature=' || true)"
log "signature: ${SIGNATURE:-unknown}"
if ! echo "$SIGNATURE" | grep -q "adhoc"; then
    fail "expected an ad-hoc signature, got: ${SIGNATURE:-none}"
fi

log "staging DMG contents"
rm -rf "$STAGING"
mkdir -p "$STAGING"
cp -R "$APP_PATH" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
cp "$ROOT/LICENSE" "$STAGING/LICENSE.txt" 2>/dev/null || true
if [ -f "$ROOT/THIRD_PARTY_NOTICES.md" ]; then
    cp "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGING/THIRD_PARTY_NOTICES.md"
fi
cat >"$STAGING/First launch on macOS.txt" <<'EOF'
Kujang IEC 61850 is ad-hoc signed and not notarized (the project has no
Apple developer account yet). macOS Gatekeeper may block the first launch:

  macOS 15+:  System Settings › Privacy & Security › Open Anyway
  macOS 14:   Control-click the app › Open
  Terminal:   xattr -dr com.apple.quarantine "/Applications/Kujang IEC 61850.app"

Verify the SHA-256 checksum from the release notes before opening.
See the README for details.
EOF

mkdir -p "$OUT_DIR"
rm -f "$DMG"
log "creating $DMG"
hdiutil create \
    -volname "Kujang IEC 61850" \
    -srcfolder "$STAGING" \
    -ov -format UDZO "$DMG"

SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
log "checksum: $SHA"
echo "$SHA  $(basename "$DMG")" >"$DMG.sha256"
log "wrote $DMG.sha256"
