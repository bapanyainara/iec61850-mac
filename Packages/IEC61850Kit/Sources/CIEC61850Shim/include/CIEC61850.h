// CIEC61850.h — umbrella header for the CIEC61850 Clang module.
// Bundles the public libiec61850 v1.6.2.1 API headers (MZ Automation GmbH, GPLv3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

#ifndef CIEC61850_H
#define CIEC61850_H

#include "libiec61850/hal_base.h"
#include "libiec61850/hal_time.h"
#include "libiec61850/hal_thread.h"
#include "libiec61850/hal_filesystem.h"
#include "libiec61850/hal_ethernet.h"
#include "libiec61850/hal_socket.h"
#include "libiec61850/tls_config.h"
#include "libiec61850/tls_ciphers.h"
#include "libiec61850/libiec61850_common_api.h"
#include "libiec61850/linked_list.h"
#include "libiec61850/sntp_client.h"
#include "libiec61850/iec61850_client.h"
#include "libiec61850/iec61850_common.h"
#include "libiec61850/iec61850_server.h"
#include "libiec61850/iec61850_model.h"
#include "libiec61850/iec61850_cdc.h"
#include "libiec61850/iec61850_dynamic_model.h"
#include "libiec61850/iec61850_config_file_parser.h"
#include "libiec61850/mms_value.h"
#include "libiec61850/mms_common.h"
#include "libiec61850/mms_types.h"
#include "libiec61850/mms_type_spec.h"
#include "libiec61850/mms_client_connection.h"
#include "libiec61850/mms_server.h"
#include "libiec61850/iso_connection_parameters.h"
#include "libiec61850/goose_subscriber.h"
#include "libiec61850/goose_receiver.h"
#include "libiec61850/goose_publisher.h"
#include "libiec61850/sv_subscriber.h"
#include "libiec61850/sv_publisher.h"
#include "libiec61850/r_session.h"
#include "libiec61850/logging_api.h"

#endif /* CIEC61850_H */
