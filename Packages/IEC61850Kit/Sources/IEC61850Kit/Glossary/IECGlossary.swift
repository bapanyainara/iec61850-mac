// IECGlossary.swift — one-line explanations for FC, CDC, LN class, TrgOps,
// OptFlds and control models (FR-017, F-23). IEC identifiers stay
// untranslated (NFR-L10N-02); the sentence around them is English or
// Bahasa Indonesia.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation

public struct GlossaryEntry: Sendable, Hashable, Identifiable {
    public enum Category: String, Sendable, Hashable, CaseIterable {
        case functionalConstraint
        case cdc
        case logicalNode
        case triggerOption
        case optionalField
        case controlModel

        public var title: String {
            switch self {
            case .functionalConstraint: "Functional constraint"
            case .cdc: "Common data class"
            case .logicalNode: "Logical node"
            case .triggerOption: "Trigger option"
            case .optionalField: "Optional field"
            case .controlModel: "Control model"
            }
        }

        public var titleID: String {
            switch self {
            case .functionalConstraint: "Functional constraint"
            case .cdc: "Common data class"
            case .logicalNode: "Logical node"
            case .triggerOption: "Trigger option"
            case .optionalField: "Optional field"
            case .controlModel: "Model kontrol"
            }
        }
    }

    public var id: String
    public var category: Category
    /// Untranslated IEC term (NFR-L10N-02).
    public var term: String
    public var english: String
    public var indonesian: String

    public init(id: String, category: Category, term: String, english: String, indonesian: String) {
        self.id = id
        self.category = category
        self.term = term
        self.english = english
        self.indonesian = indonesian
    }

    public func summary(languageCode: String) -> String {
        languageCode == "id" ? indonesian : english
    }
}

public enum IECGlossary {
    public static func preferredLanguageCode(locale: Locale = .current) -> String {
        locale.language.languageCode?.identifier == "id" ? "id" : "en"
    }

    public static func functionalConstraint(_ fc: FunctionalConstraint) -> GlossaryEntry {
        GlossaryEntry(
            id: "fc.\(fc.rawValue)",
            category: .functionalConstraint,
            term: fc.rawValue,
            english: fc.explanation,
            indonesian: functionalConstraintID[fc] ?? fc.explanation
        )
    }

    public static func cdc(_ code: String) -> GlossaryEntry? {
        let key = code.uppercased()
        guard let text = cdcText[key] else { return nil }
        return GlossaryEntry(id: "cdc.\(key)", category: .cdc, term: key, english: text.en, indonesian: text.id)
    }

    public static func logicalNodeClass(_ code: String) -> GlossaryEntry? {
        let key = code.uppercased()
        guard let text = lnText[key] else { return nil }
        return GlossaryEntry(id: "ln.\(key)", category: .logicalNode, term: key, english: text.en, indonesian: text.id)
    }

    public static func triggerOption(code: String) -> GlossaryEntry? {
        entry(in: triggerText, idPrefix: "trg", category: .triggerOption, code: code)
    }

    public static func optionalField(code: String) -> GlossaryEntry? {
        entry(in: optText, idPrefix: "opt", category: .optionalField, code: code)
    }

    public static func controlModel(_ model: ControlModel) -> GlossaryEntry {
        let text = controlText[model] ?? (en: model.label, id: model.label)
        return GlossaryEntry(
            id: "ctl.\(model.shortLabel)",
            category: .controlModel,
            term: model.label,
            english: text.en,
            indonesian: text.id
        )
    }

    public static var allEntries: [GlossaryEntry] {
        var entries: [GlossaryEntry] = FunctionalConstraint.allCases.map(functionalConstraint)
        entries += cdcText.keys.sorted().compactMap { cdc($0) }
        entries += lnText.keys.sorted().compactMap { logicalNodeClass($0) }
        entries += triggerText.keys.sorted().compactMap { triggerOption(code: $0) }
        entries += optText.keys.sorted().compactMap { optionalField(code: $0) }
        entries += ControlModel.allCases.map(controlModel)
        return entries
    }

    private static func entry(
        in table: [String: (en: String, id: String)],
        idPrefix: String,
        category: GlossaryEntry.Category,
        code: String
    ) -> GlossaryEntry? {
        guard let text = table[code] else { return nil }
        return GlossaryEntry(id: "\(idPrefix).\(code)", category: category, term: code, english: text.en, indonesian: text.id)
    }

