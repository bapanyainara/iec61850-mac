// SCLTests.swift — SCL parser, structural validation, optional XSD,
// communication profile prefill, and session labels
// (TC-SCL-02 – TC-SCL-09, FR-090 – FR-096, NFR-PERF-08).
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 The Kujang IEC 61850 contributors

import Foundation
import Testing
import IEC61850Kit

@Suite("SCL parser and viewer model")
struct SCLTests {
    @Test("TC-SCL-02 bundled samples of every file kind parse cleanly")
    func bundledSamples() throws {
        let expected: [(String, SCLFileKind, Int, Int)] = [
            ("kujang-demo.icd", .icd, 1, 1),
            ("kujang-demo.cid", .cid, 1, 1),
            ("kujang-demo.iid", .iid, 1, 1),
            ("kujang-demo.scd", .scd, 2, 2),
            ("kujang-demo.ssd", .ssd, 0, 0),
        ]
        for (name, kind, ieds, devices) in expected {
            let url = try #require(Fixture.sample(name))
            let opened = SCLParser.open(contentsOf: url)
            let document = try #require(opened.document)
            #expect(document.fileKind == kind)
            #expect(document.ieds.count == ieds)
            #expect(document.logicalDeviceCount == devices)
            #expect(document.parseFindings.isEmpty, "\(name) XML findings: \(document.parseFindings.map(\.message))")
            #expect(document.errorCount == 0, "\(name) errors: \(document.findings.filter { $0.severity == .error }.map(\.message))")
            #expect(document.warningCount == 0, "\(name) warnings: \(document.findings.filter { $0.severity == .warning }.map(\.message))")
        }
    }

    @Test("TC-SCL-02 libiec61850 fixtures: element counts")
    func vendorFixtures() throws {
        // Counts are <LD>, <LN0>+<LN>, <DO>, <SDO>, <DA>, <BDA> in the file
        // (definitions). They are the oracle for FR-091 until genconfig .cfg
        // files are committed (TEST-PLAN §3.3).
        let rows: [(String, Int, Int, Int, Int, Int, Int)] = [
            ("Vendor/libiec61850/tools/model_generator/sampleModel.icd", 1, 6, 33, 0, 29, 1),
            ("Vendor/libiec61850/tools/model_generator/sampleModel_with_dataset.icd", 1, 6, 33, 0, 29, 1),
            ("Vendor/libiec61850/tools/model_generator/complexModel.icd", 3, 10, 56, 7, 33, 3),
            ("Vendor/libiec61850/tools/model_generator/simpleIO_direct_control_goose.scd", 1, 3, 23, 0, 44, 9),
            ("Vendor/libiec61850/examples/server_example_basic_io/simpleIO_direct_control.cid", 1, 3, 23, 0, 37, 9),
            ("Vendor/libiec61850/demos/beaglebone/beagle_demo.iid", 1, 7, 110, 0, 84, 28),
        ]
        for row in rows {
            let url = try #require(Fixture.repo(row.0), "missing \(row.0)")
            let document = try #require(SCLParser.open(contentsOf: url).document)
            #expect(document.parseFindings.isEmpty, "\(row.0)")
            #expect(document.logicalDeviceCount == row.1, "\(row.0)")
            #expect(document.logicalNodeCount == row.2, "\(row.0)")
            #expect(document.definedDataObjectCount == row.3, "\(row.0)")
            #expect(document.definedSubDataObjectCount == row.4, "\(row.0)")
            #expect(document.definedDataAttributeCount == row.5, "\(row.0)")
            #expect(document.definedBasicDataAttributeCount == row.6, "\(row.0)")
        }
    }

    @Test("TC-SCL-03 sampleModel_errors.icd reports the missing AccessPoint name with its line")
    func errorFixtureLineNumber() throws {
        let url = try #require(Fixture.repo("Vendor/libiec61850/tools/model_generator/sampleModel_errors.icd"))
        let document = try #require(SCLParser.open(contentsOf: url).document)
        let missing = document.structuralFindings.filter { $0.code == "missingAttribute" }
        #expect(missing.contains { $0.line == 20 && $0.message.contains("AccessPoint") })
        #expect(missing.allSatisfy { $0.line > 0 })
    }

