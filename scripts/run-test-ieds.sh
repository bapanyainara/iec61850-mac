#!/usr/bin/env bash
# Start/stop libiec61850 example servers as deterministic test IEDs on loopback.
#
# Usage:
#   ./scripts/run-test-ieds.sh start   # IED-BASIC :10102, IED-CTRL :10103, IED-AUTH :10104
#                                    # IED-FILES :10105, IED-LOG :10106
#                                    # IED-TLS :3782, IED-TLS12 :13783 (when built)
#   ./scripts/run-test-ieds.sh stop
#   ./scripts/run-test-ieds.sh status
#
# The started servers print to .deps/test-ieds/<name>.log; PIDs are tracked in
# .deps/test-ieds/*.pid and endpoints are exported for tests in
# .deps/test-ieds/env.sh.
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 The Kujang IEC 61850 contributors

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXAMPLES="$ROOT/.deps/examples"
RUN_DIR="$ROOT/.deps/test-ieds"
ENV_FILE="$RUN_DIR/env.sh"

BASIC_PORT="${KUJANG_IED_BASIC_PORT:-10102}"
CTRL_PORT="${KUJANG_IED_CTRL_PORT:-10103}"
AUTH_PORT="${KUJANG_IED_AUTH_PORT:-10104}"
# 10104 is IED-AUTH. File and log examples use the next free loopback ports
# (TEST-PLAN lists 10104 for files as an illustration of the binary, not a reservation).
FILES_PORT="${KUJANG_IED_FILES_PORT:-10105}"
LOG_PORT="${KUJANG_IED_LOG_PORT:-10106}"
TLS_PORT="${KUJANG_IED_TLS_PORT:-3782}"
TLS12_PORT="${KUJANG_IED_TLS12_PORT:-13783}"

log() { printf '\033[1;34m[run-test-ieds]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[run-test-ieds] error:\033[0m %s\n' "$*" >&2; exit 1; }

require_examples() {
    if [ ! -x "$EXAMPLES/server_example_basic_io" ]; then
        fail "example servers not built. Run ./scripts/bootstrap.sh first."
    fi
}

start_one() {
    local name="$1" binary="$2" port="$3"
    if [ -f "$RUN_DIR/$name.pid" ] && kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
        log "$name already running (pid $(cat "$RUN_DIR/$name.pid"))"
        return 0
    fi
    log "starting $name on 127.0.0.1:$port"
    # Unbuffered stdout only when the shim was built (test logs are parsed
    # by TC-CTL-07); never fail the server because of it.
    if [ -f "$ROOT/.deps/unbuffer.dylib" ]; then
        export DYLD_INSERT_LIBRARIES="$ROOT/.deps/unbuffer.dylib"
    fi
    "$EXAMPLES/$binary" "$port" >"$RUN_DIR/$name.log" 2>&1 &
    echo $! >"$RUN_DIR/$name.pid"
    # give it up to 5 s to bind (slow/loaded CI runners)
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null && break
        sleep 0.5
    done
    if ! kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
        log "server log follows:"
        cat "$RUN_DIR/$name.log" 2>/dev/null || true
        fail "$name failed to start; see $RUN_DIR/$name.log"
    fi
}

wait_for_port() {
    local port="$1"
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        if nc -z 127.0.0.1 "$port" >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.25
    done
    fail "nothing is listening on 127.0.0.1:$port"
}

