// Android Auto (1.83.0): der N8 Client im Auto-Display – als Audio-App („Medien“) mit eigener Funkanzeige.
//
// Android Auto zeichnet die Oberfläche selbst (Vorlagen des Fahrzeugs, damit nichts vom Fahren ablenkt). Eigene
// Widgets gibt es dort nicht – was der Client gestalten kann, sind:
//   • das große Bild der Wiedergabe-Seite: Der Client zeichnet es selbst im N8-Design (Stil, Farbe und Inhalt
//     einstellbar) und schickt es bei jeder Änderung neu – Sprecher, Kanal, Senden, Pegel …
//   • Titel/Untertitel, die Knöpfe neben Play/Pause (Reihenfolge einstellbar) und die Listen („Reiter“) im Menü.
//   • was Lenkradtasten tun: Play/Pause = Senden ein/aus (Standard) oder Ton aus, Weiter/Zurück = Kanal ±.
//
// Diese Datei ist reine Logik ohne Flutter-Oberfläche und ohne Plattformkanal (testbar). Die Brücke zum Android-Dienst
// steckt in car_bridge.dart, das Bild in ui/widgets/car_art.dart.

/// Bildstile der Wiedergabe-Seite (ID → Bezeichnung, Erklärung).
const carStyles = <String, (String, String)>{
  'funk': ('Funkdisplay', 'Wie das Display eines Funkgeräts: Kanalzeile, großes Rufzeichen, Pegel'),
  'gross': ('Großes Rufzeichen', 'Nur das Wichtigste, riesig – gut ablesbar auf kleinen Displays'),
  'karte': ('N8-Karte', 'Glas-Karte im Stil des N8 Clients mit Farbverlauf'),
};

/// Akzentfarben (ID → Bezeichnung, ARGB). 'auto' = Farbe des gewählten Farbprofils.
const carAccents = <String, (String, int)>{
  'auto': ('wie Farbprofil', 0),
  'n8': ('N8-Blau', 0xFF3D9BFF),
  'cyan': ('Cyan', 0xFF40C8E0),
  'green': ('Grün', 0xFF31CA62),
  'amber': ('Bernstein', 0xFFFFB200),
  'magenta': ('Magenta', 0xFFFF2DD1),
};

/// Hintergrund der Bilder: Android Auto ist fast immer dunkel; „hell“ für Fahrzeuge mit Tag-Modus.
const carBackgrounds = <String, String>{'dark': 'Dunkel', 'black': 'Schwarz (OLED)', 'light': 'Hell'};

/// Inhalte des Bildes (ID → Bezeichnung). Reihenfolge = Anzeige-Reihenfolge im Einstellungsdialog.
const carShowItems = <String, String>{
  'channel': 'Kanalnummer und -name',
  'name': 'Name und Ort des Sprechers',
  'state': 'Zustand (Bereit / Empfang / Senden) mit Zeit',
  'level': 'Pegel (Empfang bzw. Mikrofon)',
  'last': 'Zuletzt gehört',
  'clock': 'Uhrzeit',
  'qcode': 'Betriebsart (QRV / QRL / QRT)',
  'count': 'Stationen im Kanal',
};

const carShowDefault = ['channel', 'name', 'state', 'level', 'last', 'qcode', 'count'];

/// Knöpfe neben Play/Pause (eigene Aktionen in Android Auto). Reihenfolge = Platz in der Leiste.
const carButtons = <String, (String, String)>{
  'ptt': ('Senden', 'Senden ein/aus – beendet sich spätestens nach der eingestellten Zeit'),
  'status': ('QRV / QRL / QRT', 'Betriebsart weiterschalten'),
  'home': ('Heimkanal', 'Direkt auf den Heimkanal'),
  'connect': ('Verbinden / Trennen', 'FRN-Verbindung auf- bzw. abbauen'),
  'aprs': ('APRS-Bake', 'Position jetzt senden (nur mit eingeschaltetem APRS)'),
};