    private static let functionalConstraintID: [FunctionalConstraint: String] = [
        .st: "Status — informasi keadaan proses (posisi, indikasi)",
        .mx: "Measurands — nilai ukur analog",
        .sp: "Setpoint — nilai setpoint yang dapat ditulis klien",
        .sv: "Substitution — nilai pengganti bila nilai proses tidak valid",
        .cf: "Configuration — parameter konfigurasi perangkat",
        .dc: "Description — deskripsi yang dapat dibaca manusia",
        .sg: "Setting group — nilai setting yang sedang aktif",
        .se: "Setting group editable — nilai setting yang dapat diedit",
        .sr: "Service response — respons pelacakan layanan",
        .or: "Operate received — kontrol terakhir yang dioperasikan",
        .bl: "Blocking — perilaku blok dan kualitas objek",
        .ex: "Extended definition — nameplate dan atribut tambahan",
        .co: "Control — atribut layanan kontrol (Oper, SBO, SBOw, Cancel)",
        .us: "Unicast Sampled Values control",
        .ms: "Multicast Sampled Values control",
        .rp: "Unbuffered report control blocks (URCB)",
        .br: "Buffered report control blocks (BRCB)",
        .lg: "Log control blocks (LCB)",
        .go: "GOOSE control blocks (GoCB)",
    ]

    private static let cdcText: [String: (en: String, id: String)] = [
        "SPS": ("Single point status — a boolean process state", "Single point status — keadaan proses boolean"),
        "DPS": ("Double point status — intermediate, off, on, or bad", "Double point status — antara, off, on, atau bad"),
        "INS": ("Integer status — a process state as an integer", "Integer status — keadaan proses berupa integer"),
        "ENS": ("Enumerated status — a process state from an enumeration", "Enumerated status — keadaan proses dari enumerasi"),
        "ACT": ("Protection activation information", "Informasi aktivasi proteksi"),
        "ACD": ("Directional protection activation information", "Informasi aktivasi proteksi berarah"),
        "BCR": ("Binary counter reading", "Pembacaan pencacah biner"),
        "MV": ("Measured value — a magnitude, often with quality and time", "Measured value — besaran, biasanya dengan quality dan waktu"),
        "CMV": ("Complex measured value — magnitude and angle", "Complex measured value — magnitudo dan sudut"),
        "SAV": ("Sampled value — an instantaneous sample", "Sampled value — satu sampel sesaat"),
        "WYE": ("Phase-to-ground values for three phases, plus neutral", "Nilai fase ke tanah untuk tiga fase, plus netral"),
        "DEL": ("Phase-to-phase values for three phases", "Nilai antar-fase untuk tiga fase"),
        "SEQ": ("Sequence components — positive, negative, zero", "Komponen urutan — positif, negatif, nol"),
        "SPC": ("Controllable single point — boolean operate", "Controllable single point — operate boolean"),
        "DPC": ("Controllable double point — open/close operate", "Controllable double point — operate open/close"),
        "INC": ("Controllable integer status", "Integer status yang dapat dikontrol"),
        "ENC": ("Controllable enumerated status", "Enumerated status yang dapat dikontrol"),
        "BSC": ("Binary controlled step position", "Posisi langkah yang dikontrol biner"),
        "ISC": ("Integer controlled step position", "Posisi langkah yang dikontrol integer"),
        "APC": ("Controllable analogue process value", "Nilai proses analog yang dapat dikontrol"),
        "SPG": ("Single point setting", "Setting titik tunggal"),
        "ING": ("Integer setting", "Setting integer"),
        "ENG": ("Enumerated setting", "Setting enumerasi"),
        "ASG": ("Analogue setting", "Setting analog"),
        "ORG": ("Object reference setting", "Setting referensi objek"),
        "TSG": ("Time setting", "Setting waktu"),
        "DPL": ("Device name plate", "Nameplate perangkat"),
        "LPL": ("Logical node name plate", "Nameplate logical node"),
        "HMV": ("Harmonic value", "Nilai harmonik"),
        "HWYE": ("Harmonic phase-to-ground values", "Nilai harmonik fase ke tanah"),
        "HDEL": ("Harmonic phase-to-phase values", "Nilai harmonik antar-fase"),
    ]

