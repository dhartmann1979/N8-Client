// APRS (1.56.0): Bausteine für die Positionsmeldung an APRS-IS – rein rechnerisch, ohne Netz und GPS, damit testbar.
//
// • Rufzeichen prüfen und SSID anhängen, APRS-IS-Passcode berechnen (öffentlich bekanntes Verfahren)
// • Positionspaket (unkomprimiert, mit Kurs/Geschwindigkeit/Höhe) und Statuspaket bauen
// • SmartBeaconing: wann die nächste Meldung fällig ist (langsam/schnell/Kurvenfahrt)

import 'dart:math' as math;

/// Kennung des N8-Clients im APRS-Netz (Ziel-Feld). „APZ…“ ist der Bereich für eigene/experimentelle Software.
const aprsToCall = 'APZN8C';

/// Voreingestellter APRS-IS-Server der N8schicht.
const aprsDefaultServer = 'aprs.die-n8schicht.de';
const aprsDefaultPort = 14580;

/// Amateurfunk-Rufzeichen (ohne SSID): 1–2 Zeichen Präfix, eine Ziffer, 1–4 Buchstaben – z. B. DO1ABC, DL0XYZ, 9A1AA.
final _callRe = RegExp(r'^(?:[A-Z]{1,2}|[0-9][A-Z]|[A-Z][0-9])[0-9][A-Z]{1,4}$');

/// Rufzeichen aus dem FRN-Konto bereinigen: Großbuchstaben, nur der erste Teil („DO1ABC, Daniel“ → „DO1ABC“),
/// vorhandene SSID bzw. Zusätze wie „/P“ entfernen. Leer, wenn es kein gültiges Amateurfunk-Rufzeichen ist.
String aprsBaseCall(String raw) {
  var c = raw.trim().toUpperCase();
  c = c.split(RegExp(r'[\s,;]')).first;
  c = c.split('-').first;
  if (c.contains('/')) {
    final parts = c.split('/');
    // „DL/OE1ABC“ oder „DO1ABC/P“: der längste Teil ist das Rufzeichen
    parts.sort((a, b) => b.length.compareTo(a.length));
    c = parts.first;
  }
  return _callRe.hasMatch(c) ? c : '';
}

/// 1.64.0: Rufzeichen aus dem FRN-Konto für APRS. [ham] = gültiges Amateurfunk-Rufzeichen. Andere FRN-Kennungen
/// (z. B. CB „13DE123“) werden bereinigt übernommen – sie gehen nur an eigene Server wie den der N8schicht,
/// nie ins weltweite APRS-IS (siehe [aprsPublicServer]).
class AprsCall {
  final String call;
  final bool ham;
  const AprsCall(this.call, this.ham);
  bool get isEmpty => call.isEmpty;
}

AprsCall aprsFrnCall(String raw) {
  final ham = aprsBaseCall(raw);
  if (ham.isNotEmpty) return AprsCall(ham, true);
  final first = raw.trim().toUpperCase().split(RegExp(r'[\s,;]')).first;
  final c = first.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  // APRS-IS: höchstens 9 Zeichen, Buchstaben und Ziffern gemischt (keine reinen Namen oder Nummern)
  if (c.length < 3 || c.length > 9 || !c.contains(RegExp(r'[0-9]')) || !c.contains(RegExp(r'[A-Z]'))) return const AprsCall('', false);
  return AprsCall(c, false);
}

/// Server des weltweiten APRS-IS-Netzes (dort nur echte Amateurfunk-Rufzeichen).
bool aprsPublicServer(String host) {
  final h = host.trim().toLowerCase();
  return RegExp(r'(^|\.)(aprs2\.net|aprs\.net|aprs-is\.net|firenet\.us|aprs\.fi)$').hasMatch(h) || h.startsWith('rotate.aprs');
}

/// Rufzeichen mit SSID: ssid 0 = ohne Zusatz, 1…15 = „-N“.
String aprsCallWithSsid(String base, int ssid) => ssid <= 0 || ssid > 15 || base.length + (ssid > 9 ? 3 : 2) > 9 ? base : '$base-$ssid';

/// SSID für „automatisch“: Handy/PoC unterwegs (9 = mobil), Rechner 10 (Internet/Echolink/FRN-Gateways).
int aprsAutoSsid({required bool mobile}) => mobile ? 9 : 10;