const carButtonsDefault = ['ptt', 'status', 'home'];

/// Listen im Android-Auto-Menü (Reiter oben). Android Auto zeigt höchstens vier.
const carTabs = <String, (String, String)>{
  'channels': ('Kanäle', 'Kanalliste aus der CPS bzw. alle Räume des Servers'),
  'rooms': ('Räume', 'Alle Räume des Servers mit Belegung (nur wenn es eine eigene Kanalliste gibt)'),
  'stations': ('Stationen', 'Wer gerade im Kanal ist'),
  'heard': ('Gehört', 'Die letzten Durchgänge mit Uhrzeit'),
};

const carTabsDefault = ['channels', 'stations', 'heard'];

/// Lenkrad- bzw. Medientaste Play/Pause.
const carPlayKeys = <String, String>{'ptt': 'Senden ein/aus', 'mute': 'Ton aus/an', 'off': 'nichts'};

/// Lenkradtasten Weiter/Zurück (auch die ⏮ ⏭ auf dem Display).
const carSkipKeys = <String, String>{'channel': 'Kanal weiter/zurück', 'off': 'nicht belegt (Platz für Knöpfe)'};

/// Höchste Sendedauer per Knopf/Lenkrad in Sekunden (Sicherheit, falls man das Ausschalten vergisst).
const carTxLimits = [30, 60, 90, 120, 180, 300];

/// Einstellungen für Android Auto (gespeichert als AppSettings.carAuto, Teil des Codeplugs).
class CarConfig {
  bool enabled;
  String style;
  String accent;
  String background;
  List<String> show;
  List<String> buttons;
  List<String> tabs;
  String playKey;
  String skipKeys;
  int txLimit;
  bool autoConnect; // beim Verbinden mit dem Auto die FRN-Verbindung aufbauen
  bool txBorder; // beim Senden roter Rahmen ums Bild
  bool bigCall; // Rufzeichen so groß wie möglich (alle Stile)

  CarConfig({
    this.enabled = true,
    this.style = 'funk',
    this.accent = 'auto',
    this.background = 'dark',
    List<String>? show,
    List<String>? buttons,
    List<String>? tabs,
    this.playKey = 'ptt',
    this.skipKeys = 'channel',
    this.txLimit = 120,
    this.autoConnect = true,
    this.txBorder = true,
    this.bigCall = false,
  })  : show = show ?? List.of(carShowDefault),
        buttons = buttons ?? List.of(carButtonsDefault),
        tabs = tabs ?? List.of(carTabsDefault);

  factory CarConfig.defaults() => CarConfig();

  bool shows(String id) => show.contains(id);

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'style': style,
        'accent': accent,
        'background': background,
        'show': show,
        'buttons': buttons,
        'tabs': tabs,
        'playKey': playKey,
        'skipKeys': skipKeys,
        'txLimit': txLimit,
        'autoConnect': autoConnect,
        'txBorder': txBorder,
        'bigCall': bigCall,
      };

  /// Unbekannte Werte fallen still auf den Standard zurück (Format zwischen Versionen austauschbar).
  factory CarConfig.fromJson(Map<String, dynamic>? j) {
    if (j == null) return CarConfig();
    String pick(String k, Map<String, Object> allowed, String def) {
      final v = '${j[k] ?? ''}';
      return allowed.containsKey(v) ? v : def;
    }

    List<String> list(String k, Iterable<String> allowed, List<String> def, {int? max}) {
      final v = j[k];
      if (v is! List) return List.of(def);
      final out = <String>[];
      for (final x in v) {
        final s = '$x';
        if (allowed.contains(s) && !out.contains(s)) out.add(s);
      }
      return max != null && out.length > max ? out.sublist(0, max) : out;
    }

    final lim = (j['txLimit'] as num?)?.toInt() ?? 120;
    return CarConfig(
      enabled: j['enabled'] != false,
      style: pick('style', carStyles, 'funk'),
      accent: pick('accent', carAccents, 'auto'),
      background: pick('background', carBackgrounds, 'dark'),
      show: list('show', carShowItems.keys, carShowDefault),
      buttons: list('buttons', carButtons.keys, carButtonsDefault, max: 4),
      tabs: list('tabs', carTabs.keys, carTabsDefault, max: 4),
      playKey: pick('playKey', carPlayKeys, 'ptt'),
      skipKeys: pick('skipKeys', carSkipKeys, 'channel'),
      txLimit: carTxLimits.contains(lim) ? lim : 120,
      autoConnect: j['autoConnect'] != false,
      txBorder: j['txBorder'] != false,
      bigCall: j['bigCall'] == true,
    );
  }
}

