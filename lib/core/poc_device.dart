// PoC-Funkgeräte (Android-Handfunkgeräte mit eigener PTT-Taste) erkennen.
//
// Die Erkennung ist eine reine Funktion über die Angaben, die Android liefert (Hersteller, Marke, Modell, Gerät,
// erkannte PTT-Tastencodes der Eingabegeräte, Namen der Eingabegeräte, installierte PoC-Apps). So lässt sie sich
// ohne Gerät testen. Hersteller-Profile bringen die passenden PTT-Nachrichten und Tastencodes mit – Schwerpunkt
// Hytera (PNC-, PDC-, PTC- und P-Serie).

import 'dart:math' as math;

import 'display_info.dart';

/// Profil eines PoC-Herstellers: bekannte PTT-Nachrichten (Broadcasts) und Tastencodes.
class PocProfile {
  final String vendor;
  final List<String> down, up;
  final List<int> keys;
  final String hint;
  const PocProfile(this.vendor, {this.down = const [], this.up = const [], this.keys = const [], this.hint = ''});
}

/// Tastencodes, die PoC-Geräte für die seitliche PTT-Taste melden (nur aktiv, wenn ein PoC-Gerät erkannt ist –
/// auf normalen Handys bleiben die Tasten unangetastet).
///  • 634 – Hytera P50/P60 und weitere Hytera-Geräte (Linux KEY_SELECTIVE_SCREEN 0x27A, als PTT belegt)
///  • 228, 230 – verbreitet bei PoC-Firmware (u. a. Motorola LEX, viele chinesische PoC-Geräte, ProPTT2-Standard)
///  • 301, 381 – Ulefone Armor mit PTT-Taste · 520–522 – Urovo
const genericPocKeys = <int>[634, 228, 230, 301, 381, 520, 521, 522];

const hyteraProfile = PocProfile(
  'Hytera',
  down: [
    'com.hytera.ptt.down', 'com.hytera.action.PTT_DOWN', 'com.hytera.intent.action.PTT_DOWN', //
    'hytera.intent.action.PTT_DOWN', 'com.hytera.ptt.KEY_DOWN', 'android.intent.action.PTT_DOWN',
    'android.intent.action.ACTION_PTT_BUTTON_DOWN', 'android.intent.action.PTT.down', // 1.80.0 (P50-Tastentester)
  ],
  up: [
    'com.hytera.ptt.up', 'com.hytera.action.PTT_UP', 'com.hytera.intent.action.PTT_UP', //
    'hytera.intent.action.PTT_UP', 'com.hytera.ptt.KEY_UP', 'android.intent.action.PTT_UP',
    'android.intent.action.ACTION_PTT_BUTTON_UP', 'android.intent.action.PTT.up',
  ],
  keys: [634, 636, 230, 228],
  hint: 'Hytera: PTT kommt je nach Modell als Systemnachricht (auch im Hintergrund) oder als Tastencode 634. '
      'Belegt HyTalk die Taste fest, in HyTalk unter Einstellungen die PTT-Taste für andere Apps freigeben bzw. HyTalk beenden.',
);

/// 1.77.0: Tasten ohne Android-Keycode (KEYCODE_UNKNOWN, z. B. GPIO-Seitentasten am Motorola LEX L11) führt der
/// Client über ihren Scancode als [scanBase] + Scancode; eingetragen und angezeigt als „s744“.
const scanBase = 100000;

/// „634“ → 634, „s744“/„S 744“/„scan744“ → [scanBase] + 744, sonst null.
int? parseKeyCode(String v) {
  final t = v.trim().toLowerCase();
  final m = RegExp(r'^(?:s|scan)\s*:?\s*(\d+)$').firstMatch(t);
  if (m != null) {
    final n = int.parse(m.group(1)!);
    return n > 0 && n < scanBase ? scanBase + n : null;
  }
  final n = int.tryParse(t);
  return n != null && n > 0 ? n : null;
}

/// Anzeige eines Tastencodes: Keycode als Zahl, Scancode-Tasten als „s744“.
String keyCodeLabel(int code) => code >= scanBase ? 's${code - scanBase}' : '$code';

