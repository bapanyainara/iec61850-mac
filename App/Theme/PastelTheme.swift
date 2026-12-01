// Nara Pastel — shared design tokens for OpenSource Industrial Mac
// iec61850-mac, plc-editor-mac, modbus-mac, iec104-mac
//
// Copyright (c) 2026 Alli Nur Magribi
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Adaptive light/dark colors via NSColor dynamic providers.
// Requires macOS 14 or later. Keep this file in sync with palette.json.

import AppKit
import SwiftUI

/// Metadata and resolved-hex access for the shared Nara Pastel theme.
public struct NaraTheme: Sendable, Equatable {
    public static let name = "Nara Pastel"
    public static let version = "1.0.0"
    public static let license = "GPL-3.0-or-later"
    /// Token key of the primary brand accent (focus, selection, primary buttons).
    public static let primaryAccent = "brand.lavender"

    public var isDark: Bool

    public init(isDark: Bool) {
        self.isDark = isDark
    }

    /// Resolves the current app appearance to light or dark.
    @MainActor
    public static func current(from appearance: NSAppearance = NSApp.effectiveAppearance) -> NaraTheme {
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NaraTheme(isDark: dark)
    }

    /// Hex string (including `#`) for a dynamic `NSColor` in this theme's mode.
    public func hex(for color: NSColor) -> String {
        let resolved = NaraTheme.sRGB(color, dark: isDark)
        guard let rgb = resolved.usingColorSpace(.sRGB) else {
            return "#000000"
        }
        let r = Int((rgb.redComponent * 255.0).rounded())
        let g = Int((rgb.greenComponent * 255.0).rounded())
        let b = Int((rgb.blueComponent * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Recommended shadow opacity for this mode.
    public var shadowOpacity: CGFloat {
        isDark ? 0.48 : 0.12
    }

    public var shadowColor: Color {
        Color.naraShadow.opacity(shadowOpacity)
    }

    /// Resolve a dynamic color against an explicit light or dark appearance.
    public static func sRGB(_ color: NSColor, dark: Bool) -> NSColor {
        guard let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) else {
            return color.usingColorSpace(.sRGB) ?? color
        }
        var resolved: NSColor = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved
    }
}

// MARK: - Hex constants (non-adaptive, for tests, docs, and export)

public enum NaraHex {
    public enum Light {
        public static let naraCanvas = "#F4F0F8"
        public static let naraBase = "#FFFBFE"
        public static let naraSunken = "#EBE6F3"
        public static let naraRaised = "#FFFFFF"
        public static let naraOverlay = "#FFFFFF"
        public static let naraRowAlt = "#F7F3FB"
        public static let naraHover = "#EEE6F8"
        public static let naraPressed = "#E4DCF2"
        public static let naraBorderSubtle = "#E6E0EE"
        public static let naraBorderDefault = "#D0C8DC"
        public static let naraBorderStrong = "#B4ABC4"
        public static let naraBorderFocus = "#6F58B8"
        public static let naraTextPrimary = "#2A2438"
        public static let naraTextSecondary = "#524C62"
        public static let naraTextTertiary = "#6A6478"
        public static let naraTextDisabled = "#827C90"
        public static let naraTextOnAccent = "#FFFFFF"
        public static let naraTextLink = "#255A8C"
        public static let naraShadow = "#2A2438"
        public static let naraLavenderFill = "#EDE3FB"
        public static let naraLavenderMid = "#6F58B8"
        public static let naraLavenderInk = "#4A3680"
        public static let naraLavenderSolid = "#6F58B8"
        public static let naraMintFill = "#D5F3E6"
        public static let naraMintMid = "#1C7A54"
        public static let naraMintInk = "#165C3E"
        public static let naraMintSolid = "#1C8156"
        public static let naraPeachFill = "#FFE3D4"
        public static let naraPeachMid = "#C05628"
        public static let naraPeachInk = "#8A3A18"
        public static let naraPeachSolid = "#B8542B"
        public static let naraSkyFill = "#D5EAF8"
        public static let naraSkyMid = "#2F74A8"
        public static let naraSkyInk = "#1A5278"
        public static let naraSkySolid = "#2F74A8"
        public static let naraButterFill = "#FBEFC2"
        public static let naraButterMid = "#8A6A10"
        public static let naraButterInk = "#6A5208"
        public static let naraButterSolid = "#8A6A10"
        public static let naraRoseFill = "#F8DCE4"
        public static let naraRoseMid = "#B84460"
        public static let naraRoseInk = "#8A2E48"
        public static let naraRoseSolid = "#B84460"
        public static let naraGoodFill = "#D2F2E0"
        public static let naraGoodMid = "#187A4C"
        public static let naraGoodInk = "#145C3A"
        public static let naraGoodSolid = "#1A7A4C"
        public static let naraWarningFill = "#FBEBB8"
        public static let naraWarningMid = "#8A6A08"
        public static let naraWarningInk = "#6A5200"
        public static let naraWarningSolid = "#8A6A08"
        public static let naraAlarmFill = "#F8D4D6"
        public static let naraAlarmMid = "#C02832"
        public static let naraAlarmInk = "#8A1820"
        public static let naraAlarmSolid = "#C02832"
        public static let naraOfflineFill = "#E6E2EE"
        public static let naraOfflineMid = "#5A5468"
        public static let naraOfflineInk = "#3E3A4C"
        public static let naraOfflineSolid = "#5A5468"
        public static let naraInvalidFill = "#E8D6F4"
        public static let naraInvalidMid = "#7A3A9A"
        public static let naraInvalidInk = "#5C2878"
        public static let naraInvalidSolid = "#7A3A9A"
        public static let naraSelectedFill = "#E6DCF8"
        public static let naraSelectedMid = "#6F58B8"
        public static let naraSelectedInk = "#3E2A70"
        public static let naraSelectedSolid = "#6F58B8"
        public static let naraGooseFill = "#FFE0D2"
        public static let naraGooseMid = "#C05228"
        public static let naraGooseInk = "#8A3416"
        public static let naraGooseSolid = "#C05228"
        public static let naraMmsFill = "#D2E8F8"
        public static let naraMmsMid = "#2C6FA0"
        public static let naraMmsInk = "#1A5278"
        public static let naraMmsSolid = "#2C6FA0"
        public static let naraSvFill = "#CFF0EA"
        public static let naraSvMid = "#1A7A70"
        public static let naraSvInk = "#146058"
        public static let naraSvSolid = "#1A7A70"
        public static let naraReportFill = "#F8EBB8"
        public static let naraReportMid = "#8A6A10"
        public static let naraReportInk = "#6A5208"
        public static let naraReportSolid = "#8A6A10"
    }

    public enum Dark {
        public static let naraCanvas = "#14121C"
        public static let naraBase = "#1C1926"
        public static let naraSunken = "#101018"
        public static let naraRaised = "#2A2636"
        public static let naraOverlay = "#322E40"
        public static let naraRowAlt = "#221E2C"
        public static let naraHover = "#322C44"
        public static let naraPressed = "#3A3458"
        public static let naraBorderSubtle = "#2C2838"
        public static let naraBorderDefault = "#3E384C"
        public static let naraBorderStrong = "#5A5468"
        public static let naraBorderFocus = "#B8A6EC"
        public static let naraTextPrimary = "#F3EEF8"
        public static let naraTextSecondary = "#C6BFDA"
        public static let naraTextTertiary = "#9B94AE"
        public static let naraTextDisabled = "#8A8498"
        public static let naraTextOnAccent = "#FFFFFF"
        public static let naraTextLink = "#8EC4F0"
        public static let naraShadow = "#000000"
        public static let naraLavenderFill = "#3A2F58"
        public static let naraLavenderMid = "#B8A6EC"
        public static let naraLavenderInk = "#E8DCFC"
        public static let naraLavenderSolid = "#7A66BB"
        public static let naraMintFill = "#1A3C30"
        public static let naraMintMid = "#6ED9A8"
        public static let naraMintInk = "#C8F6E0"
        public static let naraMintSolid = "#267E58"
        public static let naraPeachFill = "#4A2C20"
        public static let naraPeachMid = "#F0A07A"
        public static let naraPeachInk = "#FFD8C8"
        public static let naraPeachSolid = "#AF5730"
        public static let naraSkyFill = "#1C3448"
        public static let naraSkyMid = "#7EB8E0"
        public static let naraSkyInk = "#D0E8F8"
        public static let naraSkySolid = "#3472A4"
        public static let naraButterFill = "#3A3010"
        public static let naraButterMid = "#E8C84A"
        public static let naraButterInk = "#F8EBB0"
        public static let naraButterSolid = "#8A6F12"
        public static let naraRoseFill = "#4A2430"
        public static let naraRoseMid = "#F090A8"
        public static let naraRoseInk = "#F8D8E0"
        public static let naraRoseSolid = "#B44C68"
        public static let naraGoodFill = "#163A2C"
        public static let naraGoodMid = "#4ECF8A"
        public static let naraGoodInk = "#C0F4D8"
        public static let naraGoodSolid = "#1A7A4C"
        public static let naraWarningFill = "#3A3010"
        public static let naraWarningMid = "#E8C44A"
        public static let naraWarningInk = "#F8EBB0"
        public static let naraWarningSolid = "#8A6F0F"
        public static let naraAlarmFill = "#4A1C20"
        public static let naraAlarmMid = "#F07078"
        public static let naraAlarmInk = "#F8D0D4"
        public static let naraAlarmSolid = "#D03640"
        public static let naraOfflineFill = "#2A2834"
        public static let naraOfflineMid = "#A8A2B6"
        public static let naraOfflineInk = "#E0DCEC"
        public static let naraOfflineSolid = "#6E687C"
        public static let naraInvalidFill = "#3A2248"
        public static let naraInvalidMid = "#C888E0"
        public static let naraInvalidInk = "#F0D8F8"
        public static let naraInvalidSolid = "#8A4CAA"
        public static let naraSelectedFill = "#3A2F58"
        public static let naraSelectedMid = "#B8A6EC"
        public static let naraSelectedInk = "#E8DCFC"
        public static let naraSelectedSolid = "#7A66BB"
        public static let naraGooseFill = "#4A2C20"
        public static let naraGooseMid = "#F08A62"
        public static let naraGooseInk = "#FFD8C8"
        public static let naraGooseSolid = "#BB5630"
        public static let naraMmsFill = "#1C3448"
        public static let naraMmsMid = "#7EB8E0"
        public static let naraMmsInk = "#D0E8F8"
        public static let naraMmsSolid = "#3676A9"
        public static let naraSvFill = "#143832"
        public static let naraSvMid = "#5ED0C0"
        public static let naraSvInk = "#C8F4EE"
        public static let naraSvSolid = "#217E73"
        public static let naraReportFill = "#3A3010"
        public static let naraReportMid = "#E8C44A"
        public static let naraReportInk = "#F8EBB0"
        public static let naraReportSolid = "#8A6F0F"
    }
}

// MARK: - SwiftUI colors (adaptive)

public extension Color {
    /// Canvas — App window and page background
    static let naraCanvas = Color(nsColor: .naraCanvas)

    /// Base — Primary content surface: tables, editors, form panels
    static let naraBase = Color(nsColor: .naraBase)

    /// Sunken — Sidebar, inset wells, status bar, recessed toolbars
    static let naraSunken = Color(nsColor: .naraSunken)

    /// Raised — Elevated cards, popovers, menus
    static let naraRaised = Color(nsColor: .naraRaised)

    /// Overlay — Modal sheets, context menus, inspector overlays
    static let naraOverlay = Color(nsColor: .naraOverlay)

    /// Row Alternate — Zebra striping on data tables
    static let naraRowAlt = Color(nsColor: .naraRowAlt)

    /// Hover — Row and sidebar item hover highlight
    static let naraHover = Color(nsColor: .naraHover)

    /// Pressed — Pressed or active well behind a control
    static let naraPressed = Color(nsColor: .naraPressed)

    /// Subtle — Hairline dividers, table grid lines
    static let naraBorderSubtle = Color(nsColor: .naraBorderSubtle)

    /// Default — Control outlines, card edges, sidebar rule
    static let naraBorderDefault = Color(nsColor: .naraBorderDefault)

    /// Strong — Emphasized outlines, keyboard-focus fallback
    static let naraBorderStrong = Color(nsColor: .naraBorderStrong)

    /// Focus — Keyboard focus ring (lavender accent)
    static let naraBorderFocus = Color(nsColor: .naraBorderFocus)

    /// Primary — Body copy, table values, headings
    static let naraTextPrimary = Color(nsColor: .naraTextPrimary)

    /// Secondary — Section labels, column headers, icon labels
    static let naraTextSecondary = Color(nsColor: .naraTextSecondary)

    /// Tertiary — Helper text, timestamps, unit suffixes
    static let naraTextTertiary = Color(nsColor: .naraTextTertiary)

    /// Disabled — Inactive controls (WCAG AA 3:1 UI contrast; not for body copy)
    static let naraTextDisabled = Color(nsColor: .naraTextDisabled)

    /// On Accent — Text and icons on solid accent or status buttons
    static let naraTextOnAccent = Color(nsColor: .naraTextOnAccent)

    /// Link — Inline links and navigational text buttons
    static let naraTextLink = Color(nsColor: .naraTextLink)

    /// Shadow — Shadow tint; use 12% opacity in light, 48% in dark
    static let naraShadow = Color(nsColor: .naraShadow)

    /// Lavender Fill — Primary tint: chips, selected sidebar, soft badges
    static let naraLavenderFill = Color(nsColor: .naraLavenderFill)

    /// Lavender Mid — Primary icons, charts, focus-adjacent strokes
    static let naraLavenderMid = Color(nsColor: .naraLavenderMid)

    /// Lavender Ink — Text on lavender fill
    static let naraLavenderInk = Color(nsColor: .naraLavenderInk)

    /// Lavender Solid — Primary buttons; use text.onAccent
    static let naraLavenderSolid = Color(nsColor: .naraLavenderSolid)

    /// Mint Fill — Mint tint backgrounds and badges
    static let naraMintFill = Color(nsColor: .naraMintFill)

    /// Mint Mid — Mint icons and chart series
    static let naraMintMid = Color(nsColor: .naraMintMid)

    /// Mint Ink — Text on mint fill
    static let naraMintInk = Color(nsColor: .naraMintInk)

    /// Mint Solid — Mint solid buttons; use text.onAccent
    static let naraMintSolid = Color(nsColor: .naraMintSolid)

    /// Peach Fill — Peach tint backgrounds and badges
    static let naraPeachFill = Color(nsColor: .naraPeachFill)

    /// Peach Mid — Peach icons and chart series
    static let naraPeachMid = Color(nsColor: .naraPeachMid)

    /// Peach Ink — Text on peach fill
    static let naraPeachInk = Color(nsColor: .naraPeachInk)

    /// Peach Solid — Peach solid buttons; use text.onAccent
    static let naraPeachSolid = Color(nsColor: .naraPeachSolid)

    /// Sky Fill — Sky tint backgrounds and badges
    static let naraSkyFill = Color(nsColor: .naraSkyFill)

    /// Sky Mid — Sky icons and chart series
    static let naraSkyMid = Color(nsColor: .naraSkyMid)

    /// Sky Ink — Text on sky fill
    static let naraSkyInk = Color(nsColor: .naraSkyInk)

    /// Sky Solid — Sky solid buttons; use text.onAccent
    static let naraSkySolid = Color(nsColor: .naraSkySolid)

    /// Butter Fill — Butter tint backgrounds and badges
    static let naraButterFill = Color(nsColor: .naraButterFill)

    /// Butter Mid — Butter icons and chart series (deepened in light for contrast)
    static let naraButterMid = Color(nsColor: .naraButterMid)

    /// Butter Ink — Text on butter fill
    static let naraButterInk = Color(nsColor: .naraButterInk)

    /// Butter Solid — Butter solid buttons; use text.onAccent (not pale yellow)
    static let naraButterSolid = Color(nsColor: .naraButterSolid)

    /// Rose Fill — Rose tint backgrounds and badges
    static let naraRoseFill = Color(nsColor: .naraRoseFill)

    /// Rose Mid — Rose icons and chart series
    static let naraRoseMid = Color(nsColor: .naraRoseMid)

    /// Rose Ink — Text on rose fill
    static let naraRoseInk = Color(nsColor: .naraRoseInk)

    /// Rose Solid — Rose solid buttons; use text.onAccent
    static let naraRoseSolid = Color(nsColor: .naraRoseSolid)

    /// Good Fill — Online / healthy / quality-good chip background
    static let naraGoodFill = Color(nsColor: .naraGoodFill)

    /// Good Mid — Online icons, status dots, sparkline
    static let naraGoodMid = Color(nsColor: .naraGoodMid)

    /// Good Ink — Text on good fill
    static let naraGoodInk = Color(nsColor: .naraGoodInk)

    /// Good Solid — Online solid indicators; use text.onAccent
    static let naraGoodSolid = Color(nsColor: .naraGoodSolid)

    /// Warning Fill — Warning / questionable quality chip background
    static let naraWarningFill = Color(nsColor: .naraWarningFill)

    /// Warning Mid — Warning icons and status dots
    static let naraWarningMid = Color(nsColor: .naraWarningMid)

    /// Warning Ink — Text on warning fill
    static let naraWarningInk = Color(nsColor: .naraWarningInk)

    /// Warning Solid — Warning solid indicators; use text.onAccent
    static let naraWarningSolid = Color(nsColor: .naraWarningSolid)

    /// Alarm Fill — Alarm / fault / trip chip background
    static let naraAlarmFill = Color(nsColor: .naraAlarmFill)

    /// Alarm Mid — Alarm icons and status dots — must stay unmistakable
    static let naraAlarmMid = Color(nsColor: .naraAlarmMid)

    /// Alarm Ink — Text on alarm fill
    static let naraAlarmInk = Color(nsColor: .naraAlarmInk)

    /// Alarm Solid — Alarm solid indicators; use text.onAccent
    static let naraAlarmSolid = Color(nsColor: .naraAlarmSolid)

    /// Offline Fill — Offline / stale / not-updating chip background
    static let naraOfflineFill = Color(nsColor: .naraOfflineFill)

    /// Offline Mid — Offline icons and status dots
    static let naraOfflineMid = Color(nsColor: .naraOfflineMid)

    /// Offline Ink — Text on offline fill
    static let naraOfflineInk = Color(nsColor: .naraOfflineInk)

    /// Offline Solid — Offline solid indicators; use text.onAccent
    static let naraOfflineSolid = Color(nsColor: .naraOfflineSolid)

    /// Invalid Fill — Quality-invalid / substituted / overflow chip background
    static let naraInvalidFill = Color(nsColor: .naraInvalidFill)

    /// Invalid Mid — Invalid-quality icons and status dots
    static let naraInvalidMid = Color(nsColor: .naraInvalidMid)

    /// Invalid Ink — Text on invalid fill
    static let naraInvalidInk = Color(nsColor: .naraInvalidInk)

    /// Invalid Solid — Invalid solid indicators; use text.onAccent
    static let naraInvalidSolid = Color(nsColor: .naraInvalidSolid)

    /// Selected Fill — Selected table row or sidebar item background
    static let naraSelectedFill = Color(nsColor: .naraSelectedFill)

    /// Selected Mid — Selection indicator bar and checkmarks
    static let naraSelectedMid = Color(nsColor: .naraSelectedMid)

    /// Selected Ink — Emphasized text on a selected row if not using text.primary
    static let naraSelectedInk = Color(nsColor: .naraSelectedInk)

    /// Selected Solid — Solid selection pip; use text.onAccent
    static let naraSelectedSolid = Color(nsColor: .naraSelectedSolid)

    /// GOOSE Fill — GOOSE event / dataset chip background
    static let naraGooseFill = Color(nsColor: .naraGooseFill)

    /// GOOSE Mid — GOOSE icons, map pins, timeline marks
    static let naraGooseMid = Color(nsColor: .naraGooseMid)

    /// GOOSE Ink — Text on GOOSE fill
    static let naraGooseInk = Color(nsColor: .naraGooseInk)

    /// GOOSE Solid — GOOSE solid badges; use text.onAccent
    static let naraGooseSolid = Color(nsColor: .naraGooseSolid)

    /// MMS Fill — MMS read/write / report-control chip background
    static let naraMmsFill = Color(nsColor: .naraMmsFill)

    /// MMS Mid — MMS icons and association marks
    static let naraMmsMid = Color(nsColor: .naraMmsMid)

    /// MMS Ink — Text on MMS fill
    static let naraMmsInk = Color(nsColor: .naraMmsInk)

    /// MMS Solid — MMS solid badges; use text.onAccent
    static let naraMmsSolid = Color(nsColor: .naraMmsSolid)

    /// Sampled Values Fill — Sampled Values stream chip background
    static let naraSvFill = Color(nsColor: .naraSvFill)

    /// Sampled Values Mid — SV icons and waveform marks (teal, distinct from status.good)
    static let naraSvMid = Color(nsColor: .naraSvMid)

    /// Sampled Values Ink — Text on SV fill
    static let naraSvInk = Color(nsColor: .naraSvInk)

    /// Sampled Values Solid — SV solid badges; use text.onAccent
    static let naraSvSolid = Color(nsColor: .naraSvSolid)

    /// Report Fill — Buffered / unbuffered report chip background
    static let naraReportFill = Color(nsColor: .naraReportFill)

    /// Report Mid — Report icons and log marks
    static let naraReportMid = Color(nsColor: .naraReportMid)

    /// Report Ink — Text on report fill
    static let naraReportInk = Color(nsColor: .naraReportInk)

    /// Report Solid — Report solid badges; use text.onAccent
    static let naraReportSolid = Color(nsColor: .naraReportSolid)
}

// MARK: - ShapeStyle aliases so `.fill(.naraCanvas)` works

public extension ShapeStyle where Self == Color {
    static var naraCanvas: Color { .naraCanvas }
    static var naraBase: Color { .naraBase }
    static var naraSunken: Color { .naraSunken }
    static var naraRaised: Color { .naraRaised }
    static var naraOverlay: Color { .naraOverlay }
    static var naraRowAlt: Color { .naraRowAlt }
    static var naraHover: Color { .naraHover }
    static var naraPressed: Color { .naraPressed }
    static var naraBorderSubtle: Color { .naraBorderSubtle }
    static var naraBorderDefault: Color { .naraBorderDefault }
    static var naraBorderStrong: Color { .naraBorderStrong }
    static var naraBorderFocus: Color { .naraBorderFocus }
    static var naraTextPrimary: Color { .naraTextPrimary }
    static var naraTextSecondary: Color { .naraTextSecondary }
    static var naraTextTertiary: Color { .naraTextTertiary }
    static var naraTextDisabled: Color { .naraTextDisabled }
    static var naraTextOnAccent: Color { .naraTextOnAccent }
    static var naraTextLink: Color { .naraTextLink }
    static var naraShadow: Color { .naraShadow }
    static var naraLavenderFill: Color { .naraLavenderFill }
    static var naraLavenderMid: Color { .naraLavenderMid }
    static var naraLavenderInk: Color { .naraLavenderInk }
    static var naraLavenderSolid: Color { .naraLavenderSolid }
    static var naraMintFill: Color { .naraMintFill }
    static var naraMintMid: Color { .naraMintMid }
    static var naraMintInk: Color { .naraMintInk }
    static var naraMintSolid: Color { .naraMintSolid }
    static var naraPeachFill: Color { .naraPeachFill }
    static var naraPeachMid: Color { .naraPeachMid }
    static var naraPeachInk: Color { .naraPeachInk }
    static var naraPeachSolid: Color { .naraPeachSolid }
    static var naraSkyFill: Color { .naraSkyFill }
    static var naraSkyMid: Color { .naraSkyMid }
    static var naraSkyInk: Color { .naraSkyInk }
    static var naraSkySolid: Color { .naraSkySolid }
    static var naraButterFill: Color { .naraButterFill }
    static var naraButterMid: Color { .naraButterMid }
    static var naraButterInk: Color { .naraButterInk }
    static var naraButterSolid: Color { .naraButterSolid }
    static var naraRoseFill: Color { .naraRoseFill }
    static var naraRoseMid: Color { .naraRoseMid }
    static var naraRoseInk: Color { .naraRoseInk }
    static var naraRoseSolid: Color { .naraRoseSolid }
    static var naraGoodFill: Color { .naraGoodFill }
    static var naraGoodMid: Color { .naraGoodMid }
    static var naraGoodInk: Color { .naraGoodInk }
    static var naraGoodSolid: Color { .naraGoodSolid }
    static var naraWarningFill: Color { .naraWarningFill }
    static var naraWarningMid: Color { .naraWarningMid }
    static var naraWarningInk: Color { .naraWarningInk }
    static var naraWarningSolid: Color { .naraWarningSolid }
    static var naraAlarmFill: Color { .naraAlarmFill }
    static var naraAlarmMid: Color { .naraAlarmMid }
    static var naraAlarmInk: Color { .naraAlarmInk }
    static var naraAlarmSolid: Color { .naraAlarmSolid }
    static var naraOfflineFill: Color { .naraOfflineFill }
    static var naraOfflineMid: Color { .naraOfflineMid }
    static var naraOfflineInk: Color { .naraOfflineInk }
    static var naraOfflineSolid: Color { .naraOfflineSolid }
    static var naraInvalidFill: Color { .naraInvalidFill }
    static var naraInvalidMid: Color { .naraInvalidMid }
    static var naraInvalidInk: Color { .naraInvalidInk }
    static var naraInvalidSolid: Color { .naraInvalidSolid }
    static var naraSelectedFill: Color { .naraSelectedFill }
    static var naraSelectedMid: Color { .naraSelectedMid }
    static var naraSelectedInk: Color { .naraSelectedInk }
    static var naraSelectedSolid: Color { .naraSelectedSolid }
    static var naraGooseFill: Color { .naraGooseFill }
    static var naraGooseMid: Color { .naraGooseMid }
    static var naraGooseInk: Color { .naraGooseInk }
    static var naraGooseSolid: Color { .naraGooseSolid }
    static var naraMmsFill: Color { .naraMmsFill }
    static var naraMmsMid: Color { .naraMmsMid }
    static var naraMmsInk: Color { .naraMmsInk }
    static var naraMmsSolid: Color { .naraMmsSolid }
    static var naraSvFill: Color { .naraSvFill }
    static var naraSvMid: Color { .naraSvMid }
    static var naraSvInk: Color { .naraSvInk }
    static var naraSvSolid: Color { .naraSvSolid }
    static var naraReportFill: Color { .naraReportFill }
    static var naraReportMid: Color { .naraReportMid }
    static var naraReportInk: Color { .naraReportInk }
    static var naraReportSolid: Color { .naraReportSolid }
}

// MARK: - AppKit dynamic providers

public extension NSColor {
    /// Canvas — App window and page background
    static let naraCanvas = NSColor.naraDynamic(
        name: "naraCanvas",
        light: NSColor(srgbRed: 244.0/255.0, green: 240.0/255.0, blue: 248.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 20.0/255.0, green: 18.0/255.0, blue: 28.0/255.0, alpha: 1)
    )

    /// Base — Primary content surface: tables, editors, form panels
    static let naraBase = NSColor.naraDynamic(
        name: "naraBase",
        light: NSColor(srgbRed: 255.0/255.0, green: 251.0/255.0, blue: 254.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 28.0/255.0, green: 25.0/255.0, blue: 38.0/255.0, alpha: 1)
    )

    /// Sunken — Sidebar, inset wells, status bar, recessed toolbars
    static let naraSunken = NSColor.naraDynamic(
        name: "naraSunken",
        light: NSColor(srgbRed: 235.0/255.0, green: 230.0/255.0, blue: 243.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 16.0/255.0, green: 16.0/255.0, blue: 24.0/255.0, alpha: 1)
    )

    /// Raised — Elevated cards, popovers, menus
    static let naraRaised = NSColor.naraDynamic(
        name: "naraRaised",
        light: NSColor(srgbRed: 255.0/255.0, green: 255.0/255.0, blue: 255.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 42.0/255.0, green: 38.0/255.0, blue: 54.0/255.0, alpha: 1)
    )

    /// Overlay — Modal sheets, context menus, inspector overlays
    static let naraOverlay = NSColor.naraDynamic(
        name: "naraOverlay",
        light: NSColor(srgbRed: 255.0/255.0, green: 255.0/255.0, blue: 255.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 50.0/255.0, green: 46.0/255.0, blue: 64.0/255.0, alpha: 1)
    )

    /// Row Alternate — Zebra striping on data tables
    static let naraRowAlt = NSColor.naraDynamic(
        name: "naraRowAlt",
        light: NSColor(srgbRed: 247.0/255.0, green: 243.0/255.0, blue: 251.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 34.0/255.0, green: 30.0/255.0, blue: 44.0/255.0, alpha: 1)
    )

    /// Hover — Row and sidebar item hover highlight
    static let naraHover = NSColor.naraDynamic(
        name: "naraHover",
        light: NSColor(srgbRed: 238.0/255.0, green: 230.0/255.0, blue: 248.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 50.0/255.0, green: 44.0/255.0, blue: 68.0/255.0, alpha: 1)
    )

    /// Pressed — Pressed or active well behind a control
    static let naraPressed = NSColor.naraDynamic(
        name: "naraPressed",
        light: NSColor(srgbRed: 228.0/255.0, green: 220.0/255.0, blue: 242.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 52.0/255.0, blue: 88.0/255.0, alpha: 1)
    )

    /// Subtle — Hairline dividers, table grid lines
    static let naraBorderSubtle = NSColor.naraDynamic(
        name: "naraBorderSubtle",
        light: NSColor(srgbRed: 230.0/255.0, green: 224.0/255.0, blue: 238.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 44.0/255.0, green: 40.0/255.0, blue: 56.0/255.0, alpha: 1)
    )

    /// Default — Control outlines, card edges, sidebar rule
    static let naraBorderDefault = NSColor.naraDynamic(
        name: "naraBorderDefault",
        light: NSColor(srgbRed: 208.0/255.0, green: 200.0/255.0, blue: 220.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 62.0/255.0, green: 56.0/255.0, blue: 76.0/255.0, alpha: 1)
    )

    /// Strong — Emphasized outlines, keyboard-focus fallback
    static let naraBorderStrong = NSColor.naraDynamic(
        name: "naraBorderStrong",
        light: NSColor(srgbRed: 180.0/255.0, green: 171.0/255.0, blue: 196.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 90.0/255.0, green: 84.0/255.0, blue: 104.0/255.0, alpha: 1)
    )

    /// Focus — Keyboard focus ring (lavender accent)
    static let naraBorderFocus = NSColor.naraDynamic(
        name: "naraBorderFocus",
        light: NSColor(srgbRed: 111.0/255.0, green: 88.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 184.0/255.0, green: 166.0/255.0, blue: 236.0/255.0, alpha: 1)
    )

    /// Primary — Body copy, table values, headings
    static let naraTextPrimary = NSColor.naraDynamic(
        name: "naraTextPrimary",
        light: NSColor(srgbRed: 42.0/255.0, green: 36.0/255.0, blue: 56.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 243.0/255.0, green: 238.0/255.0, blue: 248.0/255.0, alpha: 1)
    )

    /// Secondary — Section labels, column headers, icon labels
    static let naraTextSecondary = NSColor.naraDynamic(
        name: "naraTextSecondary",
        light: NSColor(srgbRed: 82.0/255.0, green: 76.0/255.0, blue: 98.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 198.0/255.0, green: 191.0/255.0, blue: 218.0/255.0, alpha: 1)
    )

    /// Tertiary — Helper text, timestamps, unit suffixes
    static let naraTextTertiary = NSColor.naraDynamic(
        name: "naraTextTertiary",
        light: NSColor(srgbRed: 106.0/255.0, green: 100.0/255.0, blue: 120.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 155.0/255.0, green: 148.0/255.0, blue: 174.0/255.0, alpha: 1)
    )

    /// Disabled — Inactive controls (WCAG AA 3:1 UI contrast; not for body copy)
    static let naraTextDisabled = NSColor.naraDynamic(
        name: "naraTextDisabled",
        light: NSColor(srgbRed: 130.0/255.0, green: 124.0/255.0, blue: 144.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 138.0/255.0, green: 132.0/255.0, blue: 152.0/255.0, alpha: 1)
    )

    /// On Accent — Text and icons on solid accent or status buttons
    static let naraTextOnAccent = NSColor.naraDynamic(
        name: "naraTextOnAccent",
        light: NSColor(srgbRed: 255.0/255.0, green: 255.0/255.0, blue: 255.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 255.0/255.0, green: 255.0/255.0, blue: 255.0/255.0, alpha: 1)
    )

    /// Link — Inline links and navigational text buttons
    static let naraTextLink = NSColor.naraDynamic(
        name: "naraTextLink",
        light: NSColor(srgbRed: 37.0/255.0, green: 90.0/255.0, blue: 140.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 142.0/255.0, green: 196.0/255.0, blue: 240.0/255.0, alpha: 1)
    )

    /// Shadow — Shadow tint; use 12% opacity in light, 48% in dark
    static let naraShadow = NSColor.naraDynamic(
        name: "naraShadow",
        light: NSColor(srgbRed: 42.0/255.0, green: 36.0/255.0, blue: 56.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 0.0/255.0, green: 0.0/255.0, blue: 0.0/255.0, alpha: 1)
    )

    /// Lavender Fill — Primary tint: chips, selected sidebar, soft badges
    static let naraLavenderFill = NSColor.naraDynamic(
        name: "naraLavenderFill",
        light: NSColor(srgbRed: 237.0/255.0, green: 227.0/255.0, blue: 251.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 47.0/255.0, blue: 88.0/255.0, alpha: 1)
    )

    /// Lavender Mid — Primary icons, charts, focus-adjacent strokes
    static let naraLavenderMid = NSColor.naraDynamic(
        name: "naraLavenderMid",
        light: NSColor(srgbRed: 111.0/255.0, green: 88.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 184.0/255.0, green: 166.0/255.0, blue: 236.0/255.0, alpha: 1)
    )

    /// Lavender Ink — Text on lavender fill
    static let naraLavenderInk = NSColor.naraDynamic(
        name: "naraLavenderInk",
        light: NSColor(srgbRed: 74.0/255.0, green: 54.0/255.0, blue: 128.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 232.0/255.0, green: 220.0/255.0, blue: 252.0/255.0, alpha: 1)
    )

    /// Lavender Solid — Primary buttons; use text.onAccent
    static let naraLavenderSolid = NSColor.naraDynamic(
        name: "naraLavenderSolid",
        light: NSColor(srgbRed: 111.0/255.0, green: 88.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 122.0/255.0, green: 102.0/255.0, blue: 187.0/255.0, alpha: 1)
    )

    /// Mint Fill — Mint tint backgrounds and badges
    static let naraMintFill = NSColor.naraDynamic(
        name: "naraMintFill",
        light: NSColor(srgbRed: 213.0/255.0, green: 243.0/255.0, blue: 230.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 26.0/255.0, green: 60.0/255.0, blue: 48.0/255.0, alpha: 1)
    )

    /// Mint Mid — Mint icons and chart series
    static let naraMintMid = NSColor.naraDynamic(
        name: "naraMintMid",
        light: NSColor(srgbRed: 28.0/255.0, green: 122.0/255.0, blue: 84.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 110.0/255.0, green: 217.0/255.0, blue: 168.0/255.0, alpha: 1)
    )

    /// Mint Ink — Text on mint fill
    static let naraMintInk = NSColor.naraDynamic(
        name: "naraMintInk",
        light: NSColor(srgbRed: 22.0/255.0, green: 92.0/255.0, blue: 62.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 200.0/255.0, green: 246.0/255.0, blue: 224.0/255.0, alpha: 1)
    )

    /// Mint Solid — Mint solid buttons; use text.onAccent
    static let naraMintSolid = NSColor.naraDynamic(
        name: "naraMintSolid",
        light: NSColor(srgbRed: 28.0/255.0, green: 129.0/255.0, blue: 86.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 38.0/255.0, green: 126.0/255.0, blue: 88.0/255.0, alpha: 1)
    )

    /// Peach Fill — Peach tint backgrounds and badges
    static let naraPeachFill = NSColor.naraDynamic(
        name: "naraPeachFill",
        light: NSColor(srgbRed: 255.0/255.0, green: 227.0/255.0, blue: 212.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 74.0/255.0, green: 44.0/255.0, blue: 32.0/255.0, alpha: 1)
    )

    /// Peach Mid — Peach icons and chart series
    static let naraPeachMid = NSColor.naraDynamic(
        name: "naraPeachMid",
        light: NSColor(srgbRed: 192.0/255.0, green: 86.0/255.0, blue: 40.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 240.0/255.0, green: 160.0/255.0, blue: 122.0/255.0, alpha: 1)
    )

    /// Peach Ink — Text on peach fill
    static let naraPeachInk = NSColor.naraDynamic(
        name: "naraPeachInk",
        light: NSColor(srgbRed: 138.0/255.0, green: 58.0/255.0, blue: 24.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 255.0/255.0, green: 216.0/255.0, blue: 200.0/255.0, alpha: 1)
    )

    /// Peach Solid — Peach solid buttons; use text.onAccent
    static let naraPeachSolid = NSColor.naraDynamic(
        name: "naraPeachSolid",
        light: NSColor(srgbRed: 184.0/255.0, green: 84.0/255.0, blue: 43.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 175.0/255.0, green: 87.0/255.0, blue: 48.0/255.0, alpha: 1)
    )

    /// Sky Fill — Sky tint backgrounds and badges
    static let naraSkyFill = NSColor.naraDynamic(
        name: "naraSkyFill",
        light: NSColor(srgbRed: 213.0/255.0, green: 234.0/255.0, blue: 248.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 28.0/255.0, green: 52.0/255.0, blue: 72.0/255.0, alpha: 1)
    )

    /// Sky Mid — Sky icons and chart series
    static let naraSkyMid = NSColor.naraDynamic(
        name: "naraSkyMid",
        light: NSColor(srgbRed: 47.0/255.0, green: 116.0/255.0, blue: 168.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 126.0/255.0, green: 184.0/255.0, blue: 224.0/255.0, alpha: 1)
    )

    /// Sky Ink — Text on sky fill
    static let naraSkyInk = NSColor.naraDynamic(
        name: "naraSkyInk",
        light: NSColor(srgbRed: 26.0/255.0, green: 82.0/255.0, blue: 120.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 208.0/255.0, green: 232.0/255.0, blue: 248.0/255.0, alpha: 1)
    )

    /// Sky Solid — Sky solid buttons; use text.onAccent
    static let naraSkySolid = NSColor.naraDynamic(
        name: "naraSkySolid",
        light: NSColor(srgbRed: 47.0/255.0, green: 116.0/255.0, blue: 168.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 52.0/255.0, green: 114.0/255.0, blue: 164.0/255.0, alpha: 1)
    )

    /// Butter Fill — Butter tint backgrounds and badges
    static let naraButterFill = NSColor.naraDynamic(
        name: "naraButterFill",
        light: NSColor(srgbRed: 251.0/255.0, green: 239.0/255.0, blue: 194.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 48.0/255.0, blue: 16.0/255.0, alpha: 1)
    )

    /// Butter Mid — Butter icons and chart series (deepened in light for contrast)
    static let naraButterMid = NSColor.naraDynamic(
        name: "naraButterMid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 16.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 232.0/255.0, green: 200.0/255.0, blue: 74.0/255.0, alpha: 1)
    )

    /// Butter Ink — Text on butter fill
    static let naraButterInk = NSColor.naraDynamic(
        name: "naraButterInk",
        light: NSColor(srgbRed: 106.0/255.0, green: 82.0/255.0, blue: 8.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 248.0/255.0, green: 235.0/255.0, blue: 176.0/255.0, alpha: 1)
    )

    /// Butter Solid — Butter solid buttons; use text.onAccent (not pale yellow)
    static let naraButterSolid = NSColor.naraDynamic(
        name: "naraButterSolid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 16.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 138.0/255.0, green: 111.0/255.0, blue: 18.0/255.0, alpha: 1)
    )

    /// Rose Fill — Rose tint backgrounds and badges
    static let naraRoseFill = NSColor.naraDynamic(
        name: "naraRoseFill",
        light: NSColor(srgbRed: 248.0/255.0, green: 220.0/255.0, blue: 228.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 74.0/255.0, green: 36.0/255.0, blue: 48.0/255.0, alpha: 1)
    )

    /// Rose Mid — Rose icons and chart series
    static let naraRoseMid = NSColor.naraDynamic(
        name: "naraRoseMid",
        light: NSColor(srgbRed: 184.0/255.0, green: 68.0/255.0, blue: 96.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 240.0/255.0, green: 144.0/255.0, blue: 168.0/255.0, alpha: 1)
    )

    /// Rose Ink — Text on rose fill
    static let naraRoseInk = NSColor.naraDynamic(
        name: "naraRoseInk",
        light: NSColor(srgbRed: 138.0/255.0, green: 46.0/255.0, blue: 72.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 248.0/255.0, green: 216.0/255.0, blue: 224.0/255.0, alpha: 1)
    )

    /// Rose Solid — Rose solid buttons; use text.onAccent
    static let naraRoseSolid = NSColor.naraDynamic(
        name: "naraRoseSolid",
        light: NSColor(srgbRed: 184.0/255.0, green: 68.0/255.0, blue: 96.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 180.0/255.0, green: 76.0/255.0, blue: 104.0/255.0, alpha: 1)
    )

    /// Good Fill — Online / healthy / quality-good chip background
    static let naraGoodFill = NSColor.naraDynamic(
        name: "naraGoodFill",
        light: NSColor(srgbRed: 210.0/255.0, green: 242.0/255.0, blue: 224.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 22.0/255.0, green: 58.0/255.0, blue: 44.0/255.0, alpha: 1)
    )

    /// Good Mid — Online icons, status dots, sparkline
    static let naraGoodMid = NSColor.naraDynamic(
        name: "naraGoodMid",
        light: NSColor(srgbRed: 24.0/255.0, green: 122.0/255.0, blue: 76.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 78.0/255.0, green: 207.0/255.0, blue: 138.0/255.0, alpha: 1)
    )

    /// Good Ink — Text on good fill
    static let naraGoodInk = NSColor.naraDynamic(
        name: "naraGoodInk",
        light: NSColor(srgbRed: 20.0/255.0, green: 92.0/255.0, blue: 58.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 192.0/255.0, green: 244.0/255.0, blue: 216.0/255.0, alpha: 1)
    )

    /// Good Solid — Online solid indicators; use text.onAccent
    static let naraGoodSolid = NSColor.naraDynamic(
        name: "naraGoodSolid",
        light: NSColor(srgbRed: 26.0/255.0, green: 122.0/255.0, blue: 76.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 26.0/255.0, green: 122.0/255.0, blue: 76.0/255.0, alpha: 1)
    )

    /// Warning Fill — Warning / questionable quality chip background
    static let naraWarningFill = NSColor.naraDynamic(
        name: "naraWarningFill",
        light: NSColor(srgbRed: 251.0/255.0, green: 235.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 48.0/255.0, blue: 16.0/255.0, alpha: 1)
    )

    /// Warning Mid — Warning icons and status dots
    static let naraWarningMid = NSColor.naraDynamic(
        name: "naraWarningMid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 8.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 232.0/255.0, green: 196.0/255.0, blue: 74.0/255.0, alpha: 1)
    )

    /// Warning Ink — Text on warning fill
    static let naraWarningInk = NSColor.naraDynamic(
        name: "naraWarningInk",
        light: NSColor(srgbRed: 106.0/255.0, green: 82.0/255.0, blue: 0.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 248.0/255.0, green: 235.0/255.0, blue: 176.0/255.0, alpha: 1)
    )

    /// Warning Solid — Warning solid indicators; use text.onAccent
    static let naraWarningSolid = NSColor.naraDynamic(
        name: "naraWarningSolid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 8.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 138.0/255.0, green: 111.0/255.0, blue: 15.0/255.0, alpha: 1)
    )

    /// Alarm Fill — Alarm / fault / trip chip background
    static let naraAlarmFill = NSColor.naraDynamic(
        name: "naraAlarmFill",
        light: NSColor(srgbRed: 248.0/255.0, green: 212.0/255.0, blue: 214.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 74.0/255.0, green: 28.0/255.0, blue: 32.0/255.0, alpha: 1)
    )

    /// Alarm Mid — Alarm icons and status dots — must stay unmistakable
    static let naraAlarmMid = NSColor.naraDynamic(
        name: "naraAlarmMid",
        light: NSColor(srgbRed: 192.0/255.0, green: 40.0/255.0, blue: 50.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 240.0/255.0, green: 112.0/255.0, blue: 120.0/255.0, alpha: 1)
    )

    /// Alarm Ink — Text on alarm fill
    static let naraAlarmInk = NSColor.naraDynamic(
        name: "naraAlarmInk",
        light: NSColor(srgbRed: 138.0/255.0, green: 24.0/255.0, blue: 32.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 248.0/255.0, green: 208.0/255.0, blue: 212.0/255.0, alpha: 1)
    )

    /// Alarm Solid — Alarm solid indicators; use text.onAccent
    static let naraAlarmSolid = NSColor.naraDynamic(
        name: "naraAlarmSolid",
        light: NSColor(srgbRed: 192.0/255.0, green: 40.0/255.0, blue: 50.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 208.0/255.0, green: 54.0/255.0, blue: 64.0/255.0, alpha: 1)
    )

    /// Offline Fill — Offline / stale / not-updating chip background
    static let naraOfflineFill = NSColor.naraDynamic(
        name: "naraOfflineFill",
        light: NSColor(srgbRed: 230.0/255.0, green: 226.0/255.0, blue: 238.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 42.0/255.0, green: 40.0/255.0, blue: 52.0/255.0, alpha: 1)
    )

    /// Offline Mid — Offline icons and status dots
    static let naraOfflineMid = NSColor.naraDynamic(
        name: "naraOfflineMid",
        light: NSColor(srgbRed: 90.0/255.0, green: 84.0/255.0, blue: 104.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 168.0/255.0, green: 162.0/255.0, blue: 182.0/255.0, alpha: 1)
    )

    /// Offline Ink — Text on offline fill
    static let naraOfflineInk = NSColor.naraDynamic(
        name: "naraOfflineInk",
        light: NSColor(srgbRed: 62.0/255.0, green: 58.0/255.0, blue: 76.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 224.0/255.0, green: 220.0/255.0, blue: 236.0/255.0, alpha: 1)
    )

    /// Offline Solid — Offline solid indicators; use text.onAccent
    static let naraOfflineSolid = NSColor.naraDynamic(
        name: "naraOfflineSolid",
        light: NSColor(srgbRed: 90.0/255.0, green: 84.0/255.0, blue: 104.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 110.0/255.0, green: 104.0/255.0, blue: 124.0/255.0, alpha: 1)
    )

    /// Invalid Fill — Quality-invalid / substituted / overflow chip background
    static let naraInvalidFill = NSColor.naraDynamic(
        name: "naraInvalidFill",
        light: NSColor(srgbRed: 232.0/255.0, green: 214.0/255.0, blue: 244.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 34.0/255.0, blue: 72.0/255.0, alpha: 1)
    )

    /// Invalid Mid — Invalid-quality icons and status dots
    static let naraInvalidMid = NSColor.naraDynamic(
        name: "naraInvalidMid",
        light: NSColor(srgbRed: 122.0/255.0, green: 58.0/255.0, blue: 154.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 200.0/255.0, green: 136.0/255.0, blue: 224.0/255.0, alpha: 1)
    )

    /// Invalid Ink — Text on invalid fill
    static let naraInvalidInk = NSColor.naraDynamic(
        name: "naraInvalidInk",
        light: NSColor(srgbRed: 92.0/255.0, green: 40.0/255.0, blue: 120.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 240.0/255.0, green: 216.0/255.0, blue: 248.0/255.0, alpha: 1)
    )

    /// Invalid Solid — Invalid solid indicators; use text.onAccent
    static let naraInvalidSolid = NSColor.naraDynamic(
        name: "naraInvalidSolid",
        light: NSColor(srgbRed: 122.0/255.0, green: 58.0/255.0, blue: 154.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 138.0/255.0, green: 76.0/255.0, blue: 170.0/255.0, alpha: 1)
    )

    /// Selected Fill — Selected table row or sidebar item background
    static let naraSelectedFill = NSColor.naraDynamic(
        name: "naraSelectedFill",
        light: NSColor(srgbRed: 230.0/255.0, green: 220.0/255.0, blue: 248.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 47.0/255.0, blue: 88.0/255.0, alpha: 1)
    )

    /// Selected Mid — Selection indicator bar and checkmarks
    static let naraSelectedMid = NSColor.naraDynamic(
        name: "naraSelectedMid",
        light: NSColor(srgbRed: 111.0/255.0, green: 88.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 184.0/255.0, green: 166.0/255.0, blue: 236.0/255.0, alpha: 1)
    )

    /// Selected Ink — Emphasized text on a selected row if not using text.primary
    static let naraSelectedInk = NSColor.naraDynamic(
        name: "naraSelectedInk",
        light: NSColor(srgbRed: 62.0/255.0, green: 42.0/255.0, blue: 112.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 232.0/255.0, green: 220.0/255.0, blue: 252.0/255.0, alpha: 1)
    )

    /// Selected Solid — Solid selection pip; use text.onAccent
    static let naraSelectedSolid = NSColor.naraDynamic(
        name: "naraSelectedSolid",
        light: NSColor(srgbRed: 111.0/255.0, green: 88.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 122.0/255.0, green: 102.0/255.0, blue: 187.0/255.0, alpha: 1)
    )

    /// GOOSE Fill — GOOSE event / dataset chip background
    static let naraGooseFill = NSColor.naraDynamic(
        name: "naraGooseFill",
        light: NSColor(srgbRed: 255.0/255.0, green: 224.0/255.0, blue: 210.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 74.0/255.0, green: 44.0/255.0, blue: 32.0/255.0, alpha: 1)
    )

    /// GOOSE Mid — GOOSE icons, map pins, timeline marks
    static let naraGooseMid = NSColor.naraDynamic(
        name: "naraGooseMid",
        light: NSColor(srgbRed: 192.0/255.0, green: 82.0/255.0, blue: 40.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 240.0/255.0, green: 138.0/255.0, blue: 98.0/255.0, alpha: 1)
    )

    /// GOOSE Ink — Text on GOOSE fill
    static let naraGooseInk = NSColor.naraDynamic(
        name: "naraGooseInk",
        light: NSColor(srgbRed: 138.0/255.0, green: 52.0/255.0, blue: 22.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 255.0/255.0, green: 216.0/255.0, blue: 200.0/255.0, alpha: 1)
    )

    /// GOOSE Solid — GOOSE solid badges; use text.onAccent
    static let naraGooseSolid = NSColor.naraDynamic(
        name: "naraGooseSolid",
        light: NSColor(srgbRed: 192.0/255.0, green: 82.0/255.0, blue: 40.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 187.0/255.0, green: 86.0/255.0, blue: 48.0/255.0, alpha: 1)
    )

    /// MMS Fill — MMS read/write / report-control chip background
    static let naraMmsFill = NSColor.naraDynamic(
        name: "naraMmsFill",
        light: NSColor(srgbRed: 210.0/255.0, green: 232.0/255.0, blue: 248.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 28.0/255.0, green: 52.0/255.0, blue: 72.0/255.0, alpha: 1)
    )

    /// MMS Mid — MMS icons and association marks
    static let naraMmsMid = NSColor.naraDynamic(
        name: "naraMmsMid",
        light: NSColor(srgbRed: 44.0/255.0, green: 111.0/255.0, blue: 160.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 126.0/255.0, green: 184.0/255.0, blue: 224.0/255.0, alpha: 1)
    )

    /// MMS Ink — Text on MMS fill
    static let naraMmsInk = NSColor.naraDynamic(
        name: "naraMmsInk",
        light: NSColor(srgbRed: 26.0/255.0, green: 82.0/255.0, blue: 120.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 208.0/255.0, green: 232.0/255.0, blue: 248.0/255.0, alpha: 1)
    )

    /// MMS Solid — MMS solid badges; use text.onAccent
    static let naraMmsSolid = NSColor.naraDynamic(
        name: "naraMmsSolid",
        light: NSColor(srgbRed: 44.0/255.0, green: 111.0/255.0, blue: 160.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 54.0/255.0, green: 118.0/255.0, blue: 169.0/255.0, alpha: 1)
    )

    /// Sampled Values Fill — Sampled Values stream chip background
    static let naraSvFill = NSColor.naraDynamic(
        name: "naraSvFill",
        light: NSColor(srgbRed: 207.0/255.0, green: 240.0/255.0, blue: 234.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 20.0/255.0, green: 56.0/255.0, blue: 50.0/255.0, alpha: 1)
    )

    /// Sampled Values Mid — SV icons and waveform marks (teal, distinct from status.good)
    static let naraSvMid = NSColor.naraDynamic(
        name: "naraSvMid",
        light: NSColor(srgbRed: 26.0/255.0, green: 122.0/255.0, blue: 112.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 94.0/255.0, green: 208.0/255.0, blue: 192.0/255.0, alpha: 1)
    )

    /// Sampled Values Ink — Text on SV fill
    static let naraSvInk = NSColor.naraDynamic(
        name: "naraSvInk",
        light: NSColor(srgbRed: 20.0/255.0, green: 96.0/255.0, blue: 88.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 200.0/255.0, green: 244.0/255.0, blue: 238.0/255.0, alpha: 1)
    )

    /// Sampled Values Solid — SV solid badges; use text.onAccent
    static let naraSvSolid = NSColor.naraDynamic(
        name: "naraSvSolid",
        light: NSColor(srgbRed: 26.0/255.0, green: 122.0/255.0, blue: 112.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 33.0/255.0, green: 126.0/255.0, blue: 115.0/255.0, alpha: 1)
    )

    /// Report Fill — Buffered / unbuffered report chip background
    static let naraReportFill = NSColor.naraDynamic(
        name: "naraReportFill",
        light: NSColor(srgbRed: 248.0/255.0, green: 235.0/255.0, blue: 184.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 58.0/255.0, green: 48.0/255.0, blue: 16.0/255.0, alpha: 1)
    )

    /// Report Mid — Report icons and log marks
    static let naraReportMid = NSColor.naraDynamic(
        name: "naraReportMid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 16.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 232.0/255.0, green: 196.0/255.0, blue: 74.0/255.0, alpha: 1)
    )

    /// Report Ink — Text on report fill
    static let naraReportInk = NSColor.naraDynamic(
        name: "naraReportInk",
        light: NSColor(srgbRed: 106.0/255.0, green: 82.0/255.0, blue: 8.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 248.0/255.0, green: 235.0/255.0, blue: 176.0/255.0, alpha: 1)
    )

    /// Report Solid — Report solid badges; use text.onAccent
    static let naraReportSolid = NSColor.naraDynamic(
        name: "naraReportSolid",
        light: NSColor(srgbRed: 138.0/255.0, green: 106.0/255.0, blue: 16.0/255.0, alpha: 1),
        dark: NSColor(srgbRed: 138.0/255.0, green: 111.0/255.0, blue: 15.0/255.0, alpha: 1)
    )

    fileprivate static func naraDynamic(name: String, light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: NSColor.Name(name)) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}

// MARK: - Semantic status

/// Industrial status used across all four apps.
public enum NaraStatus: String, CaseIterable, Identifiable, Sendable {
    case good
    case warning
    case alarm
    case offline
    case invalid
    case selected

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .good: return "Online"
        case .warning: return "Warning"
        case .alarm: return "Alarm"
        case .offline: return "Offline"
        case .invalid: return "Invalid"
        case .selected: return "Selected"
        }
    }