/// Funkzustand fürs Auto-Display.
enum CarRadio { offline, connecting, idle, rx, tx }

/// Alles, was Bild, Titel und Listen im Auto zeigen – fertig aufbereitet (Vorschau und echter Betrieb).
class CarSnapshot {
  final CarRadio radio;
  final String channelLabel; // Kanalname bzw. Raum
  final int channelNo; // 1-basiert, 0 = kein Kanal aus der Liste
  final int channelCount;
  final String server;
  final String call; // Sprecher bzw. eigenes Rufzeichen beim Senden
  final String name; // Name · Ort
  final Duration elapsed;
  final double level; // 0…1
  final String last; // „DO2XYZ · 14:03“
  final String qcode;
  final int stations;
  final bool muted;
  final DateTime now;
  final String own; // eigenes Rufzeichen

  const CarSnapshot({
    required this.radio,
    this.channelLabel = '',
    this.channelNo = 0,
    this.channelCount = 0,
    this.server = '',
    this.call = '',
    this.name = '',
    this.elapsed = Duration.zero,
    this.level = 0,
    this.last = '',
    this.qcode = 'QRV',
    this.stations = 0,
    this.muted = false,
    required this.now,
    this.own = '',
  });

  bool get online => radio == CarRadio.idle || radio == CarRadio.rx || radio == CarRadio.tx;

  /// Zustandswort wie im Funkdisplay.
  String get stateText => switch (radio) {
        CarRadio.offline => 'Getrennt',
        CarRadio.connecting => 'Verbinde …',
        CarRadio.idle => 'Bereit',
        CarRadio.rx => 'Empfang',
        CarRadio.tx => 'Senden',
      };