/// APRS-IS-Passcode zum Rufzeichen (ohne SSID). Bekanntes, öffentliches Verfahren aller APRS-Programme.
int aprsPasscode(String call) {
  final c = call.toUpperCase().split('-').first;
  var hash = 0x73e2;
  for (var i = 0; i < c.length; i += 2) {
    hash ^= c.codeUnitAt(i) << 8;
    if (i + 1 < c.length) hash ^= c.codeUnitAt(i + 1);
  }
  return hash & 0x7fff;
}

/// Symbol (Tabelle + Zeichen) je Auswahl. „auto“ wählt nach Geschwindigkeit.
(String, String) aprsSymbol(String choice, double speedKmh) => switch (choice) {
      'person' => ('/', '['),
      'car' => ('/', '>'),
      'bike' => ('/', 'b'),
      'house' => ('/', '-'),
      'phone' => ('/', r'$'),
      _ => speedKmh >= 15 ? ('/', '>') : ('/', '['),
    };

/// Breite als „DDMM.mmN“; [ambiguity] 0…4 ersetzt die letzten Stellen durch Leerzeichen (Position verschleiern).
String aprsLat(double lat, {int ambiguity = 0}) {
  final h = lat < 0 ? 'S' : 'N';
  final a = lat.abs().clamp(0, 89.99999);
  final d = a.floor();
  var m = (a - d) * 60;
  var mh = (m * 100).round();
  var dd = d;
  if (mh >= 6000) {
    mh = 0;
    dd++;
  }
  m = mh / 100;
  final s = '${dd.toString().padLeft(2, '0')}${m.toStringAsFixed(2).padLeft(5, '0')}';
  return '${_ambig(s, ambiguity)}$h';
}

/// Länge als „DDDMM.mmE“.
String aprsLon(double lon, {int ambiguity = 0}) {
  final h = lon < 0 ? 'W' : 'E';
  final a = lon.abs().clamp(0, 179.99999);
  final d = a.floor();
  var mh = ((a - d) * 60 * 100).round();
  var dd = d;
  if (mh >= 6000) {
    mh = 0;
    dd++;
  }
  final s = '${dd.toString().padLeft(3, '0')}${(mh / 100).toStringAsFixed(2).padLeft(5, '0')}';
  return '${_ambig(s, ambiguity)}$h';
}

String _ambig(String s, int n) {
  if (n <= 0) return s;
  // Stellen von hinten: Hundertstel, Zehntel, Minuten-Einer, Minuten-Zehner (der Punkt bleibt)
  final chars = s.split('');
  var left = n.clamp(0, 4);
  for (var i = chars.length - 1; i >= 0 && left > 0; i--) {
    if (chars[i] == '.') continue;
    chars[i] = ' ';
    left--;
  }
  return chars.join();
}

/// Kommentartext APRS-tauglich machen: nur druckbares ASCII (Umlaute umschreiben), Länge begrenzen.
String aprsClean(String s, {int max = 43}) {
  const map = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'Ä': 'Ae', 'Ö': 'Oe', 'Ü': 'Ue', 'ß': 'ss', '·': '-', '–': '-', '—': '-'};
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final m = map[ch];
    if (m != null) {
      b.write(m);
    } else if (r >= 0x20 && r < 0x7f && ch != '|' && ch != '~') {
      b.write(ch);
    }
  }
  final out = b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  return out.length > max ? out.substring(0, max).trimRight() : out;
}

/// Eine Positionsmeldung.
class AprsFix {
  final double lat, lon;
  final double? altM; // Höhe über NN in Metern
  final double speedKmh;
  final double? course; // Grad 0…360 (nur sinnvoll in Bewegung)
  final double accuracyM;
  final DateTime time;
  const AprsFix({
    required this.lat,
    required this.lon,
    this.altM,
    this.speedKmh = 0,
    this.course,
    this.accuracyM = 0,
    required this.time,
  });
}

/// Positionspaket: „CALL-9>APZN8C,TCPIP*:!5130.12N/00712.34E>090/036/A=000312N8-Client 1.56.0 …“
String aprsPositionPacket({
  required String source,
  required AprsFix fix,
  required String symbolChoice,
  String comment = '',
  int ambiguity = 0,
}) {
  final (table, code) = aprsSymbol(symbolChoice, fix.speedKmh);
  final b = StringBuffer('$source>$aprsToCall,TCPIP*:!');
  b.write(aprsLat(fix.lat, ambiguity: ambiguity));
  b.write(table);
  b.write(aprsLon(fix.lon, ambiguity: ambiguity));
  b.write(code);
  // Kurs/Geschwindigkeit (Knoten) nur in Bewegung und ohne Verschleierung
  if (ambiguity == 0 && fix.speedKmh >= 3 && fix.course != null) {
    var crs = fix.course!.round() % 360;
    if (crs == 0) crs = 360; // 000 = unbekannt
    final kn = (fix.speedKmh / 1.852).round().clamp(0, 999);
    b.write('${crs.toString().padLeft(3, '0')}/${kn.toString().padLeft(3, '0')}');
  }
  if (ambiguity == 0 && fix.altM != null) {
    final ft = (fix.altM! * 3.28084).round().clamp(-99999, 999999);
    b.write('/A=${ft < 0 ? '-${(-ft).toString().padLeft(5, '0')}' : ft.toString().padLeft(6, '0')}');
  }
  b.write(aprsClean(comment));
  return b.toString();
}