prepare_tls_material() {
    local server_dir="$ROOT/Vendor/libiec61850/examples/tls_server_example"
    local client_dir="$ROOT/Vendor/libiec61850/examples/tls_client_example"
    mkdir -p "$RUN_DIR/tls"
    if [ -d "$server_dir" ]; then
        cp -f "$server_dir"/*.pem "$server_dir"/*.key "$RUN_DIR/tls/" 2>/dev/null || true
    fi
    if [ -d "$client_dir" ]; then
        cp -f "$client_dir"/*.pem "$client_dir"/*.key "$RUN_DIR/tls/" 2>/dev/null || true
    fi
}

# Starts a binary with its working directory set, then the remaining arguments.
# tls_server_example loads certificates from the current directory and ignores
# a port argument (it binds the default TLS port, 3782).
start_in_directory() {
    local name="$1" binary="$2" workdir="$3"
    shift 3
    if [ -f "$RUN_DIR/$name.pid" ] && kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
        log "$name already running (pid $(cat "$RUN_DIR/$name.pid"))"
        return 0
    fi
    log "starting $name ($binary) in $workdir"
    if [ -f "$ROOT/.deps/unbuffer.dylib" ]; then
        export DYLD_INSERT_LIBRARIES="$ROOT/.deps/unbuffer.dylib"
    fi
    # Stay in this shell so the background server is not SIGHUP'd when a
    # subshell exits. The log path is absolute.
    pushd "$workdir" >/dev/null
    "$EXAMPLES/$binary" "$@" >"$RUN_DIR/$name.log" 2>&1 &
    echo $! >"$RUN_DIR/$name.pid"
    popd >/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if [ -f "$RUN_DIR/$name.pid" ] && kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
            break
        fi
        sleep 0.5
    done
    if [ ! -f "$RUN_DIR/$name.pid" ] || ! kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
        log "server log follows:"
        cat "$RUN_DIR/$name.log" 2>/dev/null || true
        fail "$name failed to start; see $RUN_DIR/$name.log"
    fi
}

# server_example_files serves ./vmd-filestore/ and server_example_logging
# creates log_status.db, both relative to the process working directory.
start_in_dir() {
    local name="$1" binary="$2" port="$3" workdir="$4"
    mkdir -p "$workdir"
    start_in_directory "$name" "$binary" "$workdir" "$port"
}

stop_one() {
    local name="$1"
    if [ -f "$RUN_DIR/$name.pid" ]; then
        local pid
        pid="$(cat "$RUN_DIR/$name.pid")"
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
            # wait briefly for graceful exit, then force
            for _ in 1 2 3 4 5 6 7 8 9 10; do
                kill -0 "$pid" 2>/dev/null || break
                sleep 0.2
            done
            kill -9 "$pid" 2>/dev/null || true
            log "$name stopped"
        fi
        rm -f "$RUN_DIR/$name.pid"
    fi
}

case "${1:-}" in
    start)
        require_examples
        mkdir -p "$RUN_DIR"
        start_one "basic" "server_example_basic_io" "$BASIC_PORT"
        start_one "control" "server_example_control" "$CTRL_PORT"
        start_one "auth" "server_example_password_auth" "$AUTH_PORT"
        mkdir -p "$RUN_DIR/files/vmd-filestore"
        if [ ! -f "$RUN_DIR/files/vmd-filestore/readme.txt" ]; then
            printf 'kujang-file-service\n' >"$RUN_DIR/files/vmd-filestore/readme.txt"
        fi
        start_in_dir "files" "server_example_files" "$FILES_PORT" "$RUN_DIR/files"
        mkdir -p "$RUN_DIR/logging"
        start_in_dir "logging" "server_example_logging" "$LOG_PORT" "$RUN_DIR/logging"
        prepare_tls_material
        if [ -x "$EXAMPLES/tls_server_example" ]; then
            start_in_directory "tls" "tls_server_example" "$RUN_DIR/tls"
            wait_for_port "$TLS_PORT"
        else
            log "tls_server_example not built; skipping IED-TLS"
        fi
        if [ -x "$EXAMPLES/kujang_tls_fixture_server" ]; then
            start_in_directory "tls12" "kujang_tls_fixture_server" "$RUN_DIR/tls" \
                "$TLS12_PORT" "1.2" "$RUN_DIR/tls"
            wait_for_port "$TLS12_PORT"
        else
            log "kujang_tls_fixture_server not built; skipping IED-TLS12"
        fi
        cat >"$ENV_FILE" <<EOF
# Generated by run-test-ieds.sh — source me, or read these variables.
export KUJANG_IED_BASIC="127.0.0.1:$BASIC_PORT"
export KUJANG_IED_CTRL="127.0.0.1:$CTRL_PORT"
export KUJANG_IED_AUTH="127.0.0.1:$AUTH_PORT"
export KUJANG_IED_FILES="127.0.0.1:$FILES_PORT"
export KUJANG_IED_LOG="127.0.0.1:$LOG_PORT"
export KUJANG_IED_FILES_STORE="$RUN_DIR/files/vmd-filestore"
export KUJANG_IED_AUTH_USER1="user1@testpw"
export KUJANG_IED_AUTH_USER2="user2@testpw"
export KUJANG_IED_TLS="127.0.0.1:$TLS_PORT"
export KUJANG_IED_TLS12="127.0.0.1:$TLS12_PORT"
export KUJANG_TLS_DIR="$RUN_DIR/tls"
EOF
        log "test IEDs ready:"
        log "  IED-BASIC  127.0.0.1:$BASIC_PORT  (log: $RUN_DIR/basic.log)"
        log "  IED-CTRL   127.0.0.1:$CTRL_PORT  (log: $RUN_DIR/control.log)"
        log "  IED-AUTH   127.0.0.1:$AUTH_PORT  (log: $RUN_DIR/auth.log)"
        log "  IED-FILES  127.0.0.1:$FILES_PORT  (log: $RUN_DIR/files.log)"
        log "  IED-LOG    127.0.0.1:$LOG_PORT  (log: $RUN_DIR/logging.log)"
        log "  IED-TLS    127.0.0.1:$TLS_PORT  (log: $RUN_DIR/tls.log)"
        log "  IED-TLS12  127.0.0.1:$TLS12_PORT  (log: $RUN_DIR/tls12.log)"
        ;;
    stop)
        stop_one "basic"
        stop_one "control"
        stop_one "auth"
        stop_one "files"
        stop_one "logging"
        stop_one "tls"
        stop_one "tls12"
        ;;
    status)
        for name in basic control auth files logging tls tls12; do
            if [ -f "$RUN_DIR/$name.pid" ] && kill -0 "$(cat "$RUN_DIR/$name.pid")" 2>/dev/null; then
                echo "$name: running (pid $(cat "$RUN_DIR/$name.pid"))"
            else
                echo "$name: stopped"
            fi
        done
        ;;
    *)
        echo "usage: $0 {start|stop|status}" >&2
        exit 1
        ;;
esac