  String get elapsedText {
    final s = elapsed.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// Titel (große Zeile) in Android Auto.
  String get title => switch (radio) {
        CarRadio.rx || CarRadio.tx => call,
        CarRadio.idle => channelLabel.isEmpty ? 'Bereit' : channelLabel,
        CarRadio.connecting => 'Verbinde …',
        CarRadio.offline => 'Nicht verbunden',
      };

  /// Untertitel in Android Auto.
  String get subtitle => switch (radio) {
        CarRadio.tx => 'Senden $elapsedText · $channelLabel',
        CarRadio.rx => [if (name.isNotEmpty) name, channelLabel].join(' · '),
        CarRadio.idle => [qcode, if (stations > 0) '$stations Stationen', if (muted) 'Ton aus'].join(' · '),
        CarRadio.connecting => server,
        CarRadio.offline => 'Kanal wählen oder „Verbinden“',
      };

  /// Kennung, an der man erkennt, dass sich das Bild ändern muss (ohne Pegel und Sekunden, die fließen).
  String keyFor(CarConfig c) => [
        radio.name, channelLabel, channelNo, channelCount, call, name, last, qcode, stations, muted, own,
        if (c.shows('clock')) '${now.hour}:${now.minute}',
        if (c.shows('state') && (radio == CarRadio.rx || radio == CarRadio.tx)) elapsed.inSeconds,
        if (c.shows('level') && (radio == CarRadio.rx || radio == CarRadio.tx)) (level * 10).round(),
      ].join('|');
}

/// Eintrag einer Liste im Auto-Menü.
class CarItem {
  final String id; // „ch:3“, „room:Name“, „st:<id>“, „heard:2“
  final String title;
  final String subtitle;
  final String icon; // Symbol im Android-Paket: channel, channel_on, room, station, station_talk, heard
  final bool playable; // Antippen tut etwas (Kanal wählen)
  const CarItem(this.id, this.title, this.subtitle, this.icon, {this.playable = true});
  Map<String, Object> toMap() => {'id': id, 'title': title, 'subtitle': subtitle, 'icon': icon, 'playable': playable};
}

/// Was ein Knopf bzw. eine Taste im Auto auslösen soll – entschieden ohne Seiteneffekte (testbar).
enum CarAction { none, pttOn, pttOff, mute, unmute, channelNext, channelPrev, status, home, connect, disconnect, aprs, tune }

/// Befehl aus Android Auto → Aktion. [wheel] = Lenkrad/Medientaste (sonst Bildschirm).
CarAction carActionFor(String cmd, CarConfig c, {required bool transmitting, required bool muted, required bool online, bool wheel = false}) {
  switch (cmd) {
    case 'play' || 'pause' || 'playpause':
      // Bildschirm: Play/Pause in der Mitte ist immer „Ton“. Lenkrad: wie eingestellt.
      final mode = wheel ? c.playKey : 'mute';
      if (!online && !transmitting && mode != 'off') return CarAction.connect; // getrennt: Play verbindet
      if (mode == 'ptt') return transmitting ? CarAction.pttOff : (online ? CarAction.pttOn : CarAction.connect);
      if (mode == 'mute') {
        if (cmd == 'play') return muted ? CarAction.unmute : CarAction.none;
        if (cmd == 'pause') return muted ? CarAction.none : CarAction.mute;
        return muted ? CarAction.unmute : CarAction.mute;
      }
      return CarAction.none;
    case 'next':
      return c.skipKeys == 'channel' && !transmitting ? CarAction.channelNext : CarAction.none;
    case 'prev':
      return c.skipKeys == 'channel' && !transmitting ? CarAction.channelPrev : CarAction.none;
    case 'ptt':
      return transmitting ? CarAction.pttOff : (online ? CarAction.pttOn : CarAction.connect);
    case 'status':
      return CarAction.status;
    case 'home':
      return transmitting ? CarAction.none : CarAction.home;
    case 'connect':
      return online ? CarAction.disconnect : CarAction.connect;
    case 'aprs':
      return CarAction.aprs;
    case 'stop':
      return transmitting ? CarAction.pttOff : CarAction.none;
    default:
      return cmd.startsWith('ch:') || cmd.startsWith('room:') ? (transmitting ? CarAction.none : CarAction.tune) : CarAction.none;
  }
}

/// Knöpfe, die Android Auto zeigen soll (mit Zustand für Symbol und Beschriftung).
List<Map<String, Object>> carButtonList(CarConfig c, CarSnapshot s, {bool aprsOn = false}) => [
      for (final b in c.buttons)
        if (b != 'aprs' || aprsOn)
          switch (b) {
            'ptt' => {'id': 'ptt', 'label': s.radio == CarRadio.tx ? 'Senden beenden' : 'Senden', 'icon': s.radio == CarRadio.tx ? 'ptt_on' : 'ptt'},
            'status' => {'id': 'status', 'label': 'Betriebsart ${s.qcode}', 'icon': 'status_${s.qcode.toLowerCase()}'},
            'home' => {'id': 'home', 'label': 'Heimkanal', 'icon': 'home'},
            'connect' => {'id': 'connect', 'label': s.online ? 'Trennen' : 'Verbinden', 'icon': s.online ? 'link_off' : 'link'},
            _ => {'id': 'aprs', 'label': 'APRS-Bake senden', 'icon': 'aprs'},
          },
    ];
