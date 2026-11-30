// RootView.swift — top-level layout: welcome window or session window.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        if appModel.showWelcome || appModel.activeSession == nil {
            WelcomeView()
        } else if let session = appModel.activeSession {
            SessionWindowView(session: session)
        }
    }
}
