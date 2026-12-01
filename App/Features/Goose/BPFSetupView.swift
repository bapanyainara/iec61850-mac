// BPFSetupView.swift — guided ChmodBPF-style setup (FR-124). The app never
// runs these commands and does not install a launch daemon. A privileged
// helper waits until the project has a Developer ID (SAD §8).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import AppKit
import SwiftUI
import IEC61850Kit

struct BPFSetupView: View {
    var access: RawEthernetAccess
    var onRecheck: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Raw Ethernet access")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.naraTextPrimary)
                Text("GOOSE uses Ethernet frames, not TCP. macOS only delivers those frames to a process that can open /dev/bpf. Kujang does not install a privileged helper. The steps below match the ChmodBPF approach Wireshark uses: a group is allowed to read and write the BPF devices. Every process of a member of that group can then capture packets.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                statusLine

                step(number: "1", title: "Create the access_bpf group and add yourself") {
                    commandBlock(BPFSetupText.groupCommands)
                }
                step(number: "2", title: "Make the BPF devices group-writable") {
                    Text("This lasts until the next reboot. Log out and back in afterwards so the new group membership is on your session.")
                        .font(.callout)
                        .foregroundStyle(Color.naraTextSecondary)
                    commandBlock(BPFSetupText.deviceCommands)
                }
                step(number: "3", title: "Keep it across reboots") {
                    Text("Save this launch daemon as /Library/LaunchDaemons/org.kujang.iec61850.ChmodBPF.plist and load it with sudo launchctl bootstrap system. It only runs chgrp and chmod. It is not a Kujang helper, and you can remove the file to undo it.")
                        .font(.callout)
                        .foregroundStyle(Color.naraTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    commandBlock(BPFSetupText.launchDaemon)
                }

                Text("If Wireshark’s ChmodBPF is already installed, skip the launch daemon. Add your user to access_bpf, log in again, and recheck.")
                    .font(.callout)
                    .foregroundStyle(Color.naraTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Button("Recheck access") { onRecheck() }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.naraLavenderSolid)
                        .foregroundStyle(Color.naraTextOnAccent)
                    Spacer()
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .background(Color.naraBase)
        .accessibilityElement(children: .contain)
    }

    private var statusLine: some View {
        let presentation = BPFAccessPresentation(access)
        return HStack(spacing: 8) {
            StatusChip(label: presentation.chip, systemImage: presentation.symbol, kind: presentation.kind)
            Text(presentation.detail)
                .font(.callout)
                .foregroundStyle(Color.naraTextSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func step(number: String, title: String, @ViewBuilder body: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(number). \(title)")
                .font(.headline)
                .foregroundStyle(Color.naraTextPrimary)
            body()
        }
    }

    private func commandBlock(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.naraTextPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.naraSunken, in: RoundedRectangle(cornerRadius: 8))
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            .accessibilityLabel("Copy commands")
        }
    }
}

enum BPFSetupText {
    static let groupCommands = """
    sudo dseditgroup -o create access_bpf
    sudo dseditgroup -o edit -a "$USER" -t user access_bpf
    """

    static let deviceCommands = """
    sudo chgrp access_bpf /dev/bpf*
    sudo chmod g+rw /dev/bpf*
    """

    static let launchDaemon = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key>
      <string>org.kujang.iec61850.ChmodBPF</string>
      <key>RunAtLoad</key>
      <true/>
      <key>ProgramArguments</key>
      <array>
        <string>/bin/sh</string>
        <string>-c</string>
        <string>chgrp access_bpf /dev/bpf* &amp;&amp; chmod g+rw /dev/bpf*</string>
      </array>
    </dict>
    </plist>
    """
}

struct BPFAccessPresentation: Sendable {
    var chip: String
    var symbol: String
    var kind: StatusChip.Kind
    var detail: String

    init(_ access: RawEthernetAccess) {
        switch access.kind {
        case .ready:
            chip = "BPF ready"
            symbol = "checkmark.circle.fill"
            kind = .good
            detail = "\(access.writableDeviceCount) BPF device\(access.writableDeviceCount == 1 ? "" : "s") open for this process."
        case .membershipPending:
            chip = "Log in again"
            symbol = "person.crop.circle.badge.exclamationmark"
            kind = .warning
            detail = "access_bpf includes your user, but this session cannot open /dev/bpf yet."
        case .groupAvailable:
            chip = "No raw access"
            symbol = "wifi.slash"
            kind = .offline
            detail = "The access_bpf group exists. Add your user, then log in again."
        case .devicesDenied:
            chip = "No raw access"
            symbol = "wifi.slash"
            kind = .offline
            detail = "\(access.deviceCount) BPF device\(access.deviceCount == 1 ? "" : "s") found, none writable by this process."
        case .noDevices:
            chip = "No BPF devices"
            symbol = "questionmark.circle"
            kind = .offline
            detail = "No /dev/bpf nodes were found."
        case .unsupported:
            chip = "Ethernet off"
            symbol = "xmark.octagon"
            kind = .invalid
            detail = "This build of libiec61850 has no Ethernet HAL."
        }
    }
}