/// Motorola Solutions LEX L10/L11/L11e (1.77.0, Praxis Daniel): Die Firmware fängt die PTT-Taste ab, bevor eine
/// App im Vordergrund sie bekommt (Talkgroup-Wippe/Motorola-PTT-App), und meldet sie je nach Version ohne
/// Android-Keycode. Zuverlässig geht PTT nur über die Bedienungshilfe „N8 Client – PTT-Taste“.
const motorolaLexProfile = PocProfile(
  'Motorola Solutions',
  keys: [228, 230],
  hint: 'Motorola LEX: Die PTT-Taste kommt nur über die Bedienungshilfe „N8 Client – PTT-Taste“ an (Einstellungen › '
      'Bedienungshilfen, oder per USB „Programmieren › Gerät einrichten“). Danach unter „Tastatur, Medientasten & PoC“ '
      'die Taste anlernen – Tasten ohne Keycode erscheinen als „s“ + Scancode (z. B. s744).',
);

/// Hersteller → Profil (Kleinbuchstaben, Teil von Hersteller/Marke).
const pocVendors = <String, PocProfile>{
  'hytera': hyteraProfile,
  'inrico': PocProfile('Inrico', keys: [230, 228]),
  'sonim': PocProfile('Sonim', down: ['com.sonim.intent.action.PTT_KEY_DOWN'], up: ['com.sonim.intent.action.PTT_KEY_UP']),
  'runbo': PocProfile('Runbo', down: ['com.runbo.ptt.key.down'], up: ['com.runbo.ptt.key.up']),
  'caltta': PocProfile('Caltta', down: ['com.caltta.ptt.down'], up: ['com.caltta.ptt.up']),
  'kirisun': PocProfile('Kirisun'),
  'ruggear': PocProfile('RugGear', down: ['android.intent.action.PTT.down'], up: ['android.intent.action.PTT.up']),
  'boxchip': PocProfile('BoxChip'),
  'retevis': PocProfile('Retevis'),
  'ailunce': PocProfile('Ailunce'),
  'anysecu': PocProfile('Anysecu'),
  'siyata': PocProfile('Siyata'),
  'aoro': PocProfile('AORO'),
  'uniwa': PocProfile('UNIWA'),
  'belfone': PocProfile('Belfone'),
  'senhaix': PocProfile('SenHaiX'),
  'zastone': PocProfile('Zastone'),
  'tid': PocProfile('TID'),
  'elink': elinkProfile,
  'motorola solutions': motorolaLexProfile,
};

/// Motorola-LEX-Modelle (melden als Hersteller teils nur „motorola“, daher über den Modellnamen).
final _lexModel = RegExp(r'^LEX\s?[FL]\d+', caseSensitive: false);

/// ELINK YM-258 (1.39.0): PoC-Funkgerät mit 1,77″-Farbdisplay 160×128 (quer), Tastenfeld ohne Touch. PTT kommt
/// je nach Firmware als Tastencode (verbreitet 228/230/301) oder als Systemnachricht der Zello-kompatiblen Firmware.
const elinkProfile = PocProfile(
  'ELINK',
  down: ['android.intent.action.PTT.down', 'android.intent.action.PTT_DOWN', 'com.android.action.ptt.down'],
  up: ['android.intent.action.PTT.up', 'android.intent.action.PTT_UP', 'com.android.action.ptt.up'],
  keys: [228, 230, 301, 381],
  hint: 'ELINK YM-258: Display 160×128 ohne Touch – Bedienung über die Tasten (◀ ▶ Seiten, ▲ ▼ Auswahl, OK Menü). '
      'Reagiert die PTT-Taste nicht, unter „Tastatur, Medientasten & PoC“ die Taste anlernen.',
);

/// Bekannte PoC-Geräte mit Mini-Display (Modellname → Anzeige), für die die Mini-Ansicht automatisch gilt.
final _miniModel = RegExp(r'(?<![0-9a-z])YM[-_ ]?258(?![0-9a-z])', caseSensitive: false);

/// Hytera-Modelle: PNC (PoC), PDC/PTC (Hybrid DMR/TETRA + LTE), P50/P60, MNC (Mobil-PoC), VM (Bodycam mit PTT).
/// 1.80.0: auch „P50E“, „P50 Pro“, „HYT P50“, „HYT-P50-Pro“ (Gerätename je nach Firmware mit Herstellerkürzel davor).
final _hyteraModel = RegExp(r'^(HYT[-_ ]?)?((PNC|PDC|PTC|MNC|VM)\s?\d{3}|P[56]0(?![0-9]))', caseSensitive: false);