/// Statuspaket („>“): z. B. „FRN Raum Nachtschicht @ frn.example.org - N8-Client 1.56.0 Android“.
String aprsStatusPacket({required String source, required String text}) => '$source>$aprsToCall,TCPIP*:>${aprsClean(text, max: 62)}';

/// Anmeldezeile für APRS-IS.
String aprsLogin({required String call, required int passcode, required String version}) =>
    'user $call pass $passcode vers N8-Client $version';

/// Einstellungen für SmartBeaconing (Geschwindigkeiten in km/h).
class SmartBeacon {
  final int slowRateSec; // Meldung im Stand bzw. sehr langsam
  final int fastRateSec; // Meldung bei hoher Geschwindigkeit
  final double lowKmh, highKmh;
  final double turnMinDeg; // Mindest-Kursänderung für eine Kurvenmeldung
  final double turnSlope; // zusätzliche Grad × km/h (bei langsamer Fahrt größere Kurve nötig)
  final int turnTimeSec; // frühestens so lange nach der letzten Meldung
  const SmartBeacon({
    this.slowRateSec = 1800,
    this.fastRateSec = 60,
    this.lowKmh = 5,
    this.highKmh = 90,
    this.turnMinDeg = 25,
    this.turnSlope = 400,
    this.turnTimeSec = 15,
  });

  /// Abstand zwischen zwei Meldungen bei dieser Geschwindigkeit.
  int rateFor(double kmh) {
    if (kmh <= lowKmh) return slowRateSec;
    if (kmh >= highKmh) return fastRateSec;
    return math.min(slowRateSec, (fastRateSec * highKmh / kmh).round());
  }

  /// Ist eine Meldung fällig? [last] = zuletzt gemeldete Position (null = noch keine).
  /// Liefert den Grund („erste“, „Zeit“, „Kurve“) oder null.
  String? due(AprsFix now, AprsFix? last, DateTime? lastAt) {
    if (last == null || lastAt == null) return 'erste';
    final secs = now.time.difference(lastAt).inSeconds;
    if (secs >= rateFor(now.speedKmh)) return 'Zeit';
    // Kurvenfahrt: nur in Bewegung und mit bekanntem Kurs
    if (now.speedKmh > lowKmh && now.course != null && last.course != null && secs >= turnTimeSec) {
      final diff = headingDiff(now.course!, last.course!);
      final threshold = turnMinDeg + turnSlope / now.speedKmh;
      if (diff >= threshold) return 'Kurve';
    }
    return null;
  }
}

/// Kleinster Winkel zwischen zwei Kursen (0…180).
double headingDiff(double a, double b) {
  final d = ((a - b) % 360 + 360) % 360;
  return d > 180 ? 360 - d : d;
}

/// Entfernung in Metern (Haversine).
double distanceM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a.toDouble()));
}

/// 1.64.0: Shell-Befehle (Root bzw. „adb shell“), die den Standort einschalten – GPS und Netzwerkortung, dazu
/// WLAN- und Bluetooth-Suche für die Ortung (auch wenn WLAN/Bluetooth selbst aus sind). Unbekannte Befehle einer
/// Firmware schlagen still fehl.
String aprsLocationOnCmd({bool scan = true}) => [
      'settings put secure location_mode 3',
      'settings put secure location_providers_allowed +gps',
      'settings put secure location_providers_allowed +network',
      'cmd location set-location-enabled true',
      if (scan) 'settings put global wifi_scan_always_enabled 1',
      if (scan) 'settings put global ble_scan_always_enabled 1',
    ].map((c) => '$c >/dev/null 2>&1').join('; ');

/// 1.64.0: Netzwerk-Position nehmen? Nein, solange eine höchstens 30 s alte GPS-Position mindestens so genau ist.
bool aprsPreferNet(AprsFix? gps, AprsFix net) =>
    gps == null || net.time.difference(gps.time).inSeconds > 30 || net.accuracyM < gps.accuracyM;
