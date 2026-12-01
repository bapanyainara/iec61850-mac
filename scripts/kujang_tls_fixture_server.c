/* kujang_tls_fixture_server.c — loopback TLS IED for version-bound tests.
 *
 * libiec61850's tls_server_example listens on the default TLS port and does
 * not cap the protocol version. This fixture speaks MMS over TLS on a chosen
 * port with an explicit maximum version so TC-TLS-05 can require TLS 1.3
 * against a TLS 1.2-only peer (FR-110, FR-113).
 *
 * Arguments: <port> <1.2|1.3> <certificate-directory>
 * The directory holds the upstream example material: server_CA1_1.key,
 * server_CA1_1.pem, root_CA1.pem, client_CA1_1.pem.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Copyright (c) 2026 The Kujang IEC 61850 contributors
 */

#include "iec61850_server.h"
#include "iec61850_dynamic_model.h"
#include "iec61850_cdc.h"
#include "hal_thread.h"

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static volatile sig_atomic_t running = 1;

static void
security_event(void* parameter, TLSEventLevel level, int code, const char* message, TLSConnection connection)
{
    (void)parameter;
    (void)connection;
    fprintf(stderr, "fixture tls event level=%d code=%d %s\n", (int)level, code, message != NULL ? message : "");
    fflush(stderr);
}

static void on_signal(int signalId)
{
    (void)signalId;
    running = 0;
}

static int load_file(TLSConfiguration tls, const char* directory, const char* name, int kind)
{
    char path[768];
    snprintf(path, sizeof(path), "%s/%s", directory, name);
    bool ok = false;
    if (kind == 0)
        ok = TLSConfiguration_setOwnKeyFromFile(tls, path, NULL);
    else if (kind == 1)
        ok = TLSConfiguration_setOwnCertificateFromFile(tls, path);
    else if (kind == 2)
        ok = TLSConfiguration_addCACertificateFromFile(tls, path);
    else
        ok = TLSConfiguration_addAllowedCertificateFromFile(tls, path);
    if (!ok) {
        fprintf(stderr, "kujang_tls_fixture_server: failed to load %s\n", path);
        return 0;
    }
    return 1;
}

int main(int argc, char** argv)
{
    int port = 13783;
    const char* maxTLS = "1.2";
    const char* directory = ".";

    if (argc > 1)
        port = atoi(argv[1]);
    if (argc > 2)
        maxTLS = argv[2];
    if (argc > 3)
        directory = argv[3];

    if (port < 1 || port > 65535) {
        fprintf(stderr, "kujang_tls_fixture_server: port must be 1…65535\n");
        return 2;
    }

    printf("Using libIEC61850 version %s\n", LibIEC61850_getVersionString());

    TLSConfiguration tls = TLSConfiguration_create();
    /* Same certificate policy as tls_server_example. The bundled client
     * certificate expired in 2022; allowing only that known certificate
     * clears the expiry flag, which is what the stock server does.
     * Time validation is off as well so a byte-for-byte mismatch cannot
     * turn the expired example certificate into a handshake failure. */
    TLSConfiguration_setChainValidation(tls, false);
    TLSConfiguration_setAllowOnlyKnownCertificates(tls, true);
    TLSConfiguration_setTimeValidation(tls, false);
    TLSConfiguration_setEventHandler(tls, security_event, NULL);
    if (strcmp(maxTLS, "1.3") == 0) {
        TLSConfiguration_setMinTlsVersion(tls, TLS_VERSION_TLS_1_2);
        TLSConfiguration_setMaxTlsVersion(tls, TLS_VERSION_TLS_1_3);
    } else {
        TLSConfiguration_setMinTlsVersion(tls, TLS_VERSION_TLS_1_2);
        TLSConfiguration_setMaxTlsVersion(tls, TLS_VERSION_TLS_1_2);
    }

    if (!load_file(tls, directory, "server_CA1_1.key", 0)
        || !load_file(tls, directory, "server_CA1_1.pem", 1)
        || !load_file(tls, directory, "root_CA1.pem", 2)
        || !load_file(tls, directory, "client_CA1_1.pem", 3)
        || !load_file(tls, directory, "client_CA1_2.pem", 3)) {
        TLSConfiguration_destroy(tls);
        return 3;
    }

    /* A bare LLN0 is not enough for MMS initiate. Mirror the start of
     * server_example_dynamic so the association can complete. */
    IedModel* model = IedModel_create("simpleIO");
    if (model == NULL) {
        fprintf(stderr, "kujang_tls_fixture_server: IedModel_create failed\n");
        TLSConfiguration_destroy(tls);
        return 4;
    }
    LogicalDevice* logicalDevice = LogicalDevice_create("GenericIO", model);
    LogicalNode* lln0 = LogicalNode_create("LLN0", logicalDevice);
    CDC_ENS_create("Mod", (ModelNode*)lln0, 0);
    CDC_ENS_create("Health", (ModelNode*)lln0, 0);
    SettingGroupControlBlock_create(lln0, 1, 1);

    IedServer server = IedServer_createWithTlsSupport(model, tls);
    IedServer_start(server, port);
    if (!IedServer_isRunning(server)) {
        fprintf(stderr, "kujang_tls_fixture_server: failed to listen on %d\n", port);
        IedServer_destroy(server);
        IedModel_destroy(model);
        TLSConfiguration_destroy(tls);
        return 5;
    }

    printf("kujang_tls_fixture_server listening on %d maxTLS=%s\n", port, maxTLS);
    fflush(stdout);

    signal(SIGINT, on_signal);
    signal(SIGTERM, on_signal);
    while (running)
        Thread_sleep(200);

    IedServer_stop(server);
    IedServer_destroy(server);
    IedModel_destroy(model);
    TLSConfiguration_destroy(tls);
    return 0;
}
