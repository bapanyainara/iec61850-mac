<?xml version="1.0" encoding="UTF-8"?>
<!--
  SPDX-License-Identifier: GPL-3.0-or-later
  Copyright (c) 2026 The Kujang IEC 61850 contributors

  Original demonstration SCL for Kujang IEC 61850. Fictional bay
  "DemoSub". Not copied from a vendor or from libiec61850.
-->
<SCL xmlns="http://www.iec.ch/61850/2003/SCL" version="2007" revision="B">
  <Header id="KujangDemoSCD" version="1" revision="A" toolID="Kujang" nameStructure="IEDName"/>
  <Substation name="DemoSub" desc="Fictional demonstration substation">
    <VoltageLevel name="VL150">
      <Voltage unit="V" multiplier="k">150</Voltage>
      <Bay name="Bay1">
        <ConductingEquipment name="QA1" type="CBR">
          <LNode iedName="DemoBayCtrl" ldInst="CTRL" prefix="" lnClass="XCBR" lnInst="1" lnType="XCBR_Kujang"/>
        </ConductingEquipment>
      </Bay>
    </VoltageLevel>
  </Substation>
  <Communication>
    <SubNetwork name="StationBus" type="8-MMS" desc="Station bus">
      <Text>Demonstration station bus</Text>
      <BitRate unit="b/s" multiplier="M">100</BitRate>
      <ConnectedAP iedName="DemoBayCtrl" apName="AP1">
        <Address>
          <P type="IP">192.0.2.11</P>
          <P type="IP-SUBNET">255.255.255.0</P>
          <P type="IP-GATEWAY">192.0.2.1</P>
          <P type="OSI-AP-Title">1,1,1,999,1</P>
          <P type="OSI-AE-Qualifier">12</P>
          <P type="OSI-PSEL">00000001</P>
          <P type="OSI-SSEL">0001</P>
          <P type="OSI-TSEL">0001</P>
          <P type="MMS-Port">102</P>
        </Address>
        <GSE ldInst="CTRL" cbName="gcbPos">
          <Address>
            <P type="MAC-Address">01-0C-CD-01-00-11</P>
            <P type="APPID">0011</P>
            <P type="VLAN-ID">010</P>
            <P type="VLAN-PRIORITY">4</P>
          </Address>
          <MinTime unit="s" multiplier="m">4</MinTime>
          <MaxTime unit="s" multiplier="m">2000</MaxTime>
        </GSE>
        <PhysConn type="Connection">
          <P type="Port">1-A</P>
          <P type="Type">FOC</P>
        </PhysConn>
      </ConnectedAP>
      <ConnectedAP iedName="DemoBayMeas" apName="AP1">
        <Address>
          <P type="IP">192.0.2.12</P>
          <P type="IP-SUBNET">255.255.255.0</P>
          <P type="IP-GATEWAY">192.0.2.1</P>
          <P type="MMS-Port">102</P>
        </Address>
        <SMV ldInst="MEAS" cbName="msvPhV">
          <Address>
            <P type="MAC-Address">01-0C-CD-04-00-11</P>
            <P type="APPID">4001</P>
            <P type="VLAN-ID">011</P>
            <P type="VLAN-PRIORITY">4</P>
          </Address>
        </SMV>
      </ConnectedAP>
    </SubNetwork>
  </Communication>
  <IED name="DemoBayCtrl" desc="Demonstration bay controller" type="Demo" manufacturer="Kujang" configVersion="0.2">
    <Services>
      <DynAssociation/>
      <GetDirectory/>
      <ReadWrite/>
      <GetCBValues/>
    </Services>
    <AccessPoint name="AP1">
      <Server>
        <Authentication/>
        <LDevice inst="CTRL" desc="Bay control">
          <LN0 lnClass="LLN0" inst="" lnType="LLN0_Kujang">
            <DataSet name="Positions" desc="Breaker position">
              <FCDA ldInst="CTRL" prefix="" lnClass="XCBR" lnInst="1" doName="Pos" daName="stVal" fc="ST"/>
            </DataSet>
            <ReportControl name="PosRpt" datSet="Positions" rptID="PosRpt" confRev="1" buffered="false" intgPd="5000">
              <TrgOps dchg="true" qchg="true" dupd="false" period="true" gi="true"/>
              <OptFields seqNum="true" timeStamp="true" dataSet="true" reasonCode="true" dataRef="true" entryID="false" configRef="true" bufOvfl="true"/>
              <RptEnabled max="1"/>
            </ReportControl>
            <GSEControl name="gcbPos" datSet="Positions" appID="pos" confRev="1" type="GOOSE"/>
            <DOI name="Mod">
              <DAI name="ctlModel"><Val>status-only</Val></DAI>
            </DOI>
          </LN0>
          <LN prefix="" lnClass="LPHD" inst="1" lnType="LPHD_Kujang"/>
          <LN prefix="" lnClass="XCBR" inst="1" lnType="XCBR_Kujang" desc="Bay 1 circuit breaker">
            <DOI name="Pos" desc="Breaker position">
              <DAI name="dU"><Val>Circuit breaker position</Val></DAI>
              <DAI name="ctlModel"><Val>sbo-with-enhanced-security</Val></DAI>
              
            </DOI>
          </LN>
          <LN prefix="" lnClass="CSWI" inst="1" lnType="CSWI_Kujang"/>
          <LN prefix="" lnClass="GGIO" inst="1" lnType="GGIO_Kujang">
            <DOI name="Ind1">
              <DAI name="dU"><Val>Bay 1 gas pressure alarm</Val></DAI>
            </DOI>
          </LN>
        </LDevice>
      </Server>
    </AccessPoint>
  </IED>
  <IED name="DemoBayMeas" desc="Demonstration measurement IED" type="Demo" manufacturer="Kujang" configVersion="0.2">
    <Services><GetDirectory/><ReadWrite/></Services>
    <AccessPoint name="AP1">
      <Server>
        <LDevice inst="MEAS" desc="Measurements">
          <LN0 lnClass="LLN0" inst="" lnType="LLN0_Kujang">
            <DataSet name="PhVSamples" desc="Phase voltage samples">
              <FCDA ldInst="MEAS" prefix="" lnClass="MMXU" lnInst="1" doName="PhV.phsA" fc="MX"/>
              <FCDA ldInst="MEAS" prefix="" lnClass="MMXU" lnInst="1" doName="TotW" daName="mag.f" fc="MX"/>
            </DataSet>
            <SampledValueControl name="msvPhV" datSet="PhVSamples" smvID="phv" smpRate="80" nofASDU="1" confRev="1" multicast="true"/>
          </LN0>
          <LN prefix="" lnClass="LPHD" inst="1" lnType="LPHD_Kujang"/>
          <LN prefix="" lnClass="MMXU" inst="1" lnType="MMXU_Kujang" desc="Bay 1 measurements">
            <DOI name="PhV"><DAI name="dU"><Val>Phase voltages</Val></DAI></DOI>
            <DOI name="TotW"><DAI name="dU"><Val>Total active power</Val></DAI></DOI>
          </LN>
          <LN prefix="" lnClass="TCTR" inst="1" lnType="TCTR_Kujang"/>
        </LDevice>
      </Server>
    </AccessPoint>
  </IED>
  <DataTypeTemplates>
    <LNodeType id="LLN0_Kujang" lnClass="LLN0">
      <DO name="Mod" type="INC_Mod"/>
      <DO name="Beh" type="INS_Beh"/>
      <DO name="Health" type="INS_Beh"/>
      <DO name="NamPlt" type="LPL_NamPlt"/>
    </LNodeType>
    <LNodeType id="LPHD_Kujang" lnClass="LPHD">
      <DO name="PhyNam" type="DPL_Phy"/>
      <DO name="PhyHealth" type="INS_Beh"/>
      <DO name="Proxy" type="SPS_Ind"/>
    </LNodeType>
    <LNodeType id="XCBR_Kujang" lnClass="XCBR" desc="Circuit breaker">
      <DO name="Beh" type="INS_Beh"/>
      <DO name="Pos" type="DPC_Pos"/>
      <DO name="Loc" type="SPS_Ind"/>
    </LNodeType>
    <LNodeType id="CSWI_Kujang" lnClass="CSWI">
      <DO name="Pos" type="DPC_Pos"/>
    </LNodeType>
    <LNodeType id="GGIO_Kujang" lnClass="GGIO">
      <DO name="Ind1" type="SPS_Ind"/>
    </LNodeType>
    <LNodeType id="MMXU_Kujang" lnClass="MMXU" desc="Measurement">
      <DO name="TotW" type="MV_W"/>
      <DO name="PhV" type="WYE_PhV"/>
    </LNodeType>
    <LNodeType id="TCTR_Kujang" lnClass="TCTR">
      <DO name="Amp" type="SAV_Amp"/>
    </LNodeType>
    <DOType id="INS_Beh" cdc="INS">
      <DA name="stVal" bType="INT32" fc="ST" dchg="true"/>
      <DA name="q" bType="Quality" fc="ST" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="ST"/>
    </DOType>
    <DOType id="INC_Mod" cdc="INC">
      <DA name="stVal" bType="INT32" fc="ST" dchg="true"/>
      <DA name="q" bType="Quality" fc="ST" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="ST"/>
      <DA name="ctlModel" bType="Enum" type="CtlModels" fc="CF"/>
    </DOType>
    <DOType id="SPS_Ind" cdc="SPS">
      <DA name="stVal" bType="BOOLEAN" fc="ST" dchg="true"/>
      <DA name="q" bType="Quality" fc="ST" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="ST"/>
      <DA name="dU" bType="VisString255" fc="DC"/>
    </DOType>
    <DOType id="DPC_Pos" cdc="DPC">
      <DA name="stVal" bType="Dbpos" fc="ST" dchg="true"/>
      <DA name="q" bType="Quality" fc="ST" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="ST"/>
      <DA name="ctlModel" bType="Enum" type="CtlModels" fc="CF"/>
      <DA name="dU" bType="VisString255" fc="DC"/>
    </DOType>
    <DOType id="LPL_NamPlt" cdc="LPL">
      <DA name="vendor" bType="VisString255" fc="DC"/>
      <DA name="swRev" bType="VisString255" fc="DC"/>
      <DA name="d" bType="VisString255" fc="DC"/>
      <DA name="configRev" bType="VisString255" fc="DC"/>
      <DA name="ldNs" bType="VisString255" fc="EX"/>
    </DOType>
    <DOType id="DPL_Phy" cdc="DPL">
      <DA name="vendor" bType="VisString255" fc="DC"/>
    </DOType>
    <DOType id="MV_W" cdc="MV">
      <DA name="mag" bType="Struct" type="AnalogueValue" fc="MX" dchg="true"/>
      <DA name="q" bType="Quality" fc="MX" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="MX"/>
      <DA name="dU" bType="VisString255" fc="DC"/>
    </DOType>
    <DOType id="CMV_Ph" cdc="CMV">
      <DA name="cVal" bType="Struct" type="Vector" fc="MX" dchg="true"/>
      <DA name="q" bType="Quality" fc="MX" qchg="true"/>
      <DA name="t" bType="Timestamp" fc="MX"/>
    </DOType>
    <DOType id="WYE_PhV" cdc="WYE">
      <SDO name="phsA" type="CMV_Ph"/>
      <SDO name="phsB" type="CMV_Ph"/>
      <SDO name="phsC" type="CMV_Ph"/>
    </DOType>
    <DOType id="SAV_Amp" cdc="SAV">
      <DA name="instMag" bType="Struct" type="AnalogueValue" fc="MX"/>
      <DA name="q" bType="Quality" fc="MX" qchg="true"/>
    </DOType>
    <DAType id="AnalogueValue">
      <BDA name="f" bType="FLOAT32"/>
    </DAType>
    <DAType id="Vector">
      <BDA name="mag" bType="Struct" type="AnalogueValue"/>
    </DAType>
    <EnumType id="CtlModels">
      <EnumVal ord="0">status-only</EnumVal>
      <EnumVal ord="1">direct-with-normal-security</EnumVal>
      <EnumVal ord="2">sbo-with-normal-security</EnumVal>
      <EnumVal ord="3">direct-with-enhanced-security</EnumVal>
      <EnumVal ord="4">sbo-with-enhanced-security</EnumVal>
    </EnumType>
  </DataTypeTemplates>
</SCL>