/// Modelle anderer Hersteller, deren Name schon „PoC-Funkgerät“ verrät.
final _pocModel = RegExp(
  r'\b(poc|ptt)\b|^LEX\s?[FL]\d+',
  caseSensitive: false,
);

/// Android-Pakete von PoC-Diensten der Hersteller (Hytera HyTalk u. a.).
const pocApps = <String, String>{
  'com.hytera.ocean': 'Hytera HyTalk',
  'com.hytalkpro.ocean': 'Hytera HyTalk Pro',
  'com.hytera.hytalk': 'Hytera HyTalk',
  'com.hytera.poc': 'Hytera PoC',
  'com.inrico.poc': 'Inrico PoC',
  'com.corget': 'RealPTT',
  'com.caltta.ptt': 'Caltta PoC',
};

class PocDetection {
  final bool isPoc;
  /// Gerät mit bekanntem Mini-Display (z. B. ELINK YM-258, 160×128) – Mini-Ansicht mit Tastenbedienung.
  final bool mini;
  final String vendor; // z. B. „Hytera“ oder leer
  final String model;
  final List<String> reasons; // woran erkannt (für die Einstellungen)
  final PocProfile? profile;
  /// 1.49.1: Android meldet einen benutzbaren Touchscreen (Merkmal und Eingabegerät); unbekannt = true.
  final bool touch;
  const PocDetection({required this.isPoc, this.mini = false, this.vendor = '', this.model = '', this.reasons = const [], this.profile, this.touch = true});

  static const none = PocDetection(isPoc: false);

  bool get hytera => vendor == 'Hytera';

  String get label => [vendor, model].where((e) => e.isNotEmpty).join(' ');

  /// Alle PTT-Tastencodes, auf die der Client auf diesem Gerät hört.
  List<int> keys([List<int> extra = const []]) => {...?profile?.keys, ...genericPocKeys, ...extra}.toList();
}

/// Erkennung aus den Angaben von Android (`pocInfo`).
PocDetection detectPoc(Map<String, dynamic> m) {
  String s(String k) => '${m[k] ?? ''}'.trim();
  final man = s('manufacturer'), brand = s('brand'), model = s('model'), device = s('device');
  final hay = '$man $brand'.toLowerCase();
  final reasons = <String>[];
  PocProfile? profile;
  var vendor = '';
  for (final e in pocVendors.entries) {
    if (RegExp('\\b${e.key}\\b').hasMatch(hay) || (e.key.length > 4 && hay.contains(e.key))) {
      profile = e.value;
      vendor = e.value.vendor;
      break;
    }
  }
  // Hytera-Modelle auch ohne passenden Herstellereintrag (z. B. Geräte, die als „HYT“ oder ODM-Name melden)
  final hytModel = _hyteraModel.hasMatch(model) || _hyteraModel.hasMatch(device);
  // ELINK YM-258 (meldet je nach Firmware „YM-258“, „ym_258“ oder „YM258“, Hersteller oft ODM-Name)
  final mini = _miniModel.hasMatch(model) || _miniModel.hasMatch(device) || _miniModel.hasMatch(s('product'));
  if (vendor.isEmpty && mini) {
    profile = elinkProfile;
    vendor = 'ELINK';
  }
  if ((vendor.isEmpty || vendor == 'Motorola Solutions') && (_lexModel.hasMatch(model) || _lexModel.hasMatch(device))) {
    profile = motorolaLexProfile;
    vendor = 'Motorola Solutions';
  }
  if (vendor.isEmpty && (hytModel || hay.contains('hyt'))) {
    profile = hyteraProfile;
    vendor = 'Hytera';
  }
  var poc = false;
  if (vendor.isNotEmpty) {
    poc = true;
    reasons.add('Hersteller $vendor');
  }
  if (vendor == 'Hytera' && hytModel) reasons.add('Modell $model');
  if (vendor == 'Motorola Solutions' && _lexModel.hasMatch(model)) reasons.add('Modell $model');
  if (mini) reasons.add('Modell ${model.isEmpty ? device : model} (Display 160×128)');
  if (vendor.isEmpty && _pocModel.hasMatch(model)) {
    poc = true;
    reasons.add('Modellname $model');
  }
  final keys = ((m['pttKeys'] as List?) ?? const []).map((e) => '$e').toList();
  if (keys.isNotEmpty) {
    poc = true;
    reasons.add('PTT-Taste (Code ${keys.join(', ')})');
  }
  final inputs = ((m['inputs'] as List?) ?? const []).map((e) => '$e').where((n) => RegExp(r'ptt|poc|side.?key', caseSensitive: false).hasMatch(n)).toList();
  if (inputs.isNotEmpty) {
    poc = true;
    reasons.add('Eingabegerät „${inputs.first}“');
  }
  final apps = ((m['apps'] as List?) ?? const []).map((e) => '$e').where(pocApps.containsKey).toList();
  if (apps.isNotEmpty) {
    poc = true;
    reasons.add('PoC-App ${pocApps[apps.first]}');
    if (vendor.isEmpty && apps.first.contains('hyt')) {
      vendor = 'Hytera';
      profile = hyteraProfile;
    }
  }
  final touch = m['touch'] is bool ? m['touch'] as bool : true;
  if (poc && !touch) reasons.add('ohne Touch');
  return PocDetection(isPoc: poc, mini: mini, vendor: vendor, model: model, reasons: reasons, profile: profile, touch: touch);
}

