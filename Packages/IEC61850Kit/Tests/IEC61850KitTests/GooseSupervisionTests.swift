// GooseSupervisionTests.swift — TAL, stNum, ring buffer, CSV cells, BPF
// classification (TC-GOOSE-05/06/07, TC-HLP-04/05, FR-074, FR-075, FR-124).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("GOOSE supervision and BPF classification")
struct GooseSupervisionTests {
    private func frame(
        stNum: UInt32,
        sqNum: UInt32 = 0,
        tal: UInt32 = 500,
        valid: Bool = true,
        goCbRef: String = "LD/LN$GO$gcb1"
    ) -> GooseFrame {
        GooseFrame(
            sourceMAC: MACAddress(bytes: [0, 1, 2, 3, 4, 5]),
            destinationMAC: MACAddress(bytes: [1, 0x0C, 0xCD, 1, 0, 1]),
            appID: 1000,
            vlanID: 1,
            vlanPriority: 4,
            goCbRef: goCbRef,
            goID: "events",
            dataSetRef: "LD/LN$Events",
            confRev: 2,
            stNum: stNum,
            sqNum: sqNum,
            timeAllowedToLiveMs: tal,
            timestampMs: 1_700_000_000_000,
            test: false,
            needsCommission: false,
            isValid: valid,
            parseError: valid ? .none : .typeMismatch,
            values: [.int(1234), .boolean(true)],
            arrivedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }

    @Test("TC-GOOSE-05 stNum change is an event; a retransmission is not")
    func stateChange() throws {
        var supervisor = GooseTALSupervisor()
        let first = supervisor.observe(frame(stNum: 1), nowMs: 1_000)
        #expect(first.map(\.kind) == [.received])
        let repeatFrame = supervisor.observe(frame(stNum: 1, sqNum: 1), nowMs: 1_100)
        #expect(repeatFrame.map(\.kind) == [.received])
        let changed = supervisor.observe(frame(stNum: 2, sqNum: 0), nowMs: 1_200)
        #expect(changed.map(\.kind) == [.stateChange])
        let snapshot = try #require(supervisor.snapshot(nowMs: 1_200).first)
        #expect(snapshot.status == .live)
        #expect(snapshot.lastStateChangeAt != nil)
    }

    @Test("TC-GOOSE-06 TAL expiry alarms once, then clears on the next frame")
    func talExpiry() {
        var supervisor = GooseTALSupervisor()
        _ = supervisor.observe(frame(stNum: 1, tal: 500), nowMs: 1_000)
        #expect(supervisor.poll(nowMs: 1_499).isEmpty)
        let expired = supervisor.poll(nowMs: 1_500)
        #expect(expired.map(\.kind) == [.talExpired])
        #expect(supervisor.snapshot(nowMs: 1_500).first?.status == .expired)
        #expect(supervisor.poll(nowMs: 9_000).isEmpty)
        _ = supervisor.observe(frame(stNum: 1, sqNum: 2, tal: 500), nowMs: 9_100)
        #expect(supervisor.snapshot(nowMs: 9_100).first?.status == .live)
    }

    @Test("FR-075 ring buffer keeps the newest 10 000 events")
    func ringDropsOldest() {
        var log = GooseEventLog(capacity: 3)
        for index in 0..<5 {
            log.append(GooseEvent(kind: .received, at: Date(), frame: frame(stNum: UInt32(index))))
        }
        #expect(log.count == 3)
        #expect(log.events.map(\.frame.stNum) == [2, 3, 4])
    }

    @Test("TC-GOOSE-07 CSV cells carry the header fields")
    func csvCells() {
        let event = GooseEvent(kind: .stateChange, at: Date(timeIntervalSince1970: 0), frame: frame(stNum: 2))
        let rows = GooseCSV.rows([event])
        #expect(GooseCSV.header.contains("gocbRef"))
        #expect(rows[0][1] == "stateChange")
        #expect(rows[0][2] == "0x03E8")
        #expect(rows[0].contains("LD/LN$GO$gcb1"))
        #expect(rows[0].last == "1234 | true")
    }

    @Test("MAC addresses parse dashed and colon forms")
    func macParse() throws {
        let dashed = try MACAddress(parsing: "01-0C-CD-01-00-01")
        let colon = try MACAddress(parsing: "01:0c:cd:01:00:01")
        #expect(dashed == colon)
        #expect(dashed.description == "01-0C-CD-01-00-01")
        do {
            _ = try MACAddress(parsing: "01-02")
            Issue.record("a short MAC must be rejected")
        } catch {
            #expect(error is GooseError)
        }
    }

    @Test("TC-HLP-04/05 ChmodBPF classification")
    func classifyAccess() {
        let device = BPFDeviceSnapshot(
            path: "/dev/bpf0", exists: true, isReadable: false, isWritable: false, groupName: "wheel"
        )
        let writable = BPFDeviceSnapshot(
            path: "/dev/bpf0", exists: true, isReadable: true, isWritable: true, groupName: "access_bpf"
        )
        #expect(RawEthernetAccess.classify(probe(devices: [writable], group: true, member: true)).kind == .ready)
        #expect(RawEthernetAccess.classify(probe(devices: [device], group: true, member: true)).kind == .membershipPending)
        #expect(RawEthernetAccess.classify(probe(devices: [device], group: true, member: false)).kind == .groupAvailable)
        let denied = RawEthernetAccess.classify(probe(devices: [device], group: false, member: false))
        #expect(denied.kind == .devicesDenied)
        #expect(denied.showsOnboarding)
        #expect(!denied.canCapture)
        #expect(RawEthernetAccess.classify(probe(devices: [], group: false, member: false)).kind == .noDevices)
        var unsupported = probe(devices: [writable], group: true, member: true)
        unsupported.ethernetSupported = false
        #expect(RawEthernetAccess.classify(unsupported).kind == .unsupported)
    }

    @Test("TC-GOOSE-01 live probe is consistent with capture permission")
    func liveProbe() async {
        let monitor = GooseMonitor()
        let access = await monitor.rawEthernetAccess()
        let interfaces = await monitor.networkInterfaces()
        if access.writableDeviceCount > 0 {
            #expect(access.canCapture)
            #expect(access.kind == .ready)
        } else {
            #expect(access.showsOnboarding)
        }
        #expect(Set(interfaces.map(\.name)).count == interfaces.count)
    }

    private func probe(devices: [BPFDeviceSnapshot], group: Bool, member: Bool) -> RawEthernetProbe {
        RawEthernetProbe(
            ethernetSupported: true,
            devices: devices,
            accessBPFGroupExists: group,
            userInAccessBPFGroup: member
        )
    }
}
