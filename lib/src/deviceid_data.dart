// Generated from the APRS device identification database,
// https://github.com/aprsorg/aprs-deviceid (commit 845e3f89, 2026-09-18), maintained by
// Hessu, OH7LZB, and licensed under CC BY-SA 2.0 (see THIRD-PARTY-NOTICES.md). Contact addresses
// are left out; nothing else is changed. Do not edit by hand.

import 'types.dart';

class DeviceEntry {
  final String? vendor;
  final String? model;
  final String? className;
  final String? os;
  final List<String>? features;
  const DeviceEntry({this.vendor, this.model, this.className, this.os, this.features});
  DeviceInfo toInfo() => DeviceInfo(
    vendor: vendor,
    model: model,
    className: className,
    os: os,
    features: features == null ? null : List<String>.of(features!),
  );
}

class DeviceClassInfo {
  final String className;
  final String shown;
  final String description;
  const DeviceClassInfo(this.className, this.shown, this.description);
}

const String deviceidSourceRepository = 'https://github.com/aprsorg/aprs-deviceid';
const String deviceidSourceCommit = '845e3f89d54402a9aa90e765e14c14b7e5710892';
const String deviceidSourceDate = '2026-09-18';

class TocallEntry {
  final String tocall;
  final DeviceEntry device;
  const TocallEntry(this.tocall, this.device);
}

class MicEEntry {
  final String suffix;
  final DeviceEntry device;
  const MicEEntry(this.suffix, this.device);
}

class MicELegacyEntry {
  final String prefix;
  final String? suffix;
  final DeviceEntry device;
  const MicELegacyEntry(this.prefix, this.suffix, this.device);
}