    @Test("TC-SCL-04 negative rules: missing type, duplicate LN, dangling FCDA, missing dataset, missing address")
    func negativeRules() throws {
        let url = try #require(Fixture.named("negative-rules.icd"))
        let document = try #require(SCLParser.open(contentsOf: url).document)
        func has(_ code: String) -> Bool {
            document.structuralFindings.contains { $0.code == code && $0.line > 0 }
        }
        #expect(has("unresolvedType"))
        #expect(has("duplicateName"))
        #expect(has("danglingFCDA"))
        #expect(has("missingDataset"))
        #expect(has("missingCommunicationAddress"))
        let messages = document.structuralFindings.map(\.message).joined(separator: "\n")
        #expect(messages.contains("LLN0_MISSING"))
        #expect(messages.contains("MISSING_DOTYPE"))
        #expect(messages.contains("NoSuchDO"))
        #expect(messages.contains("MissingDS"))
        #expect(messages.contains("XCBR1"))
        #expect(messages.contains("gcb1"))
    }

    @Test("TC-SCL-05 XSD validation with a user-supplied schema file and folder")
    func xsdValidation() throws {
        let schema = try #require(Fixture.named("schema/mini-scl.xsd"))
        let valid = try #require(Fixture.named("schema/valid-mini.xml"))
        let invalid = try #require(Fixture.named("schema/invalid-mini.xml"))
        let folder = schema.deletingLastPathComponent()

        let passed = SCLSchemaValidator.validate(file: valid, schema: schema)
        let passedFolder = SCLSchemaValidator.validate(file: valid, schema: folder)
        let failed = SCLSchemaValidator.validate(file: invalid, schema: schema)
        if passed.toolAvailable {
            #expect(passed.passed)
            #expect(passed.findings.isEmpty)
            #expect(passedFolder.passed)
            #expect(!failed.passed)
            #expect(failed.findings.contains { $0.line == 2 && $0.code == "schemaInvalid" })
        } else {
            #expect(passed.findings.contains { $0.code == "schemaToolMissing" })
        }
    }

