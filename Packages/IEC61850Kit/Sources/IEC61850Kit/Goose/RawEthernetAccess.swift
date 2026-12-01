// RawEthernetAccess.swift — detect ChmodBPF-style BPF permissions and list
// interfaces (FR-070, FR-124). This does not install anything and does not
// open a privileged helper; Developer ID signing is required before that
// (SAD §8, NFR-SEC-03).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import CIEC61850
import Darwin
import Foundation

/// One `/dev/bpf*` node as seen by this process.
public struct BPFDeviceSnapshot: Sendable, Hashable {
    public var path: String
    public var exists: Bool
    public var isReadable: Bool
    public var isWritable: Bool
    public var groupName: String?

    public init(path: String, exists: Bool, isReadable: Bool, isWritable: Bool, groupName: String?) {
        self.path = path
        self.exists = exists
        self.isReadable = isReadable
        self.isWritable = isWritable
        self.groupName = groupName
    }
}

/// Facts the classifier needs. Tests build this without touching `/dev`.
public struct RawEthernetProbe: Sendable, Hashable {
    public var ethernetSupported: Bool
    public var devices: [BPFDeviceSnapshot]
    public var accessBPFGroupExists: Bool
    public var userInAccessBPFGroup: Bool

    public init(
        ethernetSupported: Bool,
        devices: [BPFDeviceSnapshot],
        accessBPFGroupExists: Bool,
        userInAccessBPFGroup: Bool
    ) {
        self.ethernetSupported = ethernetSupported
        self.devices = devices
        self.accessBPFGroupExists = accessBPFGroupExists
        self.userInAccessBPFGroup = userInAccessBPFGroup
    }

    /// Reads libiec61850's HAL flag and this process's BPF credentials.
    public static func current() -> RawEthernetProbe {
        let supported = Ethernet_isSupported()
        var devices: [BPFDeviceSnapshot] = []
        for index in 0..<256 {
            let path = "/dev/bpf\(index)"
            var info = stat()
            guard stat(path, &info) == 0 else { continue }
            let readable = access(path, R_OK) == 0
            let writable = access(path, W_OK) == 0
            devices.append(BPFDeviceSnapshot(
                path: path,
                exists: true,
                isReadable: readable,
                isWritable: writable,
                groupName: groupName(gid: info.st_gid)
            ))
        }
        let group = getgrnam("access_bpf")
        let groupExists = group != nil
        let groupID = group?.pointee.gr_gid
        return RawEthernetProbe(
            ethernetSupported: supported,
            devices: devices,
            accessBPFGroupExists: groupExists,
            userInAccessBPFGroup: groupID.map(userBelongs(to:)) ?? false
        )
    }

    private static func groupName(gid: gid_t) -> String? {
        guard let group = getgrgid(gid), let name = group.pointee.gr_name else { return nil }
        return String(cString: name)
    }

    private static func userBelongs(to gid: gid_t) -> Bool {
        guard let password = getpwuid(getuid()), let name = password.pointee.pw_name else {
            return false
        }
        var count = Int32(64)
        var groups = [gid_t](repeating: 0, count: Int(count))
        let result = groups.withUnsafeMutableBufferPointer { buffer in
            getgrouplist(name, Int32(getgid()), buffer.baseAddress, &count)
        }
        let limit = min(Int(count), groups.count)
        guard result == 0 || count > 0 else { return false }
        return groups.prefix(limit).contains(gid)
    }
}