/// Informationsgrad der Funkansicht auf kleinen Displays: 0 = knapp (Raum, Sprecher, Zeit), 1 = mittel
/// (+ Stationen im Raum, letzte Durchgänge), 2 = ausführlich (+ Pegel, Grafen). [pref] 'auto', 'low', 'mid', 'high'.
/// 1.45.0: Ist die echte Displaygröße bekannt ([display], Android), zählen bei Mini-/PoC-Displays deren Pixel statt der
/// logischen Punkte – sonst bekäme ein 240×320-Display mit hoher gemeldeter Dichte zu wenig Inhalt.
int infoLevel(double w, double h, String pref, {DisplayInfo? display}) {
  if (display != null && display.valid && pref == 'auto' &&
      (display.screenClass == ScreenClass.poc || display.screenClass == ScreenClass.mini)) {
    (w, h) = display.oriented(w, h);
  }
  switch (pref) {
    case 'low':
      return 0;
    case 'mid':
      return 1;
    case 'high':
      return 2;
  }
  final area = w * h;
  if (w < 300 || h < 300 || area < 100000) return 0; // 240×320, 240×240, 320×240
  if (area < 200000 || (w < 380 && h < 560)) return 1; // 320×480, 480×320, 360×480
  return 2;
}

/// Mini-Display (1.39.0): Bildschirm, auf dem nur die Mini-Ansicht mit Tastenbedienung sinnvoll ist – z. B.
/// 160×128 (ELINK YM-258) oder 128×160, auch bei niedriger Pixeldichte (213×171 logische Punkte).
bool isMiniScreen(double w, double h) => math.min(w, h) <= 200 && math.max(w, h) <= 280;

/// Mini-Ansicht verwenden? [pref] 'auto' (Mini-Display oder bekanntes Mini-Gerät), 'on', 'off'.
/// 1.45.0: Mit bekannter echter Displaygröße ([display], Android) entscheiden die Pixel, nicht die logischen Punkte.
/// 1.49.1: [touchlessPoc] – PoC-Funkgerät ohne Touchscreen: dann bekommt auch ein kleines PoC-Display (z. B. 240×320)
/// die Mini-Ansicht mit Tastenmenü, mitskaliert.
bool useMiniView(double w, double h, String pref, {bool knownMini = false, DisplayInfo? display, bool touchlessPoc = false}) => switch (pref) {
      'on' => true,
      'off' => false,
      _ => display != null && display.valid
          // echte Pixel bekannt: Mini-Display – oder als Mini-Gerät erkanntes bzw. Touch-loses PoC-Gerät mit kleinem Display
          ? display.screenClass == ScreenClass.mini || ((knownMini || touchlessPoc) && display.screenClass == ScreenClass.poc)
          : isMiniScreen(w, h) || knownMini,
    };

/// Kleines Display (PoC-Layout: knappe Kopfzeile, kleine Schaltflächen)? Logisch schmal/niedrig oder – mit bekannter
/// echter Displaygröße – ein PoC-/Mini-Display, auch wenn die gemeldete Dichte mehr Punkte vorgaukelt.
bool isTinyScreen(double w, double h, {DisplayInfo? display}) =>
    w < 380 ||
    h < 560 ||
    (display != null && display.valid && (display.screenClass == ScreenClass.poc || display.screenClass == ScreenClass.mini));