    @Test("TC-SCL-06 a 20 MB synthetic SCD parses within the NFR-PERF-08 ceiling")
    func largeFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kujang-large-\(UUID().uuidString).scd")
        defer { try? FileManager.default.removeItem(at: url) }
        try SyntheticSCD.write(to: url, minimumBytes: 20_000_000)
        let rawSize = try FileManager.default.attributesOfItem(atPath: url.path)[.size]
        let bytes = (rawSize as? NSNumber)?.int64Value ?? 0
        #expect(bytes >= 20_000_000)
        let clock = ContinuousClock()
        let started = clock.now
        let document = try #require(SCLParser.open(contentsOf: url).document)
        let elapsed = started.duration(to: clock.now)
        // NFR-PERF-08: ≤ 5 s on M1, ≤ 10 s on a 2019 Intel MacBook Pro.
        // CI shares the machine, so the assertion uses the published 10 s ceiling.
        #expect(elapsed < .seconds(10), "parse took \(elapsed)")
        #expect(document.logicalDeviceCount > 1_000)
        #expect(document.errorCount == 0)
    }

    @Test("TC-SCL-08 communication section of simpleIO and the bundled SCD")
    func communicationSection() throws {
        let vendor = try #require(Fixture.repo("Vendor/libiec61850/tools/model_generator/simpleIO_direct_control_goose.scd"))
        let simple = try #require(SCLParser.open(contentsOf: vendor).document)
        let gse = try #require(simple.communication.subNetworks.first?.connectedAPs.first?.gses.first)
        let address = try #require(simple.communication.subNetworks.first?.connectedAPs.first?.address)
        #expect(address.ip == "10.0.0.2")
        #expect(address.ipSubnet == "255.255.255.0")
        #expect(address.ipGateway == "10.0.0.1")
        #expect(gse.address.macAddress == "01-0c-cd-01-00-01")
        #expect(gse.address.appID == "1000")
        #expect(gse.address.vlanID == "111")
        #expect(gse.address.vlanPriority == "4")
        #expect(gse.minTime == nil)
        #expect(gse.maxTime == nil)

        let scdURL = try #require(Fixture.sample("kujang-demo.scd"))
        let scd = try #require(SCLParser.open(contentsOf: scdURL).document)
        let ctrl = try #require(scd.communication.subNetworks.first?.connectedAPs.first { $0.iedName == "DemoBayCtrl" })
        let goose = try #require(ctrl.gses.first)
        #expect(ctrl.address.ip == "192.0.2.11")
        #expect(ctrl.address.osiAPTitle == "1,1,1,999,1")
        #expect(goose.address.macAddress == "01-0C-CD-01-00-11")
        #expect(goose.address.appID == "0011")
        #expect(goose.address.vlanID == "010")
        #expect(goose.address.vlanPriority == "4")
        #expect(goose.minTime?.display == "4 ms")
        #expect(goose.maxTime?.display == "2000 ms")
        let meas = try #require(scd.communication.subNetworks.first?.connectedAPs.first { $0.iedName == "DemoBayMeas" })
        #expect(meas.smvs.first?.address.macAddress == "01-0C-CD-04-00-11")
        #expect(meas.smvs.first?.address.appID == "4001")
    }

    @Test("TC-SCL-09 Connect to this IED prefills host, port and ACSE selectors")
    func connectToIED() throws {
        let url = try #require(Fixture.sample("kujang-demo.scd"))
        let document = try #require(SCLParser.open(contentsOf: url).document)
        let ap = try #require(document.communication.subNetworks.first?.connectedAPs.first { $0.iedName == "DemoBayCtrl" })
        let profile = try #require(ap.makeConnectionProfile(subNetworkName: "StationBus"))
        #expect(profile.host == "192.0.2.11")
        #expect(profile.port == 102)
        #expect(profile.name.contains("DemoBayCtrl"))
        #expect(profile.acse?.remoteAPTitle == "1,1,1,999,1")
        #expect(profile.acse?.aeQualifier == 12)
        #expect(profile.acse?.presentationSelectorHex == "00000001")
        #expect(profile.acse?.sessionSelectorHex == "0001")
        #expect(profile.acse?.transportSelectorHex == "0001")
        #expect(profile.notes.contains("StationBus"))
        #expect(profile.password == nil)

        let meas = try #require(document.communication.subNetworks.first?.connectedAPs.first { $0.iedName == "DemoBayMeas" })
        #expect(meas.makeConnectionProfile(subNetworkName: "StationBus")?.host == "192.0.2.12")
    }

    @Test("TC-SCL-07 labels: CDC, dU, description and enumeration")
    func labels() throws {
        let url = try #require(Fixture.sample("kujang-demo.scd"))
        let document = try #require(SCLParser.open(contentsOf: url).document)
        let index = SCLLabelIndex(document: document)
        let position = try #require(index.annotation(for: "DemoBayCtrlCTRL/XCBR1.Pos"))
        #expect(position.cdc == "DPC")
        #expect(position.dU == "Circuit breaker position")
        let ln = try #require(index.annotation(for: "DemoBayCtrlCTRL/XCBR1"))
        #expect(ln.lnClass == "XCBR")
        #expect(ln.description == "Bay 1 circuit breaker")
        let ctl = try #require(index.annotation(for: "DemoBayCtrlCTRL/XCBR1.Pos.ctlModel"))
        #expect(ctl.enumeration?.map(\.text).contains("sbo-with-enhanced-security") == true)
        #expect(ctl.configuredValue == "sbo-with-enhanced-security")
        #expect(ctl.fc == "CF")
        let phase = try #require(index.annotation(for: "DemoBayMeasMEAS/MMXU1.PhV.phsA"))
        #expect(phase.cdc == "CMV")
        let power = try #require(index.annotation(for: "DemoBayMeasMEAS/MMXU1.TotW"))
        #expect(power.dU == "Total active power")
        #expect(power.cdc == "MV")

        let vendor = try #require(Fixture.repo("Vendor/libiec61850/tools/model_generator/simpleIO_direct_control_goose.scd"))
        let simple = try #require(SCLParser.open(contentsOf: vendor).document)
        let live = SCLLabelIndex(document: simple)
        let spc = try #require(live.annotation(for: "simpleIOGenericIO/GGIO1.SPCSO1"))
        #expect(spc.cdc == "SPC")
        let model = try #require(live.annotation(for: "simpleIOGenericIO/GGIO1.SPCSO1.ctlModel"))
        #expect(model.enumeration?.count == 5)
        #expect(model.configuredValue == "direct-with-normal-security")
    }

    @Test("FR-091 datasets, reports, DOI values and the outline")
    func structureDetails() throws {
        let url = try #require(Fixture.sample("kujang-demo.scd"))
        let document = try #require(SCLParser.open(contentsOf: url).document)
        #expect(document.header?.id == "KujangDemoSCD")
        #expect(document.substations.first?.name == "DemoSub")
        #expect(document.dataSetCount == 2)
        #expect(document.reportControlCount == 1)
        #expect(document.gseControlCount == 1)
        #expect(document.sampledValueControlCount == 1)
        let report = document.ieds[0].logicalDevices[0].logicalNodes[0].reportControls[0]
        #expect(report.buffered == false)
        #expect(report.trgOps?.dchg == true)
        #expect(report.trgOps?.gi == true)
        #expect(report.optFields?.timeStamp == true)
        #expect(report.rptEnabledMax == "1")
        let outline = SCLOutline.items(for: document)
        #expect(outline.contains { $0.kind == .header })
        #expect(outline.contains { $0.kind == .communication })
        #expect(outline.contains { $0.kind == .ied && $0.title == "DemoBayCtrl" })
        #expect(outline.contains { $0.kind == .templates })
        let services = document.ieds[0].services.map(\.name)
        #expect(services.contains("DynAssociation"))
        #expect(document.ieds[0].manufacturer == "Kujang")
    }

    @Test("FR-090 rejects a non-SCL root and records a broken XML line")
    func malformed() {
        let notSCL = SCLParser.parse(data: Data("<IED name=\"X\"/>".utf8))
        #expect(notSCL.parseFindings.contains { $0.code == "notSCL" && $0.line > 0 })
        let broken = SCLParser.parse(data: Data("<SCL><IED></SCL>".utf8))
        #expect(broken.parseFindings.contains { $0.code == "xml" && $0.line > 0 })
    }
}