/// Whether this process can open a BPF device for GOOSE (FR-070, FR-124).
public struct RawEthernetAccess: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        /// At least one `/dev/bpf*` is readable and writable by this process.
        case ready
        /// `access_bpf` contains the user, but the process still cannot open
        /// the devices (typical after `dseditgroup` until the next login).
        case membershipPending
        /// The `access_bpf` group exists (Wireshark ChmodBPF or our steps)
        /// and this user is not a member.
        case groupAvailable
        /// BPF devices exist and this process cannot open them.
        case devicesDenied
        /// No `/dev/bpf*` nodes were found.
        case noDevices
        /// libiec61850 was built without an Ethernet HAL.
        case unsupported
    }

    public var kind: Kind
    public var deviceCount: Int
    public var writableDeviceCount: Int
    public var accessBPFGroupExists: Bool
    public var userInAccessBPFGroup: Bool
    public var ethernetSupported: Bool

    public var canCapture: Bool { kind == .ready }

    public var showsOnboarding: Bool { !canCapture }

    public init(
        kind: Kind,
        deviceCount: Int,
        writableDeviceCount: Int,
        accessBPFGroupExists: Bool,
        userInAccessBPFGroup: Bool,
        ethernetSupported: Bool
    ) {
        self.kind = kind
        self.deviceCount = deviceCount
        self.writableDeviceCount = writableDeviceCount
        self.accessBPFGroupExists = accessBPFGroupExists
        self.userInAccessBPFGroup = userInAccessBPFGroup
        self.ethernetSupported = ethernetSupported
    }

    public static func classify(_ probe: RawEthernetProbe) -> RawEthernetAccess {
        let writable = probe.devices.filter { $0.isReadable && $0.isWritable }.count
        let kind: Kind
        if !probe.ethernetSupported {
            kind = .unsupported
        } else if writable > 0 {
            kind = .ready
        } else if probe.devices.isEmpty {
            kind = .noDevices
        } else if probe.accessBPFGroupExists && probe.userInAccessBPFGroup {
            kind = .membershipPending
        } else if probe.accessBPFGroupExists {
            kind = .groupAvailable
        } else {
            kind = .devicesDenied
        }
        return RawEthernetAccess(
            kind: kind,
            deviceCount: probe.devices.count,
            writableDeviceCount: writable,
            accessBPFGroupExists: probe.accessBPFGroupExists,
            userInAccessBPFGroup: probe.userInAccessBPFGroup,
            ethernetSupported: probe.ethernetSupported
        )
    }
}

/// BSD interface names for the GOOSE interface picker (FR-070).
public enum NetworkInterfaces {
    public static func current() -> [NetworkInterfaceInfo] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return [] }
        defer { freeifaddrs(head) }

        var byName: [String: NetworkInterfaceInfo] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let entry = cursor {
            cursor = entry.pointee.ifa_next
            let name = String(cString: entry.pointee.ifa_name)
            guard !name.isEmpty else { continue }
            let flags = Int32(entry.pointee.ifa_flags)
            let family = entry.pointee.ifa_addr?.pointee.sa_family
            var info = byName[name] ?? NetworkInterfaceInfo(
                name: name,
                isUp: false,
                isLoopback: false,
                macAddress: nil
            )
            info.isUp = info.isUp || (flags & IFF_UP) != 0
            info.isLoopback = info.isLoopback || (flags & IFF_LOOPBACK) != 0
            if family == UInt8(AF_LINK), info.macAddress == nil, let address = entry.pointee.ifa_addr {
                info.macAddress = macAddress(address)
            }
            byName[name] = info
        }
        return byName.values.sorted { lhs, rhs in
            if lhs.isLoopback != rhs.isLoopback { return !lhs.isLoopback }
            return lhs.name < rhs.name
        }
    }

    private static func macAddress(_ address: UnsafePointer<sockaddr>) -> MACAddress? {
        guard address.pointee.sa_family == UInt8(AF_LINK) else { return nil }
        let link = address.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
        guard link.sdl_alen == 6 else { return nil }
        let offset = Int(link.sdl_nlen)
        let raw = withUnsafeBytes(of: link.sdl_data) { Array($0) }
        guard offset >= 0, offset + 6 <= raw.count else { return nil }
        return MACAddress(bytes: Array(raw[offset..<(offset + 6)]))
    }
}