    public var fill: Color {
        switch self {
        case .good: return .naraGoodFill
        case .warning: return .naraWarningFill
        case .alarm: return .naraAlarmFill
        case .offline: return .naraOfflineFill
        case .invalid: return .naraInvalidFill
        case .selected: return .naraSelectedFill
        }
    }

    public var mid: Color {
        switch self {
        case .good: return .naraGoodMid
        case .warning: return .naraWarningMid
        case .alarm: return .naraAlarmMid
        case .offline: return .naraOfflineMid
        case .invalid: return .naraInvalidMid
        case .selected: return .naraSelectedMid
        }
    }

    public var ink: Color {
        switch self {
        case .good: return .naraGoodInk
        case .warning: return .naraWarningInk
        case .alarm: return .naraAlarmInk
        case .offline: return .naraOfflineInk
        case .invalid: return .naraInvalidInk
        case .selected: return .naraSelectedInk
        }
    }

    public var solid: Color {
        switch self {
        case .good: return .naraGoodSolid
        case .warning: return .naraWarningSolid
        case .alarm: return .naraAlarmSolid
        case .offline: return .naraOfflineSolid
        case .invalid: return .naraInvalidSolid
        case .selected: return .naraSelectedSolid
        }
    }
}

// MARK: - Protocol accents

