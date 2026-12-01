// GooseMonitorModel.swift — main-actor state for the GOOSE monitor window.
// The actor does the C work; this type only stores snapshots (SAD §3).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Observation
import IEC61850Kit

@MainActor
@Observable
public final class GooseMonitorModel {
    private let monitor = GooseMonitor()

    var interfaceName = ""
    var mode: GooseCaptureMode = .observeAll
    var draftGoCbRef = ""
    var draftAppID = ""
    var draftMAC = ""
    var subscriptions: [GooseSubscription] = []

    private(set) var interfaces: [NetworkInterfaceInfo] = []
    private(set) var access = RawEthernetAccess(
        kind: .devicesDenied,
        deviceCount: 0,
        writableDeviceCount: 0,
        accessBPFGroupExists: false,
        userInAccessBPFGroup: false,
        ethernetSupported: true
    )
    private(set) var streams: [GooseStream] = []
    private(set) var events: [GooseEvent] = []
    var selectedStreamID: String?
    private(set) var isCapturing = false
    private(set) var isBusy = false
    var lastError: String?
    var showBPFSetup = false

    private var listenTask: Task<Void, Never>?
    private var highlightTask: Task<Void, Never>?

    func startListening() {
        guard listenTask == nil else { return }
        listenTask = Task { [weak self] in
            guard let self else { return }
            for await _ in monitor.updates {
                await self.pull()
            }
        }
    }

    func refreshAccess() async {
        let found = await monitor.networkInterfaces()
        interfaces = found
        access = await monitor.rawEthernetAccess()
        if interfaceName.isEmpty {
            interfaceName = found.first(where: { !$0.isLoopback && $0.isUp })?.name
                ?? found.first?.name
                ?? ""
        }
    }

    func addSubscription() {
        lastError = nil
        let ref = draftGoCbRef.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ref.isEmpty else {
            lastError = "Enter a gocbRef in MMS notation."
            return
        }
        var appID: UInt16?
        let appText = draftAppID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !appText.isEmpty {
            let digits = appText.hasPrefix("0x") || appText.hasPrefix("0X")
                ? String(appText.dropFirst(2)) : appText
            guard let value = UInt16(digits, radix: 16) ?? UInt16(digits) else {
                lastError = "APPID must be a number, for example 1000 or 0x03E8."
                return
            }
            appID = value
        }
        var mac: MACAddress?
        let macText = draftMAC.trimmingCharacters(in: .whitespacesAndNewlines)
        if !macText.isEmpty {
            do {
                mac = try MACAddress(parsing: macText)
            } catch {
                lastError = error.localizedDescription
                return
            }
        }
        let subscription = GooseSubscription(goCbRef: ref, appID: appID, destinationMAC: mac)
        if !subscriptions.contains(subscription) {
            subscriptions.append(subscription)
        }
        draftGoCbRef = ""
    }

    func removeSubscription(_ subscription: GooseSubscription) {
        subscriptions.removeAll { $0 == subscription }
    }

    func start() async {
        lastError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await monitor.arm(mode: mode, subscriptions: subscriptions)
            try await monitor.startCapture(on: interfaceName)
            isCapturing = true
            await pull()
        } catch {
            isCapturing = false
            lastError = error.localizedDescription
            if access.showsOnboarding {
                showBPFSetup = true
            }
            await refreshAccess()
        }
    }

    func stop() async {
        await monitor.stopCapture()
        isCapturing = false
        await pull()
    }

    func clearHistory() async {
        await monitor.resetHistory()
        await pull()
    }

    func csvData() async -> Data {
        let rows = await selectedEvents()
        return CSVWriter.data(header: GooseCSV.header, rows: GooseCSV.rows(rows))
    }

    func highlightsStateChange(_ stream: GooseStream, now: Date = Date()) -> Bool {
        guard let at = stream.lastStateChangeAt else { return false }
        return now.timeIntervalSince(at) < 0.6
    }

    private func selectedEvents() async -> [GooseEvent] {
        if let selectedStreamID {
            return await monitor.events(streamID: selectedStreamID)
        }
        return await monitor.allEvents()
    }

    private func pull() async {
        let now = GooseClock.monotonicMillis()
        streams = await monitor.streams(nowMs: now)
        isCapturing = await monitor.isCapturing
        if let selectedStreamID, streams.contains(where: { $0.id == selectedStreamID }) {
            events = await monitor.events(streamID: selectedStreamID)
        } else {
            events = await monitor.allEvents()
        }
        if streams.contains(where: { highlightsStateChange($0) }) {
            highlightTask?.cancel()
            highlightTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(650))
                await self?.pull()
            }
        }
    }
}