/// Destination (tocall) patterns: `?` one character, `*` anything, `n` a digit.
const List<TocallEntry> tocallEntries = [
  TocallEntry('AP1WWX', DeviceEntry(vendor: 'TAPR', model: 'T-238+', className: 'wx')),
  TocallEntry(
    'AP3VSS',
    DeviceEntry(vendor: 'Artur Schreiber, SP3VSS', model: 'Active APRS tracker', className: 'app', os: 'Android'),
  ),
  TocallEntry('AP4R??', DeviceEntry(vendor: 'Open Source', model: 'APRS4R', className: 'software')),
  TocallEntry('AP9BBL', DeviceEntry(vendor: 'BI9BBL', model: 'APRS Beacon Bot', className: 'daemon', os: 'Linux/Unix')),
  TocallEntry(
    'AP9UAG',
    DeviceEntry(vendor: 'Stefendy Handoko, YF9UAG', model: 'NusaAPRS', className: 'app', os: 'Android'),
  ),
  TocallEntry(
    'APAEP1',
    DeviceEntry(vendor: 'Paraguay Space Agency (AEP)', model: 'EIRUAPRSDIGIS&FV1', className: 'satellite'),
  ),
  TocallEntry('APAF??', DeviceEntry(model: 'AFilter')),
  TocallEntry('APAG??', DeviceEntry(model: 'AGate')),
  TocallEntry('APAGW', DeviceEntry(vendor: 'SV2AGW', model: 'AGWtracker', className: 'software', os: 'Windows')),
  TocallEntry('APAGW?', DeviceEntry(vendor: 'SV2AGW', model: 'AGWtracker', className: 'software', os: 'Windows')),
  TocallEntry('APAH??', DeviceEntry(model: 'AHub')),
  TocallEntry(
    'APAIOR',
    DeviceEntry(
      vendor: 'J. Angelo Racoma DU2XXR/N2RAC',
      model: 'APRSPH net bot based on Ioreth',
      className: 'service',
      os: 'Linux',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APALH*', DeviceEntry(vendor: 'Retevis')),
  TocallEntry('APALH1', DeviceEntry(vendor: 'Retevis', model: 'Ailunce H1', className: 'ht')),
  TocallEntry('APALHA', DeviceEntry(vendor: 'Retevis', model: 'Ailunce HA2', className: 'ht')),
  TocallEntry('APAM??', DeviceEntry(vendor: 'Altus Metrum', model: 'AltOS', className: 'tracker')),
  TocallEntry(
    'APANC?',
    DeviceEntry(
      vendor: 'John Rokicki, KC1VMZ',
      model: 'APRS Net Central',
      className: 'service',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APAND?', DeviceEntry(vendor: 'Open Source', model: 'APRSdroid', className: 'app', os: 'Android')),
  TocallEntry(
    'APAR??',
    DeviceEntry(vendor: 'Øyvind, LA7ECA', model: 'Arctic Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APAT16', DeviceEntry(vendor: 'AnyTone', model: 'AT-D168UV', className: 'ht')),
  TocallEntry('APAT51', DeviceEntry(vendor: 'AnyTone', model: 'AT-D578', className: 'rig')),
  TocallEntry('APAT81', DeviceEntry(vendor: 'AnyTone', model: 'AT-D878', className: 'ht')),
  TocallEntry('APAT89', DeviceEntry(vendor: 'AnyTone', model: 'AT-D890UV', className: 'ht')),
  TocallEntry('APAT??', DeviceEntry(vendor: 'AnyTone')),
  TocallEntry(
    'APATAR',
    DeviceEntry(vendor: 'TA7W/OH2UDS Baris Dinc, TA6AD Emre Keles', model: 'ATA-R APRS Digipeater', className: 'digi'),
  ),
  TocallEntry('APAVR9', DeviceEntry(vendor: 'NOR', model: 'AVRT9', className: 'ht')),
  TocallEntry('APAVT5', DeviceEntry(vendor: 'SainSonic', model: 'AP510', className: 'tracker')),
  TocallEntry('APAW??', DeviceEntry(vendor: 'SV2AGW', model: 'AGWPE', className: 'software', os: 'Windows')),
  TocallEntry('APAX??', DeviceEntry(model: 'AFilterX')),
  TocallEntry(
    'APB2MF',
    DeviceEntry(vendor: 'Mike, DL2MF', model: 'MF2APRS Radiosonde tracking tool', className: 'software', os: 'Windows'),
  ),
  TocallEntry(
    'APBCNF',
    DeviceEntry(vendor: 'Daniel Redetzke, M0LII', model: 'BEACONFIRE', className: 'software', os: 'Multiple'),
  ),
  TocallEntry('APBK??', DeviceEntry(vendor: 'PY5BK', model: 'Bravo Tracker', className: 'tracker')),
  TocallEntry('APBL??', DeviceEntry(vendor: 'BigRedBee', model: 'BeeLine GPS', className: 'tracker')),
  TocallEntry('APBM??', DeviceEntry(vendor: 'R3ABM', model: 'BrandMeister DMR')),
  TocallEntry(
    'APBOX0',
    DeviceEntry(vendor: 'SQ9MDD Ryszard Labus', model: 'APRSBox', className: 'daemon', os: 'Linux/Unix'),
  ),
  TocallEntry(
    'APBPQ?',
    DeviceEntry(vendor: 'John Wiseman, G8BPQ', model: 'BPQ32', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APBSD?', DeviceEntry(vendor: 'hambsd.org', model: 'HamBSD')),
  TocallEntry('APBT*', DeviceEntry(vendor: 'BTECH')),
  TocallEntry('APBT62', DeviceEntry(vendor: 'BTECH', model: 'DMR 6x2', className: 'ht')),
  TocallEntry('APBT72', DeviceEntry(vendor: 'BTECH', model: 'DA 7X2', className: 'ht')),
  TocallEntry('APBTUV', DeviceEntry(vendor: 'BTECH', model: 'UV-PRO', className: 'ht')),
  TocallEntry('APC???', DeviceEntry(vendor: 'Rob Wittner, KZ5RW', model: 'APRS/CE', className: 'app')),
  TocallEntry('APCDS0', DeviceEntry(vendor: 'ZS6LMG', model: 'cell tracker', className: 'tracker')),
  TocallEntry(
    'APCHP?',
    DeviceEntry(
      vendor: 'Chip Cuccio, W0CHP',
      model: 'Digital Voice & APRS Software',
      className: 'software',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry('APCLEY', DeviceEntry(vendor: 'ZS6EY', model: 'EYTraker', className: 'tracker')),
  TocallEntry('APCLEZ', DeviceEntry(vendor: 'ZS6EY', model: 'Telit EZ10 GSM application', className: 'tracker')),
  TocallEntry('APCLUB', DeviceEntry(model: 'Brazil APRS network')),
  TocallEntry('APCLWX', DeviceEntry(vendor: 'ZS6EY', model: 'EYWeather', className: 'wx')),
  TocallEntry(
    'APCMD?',
    DeviceEntry(vendor: 'James Rospopo, KE4CON', model: 'APRS Command', className: 'software', os: 'Multiple'),
  ),
  TocallEntry('APCN??', DeviceEntry(vendor: 'DG5OAW', model: 'carNET')),
  TocallEntry('APCSMS', DeviceEntry(vendor: 'USNA', model: 'Cosmos')),
  TocallEntry('APCSS', DeviceEntry(vendor: 'AMSAT', model: 'CubeSatSim CubeSat Simulator')),
  TocallEntry('APCTLK', DeviceEntry(vendor: 'Open Source', model: 'Codec2Talkie', className: 'app')),
  TocallEntry('APCWP8', DeviceEntry(vendor: 'GM7HHB', model: 'WinphoneAPRS', className: 'app')),
  TocallEntry('APD5T?', DeviceEntry(vendor: 'Geoffrey, F4FXL', model: 'Open Source DStarGateway', className: 'dstar')),
  TocallEntry('APDAGW', DeviceEntry(vendor: 'Diego Guevara, HJ3DAG', model: 'NodeJS APRS WX', className: 'wx')),
  TocallEntry(
    'APDDRW',
    DeviceEntry(
      vendor: 'Ralph, DD5RW',
      model: 'Dynamic Mobile Multi-Band Tracker & Bidirectional iGate',
      className: 'igate',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry('APDF??', DeviceEntry(model: 'Automatic DF units')),
  TocallEntry('APDG??', DeviceEntry(vendor: 'Jonathan, G4KLX', model: 'ircDDB Gateway', className: 'dstar')),
  TocallEntry('APDI??', DeviceEntry(vendor: 'Bela, HA5DI', model: 'DIXPRS', className: 'software')),
  TocallEntry(
    'APDMPS',
    DeviceEntry(vendor: 'Douglas Pervine', model: 'DMP APRS Simulator', className: 'software', os: 'Linux/Unix'),
  ),
  TocallEntry('APDNO?', DeviceEntry(vendor: 'DO3SWW', model: 'APRSduino', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APDP25',
    DeviceEntry(vendor: 'vk44.net', model: 'Project 25 (P25)', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APDPRS', DeviceEntry(vendor: 'unknown', model: 'D-Star APDPRS', className: 'dstar')),
  TocallEntry('APDR??', DeviceEntry(vendor: 'Open Source', model: 'APRSdroid', className: 'app', os: 'Android')),
  TocallEntry('APDS??', DeviceEntry(vendor: 'SP9UOB', model: 'dsDIGI', os: 'embedded')),
  TocallEntry('APDST?', DeviceEntry(vendor: 'SP9UOB', model: 'dsTracker', os: 'embedded')),
  TocallEntry('APDT??', DeviceEntry(vendor: 'unknown', model: 'APRStouch Tone (DTMF)')),
  TocallEntry('APDU??', DeviceEntry(vendor: 'JA7UDE', model: 'U2APRS', className: 'app', os: 'Android')),
  TocallEntry('APDV??', DeviceEntry(vendor: 'OE6PLD', model: 'SSTV with APRS', className: 'software')),
  TocallEntry('APDW??', DeviceEntry(vendor: 'WB2OSZ', model: 'DireWolf')),
  TocallEntry('APDnnn', DeviceEntry(vendor: 'Open Source', model: 'aprsd', className: 'software', os: 'Linux/Unix')),
  TocallEntry(
    'APE2A?',
    DeviceEntry(vendor: 'NoseyNick, VA3NNW', model: 'Email-2-APRS gateway', className: 'software', os: 'Linux/Unix'),
  ),
  TocallEntry('APE32I', DeviceEntry(vendor: 'Hiperion', model: 'esp32idf_APRS', className: 'igate', os: 'embedded')),
  TocallEntry('APE???', DeviceEntry(model: 'Telemetry devices')),
  TocallEntry(
    'APECAN',
    DeviceEntry(vendor: 'KT5TK/DL7AD', model: 'Pecan Pico APRS Balloon Tracker', className: 'tracker'),
  ),
  TocallEntry(
    'APECWB',
    DeviceEntry(
      vendor: 'Tomas Voboril, KC0EQQ',
      model: 'ecowitt-to-aprs-bridge',
      className: 'daemon',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry('APELK?', DeviceEntry(vendor: 'WB8ELK', model: 'Balloon tracker', className: 'tracker')),
  TocallEntry(
    'APEML?',
    DeviceEntry(vendor: 'Leszek, SP9MLI', model: 'SP9MLI for WX, Telemetry', className: 'software'),
  ),
  TocallEntry(
    'APEP??',
    DeviceEntry(vendor: 'Patrick EGLOFF, TK5EP', model: 'LoRa WX station', className: 'wx', os: 'embedded'),
  ),
  TocallEntry('APERHX', DeviceEntry(vendor: 'Damian, SQ9RHX', model: 'WX, Telemetry Scripts', className: 'software')),
  TocallEntry(
    'APERRB',
    DeviceEntry(vendor: 'KG5JNC', model: 'APRS Backend for Errbot', className: 'service', features: ['messaging']),
  ),
  TocallEntry('APERS?', DeviceEntry(vendor: 'Jason, KG7YKZ', model: 'Runner tracking', className: 'tracker')),
  TocallEntry('APERXQ', DeviceEntry(vendor: 'PE1RXQ', model: 'PE1RXQ APRS Tracker', className: 'tracker')),
  TocallEntry('APESP1', DeviceEntry(vendor: 'LY3PH', model: 'APRS-ESP', os: 'embedded')),
  TocallEntry('APESPG', DeviceEntry(vendor: 'OH2TH', model: 'ESP SmartBeacon APRS-IS Client', os: 'embedded')),
  TocallEntry('APESPW', DeviceEntry(vendor: 'OH2TH', model: 'ESP Weather Station APRS-IS Client', os: 'embedded')),
  TocallEntry(
    'APETBT',
    DeviceEntry(vendor: 'PD7R', model: 'TBTracker Balloon Telemetry Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APFG??', DeviceEntry(vendor: 'KP4DJT', model: 'Flood Gage', className: 'software')),
  TocallEntry('APFI??', DeviceEntry(vendor: 'aprs.fi', className: 'app')),
  TocallEntry('APFIAN', DeviceEntry(vendor: 'aprs.fi', model: 'Android app', className: 'app', os: 'Android')),
  TocallEntry('APFII?', DeviceEntry(vendor: 'aprs.fi', model: 'iPhone/iPad app', className: 'app', os: 'ios')),
  TocallEntry(
    'APFLIP',
    DeviceEntry(vendor: 'LU3ARN', model: '818 APRS Transceiver', className: 'gadget', os: 'embedded'),
  ),
  TocallEntry(
    'APFLPZ',
    DeviceEntry(vendor: 'YO3GND', model: 'Flipper Zero standalone beacon', className: 'gadget', os: 'embedded'),
  ),
  TocallEntry(
    'APFMN?',
    DeviceEntry(vendor: 'Thomas Beiderwieden, DL3EL', model: 'FM-Funknetz HS Dashboard', className: 'service'),
  ),
  TocallEntry(
    'APFMO?',
    DeviceEntry(vendor: 'BG5ESN', model: 'FMO (NFM Over Internet)', className: 'gadget', os: 'embedded'),
  ),
  TocallEntry(
    'APFSYC',
    DeviceEntry(vendor: 'David McKenzie, K1FSY', model: 'FSY Packet Console', className: 'software'),
  ),
  TocallEntry('APGBLN', DeviceEntry(vendor: 'NW5W', model: 'GoBalloon', className: 'tracker')),
  TocallEntry('APGDT?', DeviceEntry(vendor: 'VK4FAST', model: 'Graphic Data Terminal')),
  TocallEntry('APGKEY', DeviceEntry(vendor: 'Mohammad Zaki, 9W2KEY', model: '9W2KEY iGate', className: 'igate')),
  TocallEntry('APGLDG', DeviceEntry(vendor: 'AI7BQ', model: 'GoldenGate AREDN MeshChat gateway', className: 'service')),
  TocallEntry('APGO??', DeviceEntry(vendor: 'AA3NJ', model: 'APRS-Go', className: 'app')),
  TocallEntry(
    'APGRW?',
    DeviceEntry(vendor: 'Chris Snell, NW5W', model: 'NW5W Graywolf', className: 'software', os: 'Multiple'),
  ),
  TocallEntry(
    'APHAX?',
    DeviceEntry(vendor: 'PY2UEP', model: 'SM2APRS SondeMonitor', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APHBL?', DeviceEntry(vendor: 'KF7EEL', model: 'HBLink D-APRS Gateway', className: 'software')),
  TocallEntry('APHH?', DeviceEntry(vendor: 'Steven D. Bragg, KA9MVA', model: 'HamHud', className: 'tracker')),
  TocallEntry('APHK??', DeviceEntry(vendor: 'LA1BR', model: 'Digipeater/tracker')),
  TocallEntry('APHMEY', DeviceEntry(vendor: 'Tapio Heiskanen, OH2TH', model: 'APRS-IS Client for Athom Homey')),
  TocallEntry('APHPIA', DeviceEntry(vendor: 'HP3ICC', model: 'Arduino APRS')),
  TocallEntry('APHPIB', DeviceEntry(vendor: 'HP3ICC', model: 'Python APRS Beacon')),
  TocallEntry('APHPIW', DeviceEntry(vendor: 'HP3ICC', model: 'Python APRS WX')),
  TocallEntry('APHRM?', DeviceEntry(vendor: 'Giovanni, IW1CGW', model: 'Meteo', className: 'wx')),
  TocallEntry('APHRT?', DeviceEntry(vendor: 'Giovanni, IW1CGW', model: 'Telemetry')),
  TocallEntry('APHT??', DeviceEntry(vendor: 'IU0AAC', model: 'HMTracker', className: 'tracker')),
  TocallEntry('APHW??', DeviceEntry(vendor: 'HamWAN')),
  TocallEntry('API282', DeviceEntry(vendor: 'Icom', model: 'IC-2820', className: 'dstar')),
  TocallEntry('API31', DeviceEntry(vendor: 'Icom', model: 'IC-31', className: 'dstar')),
  TocallEntry('API410', DeviceEntry(vendor: 'Icom', model: 'IC-4100', className: 'dstar')),
  TocallEntry('API51', DeviceEntry(vendor: 'Icom', model: 'IC-51', className: 'dstar')),
  TocallEntry('API510', DeviceEntry(vendor: 'Icom', model: 'IC-5100', className: 'dstar')),
  TocallEntry('API710', DeviceEntry(vendor: 'Icom', model: 'IC-7100', className: 'dstar')),
  TocallEntry('API80', DeviceEntry(vendor: 'Icom', model: 'IC-80', className: 'dstar')),
  TocallEntry('API880', DeviceEntry(vendor: 'Icom', model: 'IC-880', className: 'dstar')),
  TocallEntry('API910', DeviceEntry(vendor: 'Icom', model: 'IC-9100', className: 'dstar')),
  TocallEntry('API92', DeviceEntry(vendor: 'Icom', model: 'IC-92', className: 'dstar')),
  TocallEntry('API970', DeviceEntry(vendor: 'Icom', model: 'IC-9700', className: 'dstar')),
  TocallEntry('API???', DeviceEntry(vendor: 'Icom', model: 'unknown', className: 'dstar')),
  TocallEntry('APIC??', DeviceEntry(vendor: 'HA9MCQ', model: 'PICiGATE')),
  TocallEntry('APIE??', DeviceEntry(vendor: 'W7KMV', model: 'PiAPRS')),
  TocallEntry('APIN??', DeviceEntry(vendor: 'AB0WV', model: 'PinPoint')),
  TocallEntry(
    'APIZCI',
    DeviceEntry(
      vendor: 'TA7W/OH2UDS Baris Dinc, TA6AD Emre Keles',
      model: 'hymTR IZCI Tracker',
      className: 'tracker',
      os: 'embedded',
    ),
  ),
  TocallEntry('APJ8??', DeviceEntry(vendor: 'KN4CRD', model: 'JS8Call', className: 'software')),
  TocallEntry('APJA??', DeviceEntry(vendor: 'K4HG & AE5PL', model: 'JavAPRS')),
  TocallEntry('APJE??', DeviceEntry(vendor: 'Gregg Wonderly, W5GGW', model: 'JeAPRS')),
  TocallEntry('APJI??', DeviceEntry(vendor: 'Peter Loveall, AE5PL', model: 'jAPRSIgate', className: 'software')),
  TocallEntry('APJID2', DeviceEntry(vendor: 'Peter Loveall, AE5PL', model: 'D-Star APJID2', className: 'dstar')),
  TocallEntry('APJS??', DeviceEntry(vendor: 'Peter Loveall, AE5PL', model: 'javAPRSSrvr')),
  TocallEntry('APJY??', DeviceEntry(vendor: 'KA2DDO', model: 'YAAC', className: 'software')),
  TocallEntry('APK003', DeviceEntry(vendor: 'Kenwood', model: 'TH-D72', className: 'ht')),
  TocallEntry('APK004', DeviceEntry(vendor: 'Kenwood', model: 'TH-D74', className: 'ht')),
  TocallEntry('APK005', DeviceEntry(vendor: 'Kenwood', model: 'TH-D75', className: 'ht')),
  TocallEntry('APK0??', DeviceEntry(vendor: 'Kenwood', model: 'TH-D7', className: 'ht')),
  TocallEntry('APK1??', DeviceEntry(vendor: 'Kenwood', model: 'TM-D700', className: 'rig')),
  TocallEntry(
    'APKDXn',
    DeviceEntry(vendor: 'KelateDX, 9M2D', model: 'LAHKHUANO APRS', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APKEYn', DeviceEntry(vendor: '9W2KEY', model: 'ESP8266 APRS', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APKHTW',
    DeviceEntry(vendor: 'Kip, W3SN', model: 'Tempest Weather Bridge', className: 'wx', os: 'embedded'),
  ),
  TocallEntry('APKJH?', DeviceEntry(vendor: 'VA3KJH', model: 'TD-H9 BLE KISS', className: 'app', os: 'Android')),
  TocallEntry('APKRAM', DeviceEntry(vendor: 'kramstuff.com', model: 'Ham Tracker', className: 'app', os: 'ios')),
  TocallEntry(
    'APKTY1',
    DeviceEntry(vendor: 'Kirby Frugia, W7TTY', model: 'KISSTTY', className: 'software', os: 'Multiple'),
  ),
  TocallEntry(
    'APKVPA',
    DeviceEntry(
      vendor: 'kv4p HT open source project',
      model: 'kv4p HT (Android)',
      className: 'app',
      os: 'Android',
      features: ['item-in-msg'],
    ),
  ),
  TocallEntry(
    'APKVPI',
    DeviceEntry(
      vendor: 'kv4p HT open source project',
      model: 'kv4p HT (iOS)',
      className: 'app',
      os: 'iOS',
      features: ['item-in-msg'],
    ),
  ),
  TocallEntry('APLC??', DeviceEntry(vendor: 'DL3DCW', model: 'APRScube')),
  TocallEntry(
    'APLDAG',
    DeviceEntry(
      vendor: 'Inigo, EA2CQ',
      model: 'DAGA LoRa/APRS SOTA spotting',
      className: 'service',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APLDG?', DeviceEntry(vendor: 'Eddie, 9W2LWK', model: 'LoRAIGate', className: 'igate', os: 'embedded')),
  TocallEntry(
    'APLDH?',
    DeviceEntry(vendor: 'Eddie, 9W2LWK', model: 'LoraTracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APLDI?', DeviceEntry(vendor: 'David, OK2DDS', model: 'LoRa IGate/Digipeater', className: 'digi')),
  TocallEntry(
    'APLDL1',
    DeviceEntry(
      vendor: 'ORARI Lokal KTS, Handiko Gesang, YB1SDL',
      model: 'LoRa Digipeater',
      className: 'digi',
      os: 'embedded',
    ),
  ),
  TocallEntry('APLDM?', DeviceEntry(vendor: 'David, OK2DDS', model: 'LoRa Meteostation', className: 'wx')),
  TocallEntry('APLER?', DeviceEntry(vendor: 'Ercan, TA3OER', model: 'TROY LoRa Tracker/iGate', os: 'embedded')),
  TocallEntry('APLETK', DeviceEntry(vendor: 'DL5TKL', model: 'T-Echo', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APLFG?',
    DeviceEntry(vendor: 'Gabor, HG3FUG', model: 'LoRa WX station', className: 'wx', os: 'embedded'),
  ),
  TocallEntry(
    'APLFL?',
    DeviceEntry(vendor: 'Damian, SQ2CPA', model: 'LoRa/APRS Balloon', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APLFM?', DeviceEntry(vendor: 'DO1MA', model: 'FemtoAPRS', className: 'tracker', os: 'embedded')),
  TocallEntry('APLG??', DeviceEntry(vendor: 'OE5BPA', model: 'LoRa Gateway/Digipeater', className: 'digi')),
  TocallEntry(
    'APLHB9',
    DeviceEntry(vendor: 'SWISS-ARTG', model: 'LoRa iGate RPI', className: 'igate', os: 'Linux/Unix'),
  ),
  TocallEntry(
    'APLHI?',
    DeviceEntry(vendor: 'Giovanni, IW1CGW', model: 'LoRa IGate/Digipeater/Telemetry', className: 'digi'),
  ),
  TocallEntry('APLHM?', DeviceEntry(vendor: 'Giovanni, IW1CGW', model: 'LoRa Meteostation', className: 'wx')),
  TocallEntry('APLHT1', DeviceEntry(vendor: 'HA8LHT', model: 'LoRa Gateway', className: 'igate', os: 'embedded')),
  TocallEntry('APLHT2', DeviceEntry(vendor: 'HA8LHT', model: 'LoRa Tracker', className: 'tracker', os: 'embedded')),
  TocallEntry('APLIF?', DeviceEntry(vendor: 'TA5Y', model: 'TIF LORA APRS I-GATE', className: 'igate')),
  TocallEntry('APLIG?', DeviceEntry(vendor: 'TA2MUN/TA9OHC', model: 'LightAPRS Tracker', className: 'tracker')),
  TocallEntry('APLLO?', DeviceEntry(vendor: 'HB4LO', model: 'HAB BOT', className: 'tracker')),
  TocallEntry(
    'APLLT?',
    DeviceEntry(
      vendor: 'George K. Scott, K6GKS (Technology Integrators)',
      model: 'LoRa Tracker',
      className: 'tracker',
      os: 'embedded',
    ),
  ),
  TocallEntry('APLM??', DeviceEntry(vendor: 'WA0TQG', className: 'software')),
  TocallEntry('APLO??', DeviceEntry(vendor: 'SQ9MDD', model: 'LoRa KISS TNC/Tracker', className: 'tracker')),
  TocallEntry('APLP0?', DeviceEntry(vendor: 'SQ9P', model: 'fajne digi', className: 'digi', os: 'embedded')),
  TocallEntry(
    'APLP1?',
    DeviceEntry(vendor: 'SQ9P', model: 'LORA/FSK/AFSK fajny tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APLPS?', DeviceEntry(vendor: 'Jose, XE3JAC', model: 'ESP-32 LoRa', os: 'embedded')),
  TocallEntry('APLRF?', DeviceEntry(vendor: 'Damian, SQ2CPA', model: 'LoRa APRS', os: 'embedded')),
  TocallEntry(
    'APLRG?',
    DeviceEntry(vendor: 'Ricardo, CA2RXU', model: 'ESP32 LoRa iGate', className: 'igate', os: 'embedded'),
  ),
  TocallEntry(
    'APLRM?',
    DeviceEntry(vendor: 'Railab Srl, IU2TZK', model: 'Railab LoRa board', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry(
    'APLRS?',
    DeviceEntry(vendor: 'Railab Srl, IU2TZK', model: 'Railab LoRa board', className: 'igate', os: 'embedded'),
  ),
  TocallEntry(
    'APLRT?',
    DeviceEntry(vendor: 'Ricardo, CA2RXU', model: 'ESP32 LoRa Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APLS??', DeviceEntry(vendor: 'SARIMESH', model: 'SARIMESH', className: 'software')),
  TocallEntry('APLT??', DeviceEntry(vendor: 'OE5BPA', model: 'LoRa Tracker', className: 'tracker')),
  TocallEntry(
    'APLU0?',
    DeviceEntry(vendor: 'SP9UP', model: 'ESP32/SX12xx LoRa iGate / Digi', className: 'digi', os: 'embedded'),
  ),
  TocallEntry(
    'APLU1?',
    DeviceEntry(vendor: 'SP9UP', model: 'ESP32/SX12xx LoRa Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APLUL?', DeviceEntry(vendor: 'Alex YO2LDK')),
  TocallEntry(
    'APLULD',
    DeviceEntry(vendor: 'Alex YO2LDK', model: 'ESP32S3 UltimateLoRa iGate+Digi', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry(
    'APLULT',
    DeviceEntry(vendor: 'Alex YO2LDK', model: 'ESP32S3 UltimateLoRa Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry(
    'APLXY1',
    DeviceEntry(vendor: '2E0LXY', model: '2E0LXY LoRa APRS iGate', className: 'igate', os: 'embedded'),
  ),
  TocallEntry('APLZA?', DeviceEntry(vendor: 'Huang Xuewu, BD5HTY', model: 'LoRa', os: 'embedded')),
  TocallEntry('APLZX?', DeviceEntry(vendor: 'N1AF', model: 'LoRa-APRS', os: 'embedded')),
  TocallEntry('APM2A?', DeviceEntry(vendor: 'ZR1RF', model: 'Meshtastic to APRS (mesh2aprs)', className: 'daemon')),
  TocallEntry('APMAA?', DeviceEntry(vendor: 'Terje Husby, LA3MAA', model: 'LA3MAA messaging projects')),
  TocallEntry('APMAIL', DeviceEntry(vendor: 'Mike, NA7Q', model: 'APRS Mailbox', className: 'service')),
  TocallEntry('APMBL3', DeviceEntry(vendor: 'Mobilinkd LLC', model: 'TNC3', className: 'digi', os: 'embedded')),
  TocallEntry('APMBL4', DeviceEntry(vendor: 'Mobilinkd LLC', model: 'TNC4', className: 'digi', os: 'embedded')),
  TocallEntry('APMBL?', DeviceEntry(vendor: 'Mobilinkd LLC')),
  TocallEntry('APMBLN', DeviceEntry(vendor: 'Mobilinkd LLC', model: 'NucleoTNC', className: 'digi', os: 'embedded')),
  TocallEntry('APMDN?', DeviceEntry(vendor: 'Eric Pasch, KM4TJO', model: 'Meridian APRS')),
  TocallEntry('APMG??', DeviceEntry(vendor: 'Alex, AB0TJ', model: 'PiCrumbs and MiniGate', className: 'software')),
  TocallEntry('APMI01', DeviceEntry(vendor: 'Microsat', model: 'WX3in1', os: 'embedded')),
  TocallEntry('APMI02', DeviceEntry(vendor: 'Microsat', model: 'WXEth', os: 'embedded')),
  TocallEntry('APMI03', DeviceEntry(vendor: 'Microsat', model: 'PLXDigi', os: 'embedded')),
  TocallEntry('APMI04', DeviceEntry(vendor: 'Microsat', model: 'WX3in1 Mini', os: 'embedded')),
  TocallEntry('APMI05', DeviceEntry(vendor: 'Microsat', model: 'PLXTracker', os: 'embedded')),
  TocallEntry('APMI06', DeviceEntry(vendor: 'Microsat', model: 'WX3in1 Plus 2.0', os: 'embedded')),
  TocallEntry('APMI??', DeviceEntry(vendor: 'Microsat', os: 'embedded')),
  TocallEntry(
    'APMON?',
    DeviceEntry(vendor: 'Amon Schumann, DL9AS', model: 'APRS Balloon Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry(
    'APMPAD',
    DeviceEntry(vendor: 'DF1JSL', model: 'Multi-Purpose APRS Daemon', className: 'service', features: ['messaging']),
  ),
  TocallEntry('APMQ??', DeviceEntry(vendor: 'WB2OSZ', model: 'Ham Radio of Things')),
  TocallEntry('APMT??', DeviceEntry(vendor: 'LZ1PPL', model: 'Micro APRS Tracker', className: 'tracker')),
  TocallEntry(
    'APN0A?',
    DeviceEntry(
      vendor: 'Jeremy Cooper, KE6JJJ',
      model: 'N0ARY Full Service Packet BBS',
      className: 'daemon',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry('APN102', DeviceEntry(vendor: 'Gregg Wonderly, W5GGW', model: 'APRSNow', className: 'app', os: 'ipad')),
  TocallEntry('APN2??', DeviceEntry(vendor: 'VE4KLM', model: 'NOSaprs for JNOS 2.0')),
  TocallEntry('APN3??', DeviceEntry(vendor: 'Kantronics', model: 'KPC-3')),
  TocallEntry('APN9??', DeviceEntry(vendor: 'Kantronics', model: 'KPC-9612')),
  TocallEntry(
    'APNCM',
    DeviceEntry(vendor: 'Keith Kaiser, WA0TJT', model: 'Net Control Manager', className: 'software', os: 'browser'),
  ),
  TocallEntry('APND??', DeviceEntry(vendor: 'PE1MEW', model: 'DIGI_NED')),
  TocallEntry(
    'APNEO?',
    DeviceEntry(vendor: 'chevybowtie', model: 'nesdr-aprs-igate', className: 'daemon', os: 'Linux'),
  ),
  TocallEntry('APNIC4', DeviceEntry(vendor: 'SQ5EKU', model: 'BidaTrak', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APNIFC',
    DeviceEntry(vendor: 'Mike, NA7Q', model: 'National Interagency Fire Center Alerts', className: 'service'),
  ),
  TocallEntry(
    'APNJS?',
    DeviceEntry(
      vendor: 'Julien Sansonnens, HB9HRD',
      model: 'Web messaging service',
      className: 'service',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APNK01', DeviceEntry(vendor: 'Kenwood', model: 'TM-D700', className: 'rig', features: ['messaging'])),
  TocallEntry('APNK80', DeviceEntry(vendor: 'Kantronics', model: 'KAM')),
  TocallEntry('APNKMP', DeviceEntry(vendor: 'Kantronics', model: 'KAM+')),
  TocallEntry('APNKMX', DeviceEntry(vendor: 'Kantronics', model: 'KAM-XL')),
  TocallEntry('APNL??', DeviceEntry(vendor: 'OE5DXL, OE5HPM', model: 'dxlAPRS', className: 'daemon', os: 'Linux/Unix')),
  TocallEntry('APNM??', DeviceEntry(vendor: 'MFJ', model: 'TNC')),
  TocallEntry('APNP??', DeviceEntry(vendor: 'PacComm', model: 'TNC')),
  TocallEntry('APNT??', DeviceEntry(vendor: 'SV2AGW', model: 'TNT TNC as a digipeater', className: 'digi')),
  TocallEntry('APNU??', DeviceEntry(vendor: 'IW3FQG', model: 'UIdigi', className: 'digi')),
  TocallEntry('APNV0?', DeviceEntry(vendor: 'SQ8L', model: 'VP-Digi', className: 'digi', os: 'embedded')),
  TocallEntry('APNV1?', DeviceEntry(vendor: 'SQ8L', model: 'VP-Node', os: 'embedded')),
  TocallEntry('APNV2?', DeviceEntry(vendor: 'SQ8L', model: 'VP-Tracker', className: 'tracker')),
  TocallEntry('APNV??', DeviceEntry(vendor: 'SQ8L')),
  TocallEntry('APNW??', DeviceEntry(vendor: 'SQ3FYK', model: 'WX3in1', os: 'embedded')),
  TocallEntry('APNX??', DeviceEntry(vendor: 'K6DBG', model: 'TNC-X')),
  TocallEntry('APOA??', DeviceEntry(vendor: 'OpenAPRS', model: 'app', className: 'app', os: 'ios')),
  TocallEntry('APOCSG', DeviceEntry(vendor: 'N0AGI', model: 'POCSAG')),
  TocallEntry(
    'APODOT',
    DeviceEntry(vendor: 'Mike, NA7Q', model: 'Oregon Department of Transportion Traffic Alerts', className: 'service'),
  ),
  TocallEntry(
    'APOFA?',
    DeviceEntry(
      vendor: 'OffARO',
      model: 'OffARO — Offline APRS Radio Operation',
      className: 'software',
      os: 'Multiple',
    ),
  ),
  TocallEntry('APOG7?', DeviceEntry(vendor: 'OpenGD77', model: 'OpenGD77', os: 'embedded')),
  TocallEntry('APOLU?', DeviceEntry(vendor: 'AMSAT-LU', model: 'Oscar', className: 'satellite')),
  TocallEntry(
    'APOMTR',
    DeviceEntry(vendor: 'Adrian Craig, M0GLJ', model: 'OZ-TRAK APRS Mobile Tracker', className: 'tracker', os: 'Linux'),
  ),
  TocallEntry('APONE?', DeviceEntry(vendor: 'aprs.one')),
  TocallEntry('APONEA', DeviceEntry(vendor: 'aprs.one', model: 'Mobile app tracker', className: 'app')),
  TocallEntry('APONET', DeviceEntry(vendor: 'aprs.one', model: 'Hardware tracker', className: 'tracker')),
  TocallEntry('APOPEN', DeviceEntry(vendor: 'David Platt, AE6EO', model: 'OpenTNC', os: 'embedded')),
  TocallEntry('APOPYT', DeviceEntry(vendor: 'Mike, NA7Q', model: 'NA7Q Messenger', className: 'software')),
  TocallEntry('APORT?', DeviceEntry(vendor: 'OpenRTX Contributors', model: 'OpenRTX', os: 'embedded')),
  TocallEntry(
    'APOSAT',
    DeviceEntry(vendor: 'Mike, NA7Q', model: 'Open Source Satellite Gateway', className: 'service'),
  ),
  TocallEntry('APOSB', DeviceEntry(vendor: 'SharkRF', model: 'openSPOT3', className: 'gadget', os: 'embedded')),
  TocallEntry('APOSB4', DeviceEntry(vendor: 'SharkRF', model: 'openSPOT4', className: 'gadget', os: 'embedded')),
  TocallEntry('APOSB?', DeviceEntry(vendor: 'SharkRF')),
  TocallEntry('APOSBM', DeviceEntry(vendor: 'SharkRF', model: 'M1KE', className: 'gadget', os: 'embedded')),
  TocallEntry(
    'APOSMS',
    DeviceEntry(vendor: 'Mike, NA7Q', model: 'Open Source SMS Gateway', className: 'service', features: ['messaging']),
  ),
  TocallEntry('APOSW?', DeviceEntry(vendor: 'SharkRF', model: 'openSPOT2', className: 'gadget', os: 'embedded')),
  TocallEntry('APOT??', DeviceEntry(vendor: 'Argent Data Systems', model: 'OpenTracker', className: 'tracker')),
  TocallEntry(
    'APOVK5',
    DeviceEntry(vendor: 'Buğra Canata, TA1JS', model: 'UV-K5 TA1JS', className: 'ht', os: 'embedded'),
  ),
  TocallEntry('APOVU?', DeviceEntry(vendor: 'K J Somaiya Institute', model: 'BeliefSat')),
  TocallEntry('APOZ??', DeviceEntry(vendor: 'OZ1EKD, OZ7HVO', model: 'KissOZ', className: 'tracker')),
  TocallEntry('APP6??', DeviceEntry(model: 'APRSlib')),
  TocallEntry(
    'APPCO?',
    DeviceEntry(vendor: 'RadCommSoft, LLC', model: 'PicoAPRSTracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APPIC?', DeviceEntry(vendor: 'DB1NTO', model: 'PicoAPRS', className: 'tracker')),
  TocallEntry('APPM??', DeviceEntry(vendor: 'DL1MX', model: 'rtl-sdr Python iGate', className: 'software')),
  TocallEntry(
    'APPRIS',
    DeviceEntry(vendor: 'DF1JSL', model: 'Apprise APRS plugin', className: 'service', features: ['messaging']),
  ),
  TocallEntry(
    'APPRJ?',
    DeviceEntry(
      vendor: 'Custom Digital Services, LLC',
      model: 'Traveler\'s ptFlex and ptSolar trackers',
      className: 'tracker',
      os: 'embedded',
    ),
  ),
  TocallEntry('APPRO?', DeviceEntry(vendor: 'KO6IKR', model: 'PyTNC Pro', className: 'software', os: 'Windows')),
  TocallEntry(
    'APPRPV',
    DeviceEntry(vendor: 'Wicker Made, LLC', model: 'APRS PropView', className: 'software', os: 'Windows'),
  ),
  TocallEntry(
    'APPS??',
    DeviceEntry(
      vendor: 'Øyvind, LA7ECA (for the Norwegian Radio Relay League)',
      model: 'Polaric Server',
      className: 'software',
      os: 'Linux',
    ),
  ),
  TocallEntry('APPT??', DeviceEntry(vendor: 'JF6LZE', model: 'KetaiTracker', className: 'tracker')),
  TocallEntry(
    'APPYTT',
    DeviceEntry(vendor: 'Lorenzo "vash" IU1BOT', model: 'PyttiAPRS', className: 'software', os: 'Multiple'),
  ),
  TocallEntry(
    'APQCA?',
    DeviceEntry(vendor: 'Míra Svoboda, OK1IRY', model: 'ClassicAPRS', className: 'software', os: 'macOS'),
  ),
  TocallEntry(
    'APQRX',
    DeviceEntry(vendor: 'Jesse Forkum, N0JLF', model: 'QRX - APRS Missed Message Mailbox', className: 'service'),
  ),
  TocallEntry(
    'APQTH?',
    DeviceEntry(
      vendor: 'Weston Bustraan, W8WJB',
      model: 'QTH.app',
      className: 'software',
      os: 'macOS',
      features: ['messaging'],
    ),
  ),
  TocallEntry(
    'APQUIZ',
    DeviceEntry(
      vendor: 'John Rokicki, KC1VMZ',
      model: 'QUIZME APRS Quizmaster',
      className: 'service',
      features: ['messaging'],
    ),
  ),
  TocallEntry(
    'APR2MF',
    DeviceEntry(vendor: 'Mike, DL2MF', model: 'MF2wxAPRS Tinkerforge gateway', className: 'wx', os: 'Windows'),
  ),
  TocallEntry('APR8??', DeviceEntry(vendor: 'Bob Bruninga, WB4APR', model: 'APRSdos', className: 'software')),
  TocallEntry(
    'APRARX',
    DeviceEntry(vendor: 'Open Source', model: 'radiosonde_auto_rx', className: 'software', os: 'Linux/Unix'),
  ),
  TocallEntry('APREAL', DeviceEntry(vendor: 'HA8LHT', model: 'Real Packet', className: 'software', os: 'Windows')),
  TocallEntry(
    'APREST',
    DeviceEntry(vendor: 'cwop.rest', model: 'HTTP - TCP CWOP Packet Submission', className: 'service'),
  ),
  TocallEntry('APRFG?', DeviceEntry(vendor: 'RF.Guru')),
  TocallEntry('APRFGB', DeviceEntry(vendor: 'RF.Guru', model: 'APRS LoRa Pager', os: 'embedded')),
  TocallEntry('APRFGD', DeviceEntry(vendor: 'RF.Guru', model: 'APRS Digipeater', className: 'digi', os: 'embedded')),
  TocallEntry('APRFGH', DeviceEntry(vendor: 'RF.Guru', model: 'Hotspot', className: 'rig', os: 'embedded')),
  TocallEntry('APRFGI', DeviceEntry(vendor: 'RF.Guru', model: 'LoRa APRS iGate', className: 'igate', os: 'embedded')),
  TocallEntry(
    'APRFGL',
    DeviceEntry(vendor: 'RF.Guru', model: 'Lora APRS Digipeater', className: 'digi', os: 'embedded'),
  ),
  TocallEntry('APRFGM', DeviceEntry(vendor: 'RF.Guru', model: 'Mobile Radio', className: 'rig', os: 'embedded')),
  TocallEntry('APRFGP', DeviceEntry(vendor: 'RF.Guru', model: 'Portable Radio', className: 'ht', os: 'embedded')),
  TocallEntry('APRFGR', DeviceEntry(vendor: 'RF.Guru', model: 'Repeater', className: 'rig', os: 'embedded')),
  TocallEntry(
    'APRFGT',
    DeviceEntry(vendor: 'RF.Guru', model: 'LoRa APRS Tracker', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry(
    'APRFGW',
    DeviceEntry(vendor: 'RF.Guru', model: 'LoRa APRS Weather Station', className: 'wx', os: 'embedded'),
  ),
  TocallEntry(
    'APRFTH',
    DeviceEntry(
      vendor: 'Xian Stannard 2E1IPS & Chung Poon M7UNG',
      model: 'Treasure Hunt Service',
      className: 'service',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APRG??', DeviceEntry(vendor: 'OH2GVE', model: 'aprsg', className: 'software', os: 'Linux/Unix')),
  TocallEntry('APRHH?', DeviceEntry(vendor: 'Steven D. Bragg, KA9MVA', model: 'HamHud', className: 'tracker')),
  TocallEntry(
    'APRKEY',
    DeviceEntry(vendor: 'Mohammad Zaki, 9W2KEY', model: 'MYANET APRS Bot', className: 'service', os: 'Linux'),
  ),
  TocallEntry(
    'APRM20',
    DeviceEntry(vendor: 'Open Source', model: 'M20 radiosonde', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APRMI?', DeviceEntry(vendor: 'Island Magic Co.', model: 'iPhone/iPad app', className: 'app', os: 'ios')),
  TocallEntry('APRNFW', DeviceEntry(vendor: 'Franek SP5FRA', model: 'RS41-NFW', className: 'tracker', os: 'embedded')),
  TocallEntry('APRNOW', DeviceEntry(vendor: 'Gregg Wonderly, W5GGW', model: 'APRSNow', className: 'app', os: 'ipad')),
  TocallEntry('APRPI?', DeviceEntry(vendor: 'TA2KVC', model: 'Raspberry Pi APRS / Pico W APRS', className: 'tracker')),
  TocallEntry('APRPJB', DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS BBS Bot', className: 'service')),
  TocallEntry(
    'APRPJC',
    DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU Malaysia Callsign Database Bot', className: 'service'),
  ),
  TocallEntry(
    'APRPJE',
    DeviceEntry(
      vendor: 'Piju, 9M2PJU',
      model: '9M2PJU APRS Echo and Signal Path Bot',
      className: 'software',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry(
    'APRPJG',
    DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS Riddle Game Bot', className: 'service'),
  ),
  TocallEntry('APRPJH', DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS Heat Bot', className: 'service')),
  TocallEntry(
    'APRPJL',
    DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU Bidirectional APRS To Email Bot', className: 'service'),
  ),
  TocallEntry('APRPJM', DeviceEntry(vendor: 'Piju, 9M2PJU', model: 'APRSMY Net Bot', className: 'service')),
  TocallEntry('APRPJS', DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS Web Messenger', className: 'service')),
  TocallEntry(
    'APRPJT',
    DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS to Telegram Bot', className: 'service'),
  ),
  TocallEntry(
    'APRPJU',
    DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS Bot', className: 'daemon', features: ['messaging']),
  ),
  TocallEntry('APRPJW', DeviceEntry(vendor: 'Piju, 9M2PJU', model: '9M2PJU APRS WX Bot', className: 'service')),
  TocallEntry(
    'APRPR?',
    DeviceEntry(vendor: 'Robert DM4RW, Peter DL6MAA', model: 'Teensy RPR TNC', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APRRDZ', DeviceEntry(vendor: 'DL9RDZ', model: 'rdzTTGOsonde', className: 'tracker')),
  TocallEntry(
    'APRRES',
    DeviceEntry(
      vendor: 'xssfox',
      model: 'APRS-RepeaterRescue',
      className: 'network',
      os: 'embedded',
      features: ['messaging'],
    ),
  ),
  TocallEntry(
    'APRRF?',
    DeviceEntry(
      vendor: 'RRF - Réseau des Répéteurs Francophones',
      model: 'Tracker for RRF',
      className: 'tracker',
      os: 'embedded',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APRRT?', DeviceEntry(vendor: 'RPC Electronics', model: 'RTrak', className: 'tracker')),
  TocallEntry('APRS', DeviceEntry(vendor: 'Unknown', model: 'Unknown')),
  TocallEntry('APRTAC', DeviceEntry(vendor: 'ModernHam', model: 'APRStac', className: 'software', os: 'Multiple')),
  TocallEntry(
    'APRX??',
    DeviceEntry(vendor: 'Kenneth W. Finnegan, W6KWF', model: 'Aprx', className: 'igate', os: 'Linux/Unix'),
  ),
  TocallEntry('APSAR', DeviceEntry(vendor: 'ZL4FOX', model: 'SARTrack', className: 'software', os: 'Windows')),
  TocallEntry('APSC20', DeviceEntry(vendor: 'OH2MQK, OH7LZB', model: 'aprsc', className: 'software')),
  TocallEntry('APSCOP', DeviceEntry(vendor: 'Greg, K0GDI', model: 'APRScope', className: 'software', os: 'Windows')),
  TocallEntry('APSDA?', DeviceEntry(vendor: 'APSD Developers', model: 'APSD', className: 'software')),
  TocallEntry('APSDR?', DeviceEntry(vendor: 'Marcus Roskosch, DL8MRE', model: 'sdr-control', className: 'app')),
  TocallEntry('APSF??', DeviceEntry(vendor: 'F5OPV, SFCP_LABS', model: 'embedded APRS devices', os: 'embedded')),
  TocallEntry(
    'APSFLG',
    DeviceEntry(vendor: 'F5OPV, SFCP_LABS', model: 'LoRa/APRS Gateway', className: 'digi', os: 'embedded'),
  ),
  TocallEntry('APSFRP', DeviceEntry(vendor: 'F5OPV, SFCP_LABS', model: 'VHF/UHF Repeater', os: 'embedded')),
  TocallEntry('APSFTL', DeviceEntry(vendor: 'F5OPV, SFCP_LABS', model: 'LoRa/APRS Telemetry Reporter', os: 'embedded')),
  TocallEntry(
    'APSFWX',
    DeviceEntry(vendor: 'F5OPV, SFCP_LABS', model: 'embedded Weather Station', className: 'wx', os: 'embedded'),
  ),
  TocallEntry(
    'APSIGK',
    DeviceEntry(vendor: 'Henri Bergius, DF4HB', model: 'Signal K APRS Plugin', className: 'service'),
  ),
  TocallEntry(
    'APSIK?',
    DeviceEntry(vendor: 'Zihao Meng, BI4KYG', model: 'SiKA APRS Suite', className: 'daemon', os: 'Multiple'),
  ),
  TocallEntry(
    'APSK63',
    DeviceEntry(vendor: 'Chris Moulding, G4HYG', model: 'APRS Messenger', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APSMS?', DeviceEntry(vendor: 'Paul Dufresne', model: 'SMS gateway', className: 'software')),
  TocallEntry(
    'APSN01',
    DeviceEntry(vendor: 'CSN Technologies Inc.', model: 'iGateMini', os: 'embedded', features: ['messaging']),
  ),
  TocallEntry('APSN??', DeviceEntry(vendor: 'CSN Technologies Inc.')),
  TocallEntry('APSPOT', DeviceEntry(vendor: 'Razvan Zeces, YO6RZV', model: 'APRSpot', className: 'app', os: 'ios')),
  TocallEntry('APSRF?', DeviceEntry(vendor: 'SoftRF', model: 'Ham Edition', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APSTAR',
    DeviceEntry(vendor: 'AllStar Link LLC', model: 'Asterisk/app_rpt', className: 'daemon', os: 'Linux/Unix'),
  ),
  TocallEntry(
    'APSTKA',
    DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (Android)', className: 'app', os: 'Android'),
  ),
  TocallEntry(
    'APSTKB',
    DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (web)', className: 'software', os: 'browser'),
  ),
  TocallEntry('APSTKI', DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (iOS)', className: 'app', os: 'ios')),
  TocallEntry(
    'APSTKL',
    DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (Linux)', className: 'software', os: 'Linux/Unix'),
  ),
  TocallEntry(
    'APSTKM',
    DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (macOS)', className: 'software', os: 'macOS'),
  ),
  TocallEntry(
    'APSTKW',
    DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect (Windows)', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APSTM?', DeviceEntry(vendor: 'W7QO', model: 'Balloon tracker', className: 'tracker')),
  TocallEntry(
    'APSTPO',
    DeviceEntry(vendor: 'N0AGI', model: 'Satellite Tracking and Operations', className: 'software'),
  ),
  TocallEntry(
    'APSVX?',
    DeviceEntry(vendor: 'Tobias Blomberg, SM0SVX', model: 'SvxLink', className: 'daemon', os: 'Linux/Unix'),
  ),
  TocallEntry('APSWIF', DeviceEntry(vendor: 'Buğra Canata, TA1JS', model: 'APRSSwift', className: 'app', os: 'ios')),
  TocallEntry('APSnnn', DeviceEntry(vendor: 'Brent Hildebrand, KH2Z', model: 'APRS+SA', className: 'software')),
  TocallEntry('APT2??', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak2', className: 'tracker')),
  TocallEntry('APT3??', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak3', className: 'tracker')),
  TocallEntry('APT4??', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak4', className: 'tracker')),
  TocallEntry('APTAAP', DeviceEntry(vendor: 'TA2AEC, TA3JO', model: 'TA-APRS', os: 'Windows')),
  TocallEntry('APTB??', DeviceEntry(vendor: 'BG5HHP', model: 'TinyAPRS')),
  TocallEntry('APTCHE', DeviceEntry(vendor: 'PU3IKE', model: 'TcheTracker, Tcheduino', className: 'tracker')),
  TocallEntry('APTCMA', DeviceEntry(vendor: 'Cleber, PU1CMA', model: 'CAPI Tracker', className: 'tracker')),
  TocallEntry(
    'APTEMP',
    DeviceEntry(vendor: 'KL7AF', model: 'APRS-Tempest Weather Gateway', className: 'wx', os: 'Linux/Unix'),
  ),
  TocallEntry('APTGIK', DeviceEntry(vendor: 'Juliet Delta, 9M4GIK', model: 'APRS Melaka', os: 'embedded')),
  TocallEntry(
    'APTHUR',
    DeviceEntry(
      vendor: 'YD0BCX',
      model: 'APRSThursday weekly event mapbot daemon',
      className: 'service',
      os: 'Linux/Unix',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APTKJ?', DeviceEntry(vendor: 'W9JAJ', model: 'ATTiny APRS Tracker', os: 'embedded')),
  TocallEntry(
    'APTKVB',
    DeviceEntry(vendor: 'IT9KVB', model: 'Python APRS QTH and Weather-Station', className: 'daemon'),
  ),
  TocallEntry('APTLVC', DeviceEntry(vendor: 'TA5LVC', model: 'TR80 APRS Tracker', className: 'tracker')),
  TocallEntry('APTNG?', DeviceEntry(vendor: 'Filip YU1TTN', model: 'Tango Tracker', className: 'tracker')),
  TocallEntry('APTPN?', DeviceEntry(vendor: 'KN4ORB', model: 'TARPN Packet Node Tracker', className: 'tracker')),
  TocallEntry('APTR??', DeviceEntry(vendor: 'Motorola', model: 'MotoTRBO')),
  TocallEntry('APTSLA', DeviceEntry(vendor: 'HA2NON', model: 'tesla-aprs', className: 'daemon')),
  TocallEntry('APTT*', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak', className: 'tracker')),
  TocallEntry(
    'APTUR?',
    DeviceEntry(
      vendor: 'aprs.ai, TA7HBK',
      model: 'Türkiye\'nin APRS Uygulaması',
      className: 'app',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APTW??', DeviceEntry(vendor: 'Byonics', model: 'WXTrak', className: 'wx')),
  TocallEntry(
    'APU1??',
    DeviceEntry(vendor: 'Roger Barker, G4IDE', model: 'UI-View16', className: 'software', os: 'Windows'),
  ),
  TocallEntry(
    'APU2*',
    DeviceEntry(vendor: 'Roger Barker, G4IDE', model: 'UI-View32', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APUAGP', DeviceEntry(vendor: 'YF9UAG', model: 'Python APRS UI', className: 'software', os: 'Windows')),
  TocallEntry('APUDR?', DeviceEntry(vendor: 'NW Digital Radio', model: 'UDR')),
  TocallEntry(
    'APURSX',
    DeviceEntry(vendor: 'Rich Beckwith, WN0X', model: 'UPRSx', className: 'software', os: 'Windows'),
  ),
  TocallEntry('APVE??', DeviceEntry(vendor: 'unknown', model: 'EchoLink')),
  TocallEntry('APVM??', DeviceEntry(vendor: 'Digital Radio China Club', model: 'DRCC-DVM', className: 'igate')),
  TocallEntry('APVOX?', DeviceEntry(vendor: 'Joel Calado, CS7BLE', model: 'VoxLink', className: 'app', os: 'Android')),
  TocallEntry('APVR??', DeviceEntry(vendor: 'unknown', model: 'IRLP')),
  TocallEntry(
    'APW2W?',
    DeviceEntry(
      vendor: 'Joachim Sonnabend, DG3FBL',
      model: 'WiresX2Web Software',
      className: 'software',
      os: 'Windows',
    ),
  ),
  TocallEntry(
    'APW9??',
    DeviceEntry(
      vendor: 'Mile Strk, 9A9Y',
      model: 'WX Katarina',
      className: 'wx',
      os: 'embedded',
      features: ['messaging'],
    ),
  ),
  TocallEntry('APWA??', DeviceEntry(vendor: 'KJ4ERJ', model: 'APRSISCE', className: 'software', os: 'Android')),
  TocallEntry(
    'APWEE?',
    DeviceEntry(
      vendor: 'Tom Keffer and Matthew Wall',
      model: 'WeeWX Weather Software',
      className: 'software',
      os: 'Linux/Unix',
    ),
  ),
  TocallEntry('APWHE?', DeviceEntry(vendor: 'KF6UFO', model: 'WX-Helios', className: 'wx', os: 'Linux')),
  TocallEntry(
    'APWM??',
    DeviceEntry(
      vendor: 'KJ4ERJ',
      model: 'APRSISCE',
      className: 'software',
      os: 'Windows Mobile',
      features: ['messaging', 'item-in-msg'],
    ),
  ),
  TocallEntry('APWOLF', DeviceEntry(vendor: 'Jim Perry, WT1W', model: 'APRSWolf')),
  TocallEntry(
    'APWW??',
    DeviceEntry(
      vendor: 'KJ4ERJ',
      model: 'APRSIS32',
      className: 'software',
      os: 'Windows',
      features: ['messaging', 'item-in-msg'],
    ),
  ),
  TocallEntry('APWXS?', DeviceEntry(vendor: 'Colin Cogle, W1DNS', model: 'aprs-weather-submit', className: 'daemon')),
  TocallEntry('APWnnn', DeviceEntry(vendor: 'Sproul Brothers', model: 'WinAPRS', className: 'software', os: 'Windows')),
  TocallEntry('APX???', DeviceEntry(vendor: 'Open Source', model: 'Xastir', className: 'software', os: 'Linux/Unix')),
  TocallEntry('APXR??', DeviceEntry(vendor: 'G8PZT', model: 'Xrouter')),
  TocallEntry('APY01D', DeviceEntry(vendor: 'Yaesu', model: 'FT1D', className: 'ht')),
  TocallEntry('APY02D', DeviceEntry(vendor: 'Yaesu', model: 'FT2D', className: 'ht')),
  TocallEntry('APY05D', DeviceEntry(vendor: 'Yaesu', model: 'FT5D', className: 'ht')),
  TocallEntry('APY200', DeviceEntry(vendor: 'Yaesu', model: 'FTM-200D', className: 'rig')),
  TocallEntry('APY300', DeviceEntry(vendor: 'Yaesu', model: 'FTM-300D', className: 'rig')),
  TocallEntry('APY310', DeviceEntry(vendor: 'Yaesu', model: 'FTM-310D', className: 'rig')),
  TocallEntry('APY400', DeviceEntry(vendor: 'Yaesu', model: 'FTM-400', className: 'rig')),
  TocallEntry('APY500', DeviceEntry(vendor: 'Yaesu', model: 'FTM-500D', className: 'rig')),
  TocallEntry('APY510', DeviceEntry(vendor: 'Yaesu', model: 'FTM-510D', className: 'rig')),
  TocallEntry('APYS??', DeviceEntry(vendor: 'W2GMD', model: 'Python APRS', className: 'software')),
  TocallEntry('APYX01', DeviceEntry(vendor: 'Yaesu', model: 'FTX-1', className: 'rig')),
  TocallEntry('APZ*', DeviceEntry(vendor: 'Unknown', model: 'Experimental')),
  TocallEntry('APZ18', DeviceEntry(vendor: 'IW3FQG', model: 'UIdigi', className: 'digi')),
  TocallEntry('APZ186', DeviceEntry(vendor: 'IW3FQG', model: 'UIdigi', className: 'digi')),
  TocallEntry('APZ19', DeviceEntry(vendor: 'IW3FQG', model: 'UIdigi', className: 'digi')),
  TocallEntry('APZ247', DeviceEntry(vendor: 'NR0Q', model: 'UPRS')),
  TocallEntry('APZG??', DeviceEntry(vendor: 'OH2GVE', model: 'aprsg', className: 'software', os: 'Linux/Unix')),
  TocallEntry('APZMAJ', DeviceEntry(vendor: 'M1MAJ', model: 'DeLorme inReach Tracker')),
  TocallEntry('APZMDR', DeviceEntry(vendor: 'Open Source', model: 'HaMDR', className: 'tracker', os: 'embedded')),
  TocallEntry(
    'APZTKP',
    DeviceEntry(vendor: 'Nick Hanks, N0LP', model: 'TrackPoint', className: 'tracker', os: 'embedded'),
  ),
  TocallEntry('APZWKR', DeviceEntry(vendor: 'GM1WKR', model: 'NetSked', className: 'software')),
  TocallEntry('APnnnD', DeviceEntry(vendor: 'Painter Engineering', model: 'uSmartDigi D-Gate', className: 'dstar')),
  TocallEntry('APnnnU', DeviceEntry(vendor: 'Painter Engineering', model: 'uSmartDigi Digipeater', className: 'digi')),
  TocallEntry('PSKAPR', DeviceEntry(vendor: 'Open Source', model: 'PSKmail', className: 'software')),
];

/// New-style Mic-E two-character suffixes (after a backtick or apostrophe type code).
const List<MicEEntry> micEEntries = [
  MicEEntry('_ ', DeviceEntry(vendor: 'Yaesu', model: 'VX-8', className: 'ht')),
  MicEEntry('_"', DeviceEntry(vendor: 'Yaesu', model: 'FTM-350', className: 'rig')),
  MicEEntry('_#', DeviceEntry(vendor: 'Yaesu', model: 'VX-8G', className: 'ht')),
  MicEEntry('_\$', DeviceEntry(vendor: 'Yaesu', model: 'FT1D', className: 'ht')),
  MicEEntry('_(', DeviceEntry(vendor: 'Yaesu', model: 'FT2D', className: 'ht')),
  MicEEntry('_0', DeviceEntry(vendor: 'Yaesu', model: 'FT3D', className: 'ht')),
  MicEEntry('_3', DeviceEntry(vendor: 'Yaesu', model: 'FT5D', className: 'ht')),
  MicEEntry('_1', DeviceEntry(vendor: 'Yaesu', model: 'FTM-300D', className: 'rig')),
  MicEEntry('_2', DeviceEntry(vendor: 'Yaesu', model: 'FTM-200D', className: 'rig')),
  MicEEntry('_4', DeviceEntry(vendor: 'Yaesu', model: 'FTM-500D', className: 'rig')),
  MicEEntry('_5', DeviceEntry(vendor: 'Yaesu', model: 'FTM-510D', className: 'rig')),
  MicEEntry('_6', DeviceEntry(vendor: 'Yaesu', model: 'FTX-1', className: 'rig')),
  MicEEntry('_7', DeviceEntry(vendor: 'Yaesu', model: 'FTM-310D', className: 'rig')),
  MicEEntry('_)', DeviceEntry(vendor: 'Yaesu', model: 'FTM-100D', className: 'rig')),
  MicEEntry('_%', DeviceEntry(vendor: 'Yaesu', model: 'FTM-400DR', className: 'rig')),
  MicEEntry('(5', DeviceEntry(vendor: 'Anytone', model: 'D578UV', className: 'ht')),
  MicEEntry('(8', DeviceEntry(vendor: 'Anytone', model: 'D878UV', className: 'ht')),
  MicEEntry('|3', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak3', className: 'tracker')),
  MicEEntry('|4', DeviceEntry(vendor: 'Byonics', model: 'TinyTrak4', className: 'tracker')),
  MicEEntry('^A', DeviceEntry(vendor: 'AxelStack LLC', model: 'APRS Connect', className: 'app')),
  MicEEntry('^v', DeviceEntry(vendor: 'HinzTec', model: 'anyfrog')),
  MicEEntry('*v', DeviceEntry(vendor: 'KissOZ', model: 'Tracker', className: 'tracker')),
  MicEEntry('*9', DeviceEntry(vendor: 'NOR', model: 'AVRT9', className: 'ht')),
  MicEEntry(':2', DeviceEntry(vendor: 'SQ8L', model: 'VP-Tracker', className: 'tracker')),
  MicEEntry(' X', DeviceEntry(vendor: 'SainSonic', model: 'AP510', className: 'tracker')),
  MicEEntry('[1', DeviceEntry(vendor: 'Open Source', model: 'APRSdroid', className: 'app', os: 'Android')),
];

/// Legacy (Kenwood) Mic-E prefix and suffix.
const List<MicELegacyEntry> micELegacyEntries = [
  MicELegacyEntry('>', null, DeviceEntry(vendor: 'Kenwood', model: 'TH-D7A', className: 'ht', features: ['messaging'])),
  MicELegacyEntry('>', '=', DeviceEntry(vendor: 'Kenwood', model: 'TH-D72', className: 'ht', features: ['messaging'])),
  MicELegacyEntry('>', '^', DeviceEntry(vendor: 'Kenwood', model: 'TH-D74', className: 'ht', features: ['messaging'])),
  MicELegacyEntry('>', '&', DeviceEntry(vendor: 'Kenwood', model: 'TH-D75', className: 'ht', features: ['messaging'])),
  MicELegacyEntry(
    ']',
    null,
    DeviceEntry(vendor: 'Kenwood', model: 'TM-D700', className: 'rig', features: ['messaging']),
  ),
  MicELegacyEntry(
    ']',
    '=',
    DeviceEntry(vendor: 'Kenwood', model: 'TM-D710', className: 'rig', features: ['messaging']),
  ),
];

/// Device classes.
const List<DeviceClassInfo> deviceClasses = [
  DeviceClassInfo('wx', 'Weather station', 'Dedicated weather station'),
  DeviceClassInfo('tracker', 'Tracker', 'Tracker device'),
  DeviceClassInfo('gadget', 'Gadget', 'Small non-tracker APRS device'),
  DeviceClassInfo('rig', 'Rig', 'Mobile or desktop radio'),
  DeviceClassInfo('ht', 'HT', 'Hand-held radio'),
  DeviceClassInfo('app', 'Mobile app', 'Mobile phone or tablet app'),
  DeviceClassInfo('software', 'Desktop software', 'Desktop software'),
  DeviceClassInfo('daemon', 'Background software', 'Computer software without user interface'),
  DeviceClassInfo('service', 'Service', 'Software running as a web service or a message bot'),
  DeviceClassInfo(
    'network',
    'APRS network hardware appliance',
    'A hardware appliance with self-contained APRS networking features',
  ),
  DeviceClassInfo('digi', 'Digipeater', 'Digipeater software'),
  DeviceClassInfo('igate', 'iGate', 'iGate software'),
  DeviceClassInfo('dstar', 'D-Star', 'D-Star radio'),
  DeviceClassInfo('satellite', 'Satellite', 'Satellite-based station'),
];