    private static let lnText: [String: (en: String, id: String)] = [
        "LLN0": ("Logical node zero — common data for the logical device", "Logical node zero — data bersama untuk logical device"),
        "LPHD": ("Physical device information — nameplate and health of the IED", "Informasi perangkat fisik — nameplate dan health IED"),
        "XCBR": ("Circuit breaker", "Circuit breaker"),
        "XSWI": ("Circuit switch, disconnector or earthing switch", "Circuit switch, disconnector, atau earthing switch"),
        "CSWI": ("Switch controller — operates a breaker or switch", "Switch controller — mengoperasikan breaker atau switch"),
        "CILO": ("Interlocking", "Interlocking"),
        "CPOW": ("Point-on-wave switching", "Point-on-wave switching"),
        "MMXU": ("Measurement — currents, voltages, power", "Measurement — arus, tegangan, daya"),
        "MMTR": ("Metering — energy totals", "Metering — energi total"),
        "MSQI": ("Sequence and imbalance", "Urutan dan ketidakseimbangan"),
        "GGIO": ("Generic process I/O — indications and single controls", "Generic process I/O — indikasi dan kontrol tunggal"),
        "GAPC": ("Generic automatic process control", "Kontrol proses otomatis generik"),
        "PTOC": ("Time overcurrent protection", "Proteksi arus lebih waktu"),
        "PTOV": ("Overvoltage protection", "Proteksi tegangan lebih"),
        "PTUV": ("Undervoltage protection", "Proteksi tegangan kurang"),
        "PDIF": ("Differential protection", "Proteksi diferensial"),
        "PDIS": ("Distance protection", "Proteksi jarak"),
        "PTRC": ("Protection trip conditioning", "Pengondisi trip proteksi"),
        "RREC": ("Autoreclosing", "Autoreclosing"),
        "RBRF": ("Breaker failure protection", "Proteksi gagal breaker"),
        "RDRE": ("Disturbance recorder function", "Fungsi disturbance recorder"),
        "ATCC": ("Automatic tap changer controller", "Pengontrol tap changer otomatis"),
        "TVTR": ("Voltage transformer", "Voltage transformer"),
        "TCTR": ("Current transformer", "Current transformer"),
        "YPTR": ("Power transformer", "Power transformer"),
        "YLTC": ("Tap changer", "Tap changer"),
        "ZBAT": ("Battery", "Battery"),
        "ZINV": ("Inverter", "Inverter"),
        "CALH": ("Alarm handling", "Penanganan alarm"),
        "IHMI": ("Human machine interface", "Human machine interface"),
        "ITCI": ("Telecontrol interface", "Antarmuka telecontrol"),
    ]

    private static let triggerText: [String: (en: String, id: String)] = [
        "dchg": ("Data change — include the member when its value changes", "Data change — ikutkan anggota bila nilainya berubah"),
        "qchg": ("Quality change — include the member when quality changes", "Quality change — ikutkan anggota bila quality berubah"),
        "dupd": ("Data update — include the member when it is updated, even if the value is unchanged", "Data update — ikutkan anggota saat diperbarui, meski nilainya sama"),
        "period": ("Integrity period — send the dataset on the integrity interval", "Integrity period — kirim dataset pada interval integritas"),
        "GI": ("General interrogation — include the member in a GI response", "General interrogation — ikutkan anggota dalam respons GI"),
    ]

    private static let optText: [String: (en: String, id: String)] = [
        "seq-num": ("Sequence number of the report", "Nomor urut report"),
        "time-stamp": ("Timestamp of the report entry", "Timestamp entri report"),
        "reason": ("Reason for inclusion of each member (dchg, qchg, dupd, period, GI)", "Alasan penyertaan tiap anggota (dchg, qchg, dupd, period, GI)"),
        "data-set": ("Data set name in the report", "Nama data set di dalam report"),
        "data-ref": ("Data reference of each included member", "Referensi data tiap anggota yang disertakan"),
        "buf-ovfl": ("Buffer overflow flag (buffered reports)", "Tanda buffer overflow (buffered report)"),
        "entryID": ("Entry identifier, used to resume a buffered report", "Pengenal entri, untuk melanjutkan buffered report"),
        "conf-rev": ("Configuration revision of the control block", "Revisi konfigurasi control block"),
    ]

    private static let controlText: [ControlModel: (en: String, id: String)] = [
        .statusOnly: (
            "Status only — the object reports state and does not accept operate.",
            "Status only — objek melaporkan keadaan dan tidak menerima operate."
        ),
        .directNormal: (
            "Direct operate with normal security — one operate, no select and no command-termination report.",
            "Direct operate dengan normal security — satu operate, tanpa select dan tanpa report command-termination."
        ),
        .sboNormal: (
            "Select-before-operate with normal security — select, then operate. No command-termination report.",
            "Select-before-operate dengan normal security — select, lalu operate. Tanpa report command-termination."
        ),
        .directEnhanced: (
            "Direct operate with enhanced security — operate, then wait for command termination.",
            "Direct operate dengan enhanced security — operate, lalu tunggu command termination."
        ),
        .sboEnhanced: (
            "Select-before-operate with enhanced security — select with value, operate, then command termination.",
            "Select-before-operate dengan enhanced security — select with value, operate, lalu command termination."
        ),
    ]
}