/// Protocol path colors (IEC 61850 and companions).
public enum NaraProtocolKind: String, CaseIterable, Identifiable, Sendable {
    case goose
    case mms
    case sampledValues
    case report

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .goose: return "GOOSE"
        case .mms: return "MMS"
        case .sampledValues: return "SV"
        case .report: return "Report"
        }
    }

    public var fill: Color {
        switch self {
        case .goose: return .naraGooseFill
        case .mms: return .naraMmsFill
        case .sampledValues: return .naraSvFill
        case .report: return .naraReportFill
        }
    }

    public var mid: Color {
        switch self {
        case .goose: return .naraGooseMid
        case .mms: return .naraMmsMid
        case .sampledValues: return .naraSvMid
        case .report: return .naraReportMid
        }
    }

    public var ink: Color {
        switch self {
        case .goose: return .naraGooseInk
        case .mms: return .naraMmsInk
        case .sampledValues: return .naraSvInk
        case .report: return .naraReportInk
        }
    }

    public var solid: Color {
        switch self {
        case .goose: return .naraGooseSolid
        case .mms: return .naraMmsSolid
        case .sampledValues: return .naraSvSolid
        case .report: return .naraReportSolid
        }
    }
}

// MARK: - Brand accents

public enum NaraBrand: String, CaseIterable, Identifiable, Sendable {
    case lavender, mint, peach, sky, butter, rose

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .lavender: return "Lavender"
        case .mint: return "Mint"
        case .peach: return "Peach"
        case .sky: return "Sky"
        case .butter: return "Butter"
        case .rose: return "Rose"
        }
    }

    /// Short poetic name used in the palette docs.
    public var moniker: String {
        switch self {
        case .lavender: return "Lilac"
        case .mint: return "Seafoam"
        case .peach: return "Apricot"
        case .sky: return "Powder"
        case .butter: return "Custard"
        case .rose: return "Blush"
        }
    }

    public var fill: Color {
        switch self {
        case .lavender: return .naraLavenderFill
        case .mint: return .naraMintFill
        case .peach: return .naraPeachFill
        case .sky: return .naraSkyFill
        case .butter: return .naraButterFill
        case .rose: return .naraRoseFill
        }
    }

    public var mid: Color {
        switch self {
        case .lavender: return .naraLavenderMid
        case .mint: return .naraMintMid
        case .peach: return .naraPeachMid
        case .sky: return .naraSkyMid
        case .butter: return .naraButterMid
        case .rose: return .naraRoseMid
        }
    }

    public var ink: Color {
        switch self {
        case .lavender: return .naraLavenderInk
        case .mint: return .naraMintInk
        case .peach: return .naraPeachInk
        case .sky: return .naraSkyInk
        case .butter: return .naraButterInk
        case .rose: return .naraRoseInk
        }
    }

    public var solid: Color {
        switch self {
        case .lavender: return .naraLavenderSolid
        case .mint: return .naraMintSolid
        case .peach: return .naraPeachSolid
        case .sky: return .naraSkySolid
        case .butter: return .naraButterSolid
        case .rose: return .naraRoseSolid
        }
    }
}

// MARK: - Environment

private struct NaraThemeKey: EnvironmentKey {
    static let defaultValue = NaraTheme(isDark: false)
}

public extension EnvironmentValues {
    var naraTheme: NaraTheme {
        get { self[NaraThemeKey.self] }
        set { self[NaraThemeKey.self] = newValue }
    }
}

public extension View {
    /// Publishes a resolved `NaraTheme` from the current SwiftUI color scheme.
    func naraTheme(_ theme: NaraTheme? = nil) -> some View {
        modifier(NaraThemeModifier(override: theme))
    }
}

private struct NaraThemeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var override: NaraTheme?

    func body(content: Content) -> some View {
        content.environment(\.naraTheme, override ?? NaraTheme(isDark: colorScheme == .dark))
    }
}
