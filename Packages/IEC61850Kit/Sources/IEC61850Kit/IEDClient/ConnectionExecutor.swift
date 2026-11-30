// ConnectionExecutor.swift — serial executor for one IED connection
// (SAD §5.2, ADR-002). Blocking libiec61850 calls run on a dedicated
// dispatch queue, never on the main actor or the cooperative pool.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Dispatch

/// A `SerialExecutor` backed by a dedicated serial `DispatchQueue`.
public final class ConnectionExecutor: SerialExecutor, @unchecked Sendable {
    public let queue: DispatchQueue
    public let label: String

    public init(label: String) {
        self.label = label
        self.queue = DispatchQueue(label: label, qos: .userInitiated)
    }

    public func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let executor = asUnownedSerialExecutor()
        queue.async {
            job.runSynchronously(on: executor)
        }
    }

    public func asUnownedSerialExecutor() -> UnownedSerialExecutor {
        UnownedSerialExecutor(ordinary: self)
    }

    /// Runs `body` synchronously on this executor's queue (used to escape
    /// onto the connection thread from non-async contexts, e.g. deinit).
    public func sync<T: Sendable>(_ body: @escaping @Sendable () -> T) -> T {
        queue.sync(execute: body)
    }
}
