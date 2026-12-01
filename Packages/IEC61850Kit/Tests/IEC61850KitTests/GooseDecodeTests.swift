// GooseDecodeTests.swift — decode publisher fixtures through GooseReceiver
// (TC-GOOSE-02/03/04/05). Frames are injected; no interface is opened.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("GOOSE decode (injected frames)")
struct GooseDecodeTests {
    private let eventsRef = "simpleIOGenericIO/LLN0$GO$gcbEvents"
    private let analogRef = "simpleIOGenericIO/LLN0$GO$gcbAnalogValues"

    @Test("TC-GOOSE-02/04 observe all decodes header fields and dataset values")
    func observeAll() async throws {
        let monitor = GooseMonitor()
        try await monitor.arm(mode: .observeAll, subscriptions: [])
        try await monitor.inject(GooseFixtures.eventsStNum1, nowMs: 1_000)
        try await monitor.inject(GooseFixtures.eventsStNum2, nowMs: 1_200)
        try await monitor.inject(GooseFixtures.analogTest, nowMs: 1_300)

        let streams = await monitor.streams(nowMs: 1_300)
        #expect(streams.count == 2)
        let events = try #require(streams.first { $0.latest.goCbRef == eventsRef })
        #expect(events.latest.appID == 1000)
        #expect(events.latest.goID == "events")
        #expect(events.latest.dataSetRef == "simpleIOGenericIO/LLN0$Events3")
        #expect(events.latest.confRev == 2)
        #expect(events.latest.stNum == 2)
        #expect(events.latest.sqNum == 0)
        #expect(events.latest.timeAllowedToLiveMs == 500)
        #expect(events.latest.vlanID == 1)
        // libiec61850 reports 0 for a tag whose PCP nibble is 4.
        #expect(events.latest.vlanPriority == 0)
        #expect(events.latest.test == false)
        #expect(events.latest.needsCommission == false)
        #expect(events.latest.isValid)
        #expect(events.latest.destinationMAC.description == "01-0C-CD-01-00-01")
        #expect(events.latest.values.count == 2)
        #expect(events.latest.values[0] == .int(1234))
        #expect(events.latest.values[1] == .boolean(false))
        #expect(events.latest.timestampMs > 0)

        let analog = try #require(streams.first { $0.latest.goCbRef == analogRef })
        #expect(analog.latest.appID == 1001)
        #expect(analog.latest.stNum == 5)
        #expect(analog.latest.sqNum == 3)
        #expect(analog.latest.test)
        #expect(analog.latest.needsCommission)
        #expect(analog.latest.timeAllowedToLiveMs == 2000)
        #expect(analog.latest.goID == "analog")

        let history = await monitor.events(streamID: events.id)
        #expect(history.map(\.kind) == [.received, .stateChange])
    }

    @Test("TC-GOOSE-03 subscribe keeps only the selected gocbRef and APPID")
    func subscribeFilter() async throws {
        let monitor = GooseMonitor()
        let mac = try MACAddress(parsing: "01-0C-CD-01-00-01")
        try await monitor.arm(
            mode: .subscribed,
            subscriptions: [GooseSubscription(goCbRef: eventsRef, appID: 1000, destinationMAC: mac)]
        )
        try await monitor.inject(GooseFixtures.eventsStNum1, nowMs: 5_000)
        try await monitor.inject(GooseFixtures.analogTest, nowMs: 5_100)
        let streams = await monitor.streams(nowMs: 5_100)
        let only = try #require(streams.first)
        #expect(streams.count == 1)
        #expect(only.latest.goCbRef == eventsRef)
        #expect(only.latest.isValid)
        #expect(only.status == .live)
    }

    @Test("TC-GOOSE-04 a repeated stNum/sqNum is not valid")
    func replayIsInvalid() async throws {
        let monitor = GooseMonitor()
        try await monitor.arm(mode: .observeAll, subscriptions: [])
        try await monitor.inject(GooseFixtures.eventsStNum1, nowMs: 1_000)
        try await monitor.inject(GooseFixtures.eventsStNum1, nowMs: 1_100)
        let latest = try #require(await monitor.streams(nowMs: 1_100).first)
        #expect(latest.latest.isValid == false)
        #expect(latest.status == .invalid)
        let kinds = await monitor.allEvents().map(\.kind)
        #expect(kinds == [.received, .invalid])
    }

    @Test("TC-GOOSE-06 monitor TAL supervision uses the injected clock")
    func talOnMonitor() async throws {
        let monitor = GooseMonitor()
        try await monitor.arm(mode: .observeAll, subscriptions: [])
        try await monitor.inject(GooseFixtures.eventsStNum1, nowMs: 10_000)
        await monitor.pollSupervision(nowMs: 10_499)
        let stillLive = try #require(await monitor.streams(nowMs: 10_499).first)
        #expect(stillLive.status == .live)
        await monitor.pollSupervision(nowMs: 10_500)
        let expired = try #require(await monitor.streams(nowMs: 10_500).first)
        #expect(expired.status == .expired)
        let kinds = await monitor.events(streamID: expired.id).map(\.kind)
        #expect(kinds.contains(.talExpired))
    }
}