@Suite("Glossary (FR-017)")
struct GlossaryTests {
    @Test("TC-BRW-08 FC=CO has an English and a Bahasa Indonesia explanation")
    func controlConstraintBothLanguages() {
        let entry = IECGlossary.functionalConstraint(.co)
        #expect(entry.summary(languageCode: "en").contains("Control"))
        #expect(entry.summary(languageCode: "id").contains("Control"))
        #expect(entry.summary(languageCode: "id").contains("kontrol"))
        #expect(entry.english != entry.indonesian)
        #expect(entry.term == "CO")
    }

    @Test("every FC, CDC sample, LN class, TrgOps, OptFlds and control model has both languages")
    func coverage() {
        for entry in IECGlossary.allEntries {
            #expect(!entry.english.isEmpty, "\(entry.id)")
            #expect(!entry.indonesian.isEmpty, "\(entry.id)")
            #expect(!entry.term.isEmpty, "\(entry.id)")
        }
        #expect(IECGlossary.cdc("SPS") != nil)
        #expect(IECGlossary.logicalNodeClass("XCBR")?.english.contains("Circuit breaker") == true)
        #expect(IECGlossary.triggerOption(code: "dchg") != nil)
        #expect(IECGlossary.optionalField(code: "entryID") != nil)
        #expect(IECGlossary.controlModel(.sboEnhanced).english.contains("Select-before-operate"))
        #expect(IECGlossary.cdc("NOT_A_CDC") == nil)
    }
}

private enum Fixture {
    static func repo(_ relative: String) -> URL? {
        let url = root().appendingPathComponent(relative)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func sample(_ name: String) -> URL? {
        repo("App/Resources/SampleSCL/\(name)")
    }

    static func named(_ relative: String) -> URL? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(relative)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func root() -> URL {
        var url = URL(fileURLWithPath: #filePath)
        let manager = FileManager.default
        while url.path != "/" {
            if manager.fileExists(atPath: url.appendingPathComponent(".gitmodules").path) {
                return url
            }
            url.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }
}

private enum SyntheticSCD {
    static func write(to url: URL, minimumBytes: Int) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let prefix = """
        <?xml version="1.0" encoding="UTF-8"?>
        <SCL xmlns="http://www.iec.ch/61850/2003/SCL">
          <Header id="KujangSynthetic"/>
          <IED name="Big">
            <AccessPoint name="AP1">
              <Server>

        """
        try handle.write(contentsOf: Data(prefix.utf8))
        var written = prefix.utf8.count
        var index = 0
        let device = "<LDevice inst=\"LD%@\"><LN0 lnClass=\"LLN0\" inst=\"\" lnType=\"LLN0_T\"/></LDevice>\n"
        while written < minimumBytes {
            var chunk = ""
            for _ in 0..<2_000 {
                chunk += String(format: device, String(format: "%07d", index))
                index += 1
            }
            let data = Data(chunk.utf8)
            try handle.write(contentsOf: data)
            written += data.count
        }
        let suffix = """
              </Server>
            </AccessPoint>
          </IED>
          <DataTypeTemplates>
            <LNodeType id="LLN0_T" lnClass="LLN0"/>
          </DataTypeTemplates>
        </SCL>
        """
        try handle.write(contentsOf: Data(suffix.utf8))
    }
}
