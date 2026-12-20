# Changelog

Alle Änderungen am N8 Client. Versionierung nach [SemVer](https://semver.org/lang/de/).

## [1.86.0] – 2026-12-21

### 🎙️ Kein Stottern mehr am Ende eines Durchgangs

**Die Meldung (Dennis, über Daniel, 21.12.2026):** „Am Ende eines Durchganges, also wenn ich die PTT loslasse,
stottert mein Ende“ – unter Android.

Zwei Ursachen, beide im Client, beide unter Android am deutlichsten:

- **Das letzte Wort wurde abgeschnitten.** Das Mikrofon liefert seine Daten in Blöcken von 256 ms. Beim Loslassen
  der PTT stoppte der Client sofort – der angefangene Block und die Eingangsverzögerung des Geräts (unter Android
  50–150 ms, im Headset-/robusten Modus mehr) gingen verloren, das Ende brach mitten in der Silbe ab. Jetzt läuft das
  Mikrofon nach dem Loslassen kurz nach (0,15–0,45 s), bis der Block mit dem zuletzt Gesprochenen da ist; erst dann
  gehen das letzte Paket und das Ende („RX0“) an den Server. Die Anzeige springt trotzdem sofort auf „Bereit“.
  Wer in dieser kurzen Zeit wieder drückt, sendet einfach weiter – ohne neue Freigabe.
- **Bei den Zuhörern hing das letzte Stück.** Lief der Wiedergabepuffer kurz vor Schluss leer (Mobilfunk,
  ungleichmäßiger Takt), wartete er auf 250 ms Nachschub. Das letzte Paket hat aber nur 200 ms – es blieb liegen, bis
  das Ende erkannt war (bis zu 0,9 s), und kam dann hinterher: „…Wor – – – t“. Jetzt spielt der Client einen
  angehaltenen Rest sofort aus, sobald der Server „niemand spricht“ meldet oder 300 ms lang nichts mehr kam.
- Das letzte Paket wird vor der Stille sanft ausgeblendet (kein Knacks).
- Neue Tests (`test/tx_tail_test.dart`). Der Empfangsteil hilft allen Zuhörern mit N8 Client ab 1.86.0, egal womit
  gesendet wird; der Sendeteil hilft allen, die mit 1.86.0 senden.

## [1.85.1] – 2026-12-20

### 🔌 T-Embed am USB: Verbinden robuster

- Bekommt der Client vom T-Embed keine Eingabeaufforderung (die Schnittstelle steckt noch in der Sitzung eines
  anderen Programms, z. B. des Embo Zero Studio), versucht er es direkt per RPC-Ping. Antwortet der T-Embed gar
  nicht, setzt der Client die USB-Verbindung einmal selbst zurück und weckt ihn neu. Gleiches Vorgehen wie
  Embo Zero Studio 2.8.4; der „qT-Embed“-Modus von Embo Zero 2.8.4 wird erkannt.

## [1.85.0] – 2026-12-20

### 🔌 CPS: Embo Zero (T-Embed) am USB-Kabel

**Der Wunsch (Daniel, 20.12.2026):** Der N8 Client soll den T-Embed erkennen.

Bisher suchte die CPS am USB nur Android-Geräte über ADB. Der T-Embed hat kein ADB und tauchte dort deshalb nie auf,
nur über WLAN, und auch das nur bei laufender FRN-App mit eingeschaltetem Programmier-Dienst.

- Unter *CPS → Mit Gerät verbinden → USB* erscheint jetzt **Embo Zero (T-Embed)** (USB-Kennung 303a:1001 bzw.
  0483:5740), ganz ohne ADB oder Platform-Tools. Der Client schaltet den T-Embed selbst in den Programmier-Modus
  (wie das Embo Zero Studio) und spricht mit ihm über das Flipper-RPC.
- Codeplug lesen, schreiben und *Rückgängig* gehen direkt auf der SD-Karte (`/ext/apps_data/frn/codeplug.n8cp`,
  Sicherung daneben). Am Kabel ohne PIN und mit FRN-Kennwort. Werte, die nur der T-Embed kennt (Kanal-Auswahl,
  Gateway, PMR), bleiben beim Schreiben erhalten. Die FRN-App muss dafür nicht laufen; ab Embo Zero 2.8.3 übernimmt
  sie einen neuen Stand auch im laufenden Betrieb.
- **WLAN** am T-Embed einrichten geht am Kabel ebenfalls: das Netz wird gespeichert, der T-Embed verbindet sich beim
  nächsten WLAN-Start damit. Gespeicherte Netze lassen sich löschen.
- Die Geräteseite zeigt beim T-Embed *Firmware* und *Embo Zero FRN* statt Android-Version und N8-Client-Version.
- Nur Windows, macOS und Linux. Das Embo Zero Studio muss dabei geschlossen sein (es belegt die Schnittstelle).
- Neue Tests gegen eine nachgebildete SD-Karte (`test/embo_usb_test.dart`).

## [1.84.0] – 2026-12-20

### 📻 CPS für Embo Zero (T-Embed)

**Der Wunsch (Daniel, 20.12.2026):** Eine FRN-App für Embo Zero im MiniPoC-Stil, deren FRN-Daten sich auch mit dem
N8 Client im CPS-Modus einstellen lassen.

Die neue FRN-App in **Embo Zero 2.8** (LilyGo T-Embed CC1101) bringt den N8-Programmierdienst gleich mit: gleiches
Protokoll (Port 47800, Suche per UDP, Bestätigung am Gerät, PIN), gleiches Codeplug-Format. Der N8 Client findet den
T-Embed deshalb ganz normal unter *CPS → Mit Gerät verbinden → WLAN*.

- **Kennwort über WLAN:** Meldet ein Gerät `passwordOverWlan` (bei Embo Zero im FRN-Menü *Kennwort über WLAN annehmen*,
  abschaltbar), schickt die CPS das FRN-Kennwort beim Schreiben mit. Der T-Embed hat kein USB-ADB, das Kennwort ginge
  sonst gar nicht aufs Gerät. Für Android-Geräte bleibt alles wie bisher: Kennwort nur über USB.
- Die Verbindungszeile zeigt jetzt die Gegenstelle, z. B. *Embo Zero FRN 1.0.0* statt immer *N8 Client*.

## [1.83.0] – 2026-12-18

### 🚗 Android Auto

**Der Wunsch (Daniel, 18.12.2026):** „Android Auto Unterstützung einbauen – optisch perfekt und anpassbar.“

Der N8 Client erscheint im Auto bei den **Audio-Apps**. Android Auto baut die Oberfläche selbst (Vorlagen des Fahrzeugs,
damit nichts vom Fahren ablenkt) – eigene Bedienelemente erlaubt es nicht. Ganz frei gestaltbar ist nur das **große Bild**
der Wiedergabe-Seite: Das zeichnet der Client jetzt selbst im N8-Design und schickt es bei jeder Änderung neu.

**Im Auto:**

- **Funkbild** mit Kanal (Nummer, Name, 3/12), großem Rufzeichen des Sprechers, Name und Ort, Zustand *Bereit / Empfang /
  Senden* mit Zeit, Pegel (Empfang bzw. Mikrofon), *zuletzt gehört*, Betriebsart und Stationen im Kanal. Beim Senden das
  eigene Rufzeichen in Rot und ein **roter Rahmen**.
- **Titel und Untertitel** wie am Funkgerät (Sprecher · Name · Kanal bzw. Kanal · QRV · Stationen).
- **Play/Pause** auf dem Display schaltet den Ton, **⏮ ⏭** wechseln den Kanal.
- **Eigene Knöpfe:** Senden (wird beim Senden zu *Senden beenden*), QRV/QRL/QRT, Heimkanal, Verbinden/Trennen, APRS-Bake.
- **Lenkradtasten:** Play/Pause = **Senden ein/aus**, Weiter/Zurück = Kanal.
- **Menü** mit Reitern *Kanäle* (Kanalliste aus der CPS bzw. alle Räume), *Räume*, *Stationen*, *Gehört* – ein Kanal
  antippen schaltet um.
- Senden per Knopf oder Lenkrad **endet spätestens nach 2 Minuten** (einstellbar), auch wenn Android Auto getrennt wird.
- Beim Verbinden mit dem Auto baut der Client die FRN-Verbindung auf (abschaltbar). Läuft der Client nicht, startet er;
  sonst zeigt das Auto *N8 Client öffnen*.

**Anpassbar** unter *Einstellungen → Android Auto* – mit **Live-Vorschau** im Android-Auto-Stil (Live, Bereit, Empfang,
Senden, Getrennt; Wiedergabe und Menü):

- **Stil:** *Funkdisplay*, *Großes Rufzeichen* oder *N8-Karte* (Glas-Karte mit Logo)
- **Akzentfarbe** (wie Farbprofil, N8-Blau, Cyan, Grün, Bernstein, Magenta) und **Hintergrund** (Dunkel, Schwarz/OLED, Hell)
- **Was das Bild zeigt** (8 Inhalte einzeln), *Rufzeichen extra groß*, *Roter Rahmen beim Senden*
- **Knöpfe** und **Reiter** in eigener Reihenfolge (je höchstens 4)
- **Lenkrad** Play/Pause (Senden, Ton, nichts), Weiter/Zurück (Kanal oder frei für Knöpfe), höchste Sendedauer (30 s–5 min)

Die Einstellungen stehen im **Codeplug** (CPS „Alle Einstellungen“) und haben *⟲ Standard*.

**Wichtig:** Weil der Client nicht aus dem Play Store kommt, in Android Auto einmal **„Unbekannte Quellen“** einschalten
(Android Auto → zehnmal auf *Version* tippen → ⋮ → *Entwicklereinstellungen*). Gesprochen wird über das **Handy-Mikrofon** –
das Auto-Mikrofon gibt Android Auto nur an Telefonie-Apps, deren Vorlage bei Google noch im Beta-Test ist.

**Technik:** `N8CarService` (MediaBrowserService, Mediensitzung, eigene Knöpfe, Listen), `CarHub` (Zustand und Befehle),
`N8CarArtProvider` (liefert das Bild als Inhalts-Adresse), `automotive_app_desc.xml`; in Dart `core/car_auto.dart`
(Einstellungen, Zuordnung der Tasten, testbar), `core/car_bridge.dart`, `ui/widgets/car_art.dart`, `ui/pages/car_settings.dart`.
Anleitung Abschnitt 21 mit Bildern, README und Screenshots `desktop-auto*`/`handy-auto` sind neu. Tests: 209.

## [1.82.0] – 2026-12-17

### 🎧 Bluetooth-PTT direkt am PoC-Gerät einrichten (Hytera P50)

**Die Rückmeldung (Daniel, Tester Torsten DGN, 17.12.2026):** „Auf dem P50 gibt es die Einstellung nicht, um eine BT-PTT zu
binden – das muss mit rein.“

**Die Ursache:** Der P50 läuft in der Mini-Ansicht (Tastenbedienung). Deren Menü hatte keinen Punkt für die Bluetooth-PTT.
Die Einstellung gab es nur in der vollen Ansicht unter *Einstellungen → PTT & Tasten → Bluetooth-Taste*, und die ist ohne
Touch kaum bedienbar.

**Neu:**

- **Menü → BT-PTT** in der Mini-Ansicht, mit dem Zustand im Menüpunkt (*aus*, *verbunden*, *nicht erreichbar* oder die
  angelernte Taste).
- Das Untermenü **sucht beim Öffnen** 8 s nach Bluetooth-Knöpfen. Schon gekoppelte und verbundene Knöpfe stehen oben mit
  „gekoppelt“. **Suchen** sucht erneut.
- **Knopf wählen → OK** lernt ihn an: Der Client verbindet sich und erkennt eine BLE-Meldung **oder** eine Tastatur-/Headset-
  Taste (wie in 1.81.0), Zwischenstände stehen unten im Display.
- **Benutzen** (an/aus), **Verhalten** (Halten/Umschalten), **Taste lernen** (Tastatur-/Headset-Taste ohne Suche), dazu
  **Angelernt** und **Zuletzt** (was zuletzt ankam).
- Das Anlernen ist jetzt eine gemeinsame Funktion für Einstellungen und Mini-Ansicht (`AppController.learnBluetoothButton`).

Anleitung 13.1 (*Bluetooth-PTT-Knopf am Gerät anlernen*, Bild 13n), README und Screenshots `mini-ym258-btptt*` sind neu.
Tests: 197.

## [1.81.0] – 2026-12-17

### 🎧 Bluetooth-PTT am Hytera P50 (und allen Android-Geräten) wird erkannt

**Die Rückmeldung (Daniel, Tester Torsten DGN, 17.12.2026):** „Am Hytera P50 wird BT PTT nicht erkannt.“

**Die Ursache:** Bluetooth-PTT-Tasten melden sich auf drei Arten – als BLE-Merkmal, seriell (SPP) oder als **Taste**.
Viele Lautsprechermikrofone und Headsets schicken ihre Taste als **Medientaste** (Play/Pause bzw. Headset-Taste über das
Bluetooth-Profil AVRCP). Solche Tasten gibt Android **nicht** an das Fenster der App und auch nicht an die Bedienungshilfe,
sondern direkt an die *Mediensitzung* der App, die zuletzt Ton abgespielt hat. Der Client hatte keine Mediensitzung – die
Taste landete beim Musikplayer oder im Nichts, und auch „Taste anlernen“ sah nichts. Bluetooth-Knöpfe mit Tastaturprofil
(HID über BLE) zeigen Android-Apps außerdem keine BLE-Merkmale: *Bluetooth-Taste → Anlernen* meldete dann „keine meldende
Charakteristik“ bzw. „Kein Tastendruck erkannt“, obwohl die Taste als Tastendruck sehr wohl ankam.

**Neu:**

- **Medientasten von Bluetooth-Headsets als PTT (Android):** Der Client hat eine eigene Mediensitzung, solange angelernt wird
  oder eine Medientaste (Headset-Taste 79, Play/Pause 85, Play/Pause einzeln, Weiter/Zurück …) als PTT-Taste eingetragen ist.
  Anlernen unter *PTT & Tasten → Tastatur, Medientasten & PoC → Taste anlernen*. Wirkt **auch im Hintergrund**.
- **Umschalten oder Halten – automatisch:** Viele Headsets schicken „gedrückt“ und „losgelassen“ sofort zusammen. Ein kurzer
  Druck schaltet das Senden daher ein, der nächste wieder aus. Meldet die Taste echtes Halten (Loslassen nach mehr als 0,6 s),
  endet das Senden beim Loslassen. Drücken während einer laufenden Sendung beendet sie.
- **Bluetooth-Taste → Anlernen übernimmt auch Tastatur- und Medientasten:** Während eine BLE-Taste angelernt wird, achtet der
  Client zusätzlich auf Tastendrücke. Kommt der Druck als Taste statt als BLE-Meldung, wird er als PTT-Taste übernommen
  („… meldet sich als Taste 85 (Play/Pause) – als PTT-Taste übernommen“). Ein Verbindungsfehler beim Anlernen hängt nicht mehr.
- **„Zuletzt empfangen“ zeigt jede Bluetooth-/USB-Taste:** Nicht belegte Tasten externer Geräte erscheinen mit Code und
  Gerätename („Taste 85 (Play/Pause) von „BT-PTT“ – nicht als PTT belegt, „Taste anlernen““) und im Protokoll – so sieht man
  sofort, ob und als was eine Bluetooth-PTT ankommt.
- Die Mediensitzung ist aus, solange keine Medientaste als PTT eingetragen ist – Musik-Apps behalten dann ihre Play/Pause-Taste.

**Technik:** `android/…/MediaPtt.kt` (MediaSession, kurze Stille zum Übernehmen der Medientasten ohne Audiofokus),
`PttHub` schaltet die Sitzung bei geänderten Tasten bzw. beim Anlernen, `MainActivity.dispatchKeyEvent` meldet externe Tasten
(`extkey`). Dart: `lib/ptt/media_ptt.dart` (`MediaPttLogic`, getestet), `AppController.onMediaKey/onExternalKey/
learnBluetoothKey`, `BlePtt.learn(abort:)`. Tests: 196.

## [1.80.0] – 2026-12-16

### 📟 PTT-Leiste auf PoC-Funkgeräten mit Touchscreen (Hytera P50)

**Die Rückmeldung (Tester Torsten, DGN, 16.12.2026):** „Beim Hytera P50 und Modellen mit kleineren Displays bitte die Funktion
mit dem PTT-Button noch einfügen – bei vier anderen Modellen funktioniert er einwandfrei. Das Display-Layout sieht beim
Hytera übrigens top aus.“

**Die Ursache:** Der Hytera P50 wird (wie alle Hytera PNC/PDC/PTC/MNC/P50/P60) als PoC-Funkgerät erkannt. Seit 1.38.0
blendet der Client auf PoC-Geräten die PTT-Schaltfläche ab Werk aus (*PTT-Schaltfläche auf PoC-Geräten ausblenden*),
weil das Gerät eine eigene PTT-Taste hat. Auf Geräten mit Touchscreen fehlt damit die Möglichkeit, am Display zu senden.
Die anderen getesteten Modelle wurden nicht als PoC erkannt und zeigten deshalb weiter den runden PTT-Knopf.

**Neu:**

- Auf PoC-Funkgeräten **mit Touchscreen** steht unten eine **flache PTT-Leiste** über die ganze Breite, rechts daneben die
  Betriebsart (QRV/QRL/QRT). Halten sendet (bzw. Umschalten, je nach *PTT-Modus*), zusätzlich zur Taste am Gerät.
- Die Leiste ersetzt nur die Zeile „PTT-Taste bereit“ – das **Funkdisplay darüber bleibt unverändert**, die Liste der
  letzten Durchgänge rückt etwas zusammen. Hochkant unten, quer links unter dem Display.
- Beim Senden wird die Leiste pink und zeigt die Sendezeit („SENDET 0:18“), bei QRL/QRT grau mit Schloss („QRL · gesperrt“).
- Neue Einstellung *PTT & Tasten → PoC-Funkgeräte → PTT-Leiste am Touchscreen trotzdem zeigen* (Standard **an**), auch in der
  CPS unter *System*. Gilt für alle bestehenden Installationen, ohne dass etwas umgestellt werden muss.
- PoC-Geräte ohne Touchscreen (Mini-Ansicht, z. B. ELINK YM-258) bleiben wie bisher.

#### Gerätetaste am Hytera P50: Erkennung und PTT-Nachrichten erweitert

Ob Torsten auch die **seitliche PTT-Taste** des P50 meinte, ist offen – deshalb ist sie gleich mit abgesichert. Wie der
P50 (Pro) seine PTT-Taste an Apps weitergibt, hat Hytera nicht öffentlich beschrieben; es gibt sogar eigene Tastentester
nur für dieses Gerät. Daher:

- **Modellerkennung:** Neben „P50“/„P60“ jetzt auch „P50E“, „P50 Pro“, „HYT P50“, „HYT-P50-Pro“ (Gerätename je nach Firmware).
  „P500“ oder ein Huawei P50 gelten weiter nicht als PoC.
- **Mehr PTT-Nachrichten:** `android.intent.action.ACTION_PTT_BUTTON_DOWN/UP`, `android.intent.action.PTT.down/up`,
  `com.hytera.action.PTT_DOWN/UP`, `com.hytera.intent.action.PTT_DOWN/UP` sowie ohne Richtung `android.intent.action.PTT_BUTTON`
  und `com.kodiak.intent.action.PTT_BUTTON` (Richtung aus den Zusatzangaben) – auch im Hintergrund.
- **Geht die Taste trotzdem nicht:** *Einstellungen → PTT & Tasten → PoC-Funkgeräte → Taste anlernen* wählen und die PTT-Taste
  drücken. Kommt ein Code an, wird er eingetragen; kommt nichts, steht unter „Zuletzt empfangen“ ggf. eine Nachricht des
  Geräts – die bitte an Daniel schicken. Für den Hintergrund die Bedienungshilfe *N8 Client – PTT-Taste* einschalten, und HyTalk
  darf die Taste nicht exklusiv belegen.

**Intern:** Widget `PttBar` (lib/ui/pages/live_panels.dart), `AppController.pocPttBar`, Einstellung `pocPttBar` (Codeplug,
Schema, ⟲ Standard). Vorführmodus: `N8_POC_BAR=0` zeigt den alten Zustand. Screenshots `poc-hytera-*` und Anleitungsbild
12b neu, Anleitung Kapitel 12.

## [1.79.0] – 2026-12-15

### 🚦 Kuando Busylight: Licht nach Funkzustand, Klingeltöne bei Ereignissen

**Der Wunsch (Daniel, 15.12.2026):** „Baue die Steuerung von einem Kuando Busylight mit Sound ein – mit einem schönen,
sinnvollen Menü, alles optimiert und getestet.“

Der Client steuert jetzt ein **Kuando Busylight Alpha oder Omega** (Plenom, USB) am Rechner unter **Linux und Windows**.
Neuer Abschnitt *Einstellungen → PTT & Tasten → Busylight (Kuando)*:

- **Licht je Zustand** – Senden, Empfang, Bereit, **Ungelesene Nachricht** (in Ruhe, solange Chat-Nachrichten ungelesen
  sind), Verbindet und Getrennt. Je Zustand eine Kachel mit Vorschau-LED; Antippen öffnet Farbtupfer und Muster
  (Dauerlicht, Blinken, schnell blinken, kurz aufblitzen), das Busylight zeigt jede Wahl sofort. Die Kachel des aktuellen
  Zustands ist hervorgehoben.
- **Töne bei Ereignissen** – private Nachricht, Nachricht im Raum, Empfang beginnt, **Verbindung verloren** (nur bei einem
  Abbruch, nicht beim eigenen Trennen oder Raumwechsel) und Verbunden. Je Ereignis einer der neun Klingeltöne des
  Busylight und die Dauer (1–10 s), danach ist Ruhe. Gleiche Ereignisse klingeln höchstens alle 4 s (kein Dauerklingeln bei
  vielen Chat-Nachrichten). Ein laufender Ton bleibt beim Farbwechsel erhalten.
- **Helligkeit** (10–100 %), **Lautstärke** (1–7, mit Probeton), **Alle Farben testen**, **Ton stoppen**, **Neu suchen**,
  ▶ je Zustand und Ereignis zum Ausprobieren am Gerät.
- **Werkseinstellung:** Senden rot, Empfang gelb, Bereit grün, ungelesene Nachricht blau blinkend, Verbindet gelb blinkend,
  Getrennt aus; Ton nur bei privater Nachricht (*Leise*, 2 s) und bei Verbindungsverlust (*Summer*, 1 s). ⟲ Standard stellt
  das wieder her.

#### Robust im Betrieb

- Das Busylight wird beim Einstecken automatisch erkannt (Suche alle 5 s) und nach dem Abziehen sauber freigegeben.
- Lebenszeichen (Keep-alive) alle 10 s: Ohne geht das Busylight von selbst aus – stürzt der Client ab, bleibt das Licht
  also nicht stehen. Beim Beenden gehen Licht und Ton sofort aus.
- Geschrieben wird nur, wenn sich Zustand, Farbe oder Helligkeit wirklich ändern.

#### Linux: Zugriff ohne root

- Neue udev-Regel `99-n8-busylight.rules` (Kuando 27bb:*, alt 04d8:f848) in den Paketen (deb/rpm über nfpm, AUR) und in
  `install.sh`. Fehlt sie, zeigt der Abschnitt *gefunden – kein Zugriff* mit **Freigeben** (pkexec), ebenso
  *System → Berechtigungen → Kuando Busylight*.
- Windows braucht keinen Treiber (HID über hid.dll). macOS, Android und iOS zeigen den Abschnitt nicht.

#### Technik

- `lib/core/busylight.dart`: Protokoll (64-Byte-Bericht mit sieben Schritten, Farbe 0–100 %, Blinkzeiten in 0,1 s,
  Ton-Byte mit Übernahme-Bit, Klingelton und Lautstärke, Prüfsumme), Keep-alive, Geräte unter Linux (hidraw) und Windows.
- `lib/core/busylight_controller.dart`: Suche, Zustand → Licht, Ereignis → Ton, Tests, Diagnose.
- `lib/ui/pages/busylight_settings.dart`: Kacheln, Farb- und Tonauswahl.
- Vorführung/Screenshots: `N8_BUSYLIGHT=none|denied|<zustand>`, `N8_BL_PLAY=<ereignis>`.
- 9 neue Tests (Bericht, Prüfsumme, Ton-Byte, Keep-alive, Zustände, Einstellungen, Steuerung mit Testgerät).
- **Am echten Busylight Omega (27bb:3bcd) unter Linux geprüft:** Farben, Blinkmuster, Helligkeit, Klingeltöne und
  Lautstärke, „Ton aus“, Ton läuft beim Farbwechsel weiter, Keep-alive ohne Flackern, Zeitlimit = Sekunden im Keep-alive
  (15 s → aus nach ca. 20 s, 5 s → nach 5 s), udev-Regel greift ohne neues Anstecken.

## [1.78.0] – 2026-12-15

### 🔍 Gesamtprüfung: Fehler behoben, schneller und robuster

**Der Wunsch (Daniel, 15.12.2026):** „Alles auf Bugs prüfen, alles optimieren und Anleitung, Handbuch und Screenshots
auf Stand bringen.“

Geprüft wurde der ganze Client: strengere Code-Prüfung (zusätzliche Lint-Regeln), alle Tests, eine Durchsicht von
Verbindung, Updates, APRS und CPS-Dienst und eine **Optik-Prüfung jeder Seite in acht Bildschirmgrößen** (Desktop
1440×900, Tablet 1024×768, Handy hoch und quer, PoC 240×320, 320×480, 480×320 und Mini 160×128 – 265 Läufe im
Debug-Build, der jeden Layout-Fehler meldet).

#### Behobene Fehler

- **Funkgerät-Anzeige am Desktop:** Display und *Pegel live* nebeneinander lösten bei jedem Bild Layout-Fehler aus
  (die Kopfzeilen maßen ihre Breite auf eine Art, die in einer gemeinsamen Höhe nicht geht). Im Release fehlte dadurch
  die Kopfzeile in der Höhenberechnung. Jetzt wird die Breite vorab berechnet.
- **Sprecherfeld:** „▼ RX“ und die Verlust-Anzeige konnten bei größerer Systemschrift umbrechen; das Feld lief dann
  unten 16 Pixel über. Diese Texte bleiben jetzt einzeilig.
- **Programmieren → Fernwartung:** Der Bildbereich blieb leer (Schalter *Live* ohne Breitenbegrenzung in einer Zeile).
- **Mikrofon-Test:** Beim Verlassen der Seite *Audio* bzw. *Mikrofon* meldete der Client einen Fehler („widget tree was
  locked“). Der Test wird jetzt sauber nach dem Seitenwechsel beendet.
- **Kleine Displays (PoC, 240 px):** Die Zeilen *Taste anlernen*, *PoC-Taste übernehmen/anlernen* und *Bluetooth-Geräte
  suchen* liefen rechts aus dem Bild. In der Geräteliste wurden Namen buchstabenweise umgebrochen. Knöpfe brechen jetzt
  in die nächste Zeile um, Empfang und Akku stehen unter dem Namen.
- **APRS und gpsd:** Ein Schreibfehler auf einer bereits toten Verbindung (z. B. Netz weg bei Display aus) landete als
  „Absturz“ im Protokoll – wie früher beim FRN-Socket (1.37.0). Jetzt nicht mehr; das Abo einer vom Server beendeten
  Verbindung wird sauber beendet.
- **Selbst-Update:** Ein hängender Download (Funkloch, WLAN weg) wartete ewig. Er bricht jetzt nach 60 s ohne Daten ab
  und wird beim nächsten Prüfen neu versucht. Die Datei wird immer geschlossen (Windows sperrte sie sonst bis zum
  Programmende), und die Verbindung zu GitHub wird freigegeben.
- **Absturzberichte:** `crash.log` wächst bei einer Fehlerschleife nicht mehr ohne Ende (max. 512 KB, gemeldete
  Berichte die letzten 256 KB).

#### Schneller und sparsamer

- **Linux: Ruhezustand wieder frei nach einem Absturz.** Die Sperre gegen den Ruhezustand (`systemd-inhibit`) lief mit
  „sleep infinity“ weiter, wenn der Client abstürzte – der Rechner ging bis zum Neustart nicht mehr schlafen. Jetzt endet
  sie mit dem Client, und es wird nie eine zweite Sperre gestartet.

- **Hintergrund-Benachrichtigung (Android):** wird nur noch neu gesetzt, wenn sich ihr Text ändert – bisher bei jeder
  neuen Stationsliste (auf langsamen PoCs spürbar).
- **Linux:** Beim Speichern der Einstellungen startete jedes Mal ein `chmod`-Prozess – jetzt nur, wenn die Rechte der
  Datei wirklich nicht stimmen.
- **Gerät programmieren:** Der CPS-Dienst begrenzt die Größe einer Anfrage schon beim Lesen (vorher erst nach dem
  vollständigen Einlesen in den Speicher).

#### Doku

- **Alle Screenshots neu** (Desktop, Handy, Tablet, PoC, Mini, CPS) und die Bilder der Anleitung daraus neu erzeugt.
- Anleitung: neue Einträge unter *Fehlerbehebung*, Stand 1.78.0.
- Neuer Test `radio_panel_test.dart` (Funkgerät-Anzeige in vier Breiten ohne Layout-Fehler). Tests: 180.

## [1.77.0] – 2026-12-15

### 📻 PTT-Taste am Motorola LEX L11

**Die Meldung (Daniel, 15.12.2026):** „Beim Motorola LEX L11 kann die PTT-Taste nicht angelernt werden, wird nicht erkannt.
Auch mit Code 744 direkt eingegeben geht es nur kurz und dann nicht mehr. Stattdessen wird die Wipptaste aktiviert.“

**Die Ursachen:**

1. **Taste ohne Keycode.** Das LEX L11 meldet seine Seitentasten je nach Firmware als GPIO-Taste **ohne Android-Keycode**
   (`KEYCODE_UNKNOWN` = 0) – unterscheidbar nur am **Scancode**. *Taste anlernen* verwarf Code 0 stillschweigend, deshalb
   „wird nicht erkannt“.
2. **Firmware fängt die Taste ab.** Die LEX-Firmware gibt die PTT-Taste nicht an die App im Vordergrund weiter
   (Talkgroup-Wippe / Motorola-PTT-App). Die Bedienungshilfe *N8 Client – PTT-Taste* sieht sie vorher – gab sie bis 1.76
   aber an den Client weiter, **sobald der Client vorne war**. Darum: Erster Druck aus dem Hintergrund ging (Client kam nach
   vorn), danach nicht mehr, und die Firmware machte mit der Taste ihr Eigenes.

**Neu:**

- **PTT-Tasten wertet immer die Bedienungshilfe aus**, auch wenn der Client vorne ist – kein Abreißen nach dem ersten Druck.
- **Anlernen über die Bedienungshilfe**: *Taste anlernen* (Einstellungen) und *Tasten lernen* (CPS) melden jetzt auch Tasten,
  die nur die Bedienungshilfe sieht.
- **Scancode-Tasten**: Tasten ohne Keycode werden als **`s` + Scancode** angelernt und angezeigt, z. B. **`s744`**. Im Feld
  *Zusätzliche PTT-Tastencodes* und in der CPS-Tastenbelegung lässt sich `s744` auch direkt eintragen. Eine Zahl ohne `s`
  (z. B. `744`) passt bei Tasten ohne Keycode ebenfalls auf den Scancode.
- **„Zuletzt empfangen“** zeigt beim Anlernen Keycode **und** Scancode.
- **Nichts angekommen?** Nach 15 s ohne Taste weist der Client darauf hin, die Bedienungshilfe *N8 Client – PTT-Taste*
  einzuschalten (falls sie aus ist).
- **Profil Motorola LEX** (L10/L11/L11e, Hersteller „Motorola Solutions“ oder Modellname „LEX …“): als PoC erkannt, mit Hinweis
  auf Bedienungshilfe und Anlernen.

**So richtet man das LEX L11 ein:** Bedienungshilfe *N8 Client – PTT-Taste* einschalten (Einstellungen › Bedienungshilfen, oder
per USB *Programmieren › Gerät einrichten*), alten Eintrag `744` im Feld *Zusätzliche PTT-Tastencodes* löschen, dann
*Taste anlernen* und PTT drücken.

Tests: 176.

## [1.76.0] – 2026-12-11

### 📴 Zeit bis „Display aus“ einstellbar

**Der Wunsch (Daniel, 11.12.2026):** „Einstellbar machen, nach welcher Zeit das Display dann aus geht.“

**Neu im Mini-Menü *Display*** (direkt unter *Helligkeit*): **Display aus** – jedes OK schaltet weiter:
**System** (Standard) → 15 s → 30 s → 1 min → 2 min → 5 min → 10 min → 30 min → **nie**.

- Eingestellt wird die **Android-Abschaltzeit** (`SCREEN_OFF_TIMEOUT`) – sie gilt für das ganze Gerät, wie die Helligkeit.
- **System** ändert nichts und zeigt den aktuellen Wert aus Android an (z. B. „System 30 s“). Wer wieder auf *System*
  zurückschaltet, bekommt den Wert **von vor der ersten Änderung** durch den Client zurück (auch nach Neustarts gemerkt).
- Gebraucht wird dasselbe Recht wie für die Helligkeit (`WRITE_SETTINGS`, System-App hat es schon). Fehlt es, steht gelb
  **Gesperrt · CPS › Rechte** im Menü. Der Rechte-Check heißt jetzt *Display-Helligkeit und Abschaltzeit*.
- Geht das Display **früher aus, als der Bildschirmschoner startet**, steht gelb **Hinweis · kein Schoner** im Menü
  (in der CPS: „Der Schoner kommt nie: das Display geht vorher aus.“).

**CPS (Programmieren → Mini-Ansicht):** neuer Abschnitt **Display** mit *Display aus nach* und *Helligkeit* (bisher nur am
Gerät einstellbar). Beim Schreiben aufs Gerät gelten Helligkeit, Display-Abschaltzeit und Tastenlicht jetzt **sofort**
(vorher erst nach einem Neustart des Clients).

Vorführung: `N8_SCREEN_OFF=<Sekunden>` (-1 = nie), `N8_SCREEN_LOCKED=1` (Recht fehlt). Tests: 174.

## [1.75.0] – 2026-12-11

### 🚦 Status-LED am YM-258: Rot/Grün/Gelb wieder an – mit dem Firmware-Dienst, plus LED-Tests im Display-Menü

**Die Rückmeldung (Daniel, 11.12.2026):** „Sende = rot, Empfang = grün und Hinweis = gelb funktioniert nicht. Im Display-Menü
auch Tests dafür anbieten und bitte prüfen, woran es liegt.“

**Die Ursache (am Gerät per USB gemessen):** Seit der N8-Firmware vom 11.12. läuft der Root-Dienst `n8-chargeled`
(Tasten-Ladeanzeige). Er übernimmt `red`/`green` (Besitzer root, Trigger `none`) und schaltet sie jede Sekunde aus, damit
beim Laden kein ELINK-Rot leuchtet. Damit scheiterte jeder Schreibversuch der ELINK-Firmware (`SimpleLockServer …
Exception` bei `android.ptt.send.start`/`recv.start`) – und auch das gelbe Blinken des Clients. Zusätzlich war der
Benachrichtigungszugriff des Clients nicht freigegeben.

- **Zustand an den Firmware-Dienst:** Der Client schreibt seinen Zustand in `files/n8-led` (eine Zeile:
  `radio=tx|rx|idle|offline notify=0|1 key=… test=… until=… keylight=… style=… after=… glow=… t=…`, bei Änderung und
  alle 5 s als Herzschlag). Die N8-Firmware liest sie als root und schaltet danach: Senden **rot**, Empfang **grün**,
  Hinweis **gelb blinkend**, Tastenlicht mit Laden/Faden nach den Einstellungen des Display-Menüs.
- **LED-Tests im Mini-Menü „Display“:** *Test: Senden* (rot), *Test: Empfang* (grün), *Test: Hinweis* (gelb blinkend),
  *Test: Tastenlicht* (an + faden) – jeweils über alle Wege zugleich (Firmware-Dienst, LED-Dateien, ELINK-Nachrichten).
- **Gelb aus eigenen Hinweisen:** Auf dem YM-258 gibt Android 8.1 keinen Benachrichtigungszugriff (`ro.config.low_ram=true`).
  Die Hinweis-LED blinkt deshalb bei **ungelesenen Chat-Nachrichten** und **verfügbarem Update** – Benachrichtigungen
  anderer Apps kommen dazu, wo Android den Zugriff erlaubt.
- **Rechte-Check:** Mit `n8-chargeled` bietet er „Status-LED freigeben“ und „Tastenlicht & Hinweis-LED freigeben“ nicht mehr
  an (der Dienst setzt root:root 0644 jede Sekunde durch), auf low_ram-Geräten auch keinen Benachrichtigungszugriff.
- **Gemessen am YM-258 (neue Firmware):** radio=tx → rot, rx → grün, notify → gelb ~0,4 s alle 2 s, veralteter Zustand
  (> 15 s) wird ignoriert, Tastenlicht 3 s an und ~1,2 s Ausfaden aufs Glimmen beim Laden, Display aus → sofort Ausfaden.
- Zeile *LED-Steuerung: N8-Firmware*, wenn `n8-chargeled` aktiv ist; „Tastenlicht gesperrt“ erscheint dann nicht mehr.
- Anleitung 13.1 und Fehlerbehebung ergänzt.
## [1.74.0] – 2026-12-11

### 🔋 Mini-Ansicht: Akku-Symbol jetzt wirklich live

**Der Fehler (Daniel, 11.12.2026):** „Akku Symbol ist nicht Live.“ – auch nach 1.70.0 blieb der Akkustand in der
Statuszeile des YM-258 minutenlang stehen.

**Ursache:** 1.70.0 hat sich auf die Android-Systemnachricht `ACTION_BATTERY_CHANGED` verlassen (dieselbe Quelle wie die
Android-Statusleiste). Die ist aber nur so frisch wie der Android-Akkudienst *healthd*: Meldet der Kernel-Treiber eine
Änderung nicht selbst (ELINK YM-258), liest healthd ohne Ladekabel nur jede Minute, bei ruhendem Gerät alle zehn Minuten
nach – die Nachricht kommt dann einfach nicht. Auch das Nachlesen alle 10 s holte nur diesen alten Wert.

**Jetzt:**
- Der Client liest den Akkustand **direkt vom Kernel-Treiber** (`/sys/class/power_supply/…/capacity` und `status`,
  Ladegerät über `online`) – **alle 5 s** und bei jeder Systemnachricht. Ladekabel ein/aus wird ebenso schnell erkannt.
- Ist der Kernel nicht lesbar (SELinux auf normalen Handys), fragt der Client Android direkt nach dem Ladestand
  (`BATTERY_PROPERTY_CAPACITY`, liest die Kernel-Datei ebenfalls frisch), erst zuletzt die Systemnachricht.
- **Menü › System** zeigt neu die **Akku-Quelle** (*Kernel (live)*, *Android-Dienst* oder *Systemnachricht*), ein
  Quellenwechsel steht im Ereignisprotokoll.
- Tests: 172.

## [1.73.0] – 2026-12-11

### 🔧 Android: Update blieb im Dialog „Diese App aktualisieren?“ hängen

**Die Meldung (Daniel, 11.12.2026):** „Update auf dem Smartphone klappt gerade nicht, hängt immer hier fest“ – auf einem
normalen Android-Smartphone (kein PoC, kein Root) kam der System-Dialog *„Diese App aktualisieren?“* immer wieder, egal ob
*Aktualisieren* oder *Abbrechen*.

**Ursache:** Mit *Automatisch installieren* startet der Client das Update, sobald die App wieder im Vordergrund ist. Der
Android-Dialog legt sich kurz über die App – nach *Aktualisieren* (oder *Abbrechen*) kehrt Android in den Client zurück, und
der wertete das als „wieder da“ und startete **sofort einen neuen Installationsversuch**. Seit 1.55.0 räumt jeder Versuch
zuerst alte Installer-Sitzungen weg – dabei wurde die **gerade bestätigte Installation verworfen** und ein neuer Dialog
geöffnet. Eine Endlosschleife.

**Behoben:**
- Solange der Installer-Dialog offen ist oder die Installation läuft (höchstens 3 Minuten), startet der Client **keinen
  zweiten Versuch** – weder beim Zurückkehren in die App noch durch doppeltes Tippen auf *Jetzt installieren*.
- Android-Seite: eine schon übergebene Installer-Sitzung wird **nie mehr verworfen**; aufgeräumt werden nur noch Reste, die
  nie übergeben wurden (`SessionInfo.isCommitted`).
- **Abbrechen heißt abbrechen:** Wer im Dialog *Abbrechen* tippt (oder die Installation scheitert), wird für diese Version
  nicht mehr automatisch gefragt. *Jetzt installieren* startet sie jederzeit von Hand; die nächste Version kommt wieder
  automatisch.
- Fehlte die Freigabe „Apps aus dieser Quelle zulassen“, startet das Update nach der Rückkehr aus den Einstellungen wie
  bisher selbst.

**Wer noch eine ältere Version hat und im Dialog festhängt:** *Einstellungen → System → Update & Version* →
„Updates automatisch laden und installieren“ **ausschalten**, dann **Jetzt installieren** tippen und bestätigen. Nach dem
Update kann der Schalter wieder an.

## [1.72.0] – 2026-12-11

### 📟 Funkdisplay: alle Zustände aufgeräumt + PIN lesbar

**Der Wunsch (Daniel, 10.12.2026):** „Optisch einmal komplett alle Zustände des Funkdisplays prüfen auf ordentlich hübsche,
professionelle Darstellung und Informationsgehalt.“ Dazu der Praxisfehler: „PIN-Nummer ist nicht lesbar auf dem MiniDisplay
für Fernwartung.“

Alle zwölf Zustände wurden einzeln gerendert und durchgesehen (Anleitung 13.1, *Alle Zustände auf einen Blick*, Bild 13j):

- **Ruhe** zeigt jetzt **„Bereit · PTT frei“** (grün) statt einer leeren Zeile; bei Tastensperre **„PTT gesperrt“**.
- **QRL / QRT** werden erklärt: **„QRL · nur hören“** (gelb), **„QRT · stumm“** (rot), darunter „✱ Betriebsart wechseln“.
- **Verbinden / Anmeldung:** groß „Verbinde …“ bzw. „Anmeldung“, darunter die Serveradresse, Zustand „Bitte warten …“
  bzw. „Rufzeichen wird geprüft“ – der Servername steht nicht mehr doppelt da.
- **Getrennt / Abgelehnt:** „Nicht verbunden“ bzw. „Zugang abgelehnt“ (rot), Zustand **„Anruf-Taste: verbinden“**,
  bei Ablehnung zusätzlich „Konto prüfen: Menü › FRN-Konto“.
- **Kein Konto:** „Rufzeichen fehlt“, Zustand **„OK › Menü › FRN-Konto“** statt „EINRICHTEN“; Kopf zeigt **AUS**.
- **Ohne Verbindung** sind die Kästchen FRN und QRV grau – farbig nur, wenn sie auch stimmen.
- **Senden:** das TOT-Kästchen ist weg – die Restzeit („2:47 übrig von 3:00“) steht schon darunter.
- **Update-Hinweis** als gelbe Zeile über dem Zustand.
- **PIN fürs Programmieren über WLAN:** Der Android-Dialog passte nicht auf 160×128 – die Mini-Ansicht zeigt die PIN jetzt
  selbst **bildschirmfüllend** (je Ziffer ein Kästchen, Dreiergruppen, weckt auch aus dem Schoner), *Zurück* blendet sie aus.
  Auf größeren Displays bleibt der Dialog.
- Vorführung/Screenshots: `N8_MINI_STATE=offline|connecting|login|rejected|noaccount`, `N8_CPS_PIN=482915`.

## [1.71.0] – 2026-12-11

### 💡 Tastenbeleuchtung, gelbe Hinweis-LED und Display-Menü (YM-258)

**Der Wunsch (Daniel, 10.12.2026):** „Das Laden auf der Tastenbeleuchtung anzeigen und in den Displayeinstellungen soll im
Minimenü auch Helligkeit einstellbar sein. Beim Laden soll die Tastaturbeleuchtung glimmen und wenn er fertig ist mit laden
durchleuchten. Ansonsten geht sie bei Tastendruck an und faded dann aus, auch wenn das Display dunkler oder aus geht.“ Dazu:
„Benachrichtigungen werden an der LED mit Grün+Rot = Gelb blinkend dargestellt“ und „Bildschirmschoner-Helligkeit soll auch
einstellbar sein“.

**Am echten YM-258 ausgelesen (USB, 10.12.):** Die Tastenbeleuchtung (`/sys/class/leds/button-backlight`) hängt an einem
einfachen GPIO (`gpio-leds`) – **nur an oder aus**, kein Dimmen in Hardware. Heute schaltet die ELINK-Firmware sie bei jedem
Tastendruck über `android.elink.OPEN_BUTTONLIGHT` → Qmmi → Licht-HAL für etwa 4 Sekunden an und dann hart aus. Der Kernel
meldet „Akku voll“ schon bei 49 %.

- **Tastenlicht-Dienst** (`KeyLight.kt`): eigener Thread, der die Tastenbeleuchtung in Software taktet (100 Hz, Gamma 2,2):
  - **Laden → glimmen**, **voll (100 %) → durchleuchten** (Ladestand statt Kernel-„voll“),
  - **Taste → voll an**, nach der **Nachleuchtzeit** (3–30 s, Standard 5 s) weiches **Ausfaden**,
  - **Display dunkel (Schoner) oder aus → sofort ausfaden**,
  - Licht-Art **Pulsieren** als Ausweich (kein schnelles Takten), falls das Glimmen sichtbar flackert,
  - Tastendrücke kommen aus der Activity und aus der Bedienungshilfe *PTT-Taste* (auch wenn eine andere App vorne ist),
  - in Ruhe lässt der Dienst die Firmware in Ruhe; hält er einen Zustand (Laden, Nachleuchten), setzt er ihn durch.
- **Hinweis-LED gelb** (`N8NotifyListener.kt`): Bei ungelesenen, wegwischbaren Benachrichtigungen (alle Apps, laufende
  Anzeigen wie die FRN-Verbindung zählen nicht) blinken **Rot + Grün zusammen** (0,4 s an, 1,6 s aus). Senden/Empfang hat
  Vorrang. Gezählt wird nur, Inhalte werden nicht gelesen.
- **Mini-Menü „Display“**: Helligkeit (System oder 10–100 %, setzt die Systemhelligkeit – als System-App bzw. mit
  `WRITE_SETTINGS`), Schoner, Schoner-Stil, **Schoner-Helligkeit** (1–50 %, bisher fest 10 %), Vollbild, Tastenlicht,
  Licht-Art, Nachleuchten, Ladezustand, Hinweis-LED. Vollbild und Schoner sind aus dem Hauptmenü dorthin umgezogen.
- **CPS-Rechte-Check** (Fernwartung) – drei neue, empfohlene Prüfungen auf Geräten mit Tastenbeleuchtung:
  **Tastenlicht & Hinweis-LED freigeben** (Root: `chmod 0666` für `button-backlight`, `red`, `green`, dauerhaft über
  `/system/etc/init/n8-keylight.rc`; Trigger und Firmware-Anzeige bleiben), **Benachrichtigungszugriff**
  (`cmd notification allow_listener`) und **Display-Helligkeit einstellen** (`appops … WRITE_SETTINGS allow`).
- Einstellungen in `miniLayout.options` (Codeplug/CPS): `bright`, `saverBright`, `keyLight`, `keyStyle`, `keyAfter`, `ledNotify`.
- Anleitung 13.1 *Display, Tastenlicht und Hinweis-LED* (neues Bild 13l), Menü-Tabelle, 19.12 und Fehlerbehebung ergänzt.
- Tests: 171 (Display-Menü, Rechte-Check Tastenlicht).

**Am Gerät noch mit dem Auge prüfen:** ob das Glimmen ruhig aussieht (sonst *Licht-Art → Pulsieren*) und das gelbe Blinken.

## [1.70.0] – 2026-12-10

### 🔋 Mini-Ansicht: Akku-Anzeige live

**Die Rückmeldung (Daniel, 10.12.2026):** „Akku-Anzeige ist nicht live synchron.“

- **Ursache:** Die Mini-Ansicht las den Akku nur **einmal pro Minute** und über `BATTERY_PROPERTY_CAPACITY` – ein Wert,
  den manche Firmwares (z. B. ELINK) nur verzögert nachführen.
- **Jetzt live:** Android meldet jede Änderung von Ladestand und Ladekabel per Systemnachricht
  (`ACTION_BATTERY_CHANGED`) – der Client übernimmt sie sofort. Gelesen wird aus derselben Quelle wie die
  Android-Statusleiste (Level/Scale, Ladezustand), der alte Wert nur noch als Rückfall.
- Zusätzlich liest die Mini-Ansicht alle **10 s** nach (statt jede Minute), falls eine Firmware die Nachricht nicht sendet.
- Laden wird jetzt auch bei „voll und eingesteckt“ grün angezeigt.

## [1.69.0] – 2026-12-10

### 🚦 Status-LED fertig: ELINK-Firmware schaltet Rot/Grün, Lade-Anzeige erkannt, Diagnose zum Kopieren

**Der Wunsch (Daniel, 10.12.2026):** „Die LED-Steuerung fertig machen.“ Offen war seit 1.44.0: Am YM-258 leuchtete die LED
beim Empfang **rot statt grün**. Häufigste Ursache auf PoC-Geräten: Die rote LED gehört dem **Kernel** – ein Trigger wie
`battery-charging` schaltet sie, solange ein Kabel steckt (z. B. beim Programmieren per USB), und übermalt jede Farbe des
Clients. Wer die Benachrichtigungs-LED nutzt, sieht beim Laden ebenfalls meist nur die rote Lade-LED.

**Die Ursache am YM-258** (aus der Firmware-Sicherung gelesen, 10.12.): Die **ELINK-Firmware schaltet die LED selbst**.
Ein Empfänger in `system_server` setzt Rot beim Laden (und nach dem Einschalten), Grün bei vollem Akku – und hört auf die
PTT-Nachrichten `android.ptt.send.start/over`, `android.ptt.recv.start/over` sowie `android.ptt.online/offline`. Schrieb der
Client selbst Grün in den LED-Treiber, blieb das Rot der Firmware stehen.

**Neuer Weg „Funkgerät-Firmware (ELINK)“** – auf ELINK-Geräten (YM-258, YM-N58, XW-792) automatisch: Der Client meldet der
Firmware Senden, Empfang und Verbindung mit genau diesen Nachrichten, statt selbst an der LED zu schalten. Die Firmware zeigt
dann **Rot beim Senden, Grün beim Empfang** und danach wieder ihre Bereitschafts- bzw. Lade-Anzeige. Ohne Root, ohne
Freigabe. Erkennung über Hersteller/Modell (Prüfung meldet `maker`/`model`), Ansteuerung fest wählbar unter *Ansteuerung*.

**Neu am Gerät** (*Einstellungen → PTT & Tasten → Status-LED des Geräts → Diagnose*):

- **Kernel-Trigger erkannt:** Jede LED zeigt ihren aktiven Trigger (*Kernel: battery-charging*). Darf der Client ihn lösen,
  stellt er ihn beim Einschalten der Status-LED auf `none` und gibt ihn beim Ausschalten zurück – die Lade-Anzeige kommt dann
  wieder.
- **Hinweise, warum eine andere Farbe leuchtet:** Kernel-Trigger, Gerät lädt (Lade-LED überdeckt die Benachrichtigungs-LED),
  Benachrichtigungs-LED nur bei dunklem Display – mit dem Weg, wie man es behebt.
- **Diagnose kopieren:** alle Angaben (LEDs mit Rechten, Wert, Trigger, Zuordnung, zuletzt geschrieben, Rückmeldungen,
  Hinweise) als Text in die Zwischenablage. Die Prüfung meldet jetzt auch, ob das Gerät lädt.

**Neu am Rechner** (*Programmieren → Gerät & Wartung → Fernwartung → Rechte-Check*):

- **Status-LED freigeben** (empfohlen): liest per ADB Rechte, Trigger und SELinux-Modus aller Status-LEDs. *Korrigieren*
  (Root über USB) stellt den Trigger auf `none`, gibt `brightness`/`trigger` für Apps frei (`0666`) und legt
  `/system/etc/init/n8-led.rc` an, damit das nach jedem Neustart gilt. Displaybeleuchtung, Blitz und Tasten-LEDs bleiben
  unberührt. Bei SELinux „Enforcing“ wird nichts geändert – dann bleibt die Benachrichtigungs-LED. Auf ELINK-Geräten entfällt die
  Prüfung – dort schaltet die Firmware.
- Die CPS-Seite *Status-LED → Am Gerät prüfen* zeigt dieselben Hinweise; `GET /cps/led` liefert Trigger, `charging`,
  `hints` und den Diagnose-Text.

**Am echten YM-258 geprüft (10.12., per USB):** Die Nachrichten sind nicht geschützt – jede App darf sie senden. Gemessen an
den LED-Werten: Empfang → Grün (Rot aus), Senden → Rot, Ende → aus. **Hängt das Gerät am Ladekabel, zeigt die Firmware in
Ruhe und nach dem Senden Rot (Lade-Anzeige)** – das war das „Rot“, das man sah. Beim Empfang wird es auch dann grün. Die
LED-Dateien gehören `system` (0644), der Client konnte dort ohnehin nicht schreiben; Grün hat den Kernel-Trigger
`battery-full`. Sichtprüfung der Farben mit dem Auge steht noch aus.

**Technisch:** Kotlin `ledProbe` liefert `trigger`/`trigWrite` je LED und `charging`, `ledSet` löst Trigger
(`ledTakeOver`) und gibt sie mit `release` zurück. Dart: `LedNode.trigger/kernelDriven`, `LedProbe.charging`, `ledHints()`,
`LedController.hints/diagnoseText()`; `device_setup.dart`: `SysLed`, `parseSysLeds`, `ledScanScript`, `ledUnlock`,
Prüfung `led` in `permissionChecks`; ELINK: `elinkLedActions`, `ledFirmwareOf`, `elinkTransition`, Weg `firmware` (Kotlin
sendet `fw`-Nachrichten). Demo `N8_LED_HINTS=1`, `N8_POC=YM-258`. Tests: 169.
## [1.68.0] – 2026-12-10

### 📡 Gerät programmieren: PoC-Geräte im Netz finden und am Handy programmieren

**Der Wunsch (Daniel, 10.12.2026):** „PoC zum Bearbeiten automatisch im Netzwerk finden und auch am Smartphone
Bearbeitungen zulassen.“

- **Geräte im Netz finden statt IP abtippen:** „Verbinden“ sucht sofort nach N8-Clients im selben WLAN und zeigt sie als
  Liste – eigener Gerätename (z. B. „Funk Auto“), Modell, IP-Adresse und Client-Version. Antippen → Verbinden.
  - Weg 1, **UDP-Rundruf**: Der Rechner bzw. das Handy ruft „N8CPS?1“ an Port 47800 (UDP) in jedes eigene Netz. Jedes
    Gerät, an dem *Programmieren über WLAN erlauben* an ist, antwortet in Millisekunden mit einer kurzen Beschreibung
    (kein Konto, keine Einstellungen). Ist WLAN-Programmieren aus, schweigt das Gerät und bleibt unsichtbar.
  - Weg 2, **Netz absuchen**: Gastnetze, Mesh-Systeme mit „Client-Isolation“ und iOS (ohne Apple-Multicast-Freigabe)
    lassen Rundrufe oft nicht durch. Dann fragt der Client im eigenen /24-Netz jede Adresse nach `/cps/info` – nur in
    privaten Netzen (10.x, 172.16–31.x, 192.168.x, 100.64–127.x), 48 gleichzeitig, wenige Sekunden.
  - Android hält dafür eine **Multicast-Sperre** (`CHANGE_WIFI_MULTICAST_STATE`), solange WLAN-Programmieren an ist –
    manche WLAN-Treiber verwerfen Rundrufe sonst im Ruhezustand.
  - Die IP von Hand eingeben geht weiterhin („Adresse von Hand“).
- **Programmieren am Smartphone und Tablet (Android/iOS):** Der Reiter **„Programmieren“** lässt sich jetzt auch am Handy
  einschalten (*Einstellungen → Darstellung → Anzeige → Reiter „Programmieren“ zeigen*; am Rechner ist er immer da). Am
  Handy geht es nur über **WLAN**, eigene schmale Ansicht:
  - erst die **Übersicht** (Verbindungs-Karte mit „Suchen“/„Trennen“, darunter alle Seiten), dann die Seite – zurück mit
    dem Pfeil oder der Zurück-Taste;
  - oben **Vom Gerät lesen**, **Aufs Gerät schreiben** und ⋮ (Neu, Profile, Als Profil speichern, Aus diesem Client,
    Tasten lernen);
  - Kanäle als Karten, Felder untereinander, Status-LED, WLAN und Mini-Ansicht (Vorschau oben) passen aufs Handy;
  - USB-Seiten (*Gerät einrichten*, *Fernwartung*, LED-Schnittstellen suchen) gibt es nur am Rechner.
- **Sicherheit unverändert:** Jede Sitzung muss am Funkgerät mit **Erlauben** bestätigt werden, über WLAN zusätzlich mit
  der **PIN** vom Display (3 Versuche, 3 Minuten). FRN- und WLAN-Kennwort gehen nie über WLAN – die überträgt nur der
  Rechner per USB.
- Anleitung 19 (Reiter), 19.1 (Verbinden, neues Bild 19b) und neu **19.15 Am Handy programmieren** (Bild 19t).
  Vorführung: `N8_CPS_PHONE=1` (Handy-Ansicht ohne USB), `N8_CPS_LIST=1` (Übersicht), `N8_CPS_SCANNING=1`.
- Tests: Rundruf-Antwort lesen/verwerfen, Rundruf erkennen, Absuch-Bereich, echter UDP-Rundruf gegen ein Testgerät.

## [1.67.0] – 2026-12-10

### 📟 Mini-Ansicht auf PoC: schneller Pegel, kein Rahmen, Schoner dunkel, Bluetooth und Standort oben

**Die Wünsche (Daniel, 10.12.2026):** „dB-Pegel schneller auf PoCs und es ist um das ganze Display ein Pixel breit Rahmen
in gelbgrün zu sehen, den hätte ich gern in schwarz. Wenn der Bildschirmschoner an ist Beleuchtung auf 10 %. BT- und
GPS-Symbol oben mit anzeigen bei Zugriff/Aktiv.“

- **dB-Pegel schneller:** Abfall 72 dB/s statt 24 dB/s, Spitzenwert hält 0,6 s statt 1 s und fällt schneller. Der Pegel
  hat eine eigene Zeichenebene – bisher wurde bei jeder Bewegung das ganze Display neu gezeichnet, was auf schwachen
  PoC-Geräten die Anzeige ausbremste.
- **Kein gelbgrüner Rahmen mehr:** Android ab 8.0 malt bei Tastenbedienung einen 1 px breiten Fokusrahmen in der
  Akzentfarbe um die fokussierte App. Der Client schaltet ihn ab (Theme und alle Views), der Fensterhintergrund ist
  schwarz.
- **Bildschirmschoner dunkel:** Beleuchtung auf **10 %** (nur für das Client-Fenster), beim Aufwecken wieder die
  Systemhelligkeit. Neuer Systemkanal-Befehl `brightness`.
- **Bluetooth und Standort in der Statusleiste:** vor WLAN erscheinen eine **Standort-Nadel** (gefüllt = Position da,
  hohl = sucht), solange APRS den Standort abfragt, und die **Bluetooth-Rune**, solange ein Bluetooth-Gerät benutzt wird
  (Audio, BLE-PTT-Taste). Beide lassen sich in der CPS unter *Mini-Ansicht* abschalten. Vorführung: `N8_BT=1`, `N8_GPS=1|2`.
- Anleitung 13.1 (④, ⑫, Bildschirmschoner), Screenshots der Mini-Ansicht erneuert.

## [1.66.0] – 2026-12-10

### ⏻ Beenden auf PoC-Funkgeräten, Rufzeichen nur in Großbuchstaben, Aufräumen

**Der Fehler (Daniel, 10.12.2026):** „Auf manchen PoCs konnte der N8-Client nicht beendet werden.“

**Ursache:** Der Client hatte keinen Befehl zum Beenden. „Zurück“ schickt ihn absichtlich nur in den Hintergrund
(Verbindung bleibt), der Vordergrunddienst hält ihn am Leben, und geschlossen wurde er nur durch Wegwischen in der
App-Übersicht. Genau die fehlt auf vielen PoC-Geräten: ELINK YM-258 hat weder Touch noch Übersichtstaste, auf
Touch-PoCs blendet der Vollbildmodus die Navigationsleiste nach 2 s wieder aus, und als Startbildschirm tat „Zurück“
gar nichts.

- **Neu: Beenden** an drei Stellen –
  - **Mini-Ansicht:** *Menü → Beenden* (rot, vor *Schließen*), mit Rückfrage „Nochmal OK = Beenden“ (4 s).
  - **Volle Ansicht (Android):** Ausgangs-Knopf neben *Verbinden/Trennen*, mit Rückfrage.
  - **Benachrichtigung** des Hintergrunddienstes: Knopf **Beenden** – auch wenn eine andere App vorne ist.
- Beenden bricht Senden ab, meldet vom FRN-Server ab, stoppt Gateway, APRS, Bluetooth-Taste, Wachhalten und den
  Vordergrunddienst, speichert die Einstellungen und schließt Fenster **und** Eintrag in der App-Übersicht
  (`finishAndRemoveTask`). Läuft die Bedienungshilfe *PTT-Taste* nicht, endet auch der Prozess. Mit Bedienungshilfe
  bleibt nur sie im Speicher – „Geschlossenen Client mit PTT starten“ funktioniert weiter.
- **Startbildschirm (Home-App):** Android öffnet den Startbildschirm sofort wieder – dort heißt der Eintrag
  *Beenden (nur trennen)*: abmelden und Dienst beenden, der Client bleibt sichtbar.

**Rufzeichen nur in Großbuchstaben** (Wunsch Daniel): Alle Rufzeichen-Felder – Einstellungen › FRN-Konto, Passwort
anfordern, Mini-Ansicht › FRN-Konto und CPS › FRN-Konto – wandeln jetzt beim Tippen in Großbuchstaben und entfernen
Leerzeichen. Die Tastatur startet gleich in Großbuchstaben, Autokorrektur und Vorschläge sind aus. Der neue
`CallsignFormatter` hält Cursor und Markierung an der richtigen Stelle; der alte Formatierer ließ manche
Android-Tastaturen Buchstaben doppelt schreiben, und in der Mini-Ansicht und CPS stand das Rufzeichen beim Tippen noch
klein da.

**Aufräumen / Fehler:**
- Beim Beenden der Steuerung liefen vier Zeitgeber weiter (Vollbild-Nachblenden, Audio-Route, Bluetooth-Nachlauf,
  Mikrofontest) – werden jetzt gestoppt.
- Toter Code entfernt (`serialLineName`, ungenutzter `UpperCaseFormatter`).
- `flutter analyze` ohne Befund, 159 Tests (neu: `test/quit_test.dart`).
- Anleitung: neuer Abschnitt 13.4 *Client beenden*, Rufzeichen-Hinweis in Abschnitt 2.

## [1.65.0] – 2026-12-10

### 🛰️ APRS: Rufzeichen aus dem FRN-Konto, Ortung über GPS, WLAN und Bluetooth, Standort einschalten

**Der Wunsch (Daniel, 10.12.2026):** „APRS Rufzeichen von FRN übernehmen und GPS einschalten inkl. Bluetooth und WiFi
Positionierung.“

- **Rufzeichen aus dem FRN-Konto:** APRS übernimmt das Rufzeichen aus *Konto & Server → FRN-Konto* („DO1ABC, Daniel“ →
  `DO1ABC`). Neu sind auch **Nicht-Amateurfunk-Kennungen** wie `13DE123` (CB/PMR) – sie gehen an den APRS-Server der
  N8schicht, aber nie an Server des weltweiten APRS-IS-Netzes (`*.aprs2.net`, `rotate.aprs.net` …), dort bleibt es bei
  echten Rufzeichen. SSID passt sich an (APRS-IS: höchstens 9 Zeichen). Neues Feld **APRS-Rufzeichen** (leer = aus dem
  FRN-Konto) für einen abweichenden Namen.
- **Ortung GPS + WLAN/Bluetooth/Mobilfunk** (neue Auswahl *Ortung*, Standard): Android nimmt zusätzlich zum GPS-Empfänger
  die Mischortung des Systems (Fused-Ortung mit WLAN, Bluetooth und Mobilfunk, ohne Google-Dienste der Netzwerk-Anbieter).
  Eine höchstens 30 s alte GPS-Position hat immer Vorrang; drinnen ohne GPS-Empfang meldet der Client die WLAN-Position.
  iOS, macOS und Windows mischen ohnehin selbst. *Nur GPS* schaltet die Ergänzung ab. Der Status zeigt die Quelle
  (*GPS*, *GPS (gpsd)*, *WLAN/Netz*).
- **Standort einschalten:** Ist der Standort am Gerät aus, schaltet der Client ihn auf PoC-Funkgeräten mit Root selbst ein –
  GPS, Netzwerkortung sowie WLAN- und Bluetooth-Suche für die Ortung (Schalter *Standort bei Bedarf einschalten*, Standard
  an). Sonst erscheint der Knopf **Standort einschalten** (Einstellungen und Mini-Menü), der die Standort-Einstellung öffnet.
- **Kein Neustart mehr nötig:** Fehlt beim Start die Quelle (Standort aus, gpsd nicht gestartet, Freigabe fehlt), versucht
  der Client es alle 20 s erneut. Rufzeichen nachgetragen oder Ortung umgestellt → APRS startet von selbst neu.
- **Fernwartung (Programmieren):** neuer Check *Standort an (GPS, WLAN- und Bluetooth-Ortung)* mit „Korrigieren“ per ADB;
  der Standort-Check erteilt ab Android 10 auch *Standort im Hintergrund* (für den Start als Home-App).
- **Mini-Menü → APRS:** neue Zeilen **Ortung** (GPS+WLAN+BT ↔ nur GPS) und – wenn der Standort aus ist – **Standort
  einschalten**; die Rufzeichen-Zeile sagt, warum nicht gemeldet wird.
- CPS: *APRS & Position* um APRS-Rufzeichen, Ortung und Standort-Automatik ergänzt; ⟲ Standard setzt sie zurück.
## [1.64.0] – 2026-12-10

### 📶 Mini-Ansicht: Statusleiste aufgeräumt, Symbole ordentlich angereiht

**Der Wunsch (Daniel, 10.12.2026):** „Statusleiste mehr aufräumen und Symbole ordentlicher anreihen.“

- **Gleiche Abstände:** WLAN, Mobilfunk, Akku mit Prozent und Uhr stehen rechts als vier Blöcke mit jeweils gleichem
  Abstand (4 px) – keine Lücke mehr zwischen Prozent und Uhr.
- **Eine Linie:** alle Symbole 8 px hoch und genau mittig in der 14 px hohen Zeile.
- **Scharf auf ganzen Pixeln:** Mobilfunk-Balken, WLAN-Bögen, Akkurahmen und -füllung werden auf ganze Pixel gerundet,
  Textbreiten aufgerundet – auf dem 160×128-Display nichts mehr verwaschen.
- **Gleiche Schrift:** Prozent und Uhrzeit in derselben Größe und Stärke, Netzart (4G/5G) direkt an den Balken.
- Screenshots und Anleitungsbilder der Mini-Ansicht erneuert.

## [1.63.0] – 2026-12-10

### 📶 Mini-Ansicht: FRN und QRV zurück ins Funkdisplay, Symbole am Akku ausgerichtet, dB-Meter

**Der Wunsch (Daniel, 10.12.2026):** „Die Statusleiste FRN und QRV als Badges zurück ins Funkdisplay und dann die Symbole
rechts an die Akkuanzeige ausrichten.“

- **FRN** und die Betriebsart (**QRV** grün, **QRL** gelb, **QRT** rot) stehen wieder als Kästchen **im Funkdisplay** –
  immer vorn in der Kästchenzeile unter Name und Detailzeile, davor nichts, dahinter Gerät/Band/Land beim Empfang bzw.
  Stationen und TOT beim Senden. Die Kästchenzeile ist in Ruhe, Empfang und Senden immer da, FRN und QRV stehen
  deshalb in allen Zuständen an derselben Stelle.
- **Statuszeile** links nur noch der Zustand **zZz/RX/TX** (fest groß wie in 1.61.0) und bei Tastensperre das Schloss.
- **Symbole rechts:** WLAN-Fächer, Mobilfunk (Netzart und Balken) und Akku sind jetzt gleich hoch (7 px wie die
  Akkuanzeige) und sitzen auf derselben Mitte; vorher waren WLAN und Mobilfunk höher als der Akku.
- **Akku und Prozent als eine Einheit** (Wunsch Daniel: „Akkusymbol und % stimmiger zusammen legen“): die Zahl steht
  jetzt dicht und linksbündig am Akkusymbol, gleich hoch und auf derselben Mitte; die feste Breite für „100%“ bleibt,
  der freie Platz liegt rechts vor der Uhr.
- **dB-Meter statt Stufen** (Wunsch Daniel: „S-Meter auf PoC ist dann ein dB-Meter“): Der Pegel der Mini-Ansicht zeigt
  den Empfang jetzt standardmäßig in **dBFS** (Skala −60 −40 −20 0, Wert z. B. „−9 dB“, Kennung **dB**). FRN überträgt
  keine Feldstärke, der Pegel kommt aus dem Audiosignal – dB ist die ehrliche Einheit. Gespeicherte Mini-Layouts werden
  einmalig umgestellt (Layout-Version 2); die Stufen-Anzeige *Voice-Pegel (1…9+)* bleibt in der CPS wählbar.
- CPS › Mini-Ansicht: Schalter heißt jetzt „QRV-Kästchen“; die einfache Vorschau der Listen-Seiten zeigt die
  Statuszeile wie am Gerät (ohne QRV und alte Balken).
- Anleitung 13.1 (②, ③, ④, ⑧, ⑫, ⑮ und Bild mit Nummern), 19.14 und die Screenshots der Mini-Ansicht erneuert.

## [1.62.0] – 2026-12-10

### 🛰️ APRS im Menü der Mini-Ansicht (PoC ohne Touch)

**Die Rückmeldung (Daniel, 10.12.2026):** „APRS sehe ich im Minimenü noch nicht.“

- **Menü → APRS** (vor *System & Update*) zeigt den Zustand direkt im Eintrag: *APRS: aus*, *APRS: an* (gelb, solange kein
  GPS-Empfang) bzw. *APRS: an · GPS ok*.
- **Untermenü APRS-Position** – ganz ohne Touch bedienbar:
  - **APRS melden** an/aus (OK schaltet; Hinweis, dass die Position öffentlich wird)
  - **Jetzt melden** – Position sofort senden
  - **Genauigkeit** – jedes OK: genau → ~200 m → ~2 km → ~20 km → ~100 km
  - **Raum senden** an/aus (FRN-Raum und Server in der Statusmeldung)
  - Anzeige von Rufzeichen mit SSID, GPS (Genauigkeit, Tempo), Position, Server-Anmeldung, letzter Meldung und
    Server-Adresse; ohne FRN-Verbindung „wartet auf FRN“.
- Server, SSID, Symbol und SmartBeaconing stellt man weiter in der vollen Ansicht oder per CPS (*Alle Einstellungen →
  APRS & Position*) ein.
- Vorführung/Screenshots: `N8_MINI_MENU=aprs N8_APRS=1`.

## [1.61.0] – 2026-12-10

### 📶 Mini-Ansicht: FRN und QRV als Kästchen, nichts springt mehr

**Der Wunsch (Daniel, 10.12.2026):** „FRN und QRV als Badges im Funkdisplay und keine Größenänderung im Funkdisplay
zwischen RX, TX und zZz.“

- **FRN** und die Betriebsart (**QRV** grün, **QRL** braun, **QRT** rot) stehen in der Statuszeile jetzt als
  Kästchen mit fester Größe neben dem Zustand.
- **Feste Größen überall, wo sich der Zustand ändert:** Zustandschip (zZz/RX/TX/AUS/···) mit fester Breite und Höhe,
  Akku-Prozent mit fester Breite (9 % … 100 %), Netzart (2G–5G) mit fester Breite. Beim Wechsel Ruhe → Empfang → Senden
  verschiebt oder verkleinert sich in der Statuszeile nichts mehr.
- **Großer Name** (Kanal in Ruhe, Rufzeichen bei Empfang/Senden) hat in allen Zuständen dieselbe Schriftgröße. Bisher
  wurde ein langer Name verkleinert; jetzt wird er am Rand abgeschnitten.
- Anleitung 13.1 (①–③) und alle Screenshots der Mini-Ansicht erneuert.

## [1.60.0] – 2026-12-10

### 📶 Mini-Ansicht: Verbindungsbalken vor „FRN“ entfernt

**Der Wunsch (Daniel, 10.12.2026):** „Die Empfangsbalken vor dem FRN können weg.“

- Die vier Balken links in der Statuszeile (Zustand der FRN-Verbindung) sind weg – sie waren leicht mit dem neuen
  Mobilfunk-Empfang rechts zu verwechseln. Die Statuszeile lautet jetzt: **zZz/RX/TX · FRN · QRV** (Schloss bei
  Tastensperre), Lücke, **WLAN · Mobilfunk · Akku · Uhrzeit**.
- Ob der Client mit dem FRN-Server verbunden ist, zeigt weiter der Zustandschip ganz links (**AUS** getrennt, **···**
  beim Verbinden) und die Funk-Seite (*OFFLINE*/*VERBINDE*).
- Anleitung 13.1 (②) und Screenshots angepasst.

## [1.59.0] – 2026-12-09

### 📶 Mini-Ansicht: Statuszeile in Daniels Reihenfolge

**Der Wunsch (Daniel, 09.12.2026):** „Statusleiste oben von links nach rechts: RX/TX/zZz, FRN, QRV, dann leer bis
WiFi, Mobile, Akku und Uhrzeit.“

- **Rechts jetzt von links nach rechts:** **WLAN · Mobilfunk · Akku · Uhrzeit** – die Uhr steht ganz rechts außen
  (wie in 1.57.0 nur umgekehrt). Links unverändert **zZz/RX/TX · FRN-Balken · FRN · QRV/QRL/QRT**, dazwischen Lücke.
- Das **Schloss** der Tastensperre steht jetzt links direkt hinter der Betriebsart statt vor der Uhr.
- CPS-Vorschau (*Programmieren › Mini-Ansicht*) in derselben Reihenfolge; Anleitung 13.1 (④) und Screenshots angepasst,
  Test prüft die neue Reihenfolge.

## [1.58.0] – 2026-12-09

### 🚦 Status-LED: Farben von Hand zuordnen, jede LED einzeln testen

**Der Anlass (Daniel, 09.12.2026):** „Jetzt leuchtet die LED rot bei Empfang – das soll sie aber bei PTT machen und grün bei
Empfang.“ Der Client erkennt die Farbe einer LED an ihrem Namen im Treiber (`red`, `green`, `blue` …). Passen Name und
echte Farbe nicht zusammen (vertauscht, „led1“/„led2“ oder eine einfarbige LED), leuchtet die falsche Farbe.

**Neu unter Einstellungen → PTT & Tasten → Status-LED des Geräts → Diagnose** (und im CPS unter *Status-LED → Am Gerät prüfen*):

- **Farbe dieser LED:** Für jede schaltbare LED des Treibers lässt sich die echte Farbe festlegen – *automatisch* (aus dem
  Namen, wie bisher), *Rot*, *Grün*, *Blau*, *Weiß/einfarbig* oder *nicht benutzen*. Gespeichert in der neuen Einstellung
  `ledMap` (z. B. `red=g, led1=b, x=-`), auch im Codeplug und bei „⟲ Standard“.
- **🔦 Einzeltest je LED:** schaltet nur diese eine LED 3 s lang ein und stellt danach den alten Wert wieder her – so sieht
  man sofort, welche Datei welche Farbe hat. Auch per CPS am Rechner (`POST /cps/led {"node": …}`).
- **„Zuletzt geschrieben“:** Die Diagnose zeigt, welchen Weg und welche Werte der Client zuletzt an die LED gegeben hat, dazu
  den aktuellen Wert jeder LED-Datei.
- Displaybeleuchtung, Blitz/Taschenlampe, Vibration und Speicherkarten-LED lassen sich nie zuordnen – sie bleiben unberührt.

**So behebt man „rot statt grün“:** Diagnose öffnen, jede LED mit 🔦 testen, bei der grün leuchtenden *Grün* und bei der rot
leuchtenden *Rot* wählen. Leuchtet beim Einzeltest überhaupt nur Rot, hat das Gerät nur eine rote LED oder die Firmware
schaltet selbst – dann bitte die Diagnose (Text in der Diagnose markieren/kopieren) schicken.

**Technisch:** `LedNode.assigned/assignable/autoChannel`, `parseLedMap`/`formatLedMap`, `LedProbe.mapped()`,
`LedController.eff/testNode/reapply/lastDesc`, Android `ledProbe` liefert den aktuellen Wert jeder LED. Tests: 9 LED-Tests.

## [1.57.0] – 2026-12-09

### 📶 Mini-Ansicht: Statuszeile mit Mobilfunk und WLAN, Funk-Seite aufgeräumt

**Der Wunsch (Daniel, 09.12.2026):** „Im Funkdisplay das VOL 100 kann raus und das QRV-Badge daneben auch. WiFi- und
Mobilfunkstärke in der Titelleiste anzeigen: Uhrzeit, dann Akku, dann Mobil, dann WiFi. Links bleibt der Rest.“

**Statuszeile (oben, blau):**

- **Rechts jetzt in fester Reihenfolge:** **Uhrzeit · Akku · Mobilfunk · WLAN**. Links bleibt alles wie gehabt
  (zZz/RX/TX, FRN-Verbindungsbalken, „FRN“, Betriebsart QRV/QRL/QRT, Schloss bei Tastensperre).
- **Mobilfunk:** vier ansteigende Balken (Stufe 0–4 wie in der Android-Statusleiste) mit kleiner Netzart **2G/3G/4G/5G**
  davor. Erscheint nur, wenn eine SIM-Karte bereit ist – Geräte ohne SIM zeigen nichts.
- **WLAN:** Fächer aus Punkt und drei Bögen (Stufe 0–4). Erscheint nur bei eingeschaltetem WLAN; ist das WLAN an, aber
  nicht verbunden, ist der Fächer blass und durchgestrichen.
- Beide Anzeigen sind gezeichnet statt als Icon, damit sie auch auf 160×128 bei 8 Pixel Höhe scharf bleiben. Wird die
  Zeile zu voll (große Schrift, schmale Displays), verkleinert sie sich wie bisher, statt abzuschneiden.
- **Abschaltbar:** *Programmieren › Mini-Ansicht › Statusleiste & Anzeige* hat zwei neue Schalter **Mobilfunk** und
  **WLAN** (Standard an); sie werden wie alle Mini-Optionen im Codeplug mitgeschrieben.

**Funk-Seite:**

- Die Kästchen **QRV** und **VOL 100** unter dem Kanalnamen sind weg. Die Betriebsart steht ohnehin oben in der
  Statuszeile, die Lautstärke stellt man am Gerät ein. In Ruhe bleibt nur noch **SPERRE**, wenn die Tastensperre an ist.
- Auch beim Senden entfällt das QRV-Kästchen (senden geht ohnehin nur in QRV) – übrig bleiben Stationen im Kanal und
  Sendezeitbegrenzung (TOT).

**Technik:**

- Android: neuer Systemaufruf `signal` (`MainActivity.signal()`): SIM-Zustand, `TelephonyManager.getSignalStrength()`
  (ab Android 9, ohne zusätzliche Berechtigung; auf Android 7/8 merkt sich ein `PhoneStateListener` den letzten Wert),
  Netzart aus `CellSignalStrength*` (ab Android 10), WLAN-Stufe aus `WifiManager.calculateSignalLevel`. **Keine neue
  Berechtigung** im Manifest.
- Dart: `SignalInfo` in `lib/core/net_type.dart` (Auswertung testbar), `AppController.readSignal()` alle 5 s, solange
  die Mini-Ansicht offen ist; `SignalPainter` in `lib/ui/widgets/mini_funk.dart`; Optionen `cell`/`wifi` in
  `miniOptionDefaults`.
- Vorführmodus/Screenshots: `N8_MOBIL=<0–4>[:<Netzart>]` („-“ = keine SIM), `N8_WLAN=<0–4>` („-“ = aus,
  „x“ = nicht verbunden).
- Anleitung Kapitel 13.1 (Display erklärt, ④ jetzt Uhr/Akku/Mobilfunk/WLAN), Screenshots der Mini-Ansicht und der
  CPS-Seite *Mini-Ansicht* erneuert. Neue Tests für Auswertung, Reihenfolge und Abschalten.

### 📦 AUR-Paket `n8-client-bin` wird automatisch aktualisiert

- Neuer CI-Job lädt nach jedem Release das PKGBUILD (x86_64 + aarch64) samt `.SRCINFO` ins AUR – sobald das Secret
  `AUR_SSH_PRIVATE_KEY` gesetzt ist; ohne Secret wird er übersprungen. Fehlende Versionen holt der stündliche Lauf nach.
- `.SRCINFO` schreibt `packaging/arch/srcinfo.sh` (ohne makepkg). Hostschlüssel des AUR wird geprüft.
- Einrichtung und Installation (`yay -S n8-client-bin`): [docs/aur.md](docs/aur.md).

## [1.56.0] – 2026-12-09

### 🛰️ APRS: GPS-Position smart melden – mit FRN-Raum, Gerät und Version

**Der Wunsch (Daniel, 09.12.2026):** „Wenn N8-Client auf einem System mit GPS läuft, soll er mit einstellbaren Optionen
GPS-Daten smart an das APRS-System der N8schicht weiterreichen – mit aktuellem Kanal und Position, allen nötigen Infos,
Gerätetyp N8-Client, Version usw. Der APRS-Server kann gewechselt werden, voreingestellt ist aprs.die-n8schicht.de.“

**Neu unter Einstellungen → Konto & Server → APRS-Position** (und im CPS unter *Alle Einstellungen → APRS & Position*):

- **Positionsmeldung an APRS-IS** – Schalter, Standard **aus** (die Position ist danach öffentlich, z. B. auf aprs.fi).
  Server einstellbar, voreingestellt **`aprs.die-n8schicht.de:14580`**.
- **SmartBeaconing:** im Stand bzw. langsam alle 30 min, ab 90 km/h jede Minute, dazwischen passend zum Tempo – und
  zusätzlich in **Kurven** (ab 25° + Steigung ÷ Tempo, frühestens 15 s nach der letzten Meldung). Alle Werte einstellbar.
- **Inhalt:** Position mit Kurs, Geschwindigkeit und Höhe, Kommentar „N8-Client FRN &lt;Raum&gt;“ (oder eigener Text) und eine
  **Statusmeldung** „FRN &lt;Raum&gt; @ &lt;Server&gt; - N8-Client &lt;Version&gt; &lt;System/PoC-Modell&gt;“. Ziel-Kennung `APZN8C`
  (N8-Client). Beim **Raum- oder Kanalwechsel** geht sofort eine neue Meldung raus.
- **Rufzeichen & Passcode:** Rufzeichen aus dem FRN-Konto (nur gültige Amateurfunk-Rufzeichen – sonst sendet der Client
  nichts), **SSID** automatisch (Handy/PoC `-9`, Rechner `-10`) oder fest, Passcode wird berechnet oder eingetragen. Bestätigt
  der Server den Passcode nicht, zeigt der Status das an.
- **Datenschutz:** Position auf ~200 m bis ~100 km **verschleierbar** (APRS-Mehrdeutigkeit, dann ohne Kurs/Tempo/Höhe),
  „Nur melden, solange mit FRN verbunden“ (Standard an), ungenaue Ortung (WLAN/IP, Standard schlechter als ±50 m) wird
  nicht gemeldet.
- **GPS-Quellen:** Android direkt der GPS-Empfänger (LocationManager – auch auf PoC-Geräten ohne Google-Dienste), iOS und
  macOS CoreLocation, Windows der Standortdienst, Linux/macOS **gpsd** (`127.0.0.1:2947`). Unter Android läuft der
  Vordergrunddienst bei eingeschaltetem APRS zusätzlich als Standort-Dienst – die Meldung geht auch bei Display aus weiter.
- **Live-Status:** GPS-Zustand, Position, Server (angemeldet/bestätigt), letzte Meldung mit Grund (erste/Zeit/Kurve/Raum),
  gesendetes Paket und **Jetzt melden**.
- Neue Freigaben: Standort (Android ab 12 jetzt auch angefragt, aber nur bei eingeschaltetem APRS), iOS/macOS
  Standort-Hinweistexte, macOS-Berechtigung *Standort*.

## [1.55.0] – 2026-12-09

### 🔄 PoC: Updates wirklich ohne Rückfrage · kein Hängen mehr nach dem Update

**Der Wunsch (Daniel, 09.12.2026):** „Auf dem PoC geht die Berechtigung zum Autoupdate immer noch nicht richtig, ich muss
immer noch bestätigen … Und das PoC hängt schon wieder beim Booten – ist immer nach dem Update.“

**Was am ELINK YM-258 (Android 8.1) wirklich los war** (per ADB/logcat am Gerät ausgelesen):

- **Update-Dialog:** Der Client steckt als System-App in `/system/priv-app/N8Client` – dort lag aber noch Version 1.50
  (versionCode 65). Android 8/9 gibt einem *Update* einer System-App nur die privilegierten Rechte, die auch die Kopie in
  `/system` anfordert. 1.50 forderte `INSTALL_PACKAGES` noch nicht an → das Recht fehlte → jedes Update zeigte den Dialog.
- **Hängen nach dem Update:** Ein Fehler der ELINK-Firmware (Akku-LED im Systemdienst sperrt sich gegenseitig mit
  Aktivitäts- und Energieverwaltung) löst einen Watchdog-Neustart der Android-Oberfläche aus – nach einem Update
  besonders wahrscheinlich (viel Last, Speicherdruck, Akku-/Ladewechsel). Bei diesem Soft-Neustart griff der WLAN-Schutz
  der N8-Firmware nicht; das WLAN startete zu früh und brachte das System alle ~9 s erneut zum Absturz. Behoben direkt in
  der Firmware des Geräts (WLAN-Schutz auch bei jedem Neustart der Oberfläche).

**Im Client:**

- **Rechte-Check (Programmieren → Fernwartung):** neue Zeile **Updates ohne Rückfrage**. Erkennt eine veraltete
  System-Kopie (Ordner aus `dumpsys package`) und – wenn das Gerät Root über ADB erlaubt (`adb root`, `su 0` oder `su -c`) –
  frischt sie mit **korrigieren** auf: installierte APK + Bibliotheken nach `/system/priv-app/…`, Sicherung der alten Kopie
  in `/data/local/tmp/n8-system-vorher`, Paket-Cache leeren, Neustart. Danach laufen alle Updates still. Der Schritt läuft
  bei *Korrigieren (alle)* immer als Letztes.
- **Installation ohne „App reagiert nicht“:** Die APK wird nicht mehr im Hauptthread in die Installer-Sitzung kopiert
  (auf dem YM-258 gab es dabei ANRs und abgebrochene Installationen). Reste abgebrochener Sitzungen (`vmdl*.tmp`) räumt
  der Client vor jedem Update auf.
- **Mini-Menü → System & Update** zeigt *Updates: mit Rückfrage – System-Kopie alt*, wenn genau das der Fall ist; der
  Bestätigungs-Hinweis beim Update nennt dann den Weg über den Rechte-Check.

## [1.54.0] – 2026-12-09

### 🪟 Windows: Startdiagnose und C++-Laufzeit im Paket – kein stiller Startabbruch mehr

**Die Meldung (Daniel, 09.12.2026):** „Startet hier nicht trotz C++ DLLs“ – Windows 11 Home 26H2 (Build 26300), das
*Visual C++ 2015–2022 Redistributable* ließ sich nicht installieren (0x80070666 = andere Version schon vorhanden).

**Was die Untersuchung des Pakets 1.53.0 ergab:**
- Es ist das richtige x64-Paket, alle DLLs der Plugins liegen bei.
- Das Programm wurde auf GitHub schon mit dem **Toolset von Visual Studio 2026 (14.52)** gebaut, brachte die
  C++-Laufzeit (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`) aber **nicht** mit, sondern verließ sich auf die
  Laufzeit im System. Eine ältere System-Laufzeit als die des Compilers führt zu Abstürzen direkt beim Start.
- Alle Dateien sind **unsigniert** – mit eingeschalteter *Intelligenter App-Steuerung* (Windows 11, Neuinstallationen)
  blockiert Windows sie ohne Rückfrage.
- Ging beim Start der App etwas schief, blieb der Prozess **unsichtbar** im Hintergrund: Unter Windows erscheint das
  Fenster erst mit dem ersten Bild – und das kam nie.

**Neu:**
- **C++-Laufzeit im Paket:** Der Build legt die Laufzeit aus genau dem Visual Studio, das gebaut hat, neben
  `n8_client.exe` (x64 und ARM64, von Microsoft signiert). Windows nimmt immer diese – egal, was im System installiert ist.
  Ein *Visual C++ Redistributable* ist nicht mehr nötig. Die Build-Zusammenfassung listet die Versionen auf.
- **Startprotokoll** `%APPDATA%\Die N8schicht\N8 Client\start.log` (das vorige bleibt als `start.log.vorher`):
  Windows-Version und Build, Prozessor und Bauart des Programms (Warnung bei falschem Paket), Vollständigkeit des
  Programmordners, **welche C++-Laufzeit tatsächlich geladen wurde** (Pfad + Version), installiertes Redistributable,
  Zustand der **Intelligenten App-Steuerung**, Download-Sperre (Zone.Identifier) und jeder Startschritt bis zum ersten Bild.
- **Absturzfenster:** Stürzt das Programm beim Start ab, erscheint ein Fenster mit Ausnahmecode, betroffener DLL (samt
  Version) und dem Pfad des Protokolls, statt dass der Client still verschwindet.
- **Fenster-Wache:** Kommt nach 20 s kein erstes Bild, zeigt sich das Fenster trotzdem, und das Protokoll vermerkt es.
- **Fehlerseite statt unsichtbarem Prozess (alle Systeme):** Scheitert die Initialisierung (Schlüsselbund, Datenbank, Audio)
  oder hängt sie länger als 60 s, zeigt der Client „Der N8 Client konnte nicht starten“ mit dem Bericht zum Kopieren.
- Anleitung und README: Installationshinweis aktualisiert (welches ZIP, kein Redistributable mehr), neue Zeile
  „Windows: Der Client startet nicht“ unter *Probleme und Lösungen*.

## [1.53.0] – 2026-12-09

### 🎙️ Keine falsche „! Mikrofon“-Meldung mehr auf PoC-Funkgeräten

**Der Wunsch (Daniel, 09.12.2026):** „Behebe die Mikrofon-Meldung, da das Mikrofon funktioniert, kann es ja falsch-positiv
sein.“

- Auf dem YM-258 stand in Ruhe „! Mikrofon · Menü“ und unter *Berechtigungen* „Mikrofon fehlt“, obwohl die Freigabe
  erteilt war und Senden funktionierte. Ursache: Der Check wertete die globale Mikrofon-Stummschaltung von Android
  (`AudioManager.isMicrophoneMute`) als Fehler; PoC-Funkgeräte setzen sie außerhalb des Sendens dauerhaft.
- Jetzt zählt nur die Freigabe. Ist die Stummschaltung gesetzt, steht das als Hinweis im Text („freigegeben (System
  meldet Stummschaltung …)“), ohne Warnung, Banner oder Zähler im Mini-Menü.
- Anleitung: neue Zeile unter *Probleme und Lösungen*.

## [1.52.0] – 2026-12-09

### 🛡️ Berechtigungs-Check in der Fernwartung – alle Rechte des N8 Clients am PoC-Gerät prüfen und per ADB korrigieren

**Der Wunsch (Daniel, 09.12.2026):** „Berechtigungs-Check und Korrektur über die Fernwartung am PoC starten.“

- **Programmieren → Gerät & Wartung → Fernwartung → Rechte-Check:** *Prüfen* liest das Gerät per ADB aus und zeigt jedes
  Recht mit ✓ / ✗ (nötig) / ⚠ (empfohlen): **Mikrofon**, **Benachrichtigungen** (ab Android 13), **Bluetooth** (ab Android 12),
  **Standort für die WLAN-Suche**, **PTT-Taste systemweit** (Bedienungshilfe), **Über anderen Apps einblenden**,
  **Akku-Optimierung aus**, **Im Hintergrund laufen** (`RUN_IN_BACKGROUND`/`RUN_ANY_IN_BACKGROUND`), **Updates installieren**
  (`REQUEST_INSTALL_PACKAGES`), **Startbildschirm** und ob der **Client läuft**.
- **Korrigieren** setzt alle fehlenden Rechte in einem Schritt (`pm grant`, `appops set`, `dumpsys deviceidle`, Bedienungshilfe,
  Home-Rolle, `am start`), *korrigieren* je Zeile einzeln. Danach wird automatisch neu geprüft; was die Firmware per ADB nicht
  zulässt, nennt der Check ausdrücklich (dann am Gerät über das Live-Bild erlauben). Die Befehle zeigt der Hinweis je Zeile,
  Ergebnisse stehen im Protokoll von *Gerät einrichten* und im Ereignisprotokoll.
- **Gerät auslesen** liest jetzt alle App-Operationen des Clients (`appops get`) und ob der Prozess läuft (`pidof`).

**Technik:** `lib/core/device_setup.dart` – `parseAppops`, `PermCheck`, `permissionChecks(report)` (rein, getestet);
`DeviceTools.permCheck/permFix`, Karte „Berechtigungen“ in `cps_device_tools.dart`. Vorführung `N8_PERMS=1|fixed`.
Tests: +1 (`device_setup_test.dart`).

## [1.51.0] – 2026-12-09

### ⬆️ Selbst-Update ohne Rückfrage auf PoC-Geräten mit N8-Einrichtung

**Der Wunsch (Daniel, 09.12.2026):** „alles fertig stellen und releasen und dann ist es fertig das Schätzchen 😉“ –
damit sich der fest eingebaute Client auf dem YM-258 selbst aktualisiert, ohne dass jemand am 160×128-Display einen
Dialog bestätigen muss.

- Der Client fordert `android.permission.INSTALL_PACKAGES` an. Als **privilegierte System-App** (`/system/priv-app` mit
  privapp-permissions-Freigabe, so auf dem ELINK YM-258 eingerichtet) installiert Android Updates damit **ohne
  Bestätigungsdialog**; „Apps aus dieser Quelle“ wird dann nicht mehr verlangt. Auf normalen Geräten wird die
  Berechtigung nie erteilt, dort bleibt alles wie bisher.
- *System & Update* im Mini-Menü zeigt *Updates: ohne Rückfrage*, wenn das Recht da ist.
- Anleitung 10: Abschnitt zum Selbst-Update ergänzt.

## [1.50.0] – 2026-12-09

### 🔒 Sperrbildschirm über den Bildschirmschoner · Startbildschirm im N8-Mini-Android

**Der Wunsch (Daniel, 09.12.2026):** „Ich würde auch begrüßen ein mini android dafür zu bauen aus dem backup wo schon mal
der n8-client eingebettet ist und als Home und mit Sperrbildschirmfunktion der Screensaver dann wird die App für PoCs rund.“

**Sperrbildschirm (Mini-Ansicht)**
- Der Bildschirmschoner sperrt auf Wunsch zugleich: sobald er startet, wenn das **Display ausgeht** oder über
  *Menü → Jetzt sperren*. **PTT und Empfang bleiben frei**, gesperrt sind Menü, Kanalwahl, Drehknopf und belegte Tasten.
- Arten: **aus** (Standard), **OK lang** (OK 1,2 s halten, Balken läuft voll; oder Taste mit Funktion *Tastensperre*),
  **PIN** (4 Ziffern mit Drehknopf bzw. ▲▼ und OK oder Zifferntasten; nach 5 Fehlversuchen 30 s Pause).
- Sperrbildschirm mit Uhr, Datum und **GESPERRT**; nach 10 s ohne Taste zurück in den Schoner.
- Mini-Menü: *Sperre: aus/OK lang/PIN* (beim ersten Umschalten auf PIN wird sie festgelegt), *PIN ändern*, *Jetzt sperren*.
- CPS: *Mini-Ansicht → Sperrbildschirm* mit PIN-Feld, Vorschau **Sperre**; Codeplug `miniLayout.options.lock`
  (`off`/`key`/`pin`) und `lockPin`.

**N8-Mini-Android (eigene Firmware für das ELINK YM-258)**
- Meldet die Firmware `ro.n8.firmware=1` und steckt der Client als System-App darin, bietet er sich beim Start selbst als
  **Startbildschirm** an (Home-Alias an); *System & Update* zeigt *Firmware: N8-Mini-Android*.
- Android meldet Display aus/an an den Client (Ereignis `screen`).

- **Anleitung 13.1:** neuer Abschnitt *Sperrbildschirm* mit Bildern 13l (160×128) und 13m (240×320), Menütabelle,
  Startbildschirm im N8-Mini-Android.
- Tests: Sperre mit dem Schoner, OK lang, PIN über Drehknopf und Zifferntasten, falsche PIN, PIN im Menü festlegen.

## [1.49.1] – 2026-12-09

### 💤 Mini-Ansicht: zZz, Bildschirmschoner, Voice-Pegel, PoC-Geräte ohne Touch

**Die Wünsche (Daniel, 09.12.2026):** „Anstatt Ruhe könnte in gleicher Größe wie RX TX zZz stehen“, „Bildschirmschoner
nach einstellbarer Zeit mit Optionen im Menü“, „und mit Vorschaubild auch ins PoC CPS Menü“, „simples touchloses
Tastenmenü für Geräte ohne Touch und die Optik auf kleine PoC Geräte übernehmen, und statt S-Meter ist es Voice Pegel
schön abkürzen“.

- **zZz statt RUHE** in der Statuszeile; das Kästchen ist für zZz, RX, TX, AUS und ··· gleich breit.
- **Bildschirmschoner:** nach *aus/30 s/1/2/5/10 min* (Standard 2 min) in Ruhe ohne Taste. Stile **Uhr** (groß, mit
  Datum, Kanal und Akku), **zZz** oder **Schwarz**; wandert jede Minute (kein Einbrennen). Empfang, Senden und jede
  Taste wecken, die weckende Taste löst nichts aus. Im Mini-Menü *Schoner* und *Schoner-Stil*, im Codeplug
  (`miniLayout.options.saver`, `saverStyle`) und in der CPS unter *Mini-Ansicht → Bildschirmschoner* mit Vorschau
  **Schoner**.
- **Voice-Pegel (VP)** statt S-Meter: FRN hat keine Feldstärke, angezeigt wird der Sprachpegel – Kästchen **VP**,
  Wert ohne „S“ („9+9“, unter Stufe 1 „--“). Benennung auch in CPS und Anordnung.
- **PoC-Geräte ohne Touch:** Android meldet jetzt, ob ein Touchscreen da ist (`pocInfo.touch` aus Systemmerkmal und
  Eingabegerät). Bei *Mini-Ansicht: Automatisch* bekommen PoC-Geräte mit kleinem Display (PoC-Klasse bis 480×640) ohne
  Touch die Mini-Ansicht mit Tastenmenü; sie skaliert bis 3-fach (vorher 1,7-fach).
- Die Mini-Ansicht nutzt jetzt die eingestellte Schrift auch in Listen und Menüs (vorher Systemschrift).
- JetBrains Mono enthält jetzt → ● ▲ ▼ ◀ ▶ ✓ und Rahmenzeichen (kein Wechsel der Schrift mitten im Text).
- **Anleitung 13.1:** Display-Erklärung ①–⑰ neu mit Bild, Voice-Pegel, Bildschirmschoner, PoC ohne Touch; Bilder 13b–13e
  neu, 13j (Schoner) und 13k (240×320) neu.
- Tests: Bildschirmschoner (160×128 und 240×320, alle Stile, Taste weckt ohne Wirkung).

## [1.49.0] – 2026-12-09

### 📟 Mini-Ansicht nach dem Display-Entwurf · Berechtigungen und System & Update im Mini-Menü · Update-Hinweis

**Der Wunsch (Daniel, 09.12.2026):** „Der N8-Client muss über die Android Statusleiste immer im Vordergrund … Mir ist das
noch nicht hübsch genug. So sollte das layout aussehen.“ (Entwurf mit nummerierten Bereichen) und „Ins Minimenü muss der
Berechtigungs-Check und Systeminfo mit Updatecheck sowie auf dem Funkdisplay ein Hinweis zwecks Update.“

**Funk-Seite wie im Entwurf (160×128)**
- Durchgehend **Monospace** (JetBrains Mono): Kanalgruppe/Server mit Position *3/16*, **groß** blaue Kanalnummer und
  Kanalname, Detailzeile, Kästchen (QRV, VOL …), Trennlinie.
- **Mitte:** Zustand mit Zeit (Empfang, SPRICHT, PTT gesperrt, KANALWAHL …), „Zuletzt DL1ABC Peter vor 2 min“ bzw.
  „Noch keine Rufe gehört“. „Bereit“ steht in Ruhe nicht mehr doppelt (das zeigt das grüne QRV-Kästchen).
- **S-Meter immer unten** in einem eigenen Feld mit heller Kante, **S**-Kästchen blau gefüllt, gröbere Segmente.
- Fußzeile **„OK Menü  * Status“**, rechts die Seite („1/5“); Softkeys in Monospace.
- **Hinweis in der Mitte** (gelb, nur in Ruhe): „Update 1.49.1 · Menü›System“ bzw. „! *Berechtigung* · Menü“.

**Mini-Menü**
- **Berechtigungen:** alle Prüfpunkte mit ✓ / !, „Alles beheben“ bzw. „Neu prüfen“, OK auf einem Punkt behebt ihn.
  Die Zahl fehlender Rechte steht im Menüeintrag.
- **System & Update:** Auf Update prüfen → Update laden → Installieren; Version, neueste Version, Prüfstatus,
  Auto-Update (OK schaltet), Gerät, Android, Display, PoC-Erkennung, Akku, Berechtigungen.

**Vollbild:** seit 1.48.0 blendet der Client auf PoC-Geräten mit kleinem Display die Android-Statusleiste aus
(*Menü → Vollbild: Auto/Immer/Nie*) – auf dem YM-258 lief bisher noch eine ältere Version.

**Tests:** neuer Test in `test/mini_shell_test.dart` (Menüs Berechtigungen und System, Update-Hinweis, 160×128 und
128×160 ohne Überlauf).

## [1.48.0] – 2026-12-09

### 📟 Mini-Ansicht im N8-GD-88-Stil · S-Meter aus dem Audiopegel, MIC beim Senden · Anordnung per CPS · Vollbild auf PoC-Geräten

**Der Wunsch (Daniel, 09.12.2026):** „Für Touch-lose PoC Geräte alle Einstellungen über den CPS im Client lösen. Anzeige
Einstellungen Module Widgets Anordnung wählen. Das Mini Layout optisch schicker gestalten wie beim N8-GD-88 … der Audio
Pegel als S-Meter Ersatz … beim Senden der Mic Pegel … Viele Infos zum Sprecher.“ und „Auf PoC Geräten mit kleinem Display
und kein Touch möglichst Vollbild, so dass die Android Statusleiste ausgeblendet ist.“

**Neue Funk-Seite (160×128 und größer)**
- **Statuszeile wie am N8-GD-88:** blau, links **RUHE / RX / TX** als Kästchen (schwarz/grün/rot), Verbindungsbalken, **FRN**
  und Betriebsart (QRV/QRL/QRT), rechts Tastensperre-Schloss, **Akku mit Prozent** und Uhr.
- **Kanalzeile** mit blauer Kanalnummer und Position („1/5“); in Ruhe steht dort der Server, der Kanal groß darunter.
- **Sprecher groß:** Rufzeichen, darunter Name · QTH, **Kennzeichen-Kästchen** (Gerät, Band, Land), Trennlinie,
  **Empfang** + Dauer und „zuletzt 13:42 · 3× heute“. Beim Senden: eigenes Rufzeichen, „→ Kanal“, QRV/Stationen/TOT,
  **SPRICHT** in Rot mit Dauer und „2:47 übrig von 3:00“.
- **S-Meter aus dem Audiopegel** (FRN hat keine Feldstärke): S1 = −66 dBFS, 6 dB je Stufe, S9 = −18 dBFS, darüber bis
  +40; Segmente grün bis S9, dann gelb/rot, Wert groß rechts („S9+9“), Spitzenwert-Marke 1 s.
- **MIC-Pegel beim Senden** wie am GD-88: Skala −30 … 0 dB, blau gut, gelb laut, rot übersteuert, Wert „−12 dB“.
- **Feld B** (zuletzt gehört) und optional **Feld H** (Durchgänge und Sendezeit heute) sowie Tastenhinweise.
- Neue Dateien: `lib/ui/widgets/mini_funk.dart` (Statuszeile, Funk-Seite, Softkeys, **MiniFunkPreview** ohne
  AppController – die CPS zeigt damit die echte Darstellung), `lib/ui/widgets/mini_meter.dart`.

**Anordnung für Geräte ohne Touch (CPS)**
- Neue Einstellung **miniLayout** (`lib/core/mini_layout.dart`): Seiten (ein/aus, Reihenfolge; Funk immer vorn), Module der
  Funk-Seite (Kanalzeile, Sprecher, S-Meter/MIC, Zuletzt gehört, Heute, Tastenhinweise) und Optionen (Uhr, Akku,
  Betriebsart, Skala S oder dB, Spitzenwert). Teil des Codeplugs, einstellbar am Rechner unter *Programmieren →
  Mini-Ansicht* mit Live-Vorschau Bereit/Empfang/Senden. Unbekannte Einträge werden ignoriert.
- ◀ ▶ und Zifferntasten folgen der eingestellten Seitenreihenfolge, ausgeblendete Seiten werden übersprungen.

**Vollbild auf PoC-Geräten (Android)**
- Neue Einstellung **Vollbild**: *Automatisch* (Standard – PoC-Gerät mit kleinem Display bzw. Mini-Ansicht), *Immer*, *Nie*.
  Status- und Navigationsleiste sind ausgeblendet (immersive); kommen sie durch Wischgeste, Dialog oder Home zurück,
  blendet der Client sie nach 2 s wieder aus, ebenso beim Zurückkehren in den Vordergrund.
- Einstellbar unter *Darstellung → Oberfläche*, im Mini-Menü (*Vollbild: Auto/Immer/Nie*) und im Codeplug.

**Doku & Tests**
- Anleitung 13.1 neu: Display-Erklärung ①–⑱, S-Meter-Umrechnung, Anordnung, Vollbild; Bilder 13b–13e, 13i neu.
- Vorführung: `N8_MINI_WIDGETS=channel,speaker,meter,today`, `N8_MINI_SCALE=db`.
- Neue Tests `test/mini_layout_test.dart` (Format, Fehlertoleranz, S-Meter, CPS-Vorschau ohne Überlauf, Seitenreihenfolge).
## [1.47.1] – 2026-12-09

### 🔢 CPS über WLAN: PIN steht jetzt groß im Display

**Gemeldet (Daniel, 09.12.2026):** „Leider keine PIN auf dem Gerät“ – die CPS fragte nach der PIN, am PoC-Gerät war keine zu sehen.

**Ursache:** Die PIN stand nur im Text des Bestätigungsdialogs, unter dem Hinweis auf die Softtasten. Auf kleinen Displays
(160×128, 240×320) war sie abgeschnitten, und nach „Erlauben“ schloss der Dialog – die PIN war weg, während der Rechner
erst danach nach ihr fragt.

**Jetzt:**
- Die PIN steht schon im **Titel** der Anfrage („PIN 123 456 – programmieren?“).
- Nach „Erlauben“ zeigt das Gerät die PIN **groß in einem eigenen Fenster** (nativ, über jeder Ansicht, weckt das Display),
  bis der Rechner sie richtig eingegeben hat, nach dem dritten Fehlversuch oder nach 3 Minuten.
- Zusätzlich: Hinweis „PIN für den Rechner: …“, in der **Mini-Ansicht unter Info** und in den Einstellungen unter
  *Programmieren über WLAN erlauben*.
- Eine PIN läuft nach 3 Minuten ab („Anfrage abgelaufen – bitte neu verbinden“).
- Die CPS erklärt im PIN-Feld, wo die PIN steht. **Ausweg ohne PIN:** per USB-Kabel verbinden – dort gibt es keine PIN.

Hinweis: Die neue Anzeige braucht 1.47.1 **auf dem Gerät**. Mit älteren Versionen dort steht die PIN nur im
Bestätigungsdialog – vor „Erlauben“ ablesen.

## [1.47.0] – 2026-12-09

### 🛠️ CPS: alle Einstellungen und die Mini-Ansicht am Rechner einstellen – mit Live-Vorschau

**Der Wunsch (Daniel, 09.12.2026):** „Für Touch-lose PoC-Geräte alle Einstellungen über den CPS im Client lösen. Anzeige,
Einstellungen, Module, Widgets, Anordnung wählen.“ und „Vorschau-Ansicht für die Layoutauswahl im CPS-Part.“

**Alle Einstellungen** (*Programmieren → Alle Einstellungen*)
- Neu `lib/core/settings_schema.dart`: jede Einstellung des Clients mit Bezeichnung, Art (Schalter, Zahl mit Bereich/Einheit,
  Auswahl, Text), Hilfe und „nur Android“ – gruppiert wie die Einstellungsseiten: **Verbindung, Audio, PTT & Senden,
  Betriebsart, Darstellung, System** (rund 80 Werte). Farbprofile, Schriften und Funkgerät-Designs kommen aus dem Theme.
- Die CPS baut daraus die Seiten (`lib/ui/pages/cps_all_settings.dart`, `CpsSchemaPage`): Schieberegler, Auswahl, Schalter,
  Felder; Werte, die vom gelesenen Stand des Geräts abweichen, sind **gelb markiert** und oben gezählt.
- Der **Codeplug** trägt jetzt alle diese Einstellungen (`codeplugKeys` = Geräte-Schlüssel + Schema); *Aufs Gerät schreiben*
  listet Änderungen je Gruppe. Werte werden passend zur Art übernommen (Bereich, ganze Zahl, Zahl-Auswahl wie Status 0/1/2).
- Bewusst nicht enthalten: was an einem Rechner bzw. einer Kopplung hängt (Audiogeräte, Bluetooth-Kopplungen, COM-Port,
  CM108, Fenster/Anordnung).

**Mini-Ansicht gestalten** (*Programmieren → Einstellungen → Mini-Ansicht*)
- Seiten (Funk, Gehört, Kanäle, Stationen, Info) ein-/ausschalten und ordnen; Bausteine der Funk-Seite wählen und ordnen:
  Kanalzeile, Sprecher, S-Meter/MIC-Pegel, Zuletzt gehört, Tageswerte, Tastenhinweise; Statusleiste (Uhr, Akku,
  QRV/QRL/QRT) und Pegel-Skala (S-Meter oder dB).
- **Live-Vorschau 160×128** (doppelt groß) neben der Auswahl, umschaltbar **Bereit / Empfang / Senden** – Empfang mit
  S-Meter, Senden mit MIC-Pegel, eigenem Rufzeichen und Restzeit.
- Gespeichert als Einstellung `miniLayout` (`{v, pages:[{id,on,widgets}], options}`), Format abgestimmt mit der neuen
  Mini-Ansicht im GD-88-Stil; unbekannte Bausteine übergeht das Gerät, fehlende Seiten werden ergänzt.
- Vorführung: `N8_TAB=cps N8_CPS_PAGE=mini N8_CPS_MINI=idle|rx|tx`, `N8_CPS_PAGE=s_look` usw.

**Tests:** neu `test/settings_schema_test.dart` (jede Schema-Einstellung existiert, Codeplug überträgt alle, Werte nach Art)
und `test/cps_mini_preview_test.dart` (Vorschau ohne Überlauf in allen Seiten und Zuständen, Normalisieren).

**Doku:** Anleitung 19.13 *Alle Einstellungen*, 19.14 *Mini-Ansicht gestalten* (Bilder 19o–19q); Screenshots
`desktop-cps-alle-*`, `desktop-cps-mini*`.

## [1.46.0] – 2026-12-09

### 📻 PoC-Funkgerät ohne Zello – PTT, Startbildschirm und Autostart zeigen auf den N8 Client, Gerät einrichten und Fernwartung am Rechner

**Der Wunsch (Daniel, 09.12.2026):** Auf den PoC-Geräten war Zello drauf und ist jetzt weg – alles soll jetzt auf den N8 Client
verweisen, **vor allem, was beim Drücken der PTT-Taste passiert**. Dazu das Gerät auslesen und Optionen anbieten (PTT,
Start-/Home-App), ein **Fernwartungsbild mit Steuerung**, und die Home-App muss sicher funktionieren.

#### PTT-Taste: sendet über den N8 Client – auch im Hintergrund und wenn er geschlossen ist
- **Neue Zentrale `PttHub`** (Android): Nachrichten der Firmware, Tastencodes und der Lern-Modus laufen an einer Stelle
  zusammen. Läuft die Oberfläche, sendet der Client sofort (auch im Hintergrund); läuft sie nicht, merkt sich der Hub den
  Druck, **startet den Client** und meldet beim Start, ob die Taste noch gedrückt ist.
- **Bedienungshilfe „N8 Client – PTT-Taste“** (`PttAccessibilityService`): Android gibt Tastendrücke nur an die App im
  Vordergrund. Die Bedienungshilfe fängt die **PTT-Tastencodes systemweit** ab (PoC-Profil, angelernte Taste und alle in der
  CPS auf „PTT“ gelegten Tasten) – egal welche App vorne ist. Sie liest **keine Bildschirminhalte**, hält den Prozess am Leben
  und darf den Client nach vorne holen. Ist der Client vorne, wertet er die Taste wie bisher selbst aus (kurz/lang, Lernen).
- **Zello-kompatible Nachrichten im Manifest** (`PttReceiver`): `com.zello.ptt.down/up` (so dokumentiert Zello die
  Anbindung von Hardware-Tasten) und 36 weitere PTT-Nachrichten kommen auch an, wenn der Client nicht läuft (Android 7 immer,
  ab Android 8 wenn die Firmware sie gezielt oder für Hintergrund-Apps schickt). Neu dazu: `com.elink.ptt.down/up`,
  `android.intent.action.PTT_PRESS/RELEASE`, `com.android.intent.action.PTT_DOWN/UP`. Doppelte Zustellung über mehrere
  Wege wird herausgefiltert.
- **PTT vor dem Verbinden geht nicht mehr verloren:** Wird die Taste gedrückt, während der Client noch verbindet (oder
  gerade erst gestartet wurde), sendet er, **sobald die Verbindung steht** – solange die Taste gehalten wird (bis 30 s).
- **Einstellungen → PTT & Tasten → PoC-Funkgeräte:** Zustand (Bedienungshilfe an?, darf nach vorne kommen?), Knöpfe
  *Bedienungshilfe öffnen* / *Über anderen Apps erlauben*, neue Schalter **Bei PTT nach vorne holen** (Standard an),
  **Geschlossenen Client mit PTT starten** (Standard an), **Nach dem Einschalten starten (Autostart)** (Standard aus) – auch
  im Codeplug (CPS → System) und unter „⟲ Standard“.
- **Autostart** (`BootReceiver`): nach dem Einschalten und nach einem Update, wenn eingestellt.

#### Startbildschirm (Home-App) robuster
- Als Startbildschirm schickt „Zurück“ den Client nicht mehr in den Hintergrund (vorher konnte die Vollansicht „verschwinden“).
- Home-Eintrag zusätzlich mit `LAUNCHER_APP`; am Rechner setzt *Gerät einrichten* ihn **fest als Standard**, ohne dass am
  Gerät jemand „Immer“ wählen muss.

#### Programmieren → Gerät & Wartung → Gerät einrichten (neu)
- Direkt per **ADB** (USB oder **ADB über WLAN** – auf Knopfdruck einschaltbar), ohne Programmier-Sitzung.
- **Gerät auslesen:** Modell, Hersteller, Android/API, Firmware, Displayauflösung und -dichte (auch angepasste), N8-Version,
  aktueller **Startbildschirm**, Apps, ob **Zello** noch installiert ist, Rechte des Clients, Bedienungshilfen,
  Akku-Ausnahmen, „Über anderen Apps“, **wer PTT-/Tasten-Nachrichten empfängt** (`dumpsys package r`), Systemeinstellungen mit
  **Zello-Verweis** (`com.loudtalks`) und PTT-Bezug, passende Systemwerte (`getprop`).
- **Prüfliste „Zeigt alles auf den N8 Client?“** und **Alles umstellen** mit einem Klick – oder Schritt für Schritt:
  Startbildschirm setzen (`pm enable …/.HomeAlias`, `cmd package set-home-activity`, ab Android 10 `cmd role
  add-role-holder android.app.role.HOME`), PTT-Bedienungshilfe einschalten (andere bleiben an), „Über anderen Apps
  einblenden“ erlauben, Akku-Optimierung aus, Rechte erteilen (Mikrofon, Bluetooth, Benachrichtigungen), **Zello-Verweise in
  den Einstellungen auf den N8 Client umschreiben**, Client starten. Jeder Befehl steht sichtbar dabei, das Protokoll zeigt
  Erfolg/Fehler, danach wird neu ausgelesen. Noch installiertes Zello lässt sich (mit Rückfrage) entfernen.

#### Programmieren → Gerät & Wartung → Fernwartung (neu)
- **Live-Bild** des Gerätebildschirms (`screencap`, ca. 2–3 Bilder/s) mit Auflösung und Bildrate.
- **Steuerung:** Klick = Tippen, Ziehen = Wischen; Pfeiltasten, Enter, Esc, Pos1, F1/F2 gehen ans Gerät; Tastenfeld mit
  Steuerkreuz, OK, Softkeys, Zurück, Home, Menü, Lautstärke, Wecken, Apps, Ein/Aus, Ziffern; **Texteingabe**.
- **PTT am Gerät** gedrückt halten – der Client am Gerät sendet über dessen Mikrofon (Test der Funkstrecke aus der Ferne).

**Annahmen (kein Gerät lag beim Bau vor):** Welche Nachricht bzw. welchen Tastencode die Firmware des YM-258 für PTT nutzt
und ob sie nach Zello-Einstellungen sucht, ist nicht bestätigt – deshalb mehrere Wege parallel und die Auswertung in
„Gerät einrichten“. `cmd package set-home-activity` gibt es erst ab Android 7; ab Android 8 kommen Nachrichten nur an einen
geschlossenen Client, wenn die Firmware sie dafür freigibt – die Bedienungshilfe deckt diesen Fall über Tastencodes ab.

**Technik:** `android/…/PttHub.kt` (PttHub, PttReceiver, BootReceiver), `PttAccessibilityService.kt`,
`res/xml/n8_ptt_service.xml`, `res/values/strings.xml`, Manifest (Dienst, Empfänger, `RECEIVE_BOOT_COMPLETED`,
`SYSTEM_ALERT_WINDOW`); MainActivity nutzt PttHub (`takePendingPtt`, `pttBehaviour`, `pttState`, `openAccessibility`,
`openOverlay`). `lib/core/device_setup.dart` (Auswertung und Befehle, rein), `lib/ui/pages/cps_device_tools.dart`.
Einstellungen `pttFront`, `pttWake`, `bootStart`. Vorführung: `N8_CPS_PAGE=setup|remote`, `N8_SETUP_DONE=1`,
`N8_REMOTE_IMG=<png>`, `N8_REMOTE_LIVE=1`. Neue Tests `test/device_setup_test.dart` (6).
## [1.45.0] – 2026-12-09

### 📐 Android: echte Displayauflösung entscheidet über die Ansicht · 🛠️ CPS: Gerät nimmt die Verbindung vom Rechner zuverlässig an

**Der Wunsch (Daniel, 09.12.2026):** „Android Auflösung auslesen aus dem System und passendes Layout wählen. CPS: aus dem
Desktop-Client Verbindung annehmen.“

**Displayauflösung aus dem System (Android)**
- Neu `lib/core/display_info.dart` (`DisplayInfo`, `ScreenClass` mini/poc/phone/tablet) und nativ `displayInfo` im
  Systemkanal: echte Pixel ohne abgezogene Leisten (`WindowManager.maximumWindowMetrics` ab Android 11, sonst
  `getRealMetrics`), Dichte, `densityDpi`, `xdpi`/`ydpi`. Gelesen beim Start, im Protokoll („Display: 240 × 320 px · 240 dpi ·
  1,7″ → PoC-Display“).
- Bisher entschied allein die Fenstergröße in **logischen Punkten** (Pixel ÷ Dichte). Billige PoC-Geräte melden oft eine
  unpassende Dichte: 240×320 mit Dichte 1,5 = 160×213 Punkte → fälschlich **Mini-Ansicht**; 160×128 mit Dichte 0,5 =
  320×256 Punkte → **keine** Mini-Ansicht. Jetzt gilt unter Android:
  - bis 176×240 px → **Mini-Ansicht** (Tastenbedienung),
  - bis 480×640 px oder bis 540×960 px unter 3,6″ → **PoC-Ansicht** (kompakte Kopfzeile),
  - kürzere Seite ab 600 dp oder ab 7″ → **Tablet**, sonst **Handy**.
- Der **Informationsgrad** (*Automatisch*) zählt auf PoC-/Mini-Displays die echten Pixel; ein als Mini-Gerät erkanntes
  Modell (YM-258) bekommt die Mini-Ansicht nur, wenn das Display wirklich klein ist. *Immer/Nie* bzw. feste Stufen
  übersteuern wie bisher. Desktop und iOS: unverändert nach Fenstergröße.
- *Darstellung → Oberfläche* zeigt das erkannte Display und die gewählte Ansicht; die CPS am Rechner zeigt es auf der
  Seite *Gerät* (`/cps/info` liefert `display`).
- Vorführung/Prüfung: `N8_DISPLAY=240x320@240` (Pixel, dpi).

**CPS: Verbindung vom Desktop-Client annehmen**
- **Bestätigung am Gerät kommt immer an:** Die Anfrage schaltet das Display ein (Wakelock mit `ACQUIRE_CAUSES_WAKEUP`),
  erscheint über dem Sperrbildschirm (`setShowWhenLocked`/`setTurnScreenOn`, nach 65 s zurückgesetzt) und holt den Client
  nach vorn, wenn er im Hintergrund lief.
- **Softtasten im Dialog:** linke Softtaste = Erlauben, rechte Softtaste/Zurück = Ablehnen; Hinweis steht im Dialog.
  „Ablehnen“ bleibt vorausgewählt, nach 60 s wird abgelehnt.
- **Schreiben bricht nicht mehr ab:** Bisher startete das Übernehmen den Programmier-Dienst sofort neu, wenn sich
  „Programmieren über WLAN erlauben“ änderte – mitten in der Antwort; der Rechner meldete einen Fehler, obwohl alles
  übernommen war. Jetzt startet der Dienst 1,5 s nach der Antwort neu (`restartSoon`), USB-Sitzungen bleiben erhalten
  (nur WLAN-Sitzungen enden, wenn WLAN aus ist). Neues Anmelden am FRN-Server nach geändertem Konto läuft im Hintergrund,
  die Antwort wartet nicht darauf.
- **Port belegt** (z. B. kurz nach einem Neustart der App): Der Dienst versucht es alle 5 s erneut statt aufzugeben.
- **Am Rechner:** Vor jeder USB-Sitzung holt der Client die App am Gerät nach vorn (`am start -n …/.MainActivity`, sonst
  über den Starter) und weckt das Display (`KEYCODE_WAKEUP`); dann wartet er bis zu 25 s auf den Dienst (`waitInfo`) statt
  einmal 5 s. Ältere ADB ohne `forward tcp:0` → fester Port 47811–47819. Geräte im Zustand „unauthorized“/„offline“ werden
  mit verständlicher Meldung abgewiesen.
- **Rückmeldung am Gerät:** „Gerät programmieren: … verbunden (USB/WLAN)“, „Einstellungen vom Rechner übernommen“,
  „Vorheriger Stand wiederhergestellt“, „Verbindung beendet“.

**Tests:** neu `test/display_test.dart` (Displayklassen, Diagonale mit unplausiblen dpi, Mini-/PoC-Wahl nach Pixeln,
Informationsgrad, CPS-Warten auf den Dienst) – jetzt 120 Tests.

**Doku:** Anleitung Kapitel 13 (Echte Displayauflösung, Bilder 13f/13g), 19.1 (Verbinden, Softtasten), Fehlerbehebung;
Screenshots `poc-dichte-*`, `desktop-display-erkannt`, `desktop-cps-geraet`.

## [1.44.0] – 2026-12-09

### 💡 Status-LED des PoC-Funkgeräts – rot senden, grün empfangen, blinken in Bereitschaft

**Der Wunsch (Daniel, 09.12.2026):** LED-Steuerung herausfinden und in den N8 Client einbauen – die Status-LED von
PoC-Funkgeräten wie dem ELINK YM-258 oder Hytera soll zeigen, was der Client gerade tut.

**Was die Recherche ergab:** Android hat **keine offizielle Schnittstelle**, mit der eine normale App die Geräte-LED schaltet
(die System-Schnittstelle `LightsManager` braucht eine Berechtigung, die nur Firmware-Apps bekommen). Die LED wird je nach
Gerät anders angesteuert, und die Hersteller dokumentieren das nicht öffentlich. Der Client probiert deshalb **vier Wege** und
nimmt automatisch den ersten, der am Gerät geht:

1. **LED-Treiber (sysfs)** – schreibt direkt in `/sys/class/leds/<name>/brightness`. Viele einfache PoC-Geräte lassen die
   Dateien für Apps beschreibbar; bei Markenhandys sperrt das meist SELinux. Der Client prüft jede LED mit einem echten
   Schreibversuch, erkennt den Farbkanal am Namen (red/green/blue/white, Hintergrundbeleuchtung, Blitz, Tasten-LEDs
   ausgenommen), skaliert auf `max_brightness`, mischt Gelb aus Rot + Grün und blinkt selbst.
2. **Tasten-/Eingabe-LED** (ab Android 12) – LEDs an Eingabegeräten (`InputDevice.getLightsManager`).
3. **Benachrichtigungs-LED** – über eine stille Benachrichtigung mit Lichtfarbe (ab Android 8 ein Kanal je Farbe, ohne Ton
   und Vibration). Viele Geräte zeigen sie nur bei dunklem Display.
4. **Hersteller-Nachrichten** – Systemnachrichten an die LED-Steuerung der Firmware, als Vorlage mit Platzhaltern
   (`AKTION color={color} on={on} … @paket`). Der Client fragt Android, ob die Firmware auf eine von 18 typischen
   LED-Aktionen hört, und nimmt gefundene automatisch dazu.

**Einstellungen → PTT & Tasten → Status-LED des Geräts:** Ansteuerung (automatisch oder fest ein Weg, aus), *Nur auf
PoC-Funkgeräten* (Standard an – normale Handys bleiben unberührt), **Farbe und Muster je Zustand** mit Vorschau-LED:
Senden (rot, Dauerlicht), Empfang (grün, Dauerlicht), Bereit (grün, kurz aufblitzen alle 3 s), Verbindet (gelb, blinken),
Getrennt/Fehler (rot, aufblitzen). Muster: Dauerlicht, Blinken, schnell blinken, kurz aufblitzen; 7 Farben.
**LED testen**: jede Zeile einzeln (▶), *alle Farben* nacheinander, jeden Weg einzeln; **Diagnose** zeigt alle LEDs des
Treibers mit ✓/✗, den benutzten Weg und die letzte Rückmeldung von Android. Der aktuelle Zustand ist hervorgehoben.

**Gerät programmieren → Bedienung → Status-LED:** dieselben Einstellungen im Codeplug, dazu *Am Gerät prüfen* (welche Wege
gehen), Farben/Wege **direkt am Gerät testen** und **LED-Schnittstellen suchen (USB)**: liest per ADB die Empfänger-Tabelle
der Firmware (`dumpsys package r`) und listet alle Aktionen mit „led“, „light“, „indicator“ im Namen – *übernehmen* trägt
eine Vorlage ein. Dazu die Dateirechte von `/sys/class/leds/*/brightness`.

**Technik:** `lib/core/device_led.dart` (Farben, Muster, Zustand, sysfs-Zuordnung, Vorlagen, ADB-Auswertung – reine Logik,
getestet), `lib/core/led_controller.dart` (schreibt nur bei Änderungen, Test mit Wiederherstellung), `lib/ui/widgets/led_editor.dart`,
Android `ledProbe`/`ledSet` in `MainActivity.kt`, Programmier-Dienst `GET/POST /cps/led`. Die BLE-Tasten-LEDs
(*Status-LEDs* der Bluetooth-Taste) bleiben wie bisher.

**Annahmen – bitte am Gerät prüfen:** Kein Gerät lag zum Test vor. Ob und welcher Weg am YM-258 bzw. Hytera geht, zeigt
*Gerät neu prüfen*. Die 18 Aktionsnamen der Hersteller sind Vermutungen aus üblichen Namensschemata; verlässlich ist erst
die USB-Suche am echten Gerät.

Tests: 115 (neu: `test/device_led_test.dart` mit 8 Tests).

## [1.43.0] – 2026-12-09

### 📡 WLAN einrichten – Zugangsdaten vom Rechner an das PoC-Funkgerät übergeben

**Der Wunsch (Daniel, 09.12.2026):** Der N8 Client soll WLAN-Zugangsdaten an ein PoC-Funkgerät übergeben können
(Provisioning) – für Geräte ohne Touch wie das ELINK YM-258 (Android 8.1, nur 2,4 GHz).

**Neue Seite „WLAN“ unter *Programmieren → Gerät*:** zeigt WLAN an/aus, verbundenes Netz, IP, Signal, Band/Kanal und ob das
Gerät nur 2,4 GHz kann, dazu die gespeicherten Netze (vergessen per ✕). *Netz einrichten:* SSID, Sicherheit (WPA/WPA2, WPA3,
WEP, offen), Kennwort, verstecktes Netz → **Am Gerät verbinden** legt das Netz an, verbindet und wartet bis 25 s auf eine
IP-Adresse. *Netze in Reichweite des Geräts* mit Band, Kanal, Sicherheit und Signal; reine 5-GHz-Netze sind ausgegraut
(„Gerät kann nur 2,4 GHz“), ein Klick trägt das Netz ein. Prüft Eingaben vorher (SSID ≤ 32 Byte, WPA 8–63 Zeichen bzw.
64 Hex, WEP 5/13/10/26). Das WLAN-Kennwort geht **nur über USB**, nie über WLAN.

**Programmier-Dienst:** `GET /cps/wifi[?scan=1]`, `POST /cps/wifi`, `DELETE /cps/wifi?ssid=…` (Ändern nur in USB-Sitzungen).

**Android:** neue Berechtigung `CHANGE_WIFI_STATE`; `WifiSetup.kt` mit `wifiState`, `wifiScan`, `wifiConnect`,
`wifiForget`, `wifiSelect`, `wifiEnable`. Bis Android 9 über `WifiConfiguration` (`addNetwork`/`updateNetwork`/
`enableNetwork`, gleichnamige Netze werden ersetzt), ab Android 10 als WLAN-Vorschlag (`WifiNetworkSuggestion`).

**Mini-Ansicht:** *Menü → WLAN* zeigt das verbundene Netz, schaltet WLAN an/aus, sucht Netze (2,4 GHz zuerst, gespeicherte
vor fremden) und verbindet per OK mit gespeicherten (★) oder offenen Netzen; Netze mit Kennwort (PW) verweisen auf
*Programmieren › WLAN* am PC. Die Seite *Info* zeigt das WLAN.

**Anleitung:** neuer Abschnitt **19.10 WLAN einrichten** und drei Punkte in der Fehlerhilfe.

**Tests:** 7 neue (Band/Kanal, Eingabeprüfung, Zustand, Verbinden mit Warten auf IP, Fehlermeldungen, Suche, WLAN-Menü der
Mini-Ansicht 160×128). Insgesamt 107.

## [1.42.0] – 2026-12-09

### 📶 Updates nur über WLAN oder LAN – nicht über Mobilfunk

**Der Wunsch (Daniel, 09.12.2026):** „Update nur über WLAN oder LAN, nicht Mobil.“ Ein Update ist 40–50 MB groß; auf
PoC-Funkgeräten und Handys mit SIM-Karte soll es nicht das Datenvolumen aufbrauchen.

**Neue Einstellung „Updates nur über WLAN oder LAN laden“** unter *Einstellungen → Update & Version* (**Standard: an**,
auch in *⟲ Standard* und in der CPS „Gerät programmieren“ → *System* eintragbar):
- Über **Mobilfunk**, **Bluetooth-Tethering** und **getaktete Verbindungen** (Handy-Hotspot, im System als „getaktet“
  markiertes WLAN/LAN, UMTS-/LTE-Stick) lädt der Client **kein Update**. Er merkt sich die neue Version, zeigt
  *„Version … verfügbar – wartet auf WLAN oder LAN (gerade Mobilfunk)“* und prüft jede Minute, ob wieder WLAN oder LAN da
  ist – dann lädt und installiert er wie gewohnt in einem ruhigen Moment. Im Protokoll steht, wann gewartet und wann geladen wurde.
- Die stündliche **Suche** nach neuen Versionen läuft weiter (wenige Kilobyte), nur der Download wartet.
- **„Jetzt aktualisieren“** fragt über Mobilfunk nach – mit Paketgröße: *Auf WLAN warten* oder *Trotzdem laden*.
- Neben dem Update-Status zeigt ein Chip die erkannte **Verbindung** (WLAN, LAN, Mobilfunk, getaktet).
- Schalter aus → ein wartendes Update wird sofort geladen.

**Erkennung je Plattform** (`lib/core/net_type.dart`):
- **Android:** `ConnectivityManager`/`NetworkCapabilities` über den Systemkanal (`netInfo`: WLAN, LAN, Mobilfunk,
  Bluetooth, VPN + „getaktet“). Neue Berechtigung `ACCESS_NETWORK_STATE` (normale Berechtigung, keine Rückfrage).
- **Linux:** NetworkManager über D-Bus (`busctl`: `PrimaryConnectionType`, `Metered`).
- **Windows:** Verbindungsprofil und Kostenart (`NetworkCostType` Fixed/Variable = getaktet, WWAN = Mobilfunk) per PowerShell.
- **macOS:** keine Mobilfunk-Erkennung – gilt als WLAN/LAN. Ist die Verbindung nicht erkennbar, wird nie gesperrt, damit
  kein Gerät dauerhaft ohne Updates bleibt. iOS hat kein Selbst-Update.

**Technik:** `ReleaseInfo.sizes` (Paketgröße aus der GitHub-API), `AppController.updateBlockedByNet()`,
`setUpdateWifiOnly()`, Wartezustand `updateWaitsForWlan`. Vorführung/Screenshots: `N8_NET=mobil|hotspot|wlan|lan`.
Tests: 100 (neu `test/net_type_test.dart`).

## [1.41.0] – 2026-12-09

### 🛠️ Gerät programmieren (N8 CPS) – PoC-Geräte am Rechner einrichten wie mit einer Funkgeräte-CPS

**Der Wunsch (Daniel, 09.12.2026):** Eine CPS-Software in Dart, um den N8 Client auf Geräten ohne Touch zu konfigurieren –
auch Systemeinstellungen wie PTT-Zuordnung, Drehknopf (Rotary-Encoder) für den Raum-/Kanalwechsel und Zusatz-Seitentasten mit
Schnellfunktionen. FRN-Daten aus dem Desktop-Client übernehmen oder eigene Profile anlegen. Anleitung, Handbuch und
Screenshots, alle Optionen und das Display erklärt. Auf Daniels Wunsch als Bereich im Desktop-Client statt als eigene App.

**Neuer Reiter „Programmieren“** (Windows, macOS, Linux): Codeplug **vom Gerät lesen → bearbeiten → aufs Gerät schreiben**.
Seiten *Gerät & Verbindung*, *FRN-Konto*, *Server*, *Kanäle*, *Tasten*, *Drehknopf & Kanalwechsel*, *Anzeige*, *System*.
Vor dem Schreiben eine Liste der Unterschiede; das Gerät sichert seinen alten Stand (**Letzten Stand zurückholen**).

**Verbindung:** **USB-Kabel über ADB** (empfohlen, geht ohne WLAN – ideal für die Ersteinrichtung; Geräteliste mit Zustand,
N8 Client wird bei Bedarf auf dem Gerät gestartet, ADB wird im SDK/PATH gesucht, sonst Download-Hinweis und Pfadfeld) oder
**WLAN** (am Gerät erst erlauben). **Jede Sitzung muss am Gerät bestätigt werden** (nativer Dialog, „Ablehnen“
vorausgewählt), über WLAN zusätzlich mit **6-stelliger PIN** (3 Versuche). Das **FRN-Kennwort geht nur über USB**, nie über
WLAN. Sitzungen enden nach 10 min ohne Zugriff. Programmier-Dienst `lib/core/cps_service.dart` (Port 47800, ohne WLAN-Erlaubnis
nur localhost), Gegenstelle `lib/core/cps_client.dart`.

**Profile:** *Als Profil speichern* legt `Name.n8cp` in *Dokumente/N8-CPS* an (Kennwort nur auf Wunsch), *Profile* lädt/löscht
sie und öffnet den Ordner. **Aus diesem Client** übernimmt FRN-Konto, auf Wunsch Kennwort und die Server des Rechners.

**Kanäle wie am Funkgerät:** eigene Kanalliste (Name bis 12 Zeichen, Server + Raum – auch serverübergreifend, Überspringen,
Heimkanal, Reihenfolge, *Räume vom Server holen*). Mini-Ansicht (Statusleiste **CH01**, Seite *Kanäle*, ▲▼-Vorwahl) benutzt
jetzt diese Liste; leer = wie bisher die Räume des Servers.

**Tastenbelegung kurz/lang:** jede Taste (Android-Keycode) bekommt eine Funktion für kurzes und langes Drücken (ab 0,8 s):
PTT, Kanal ±, Kanal 1–16 direkt, Heimkanal, Lauter/Leiser, Ton aus, Status QRV→QRL→QRT, Verbinden/Trennen, Zuletzt gehört,
Seite vor/zurück, Menü, Zurück, **Tastensperre** (🔒 in der Statusleiste), **Taschenlampe**, **App starten**. *Tasten lernen*
zeigt jede gedrückte Taste am Rechner; *Vorschlag fürs Gerät* für YM-258 und Hytera; Gerätebild des YM-258 zum Anklicken.
Neu in Android: `setKeyMap`, Kurz/Lang-Erkennung in `dispatchKeyEvent`, `cpsLearn`, `cpsConfirm`, `torch`.

**Drehknopf:** Keycodes rechts/links oder Scrollrad (`dispatchGenericMotionEvent`), lernbar; ändert **Kanal** oder
**Lautstärke**; Kanalwechsel **sofort**, **nach Pause** (0,3–3 s, Standard 1,2 s – beim Durchdrehen wird nicht jeder Raum
betreten) oder **mit OK**; Umlauf; beim Senden gesperrt. Serverwechsel meldet automatisch beim anderen Server an.

**Weitere Einstellungen per CPS:** Mini-Ansicht, Informationsgrad, Display an, Effekte, Betriebsart, Sendezeitbegrenzung,
Lautstärke, Auto-Verbinden, **Startbildschirm (Home-App)**, Grant-/Roger-Beep, PoC-Modus und PTT-Codes, N8-Kennung,
Gerätename, Programmieren über WLAN.

**Neue Einstellungen:** `channels`, `homeChannel`, `keyMap`, `encoder`, `deviceAlias`, `cpsWlan`. Am Gerät selbst lässt sich *Programmieren
über WLAN erlauben* unter *PTT & Tasten → PoC-Funkgeräte* einschalten (für Geräte ohne USB-Debugging).

**Anleitung:** neues Kapitel **19 Gerät programmieren** mit allen Optionen, Funktionsliste, Verbindungswegen, Profilen,
Fehlerhilfe und dem, was das Display zusätzlich zeigt; 10 neue Anleitungsbilder `19a`–`19j`, 13 Screenshots
`desktop-cps-*`. Kapitel 13.1 verweist auf belegte Tasten.

**Tests:** 8 neue (Codeplug, Übernahme ohne Kennwortverlust, Unterschiede, Kanalwechsel sofort/Pause/OK, Überspringen,
Serverwechsel, Tastensperre, Drehknopf-Lautstärke, `adb devices`, Gerätevorschläge). Insgesamt 95.

## [1.40.0] – 2026-12-09

### 📟 Mini-Ansicht im Funkgerät-Stil – professioneller, informativer, Kanalwechsel wie am Funkgerät

**Der Wunsch (Daniel, 09.12.2026):** Das PoC-Mini-Display professioneller, hübscher, funktioneller und informativer gestalten;
Anleitung, Handbuch und Screenshots dazu, jedes Element der Anzeige und die Software-Optionen erklärt.

**Statusleiste wie am Funkgerät** (oben, 14 Punkte hoch): Empfangsbalken = Zustand der FRN-Verbindung (4 grün verbunden,
2 gelb verbindet, grau getrennt, rot abgelehnt), **Kanalnummer CH01** bzw. während eines Durchgangs **RX** (blau) / **TX**
(magenta), QRL/QRT-Kennung, **Akku** (neu, Android `BatteryManager`; gelb ≤ 30 %, rot ≤ 15 %, grün beim Laden) und Uhr. Die
Leiste färbt sich bei Empfang blau, beim Senden magenta.

**Funk-Seite neu aufgebaut:** gerahmte Anzeige mit Zustandszeile (KANAL 01 · EMPFANG · SENDEN · EINRICHTEN · FRN) und Farbe
je Zustand; rechts Stationszahl bzw. Dauer. Bereit: Kanalname groß, „Bereit · PTT drücken“, zuletzt gehörte Station mit
„vor 2 min“. Empfang: Rufzeichen groß, Name fett, Ort, Pegel. Senden: SENDET, Rufzeichen und **Restzeit bis zur
Sendezeitbegrenzung**, Mikrofonpegel.

**Kanalwechsel wie am Funkgerät:** Räume heißen in der Mini-Ansicht **Kanäle** mit Nummer (01, 02 …). ▲ ▼ auf der Funk-Seite
wählt vor (gelbe Anzeige mit Name und Stationszahl, „Kanal wechseln?“), **OK** übernimmt, **Nein**/Zurück verwirft, nach 6 s
verfällt die Vorwahl. Kein versehentlicher Raumwechsel mehr.

**Softkey-Leiste** unten wie bei Tastentelefonen: links Menü/OK/Wählen, Mitte Seite („Funk 1/5“) bzw. Rückmeldung, rechts
Zurück/Funk/Nein.

**Neue Seite Info:** Rufzeichen, Server, Kanal, Durchgänge und Sprechzeit heute, eigene Sendezeit, Akku, Betriebsart, Version.

**Listen:** Kanalnummern, ▼/▲ in Blau/Magenta, ◉ für den Sprecher, × für stummgeschaltete Stationen, abwechselnd getönte Zeilen,
Auswahlbalken mit Farbkante, Bildlaufleiste rechts, Feldnamen im Konto in fester Spalte.

**Menü:** „Kanal wechseln“; Lautstärke läuft nach 200 % wieder bei 0 % an.

**Anleitung (Kapitel 13.1):** Display mit Nummern ①–⑫ erklärt (neues Bild `13e-mini-display`), alle fünf Seiten, alle Tasten,
alle Menüeinträge und die zugehörigen Einstellungen. Neue Screenshots `mini-ym258-kanal`, `-info`, `-qrl`, `-gross`.

**Tests:** 1 neuer (Kanal-Vorwahl ▲ / OK / Zurück), alle Mini-Tests an die neuen Seiten angepasst. Insgesamt 87.

## [1.39.0] – 2026-12-09

### 📟 Mini-Ansicht 160×128 für das ELINK YM-258 – ohne Touch bedienbar, als Startbildschirm (Home-App) einrichtbar

**Der Wunsch (Daniel, 08.12.2026):** Ein eigenes PoC-Layout für das ELINK YM-258 mit 160×128-Display, das sich als Home-App
einrichten lässt.

**Neue Mini-Ansicht** (`lib/ui/pages/mini_shell.dart`) – eigens für 160×128 quer gebaut, passt ohne Blättern und ohne Überlauf
aufs Display. Vier Seiten statt Menüleiste:
- **Funk:** Kopfzeile mit Verbindungspunkt, Raum, Betriebsart (nur QRL/QRT) und Uhr. Darunter groß der **Sprecher** (Rufzeichen,
  Name · Ort, Pegel, Dauer), beim eigenen Senden magentafarben **SENDET** mit Zeit und Mikrofonpegel, sonst **Bereit** mit dem
  zuletzt Gehörten, **QRL/QRT** gelb mit „PTT gesperrt“, **Getrennt/Verbinde …/Abgelehnt** bzw. **Kein Konto**.
- **Gehört:** letzte Durchgänge mit Richtung (▲ gesendet / ▼ gehört), Dauer und Uhrzeit.
- **Räume:** alle Räume mit Stationszahl, aktueller Raum markiert – **OK wechselt** den Raum.
- **Stationen:** Stationen im Raum mit QTH, der aktuelle Sprecher markiert.
- Fußzeile mit Tastenhinweis bzw. kurzer Rückmeldung („Lautstärke 80 %“, „Raum Technik“) und Seitenpunkten.

**Bedienung nur mit Tasten** (Touch geht zusätzlich, Wischen wechselt die Seite):

| Taste | Wirkung |
|---|---|
| ◀ ▶ | Seite wechseln (Funk · Gehört · Räume · Stationen) |
| ▲ ▼ | Funk: Lautstärke ±10 % · Listen und Menü: Auswahl (die Liste rückt mit, Position „3/7“ oben rechts) |
| OK | Funk: Menü · Räume: Raum wechseln · Menü: ausführen |
| Menü / linker Softkey / # | Menü öffnen oder schließen |
| Zurück / rechter Softkey | Menü schließen bzw. zurück zur Funk-Seite; als normale App auf der Funk-Seite: in den Hintergrund (Verbindung bleibt) |
| 1 – 4 | Seite direkt · ✱ Betriebsart QRV → QRL → QRT · Anruftaste: Verbinden |

Auf Android gibt `MainActivity` die Tasten (Steuerkreuz, OK/Enter, Softkeys, Menü, Zurück, Anruf/Auflegen, Ziffern, ✱, #)
als Ereignis an die Mini-Ansicht weiter, nur solange sie offen ist. Die PTT-Taste wird vorher wie gewohnt als PoC-PTT ausgewertet;
Lautstärketasten bleiben beim System.

**Menü:** Verbinden/Trennen · Raum wechseln · Betriebsart · Lautstärke · Apps (wenn Startbildschirm) · Als Startbildschirm ·
FRN-Konto · Volle Ansicht · Schließen.

**FRN-Konto ohne Touch:** *Menü → FRN-Konto* (ohne Konto direkt mit OK auf der Funk-Seite) listet Rufzeichen, Name, E-Mail,
Passwort, Ort - Locator und Land. OK öffnet das Feld mit der Texteingabe des Geräts (Mehrfachtipp), OK speichert und springt
zum nächsten Feld, Zurück bricht ab. „Fertig › Verbinden“ verbindet sofort.

**Als Startbildschirm (Home-App):**
- Neuer, standardmäßig **abgeschalteter** Alias `HomeAlias` (Kategorie HOME/DEFAULT) – auf normalen Handys ändert sich nichts.
- *Menü → Als Startbildschirm* bzw. *Einstellungen → PTT & Tasten → PoC-Funkgeräte → Als Startbildschirm (Home-App) anbieten*
  schaltet ihn ein und öffnet die Auswahl der Home-App („N8 Client“ und „Immer“ wählen). Ausschalten zieht ihn zurück.
- Ist der Client Startbildschirm, öffnet *Menü → Apps* alle anderen Apps (dazu Android-Einstellungen); die Home-Taste führt
  zurück zur Funk-Seite, Zurück schickt den Client nicht mehr weg.
- Die Activity läuft jetzt mit `launchMode="singleTask"`, damit Home immer dieselbe Instanz öffnet (keine zweite Verbindung).

**Erkennung:** ELINK YM-258 wird am Modell erkannt (`YM-258`, `ym_258`, `YM258`, auch in Gerät/Produkt und bei ODM-Hersteller)
und bekommt ein **ELINK-Profil** (Tastencodes 228/230/301/381, Zello-kompatible PTT-Nachrichten). Die Mini-Ansicht gilt
**automatisch** auf dem YM-258 und auf jedem Display bis etwa 200×280 Punkte (also auch 160×128 bei niedriger Pixeldichte,
128×160 hochkant). *Darstellung → Oberfläche → Mini-Ansicht*: Automatisch / Immer / Nie. In der vollen Ansicht führt der
Menüpunkt „Mini-Ansicht“ bzw. Zurück wieder hinein.

**Tests:** 6 neue (Erkennung YM-258 und Schreibweisen, Mini-Display-Regel, Mini-Ansicht 160×128/128×160/213×171 ohne Überlauf auf
allen Seiten und im Menü, Raumwechsel mit Tasten, Konto ohne Touch). Insgesamt jetzt 86.

**Hinweis:** Das YM-258 selbst lag nicht zum Test vor. Tastencodes und Ansicht sind nach den üblichen Werten solcher Geräte
gebaut; reagiert eine Taste nicht, hilft *Taste anlernen*. Der Client braucht mindestens Android 7.

## [1.38.0] – 2026-12-08

### 📟 PoC-Funkgeräte erkennen, PTT-Schaltfläche ausblenden, Infos nach Displaygröße – Schwerpunkt Hytera

**Der Wunsch (Daniel, 08.12.2026):** PoC-Geräte erkennen und die PTT-Taste auf dem Bildschirm ausblenden, den
Informationsgrad an die Displaygröße anpassen und vor allem Hytera-PoC besser unterstützen.

**Erkennung (Android, beim Start):** Neues Modul `lib/core/poc_device.dart`. Der Client prüft
- den **Hersteller** (Hytera, Inrico, Sonim, Runbo, Caltta, Kirisun, RugGear, BoxChip, Retevis, Anysecu, Siyata …),
- das **Modell** – Hytera-Serien PNC, PDC, PTC, MNC, VM und P50/P60, auch wenn das Gerät einen ODM-Hersteller meldet –
  sowie Modellnamen mit „PoC“/„PTT“,
- ob ein **eingebautes Eingabegerät eine PTT-Taste** hat (bekannte PTT-Tastencodes, externe Tastaturen zählen nicht) oder
  „ptt“/„poc“ im Namen trägt,
- ob ein **PoC-Dienst** installiert ist (z. B. Hytera HyTalk `com.hytera.ocean`, HyTalk Pro).

Das Ergebnis steht mit Begründung in den Einstellungen und im Protokoll („PoC-Funkgerät erkannt: Hytera PNC380 (Hersteller
Hytera, Modell PNC380, PTT-Taste (Code 634))“).

**Manuelle Übersteuerung:** *PTT & Tasten → Tastatur, Medientasten & PoC → PoC-Funkgeräte*: **Automatisch** (Standard),
**Immer PoC** oder **Nie PoC**, dazu der Schalter **PTT-Schaltfläche auf PoC-Geräten ausblenden** (Standard an).

**Auf PoC-Geräten:**
- Die **PTT-Schaltfläche verschwindet** – gesendet wird mit der Gerätetaste. Stattdessen zeigt der Client den Zustand der Taste
  („PTT-Taste bereit“, groß „SENDET 0:14“ in Magenta, „QRL · PTT gesperrt“) mit der Betriebsart-Schaltfläche.
- **Informationsgrad nach Displaygröße** (neues Panel `lib/ui/widgets/poc_panel.dart`): *knapp* bei 240×320 (Funkdisplay,
  Tastenzustand, höchstens zwei letzte Durchgänge), *mittel* ab 320×480 bzw. 480×320 (so viele letzte Durchgänge, wie Platz ist;
  quer rechts neben dem Display), *ausführlich* ab ca. 360×640 (dazu Tageswerte und Stationen im Raum mit QTH). Nichts blättert.
  Fest einstellbar unter *Darstellung → Oberfläche → Informationsgrad kleiner Displays*.
- Auf größeren Ansichten (eigene Anordnung) zeigt die Tasten-Leiste „PTT über Gerätetaste“ mit dem Gerätenamen statt der
  Bluetooth-Taste.
- Glas-Unschärfe automatisch aus (schwache Grafik, Akku).

**Hytera besser unterstützt:**
- **Hytera-Profil**: zusätzliche PTT-Nachrichten (`com.hytera.ptt.down/up`, `com.hytera.action.PTT_DOWN/UP`,
  `com.hytera.intent.action.PTT_DOWN/UP`, `hytera.intent.action.PTT_DOWN/UP`, `android.intent.action.PTT_DOWN/UP`) – auch im
  Hintergrund – und **Tastencodes 634** (seitliche PTT, z. B. P60), 636, 230, 228 im Vordergrund.
- **PTT-Tastencodes nativ**: Die Android-Seite fängt die Codes ab, bevor sie Flutter erreichen (kein doppeltes Auslösen als
  Tastatur-PTT); beim Wechsel in den Hintergrund wird eine gehaltene Taste sauber losgelassen. Auf normalen Handys bleiben
  diese Codes unangetastet.
- **Nachrichten ohne Richtung im Namen** (z. B. `com.meigsmart.meigkeyaccessibility.onkeyevent` mancher Hytera-/Meig-Geräte):
  Richtung und Taste werden aus den Zusatzangaben gelesen (KeyEvent bzw. keycode/action). Unbekannte Formate erscheinen mit
  allen Zusatzangaben als „Zuletzt empfangen“ – so lässt sich ein neues Gerät schnell einrichten.
- **Taste anlernen**: neuer Knopf – PTT am Gerät drücken, der Tastencode landet in *Zusätzliche PTT-Tastencodes*.
- Hinweis zu HyTalk, falls die Hytera-App die Taste exklusiv belegt.

**Weiteres:** Vorführmodus `N8_POC=1` (Hytera PNC380) bzw. `N8_POC=<Modell>` für Screenshots; neue Screenshots
`poc-hytera-*` und `desktop-poc-tasten`, Anleitung Kapitel 13 erweitert. Neue Tests für Erkennung, Profile und
Informationsgrad. Tests: 80.

**Hinweis:** Die Hytera-Nachrichten und -Tastencodes stammen aus öffentlich dokumentierten Geräten (P60: Tastencode 634;
HyTalk: `android.intent.action.PTT_DOWN/UP`). Für einzelne Modelle sind sie unbestätigt – meldet ein Gerät etwas anderes,
zeigt der Client es unter „Zuletzt empfangen“ an, und *Taste anlernen* übernimmt den Code.

## [1.37.0] – 2026-12-07

### 📱 Android: Verbindung hält bei ausgeschaltetem Display

**Das Problem (Daniel, 07.12.2026):** Auf Android riss die FRN-Verbindung ab, sobald das Display ausging. Im Protokoll
standen danach „Verbindung zu …:10024: Zeitüberschreitung“, direkt dahinter „Absturz: SocketException: Software caused
connection abort (errno 103)“, beim Wiederverbinden „Mikrofon neu geöffnet (Start der Aufnahme fehlgeschlagen)“ und mehrfach
„Keine Sendefreigabe vom Server (Raum belegt oder stumm geschaltet)“.

**Die Ursache:** Der Vordergrunddienst („N8 Client verbunden“), der CPU und WLAN wach hält, wurde mit der Option
`stopWithTask` gestartet. Das Plugin *flutter_foreground_task* 11 setzt diese Option nicht nur beim Wegwischen der App um,
sondern beendet den Dienst, **sobald keine Activity mehr im Vordergrund ist** – also bei jedem Display-aus und jedem
App-Wechsel. Ohne Dienst fiel der Wake-Lock weg, Android fror die App ein, der FRN-Server trennte die stumme Verbindung. Erst
beim Einschalten des Displays lief die App weiter, stellte die Zeitüberschreitung fest und verband neu. Auch das Mikrofon darf
ab Android 14 ohne Dienst im Hintergrund nicht starten.

**Jetzt:**
- **Der Dienst bleibt an**, wenn das Display ausgeht oder eine andere App geöffnet wird. Wegwischen der App beendet ihn
  weiterhin (über `android:stopWithTask` im Manifest).
- **Wächter:** Alle 15 s prüft der Client, ob der Dienst wirklich läuft, und startet ihn sonst neu („Hintergrunddienst wurde
  von Android beendet – wird neu gestartet“). Beim Zurückholen der App wird er ebenfalls geprüft (dann auch mit Mikrofon).
- **Einfrieren erkennen:** Hält Android die App trotzdem an (z. B. Hersteller-Energiesparen), steht das klar im Protokoll
  („Android hat den N8 Client 290 s angehalten …“), und die Verbindung wird sofort neu aufgebaut –
  „Zeitüberschreitung (App war … s von Android angehalten)“ statt einer allgemeinen Zeitüberschreitung.
- **Kein „Absturz“ mehr für Netzfehler:** Schreibfehler einer bereits toten Verbindung (errno 103 u. ä.) werden abgefangen und
  höchstens als Hinweis „Netzwerk: … – Verbindung wird neu aufgebaut“ protokolliert, nicht als Absturzbericht.
- **Sendefreigabe mit Grund:** Statt immer „Raum belegt oder stumm geschaltet“ nennt der Client jetzt, was zutrifft:
  „Raum belegt – DL2XYZ spricht“, „diese Station ist im Raum stumm geschaltet“, „Server antwortet seit … s nicht
  (Verbindung gestört)“, „App war … s angehalten“ oder „keine Freigabe innerhalb 3 s“.
- Neue Tests (Freigabe-Gründe, Fehlertexte, Dienst-Option, Netzfehler im Absturzprotokoll). Tests: 74.

**Tipp:** Bei manchen Herstellern (Samsung, Xiaomi, Huawei …) zusätzlich in den App-Einstellungen *Akku → Nicht
eingeschränkt* wählen. Der Prüfbericht unter *System* zeigt, ob Akku-Optimierung oder Hintergrund-Beschränkung aktiv sind.

## [1.36.0] – 2026-12-06

### 📡 Lange Durchgänge brechen nicht mehr nach 30 Sekunden ab

**Das Problem (Daniel, 06.12.2026):** Nutzer konnten nur rund 30 Sekunden am Stück senden. Danach trennte der Client die
Verbindung, baute sie neu auf – und der Durchgang war weg.

**Die Ursache:** Der FRN-Server schickt dem Sprecher während seines eigenen Durchgangs **nichts** – auch keine Antwort auf die
Abfrage „P“. Der Client hielt eine Verbindung aber für tot, wenn 30 s lang kein einziges Byte vom Server kam
(„Zeitüberschreitung“), und verband neu. Dazu fragte er während des Sendens weiter jede Sekunde mit „P“ nach; diese Abfragen
blieben unbeantwortet und verfälschten danach die Antwortzeit in der Statistik.

**Jetzt (wie SvxLink/QsoFrn):**
- **Eigene Sprache zählt als Lebenszeichen.** Tot ist eine Verbindung erst, wenn 30 s lang weder vom Server etwas kam noch
  eigene Sprache hinausging. Durchgänge dürfen so lang sein, wie die *Sendezeitbegrenzung* (PTT & Tasten, Standard 180 s)
  erlaubt – oder unbegrenzt, wenn sie aus ist.
- **Keine Abfragen während des Sendens.** Nach dem Durchgang (RX0) fragt der Client sofort wieder ab; die Antwortzeit wird
  nicht mehr durch unbeantwortete Abfragen verfälscht.
- Eine wirklich tote Verbindung (Server antwortet gar nicht mehr) wird wie bisher nach 30 s erkannt und neu aufgebaut.
- Gilt für alle Sendequellen: Bildschirm-PTT, Tasten, Bluetooth, PoC, Gateway und VOX.
- Zwei neue Tests (langer Durchgang gegen einen schweigenden Server, tote Verbindung ohne Durchgang). Tests: 70.

## [1.35.0] – 2026-12-04

### 👑 Rollen-Abzeichen passen zum Raum

**Das Problem (Daniel, 04.12.2026):** Die Abzeichen an den Stationen passten nicht zu dem, was im Raum gesetzt ist. Ein
entzogener Admin trug weiter sein 🛡️, ein neu ernannter keins, Owner und Raum-Owner sahen gleich aus.

**Die Ursachen:**
- Die **eigene Rolle** kam nur aus der FRN-Anmeldung (`AL=`). Wurde einem während der Sitzung Admin gegeben oder entzogen,
  zeigte der Client bis zur nächsten Anmeldung den alten Stand.
- Die **Rollen der anderen** kamen nur vom N8-Portal – und das kannte bis 2.76 ebenfalls nur die `AL` der Anmeldung plus eine
  Vermutung nach jedem `AA`/`DA`, auch wenn der FRN-Server den Befehl abgelehnt hatte. Nach einem Neustart des Portals fehlten
  die Rollen ganz.
- Die **Admin-Liste, die der FRN-Server selbst schickt** (Pakettyp 6, für Admins und Owner), wurde für die Abzeichen gar nicht
  benutzt – und Listen eines früheren Raums blieben nach einem Raumwechsel stehen.

**Jetzt:**
- Die **Admin-Liste des FRN-Servers ist die Wahrheit**: der Client nimmt sie, wenn er sie bekommt; das N8-Portal (ab 2.77)
  liest dieselbe Liste aus `AdminListNN.xml`. Gilt die jüngere der beiden Quellen. Stationen werden über ihre Kennung **oder ihr
  Rufzeichen** erkannt – auch nach einer neuen Anmeldung mit neuer Kennung.
- **Server-Owner** und **Raum-Owner** aus der Anmeldung bzw. vom Portal (das sie aus `server.properties` liest), die höchste
  Rolle gewinnt.
- **Eigene Abzeichen je Rolle**, gleich im Client, im N8-Portal und im DMR-Dashboard: 👑 gelb = Server-Owner, ⭐ orange =
  Raum-Owner, 🛡️ blau = Admin. Wartet eine Vergabe noch auf den Server, ist das Abzeichen **blass mit Sanduhr** („wartet auf
  Bestätigung des Servers“).
- Listen gehören zur Anmeldung: beim Verbinden und Raumwechsel werden alte Listen verworfen.
- Die Bestätigung einer Admin-Vergabe zählt nur noch echte Quellen (Liste des Servers, bestätigte Portal-Rolle) – die
  Vermutung des Portals direkt nach dem Befehl nicht mehr.

### 🛡️ Verwalten überarbeitet
- Oben **„Du bist Admin / Raum-Owner / Server-Owner“** mit dem passenden Abzeichen statt nur *Zugang ADMIN*; am Handy unter den
  Reitern statt daneben.
- **Stationen:** Server-Owner und Raum-Owner sind als *„nicht moderierbar“* gekennzeichnet und haben keine Knöpfe mehr, die der
  Server ohnehin ablehnt (der Server-Owner darf Raum-Owner weiter moderieren). Stumm, Aufheben und Sperren melden sich jetzt
  sofort unten mit *„… gesendet“* bzw. einer klaren Warnung ohne Verbindung.
- **Admins:** *„Admins dieses Raums (Liste des FRN-Servers)“* mit 🛡️, *„im Raum“* bzw. *„Ich“*, wenn die Station gerade da ist.
  **Entfernen** fragt vorher nach und läuft – ist die Station im Raum – über dieselbe Bestätigung wie an der Station
  (*„Wartet …“*). Am Handy steht der Knopf unter dem Namen.
- Geprüft in Desktop 1440×900, Tablet 1024×768, Handy 412×892 und quer, PoC 240×320 / 320×480 / 480×320 – alle Reiter ohne
  Überlauf.

Technik: `resolveRole()` in `lib/frn/n8hello.dart` (reine Funktion), `AppController.roleOf/rolePending/inAdminList/ownRole/
moderate/removeAdminEntry`, `FrnClient.listsAt`, `StationExtra.pending` (Portal 2.77 liefert `pending`). Neue Tests:
`test/role_resolve_test.dart` (68 Tests).

## [1.34.0] – 2026-12-03

### 🛡️ Admin vergeben: sofortige Rückmeldung statt „nichts passiert“

**Das Problem (Video von Daniel, 03.12.2026):** Als Admin unter 🛡️ *Verwalten* bei POCSYS auf **Admin** getippt, mit
„Ja, ausführen“ bestätigt – und nichts tat sich. Kein Abzeichen, der Knopf blieb „Admin“ statt „Admin entziehen“. Dasselbe im
Stations-Fenster mit **„Zum Admin machen“**.

**Die Ursache:** Der FRN-Server ändert nach einer Admin-Vergabe (`AA`) die Stationsliste nicht – die neue Rolle teilt er der
Station erst bei ihrer nächsten Anmeldung mit. Sichtbar wird sie vorher nur über das N8-Portal, das den Befehl im Server-Log
liest. Der Client fragte das Portal aber nur **einmal pro Minute** ab und zeigte bis dahin **gar nichts** an. Ob der Server
den Befehl angenommen hatte, war nicht zu erkennen.

**Jetzt:**
- Nach „Ja, ausführen“ erscheint sofort unten der Hinweis *„Admin-Rechte für POCSYS gesendet – warte auf Bestätigung …“*.
- Der Knopf an der Station zeigt **„Admin wartet …“** (bzw. **„Entzug wartet …“**), im Stations-Fenster *„Wartet auf
  Bestätigung …“* – kein zweites Antippen ins Leere.
- Der Client fragt die Rollen beim N8-Portal nach 2 s und danach **alle 3 s** neu ab, solange eine Vergabe offen ist (statt
  einmal pro Minute). Kommt beim Server-Owner die Admin-Liste des Servers, zählt auch die als Bestätigung.
- Bestätigt: *„POCSYS ist jetzt Admin.“* – das 🛡️ erscheint, der Knopf wird zu **„Admin entziehen“**.
- **Nach 15 s ohne Bestätigung** eine rote Meldung mit dem Grund: der FRN-Server hat den Befehl nicht angenommen (manche
  Server lassen nur den Server-Owner Admins ernennen) oder das N8-Portal ist nicht erreichbar. Steht auch im
  Ereignisprotokoll; Einzelheiten im N8-Portal unter `/api/admin/moderation`.
- Ohne Verbindung, ohne Kennung der Station oder ohne passenden Zugang gibt es ebenfalls sofort eine klare Meldung statt eines
  still verworfenen Befehls.
- Gleiches für **„Admin entziehen“** (`DA`).

Technik: `AppController.requestAdmin()` mit `adminPending` (Zeitfenster 15 s), Snackbars über `scaffoldMessengerKey`,
Portal-Abfragen gegen Überschneidung abgesichert. Neue Tests: `test/admin_confirm_test.dart` (63 Tests).

## [1.33.0] – 2026-12-03

### 🧭 Startmenü-Verknüpfung mit Icon repariert sich selbst

**Das Problem:** Fehlte der Startmenü-Eintrag (z. B. nach einer Aufräumaktion der Arbeitsumgebung, einem verschobenen
Programmordner, einem Benutzerwechsel oder einer Installation aus dem entpackten Ordner ohne `install.sh`), tauchte der N8 Client
weder im Menü noch mit Icon in Dock und Taskleiste auf. Unter Linux reicht schon ein `Exec`/`TryExec`, das ins Leere zeigt –
dann blendet GNOME bzw. KDE den Eintrag still aus. Bisher richtete nur der Installer bzw. das Selbst-Update das Menü ein.

**Jetzt prüft der Client bei jedem Start** (ein paar Sekunden nach dem Start, im Hintergrund) und legt fehlende Teile neu an:
- **Linux (GNOME, KDE Plasma, XFCE, Cinnamon, MATE …):** Menü-Eintrag `de.dien8schicht.n8_client.desktop` vorhanden
  (Benutzer oder systemweit), Programm aus `Exec`/`TryExec` startbar, **Icon-Set vollständig** (PNG 16, 32, 48, 64, 128,
  256, 512 px). Repariert wird über `install.sh --integrate` aus dem Programmordner (Starter, Menü, komplettes Icon-Set mit
  HiDPI, SVG und symbolischem Icon, AppStream, Menü- und Icon-Caches inkl. `kbuildsycoca` für KDE). Fehlt das Skript, legt der
  Client Eintrag und Icons selbst an – die PNG-Icons 16–512 px sind dafür jetzt ins Programm eingebaut.
- **Der Starter `n8-client`** prüft das ebenfalls vor jedem Start und richtet Menü und Icon neu ein, falls sie fehlen.
  Neu: `n8-client --menue` richtet nur Startmenü-Eintrag und Icon-Set neu ein.
- **Windows:** Verknüpfung „N8 Client“ im Startmenü (für den Benutzer oder alle Benutzer) mit Icon aus `n8_client.exe`. Fehlt
  sie oder zeigt sie ins Leere, wird sie neu angelegt; eine vorhandene **Desktop-Verknüpfung**, die ins Leere zeigt, wird mit
  repariert. Neue Desktop-Verknüpfungen legt der Client nicht ungefragt an.
- **macOS:** Hinweis, wenn die App nicht unter *Programme* liegt und deshalb im Launchpad fehlt (das Update registriert das
  Icon wie bisher bei Finder, Dock und Launchpad neu).
- **Paketinstallationen** (deb, rpm, Arch/AUR, Flatpak, Snap, winget, Store …) bleiben unangetastet – dort gehört das Menü der
  Paketverwaltung.

**Einstellungen → System → Update & Version:** neuer Schalter **„Startmenü-Verknüpfung mit Icon reparieren“** (Standard: an)
mit dem Ergebnis der letzten Prüfung. Abschalten gilt unter Linux auch für den Starter. **Berechtigungen:** die Zeile
*Startmenü & Icon* gibt es jetzt unter Linux, Windows und macOS, mit Knopf **Reparieren**. Jede Reparatur steht im Protokoll.

**Tests:** Exec-Zeilen mit Leerzeichen/Anführungszeichen, `.desktop`-Vorlage, fehlender/kaputter Eintrag, unvollständiges
Icon-Set, Windows-Verknüpfungen (60 Tests). Praxistest Linux: Eintrag und Icons gelöscht → Client bzw. Starter richten alle
21 Icon-Dateien und den Menü-Eintrag neu ein; mit `menue-aus` bleibt der Starter still.

## [1.32.0] – 2026-12-03

### 🛡️ Admin vergeben und entziehen geht wieder für Raum-Owner und Admins

**Der Fehler:** Seit dem Moderations-Fix funktionieren Stumm und Sperren, aber *Admin vergeben* und *Admin entziehen* ging für
Admins nicht. Der Client gab die Knöpfe seit 1.23.0 nur mit Zugang `OWNER` frei, weil das veröffentlichte FRN-Protokoll
`AA`/`DA` als „Server Owner only“ beschreibt. Wer als Raum-Owner (`NETOWNER`) oder Admin angemeldet ist, sah die Knöpfe
ausgegraut bzw. in der Admin-Liste kein *Entfernen*.

**Die Lösung:**
- *Admin* vergeben (`AA`) und entziehen (`DA`) ist für **OWNER, NETOWNER und ADMIN** frei – der FRN-Server entscheidet. Lehnt er
  ab oder trennt er, steht das wie bei allen Moderationsbefehlen genau im Ereignisprotokoll.
- **Neu: „Admin entziehen“ direkt an der Station.** Ist eine Station schon Admin (🛡️-Rolle aus dem N8-Portal), wird ihr Knopf
  *Admin* unter 🛡️ Verwalten und im Stations-Fenster zu *Admin entziehen* – vorher ging das nur über die Liste *Admins*, die
  der Server nicht immer mit Kennung schickt.
- Befehle wie seit 1.30.0 mit Kennung in `<IP>` und `<ID>`: `AA:<IP>…</IP><ID>…</ID>`, `DA:<IP>…</IP><ID>…</ID>`.
- **N8-Portal 2.75:** zeigt die neue Rolle sofort, auch wenn ein Raum-Owner oder Admin sie vergibt (bisher nur beim Owner).

**Tests:** Admin vergeben/entziehen mit Zugang NETOWNER, ADMIN und OWNER; mit Zugang OK nicht (54 Tests).

## [1.31.0] – 2026-12-03

### 🛠️ Client startet nach dem Update wieder – richtige Architektur, atomares Update, selbstheilender Starter

**Der Fehler**
- Nach dem automatischen Update auf 1.30.0 startete der Client unter Linux nicht mehr. Im Terminal stand z. B. unter fish:
  *„exec: Failed to execute process '…/.local/bin/n8-client' the file could not be run by the operating system. Maybe the
  interpreter directive (#! line) is broken?“* – unter bash *„cannot execute binary file: Exec format error“*.
- **Ursache:** Clients bis 1.29 kannten noch keine Prozessor-Architekturen und nahmen beim Selbst-Update einfach das *erste*
  Linux- bzw. Windows-Paket im Release. Seit 1.30.0 gibt es ARM64-Pakete – und die stehen alphabetisch vor den x64-Paketen.
  So installierte das Update auf normalen PCs das **ARM64-Programm**, das dort nicht läuft. Unter Windows (x64) gilt dasselbe
  für `windows-arm64.zip`. Clients ab 1.30.0 wählen bereits richtig.

**Was jetzt anders ist**
- **Neue Namen für die ARM64-Pakete:** `N8-Client-1.31.0-arm64-linux.tgz` und `N8-Client-1.31.0-arm64-win.zip`. Diese Namen
  passen nicht mehr in das Suchmuster alter Clients – ein x64-Client bis 1.29 findet wieder sein x64-Paket und aktualisiert sich
  sauber auf 1.31.0. Die x64-Pakete und alle DEB/RPM/Arch-Pakete heißen wie bisher.
- **Architekturprüfung vor dem Ersetzen:** Das Selbst-Update liest nach dem Entpacken den Kopf der Programmdatei (ELF unter
  Linux, PE unter Windows) und verwirft ein Paket, das auf diesem Rechner nicht laufen kann – bevor irgendetwas ersetzt wird
  (*„Paket ist für arm64, dieser Rechner ist x64 – Update verworfen“*). Windows auf ARM64 darf weiter x64 nehmen (Emulation).
- **Atomares Update unter Linux:** Die neue Version wird komplett neben der alten aufgebaut (`<Ordner>.neu`), Rechte werden
  gesetzt, Programmdatei, `lib`, `data` und Architektur geprüft – erst dann werden die Ordner per Umbenennen getauscht. Schlägt
  etwas fehl, bleibt die alte Version unangetastet. Die bisherige Version bleibt als `<Ordner>.vorher` liegen (z. B.
  `~/.local/share/n8-client.vorher`).
- **Selbstheilender Starter:** `~/.local/bin/n8-client` (bzw. `/usr/local/bin/n8-client`) ist jetzt ein kleines Startskript
  statt eines Links. Vor jedem Start prüft es Programmdatei und Architektur. Ist die Installation kaputt, holt es zuerst die
  vorherige Version zurück; gibt es keine, lädt es das passende Paket aus dem neuesten Release (Prüfsumme SHA-256 von GitHub,
  Architektur), installiert es neu und startet. Meldungen erscheinen im Terminal und als Desktop-Benachrichtigung.
  `n8-client --reparieren` erzwingt die Neuinstallation. Der Startmenü-Eintrag startet ebenfalls über den Starter.
- Der Build prüft jetzt, dass die Programmdatei im Linux-Paket zur Architektur im Paketnamen passt.

**Schon betroffen? So reparierst du die Installation (Linux x64)**
```
cd /tmp && curl -LO https://github.com/dhartmann1979/N8-Client/releases/latest/download/N8-Client-1.31.0-linux-x64.tar.gz \
  && tar xzf N8-Client-1.31.0-linux-x64.tar.gz && ./n8-client/install.sh
```
Die Einstellungen bleiben erhalten. Unter Windows (x64): `N8-Client-1.31.0-windows-x64.zip` laden und über den bisherigen
Programmordner entpacken.

**Technik**
- `lib/core/binary_arch.dart` (neu): Architektur aus ELF-/PE-Kopf, `archRunsOn()`.
- `SelfUpdater.checkPackage()` nach dem Entpacken und vor dem Installieren; Linux-Arbeitsskript mit Austausch per `mv` und
  Rückfall auf die alte Version, Kopien unter `.neu`/`.vorher`.
- `packaging/linux/n8-client-start.sh` (neu), `install.sh` legt ihn atomar an (`N8_DEST`/`N8_BIN` für die Reparatur),
  `--uninstall` entfernt auch `.vorher`.
- `ReleaseInfo.assetForPlatform()` erkennt die neuen und die alten ARM64-Namen (`.tgz`, `-win.zip`).
- Workflow: neue Paketnamen, Architektur-Probe, PKGBUILD (`source_aarch64`) auf `…-arm64-linux.tgz`.
- Tests: Paketwahl alter und neuer Clients, ELF/PE-Erkennung (jetzt 50 Tests).

## [1.30.0] – 2026-12-03

### 🍓 N8 Client für ARM64: Raspberry Pi 4/5, Snapdragon- und andere ARM-Notebooks

**Was neu ist**
- Linux und Windows gibt es jetzt auch für **ARM64** – gebaut nativ auf den ARM-Runnern von GitHub:

  | Paket | Für |
  |---|---|
  | `n8-client_1.30.0-1_arm64.deb` | Raspberry Pi OS (64 Bit), Debian 12+, Ubuntu 22.04+ auf ARM64 |
  | `n8-client-1.30.0-1.aarch64.rpm` | Fedora, openSUSE auf ARM64 |
  | `n8-client-1.30.0-1-aarch64.pkg.tar.zst` | Arch Linux ARM, Manjaro ARM |
  | `N8-Client-1.30.0-linux-arm64.tar.gz` | alle anderen ARM64-Distributionen (`./install.sh`) |
  | `N8-Client-1.30.0-windows-arm64.zip` | Windows 11 auf ARM (Snapdragon, Surface Pro X …) |

- Die **N8-Paketquelle** führt die ARM64-Pakete mit: apt, dnf und pacman wählen die passende Architektur selbst – die Befehle zum
  Einbinden bleiben gleich. Anleitung: **[N8-Software → N8-Client](https://www.auf-der-nachtschicht.de/software/client)**.
- Das **PKGBUILD** (`n8-client-bin`) baut jetzt für `x86_64` und `aarch64` (je eigenes Archiv und eigene Prüfsumme).
- **Selbst-Update je Architektur:** Der Client lädt beim Update das Paket seiner eigenen Architektur (`linux-arm64.tar.gz` bzw.
  `windows-arm64.zip`). Ein ARM64-Linux nimmt nie das x64-Paket; Windows auf ARM nimmt bei älteren Releases ohne ARM64-Paket das
  x64-Paket (läuft in der Emulation).
- macOS war schon universell (Intel und Apple Silicon), die Android-APK enthält ARM64 und ARMv7.
- 32-Bit-Systeme (armhf, i386) gibt es nicht – Flutter baut Desktop-Programme nur für 64 Bit.

**Technik**
- Workflow: Linux-Job als Matrix `ubuntu-22.04` (x64) und `ubuntu-22.04-arm` (arm64), Windows-Job `windows-latest` und
  `windows-11-arm`. Flutter kommt auf den ARM-Runnern aus dem Git-Repository (lädt das ARM64-Dart-SDK selbst).
- Sprachaufnahme auf Linux ARM64: `flutter_recorder` liefert Ogg/Opus/SpeexDSP nur fertig für x86_64. Der ARM64-Build bindet
  deshalb die Bibliotheken der Distribution ein (`linux_use_system_xiph`) und legt `libogg`, `libopus` und `libspeexdsp` mit ins
  Paket – der Client läuft so auch ohne nachinstallierte Audio-Bibliotheken.
- Windows ARM64: Ogg/Opus/SpeexDSP kommen aus vcpkg (`arm64-windows`, `windows_use_system_xiph`) und liegen als DLL neben
  `n8_client.exe`; `pffft.c` aus flutter_recorder bekommt im Build `#include <malloc.h>`, weil MSVC auf ARM64 `_alloca` sonst
  nicht kennt.
- `packaging/linux/build-packages.sh` nimmt die Architektur als 4. Wert (`amd64`/`arm64`, sonst `uname -m`), `packaging/nfpm.yaml`
  hat `arch: ${N8_ARCH}`; das PKGBUILD schreibt `packaging/arch/pkgbuild.sh` im Release-Job aus beiden Archiven.
- Neuer Test `test/updater_arch_test.dart` (Paketwahl je Architektur, kein x64-Paket für ARM64-Linux).

## [1.29.0] – 2026-12-03

### 🛡️ Stummschalten, Sperren, Aufheben, Entsperren und Admin-Vergabe funktionieren wieder

**Der Fehler:** Beim Stummschalten oder Sperren wurde der eigene Client kurz getrennt und verband sich neu, an der Ziel-Station
änderte sich nichts. Das Log des FRN-Servers (Java, Version 2022001) zeigte den Grund:
`main loop, Exception msg='Cannot invoke "String.equalsIgnoreCase(String)" because "clientId" is null'`.
Der Client schickte seit 1.23.0 `MC:<ID>…</ID>` – so steht es im veröffentlichten Protokoll (freeradionetwork.eu, 2.2.1).
Der Server liest die Ziel-Station aber aus dem Feld **`<IP>`**; fehlt es, stürzt seine Verarbeitung ab und er wirft den
Absender hinaus.

**Die Lösung:**
- `MC`/`UM` (stumm/aufheben), `BC`/`UC` (sperren/entsperren) und `AA`/`DA` (Admin vergeben/entziehen) tragen die Client-ID aus
  der Stationsliste jetzt in **`<IP>…</IP>`** und zusätzlich in `<ID>…</ID>`; `MC` und `BC` haben wie beim Original-Client einen
  Kommentar `<CMNT></CMNT>`. Beispiel: `MC:<IP>~bf8d~</IP><ID>~bf8d~</ID><CMNT></CMNT>`.
- Ohne Kennung (leeres Feld) oder ohne Verbindung geht kein Befehl hinaus, sondern eine Warnung ins Protokoll; Leerzeichen um
  die Kennung werden entfernt.
- **Pakettyp 11:** Der Server 2022001 schickt nach jedem Anmelden ein Paket vom Typ 11 (`1\r\n\r\n`, Senderechte-Modus). Bisher
  meldete der Client dafür „unbekannter Pakettyp 11 – Datenstrom neu synchronisiert“; jetzt liest er es als Liste wie Typ 10.

**Diagnose im Ereignisprotokoll:** Jeder Moderationsbefehl steht wörtlich darin („FRN-Befehl gesendet: MC:<IP>…“ mit Zugang).
Endet die Verbindung bis 10 s danach, steht dort, **dass der Server nach genau diesem Befehl getrennt hat**, und welche Pakete
bis dahin kamen; Verwaltungslisten nach einem Befehl werden mit Inhalt protokolliert. Das N8-Portal 2.74 zeigt unter
`/api/admin/moderation` die Zeilen des Server-Logs zu jedem Befehl.

**Tests:** Ein Test-Server, der sich wie der Java-Server verhält (ohne `<IP>` → Trennung), bleibt mit allen vier Befehlen
verbunden; Befehle im genauen Format; Trennung nach einem Befehl wird gemeldet; Typ 11 ist kein Protokollfehler (43 Tests).

## [1.28.0] – 2026-12-03

### 📦 Paket-Installationen auf allen Plattformen erkennen – dann updatet der System-Paketmanager

**Anlass:** Wird der N8-Client über eine Paketquelle installiert, darf die eingebaute Update-Funktion nichts mehr austauschen –
sonst gehören die Dateien nicht mehr zum Paket, und das nächste System-Update überschreibt sie wieder. 1.27.0 erkannte das nur
für die eigenen DEB-, RPM- und Arch-Pakete über die Kennzeichen-Datei. Jetzt erkennt der Client **jede gängige Paketquelle auf
allen fünf Plattformen** und überlässt die Updates dem System-Paketmanager.

**Was erkannt wird**

| Plattform | Paketquellen | Update über |
|---|---|---|
| Linux | DEB (apt/dpkg), RPM (dnf, zypper), Arch (pacman), **AUR** (`n8-client-bin` und selbst gebaute Pakete), Flatpak, Snap, Nix, Homebrew | `sudo apt update && sudo apt upgrade`, `sudo dnf upgrade --refresh n8-client`, `sudo pacman -Syu`, `yay -Syu`/`paru -Syu`, `flatpak update`, `sudo snap refresh` … |
| macOS | Homebrew (Cask), MacPorts, Mac App Store | `brew update && brew upgrade`, `sudo port upgrade outdated`, App Store |
| Windows | Microsoft Store, winget, Chocolatey, Scoop | Store, `winget upgrade --all`, `choco upgrade all`, `scoop update *` |
| Android | Google Play, F-Droid (auch Droid-ify, Neo Store), Galaxy Store, Amazon Appstore, Huawei AppGallery, Aurora Store, Obtainium | die jeweilige App |
| iOS | App Store / TestFlight | App Store |

**Wie erkannt wird** – mehrstufig, das Erste, was zutrifft, gilt:
1. **Laufzeitumgebung:** Flatpak (`/.flatpak-info`, `FLATPAK_ID`), Snap (`SNAP_NAME`).
2. **Kennzeichen-Datei** `.n8-paket` neben dem Programm (macOS: `Contents/Resources/.n8-paket`), Inhalt = Paketart. Die
   N8-Pakete bringen sie mit; das AUR-PKGBUILD schreibt jetzt `aur` statt `arch`, damit der richtige Update-Befehl (yay/paru)
   erscheint – `pacman -Syu` aktualisiert AUR-Pakete nicht.
3. **Installationspfad:** `/nix/store`, `/snap`, Linuxbrew, Homebrew-Caskroom, MacPorts, `WindowsApps` (Store/MSIX),
   `WinGet\Packages`, `chocolatey\lib`, `scoop\apps`; dazu der Kaufbeleg des Mac App Store.
4. **Paketdatenbank (Linux):** Gehört die Programmdatei einem Paket (`dpkg-query -S`, `rpm -qf`, `pacman -Qqo`)? Damit
   werden auch Pakete ohne Kennzeichen erkannt – etwa ältere oder von anderen gebaute Pakete. Ob ein pacman-Paket aus dem
   AUR stammt, verrät `pacman -Qqm`. Jede Abfrage hat höchstens 4 Sekunden; Installationen im eigenen Benutzerordner werden
   gar nicht erst nachgeschlagen.
5. **Android:** Die installierende App (`getInstallSourceInfo`). Eine von Hand installierte APK und das eigene Selbst-Update
   zählen nicht als Paketquelle – solche Installationen aktualisieren sich weiter selbst.

**Was sich in der App ändert**
- **Update & Version:** Der Schalter *„Updates automatisch laden und installieren“* ist bei Paket-Installationen gesperrt und
  sagt, warum. Ein blauer Hinweis nennt die Paketquelle, woran sie erkannt wurde (z. B. *„DEB-Paket (Paketdatenbank: n8-client)“*)
  und den Befehl für das Update von Hand. Der Knopf *Herunterladen* entfällt.
- Die stündliche Suche bleibt: Gibt es eine neue Version, steht oben z. B. *„Version 1.29.0 verfügbar – Update über apt: sudo
  apt update && sudo apt upgrade“*, und in der Statusleiste erscheint *Update*.
- **Doppelt abgesichert:** Auch Laden und Installieren selbst verweigern bei Paket-Installationen den Dienst – kein Weg in der
  App kann Dateien des Paketmanagers überschreiben.
- **Berechtigungen:** Unter Linux und Windows gilt der Programmordner bei Paket-Installationen als in Ordnung (er gehört der
  Paketverwaltung bzw. dem Store) und nennt die Quelle.
- Im Protokoll steht beim Start z. B. *„Installiert über Flatpak (Laufzeitumgebung: …) – Selbst-Update aus, Updates über Flatpak“*.

**Für Paketbetreuer:** Wer den Client für Flatpak, Snap, Homebrew, winget, Chocolatey, Scoop oder eine Distribution paketiert,
legt am besten `.n8-paket` mit der Paketart neben die Programmdatei – Details im README unter *Für Paketbetreuer*.

**Technik**
- Neu: `lib/core/install_source.dart` (Erkennung, Anzeige, Update-Befehle). `SelfUpdater.source` / `detectSource()` ersetzen
  das bisherige reine Kennzeichen unter Linux; Android-Kanal `installSource` in `MainActivity.kt`.
- Zum Ausprobieren: `N8_PAKET=<Paketart>[:<erkannt über>[:<Zusatz>]]`, z. B. `N8_PAKET=deb ./n8_client`.
- Tests: `test/package_marker_test.dart` deckt Kennzeichen, Pfade, Flatpak/Snap, Android-Installer und Anzeige ab (40 Tests).
- Neue Screenshots `desktop-update-paket.png` und `handy-update-paket.png`; Anleitung Kapitel 10 ergänzt.

## [1.27.0] – 2026-12-03

### 📦 Linux-Pakete DEB, RPM und Arch · Paketquelle der N8schicht

**Was neu ist**
- Für Linux gibt es den N8-Client jetzt zusätzlich als **fertiges Paket**:

  | Paket | Für | Installieren |
  |---|---|---|
  | `n8-client_1.27.0-1_amd64.deb` | Debian 12+, Ubuntu 22.04+, Linux Mint 21+ | `sudo apt install ./n8-client_1.27.0-1_amd64.deb` |
  | `n8-client-1.27.0-1.x86_64.rpm` | Fedora, openSUSE, RHEL-Abkömmlinge | `sudo dnf install ./n8-client-1.27.0-1.x86_64.rpm` |
  | `n8-client-1.27.0-1-x86_64.pkg.tar.zst` | Arch, CachyOS, Manjaro, EndeavourOS | `sudo pacman -U n8-client-1.27.0-1-x86_64.pkg.tar.zst` |
  | `N8-Client-1.27.0-PKGBUILD` | Arch mit `makepkg` (Paket `n8-client-bin`) | `makepkg -si` |
  | `N8-Client-…-linux-x64.tar.gz` | alle anderen (Slackware, Void, Gentoo …) | wie bisher `./install.sh` |

- **Paketquelle der N8schicht:** Die Pakete liegen zusätzlich in einer signierten Paketquelle auf GitHub
  (`https://dhartmann1979.github.io/adn-frn-server`) für **apt, dnf/zypper und pacman**. Einmal eingebunden, kommen neue Versionen mit den normalen
  System-Updates (`sudo apt upgrade`, `sudo dnf upgrade`, `sudo pacman -Syu`). Die Anleitung je Distribution steht im Portal unter
  **[N8-Software → N8-Client](https://www.auf-der-nachtschicht.de/software/client)**.
- Die Pakete installieren nach `/opt/n8-client`, legen `/usr/bin/n8-client` an, dazu Startmenü-Eintrag, das **komplette Icon-Set
  für GNOME und KDE** (hicolor, 16–512 px, HiDPI, SVG, symbolisch), die AppStream-Beschreibung und die **udev-Regel für
  CM108/CM119-Soundkarten** (PTT über GPIO ohne Root). Menü- und Icon-Caches werden nach Installation und Entfernen aufgefrischt.
- Abhängigkeiten zieht der Paketmanager selbst: GTK 3, ALSA und libsecret (unter Ubuntu 24.04 auch die neuen `t64`-Bibliotheken).

**Selbst-Update bei Paket-Installationen**
- Ist der Client über ein Paket installiert (Merkmal `/opt/n8-client/.n8-paket`), tauscht er seine Dateien **nicht mehr selbst** aus –
  das würde der Paketmanager beim nächsten Update überschreiben. Stattdessen zeigt er an, dass eine neue Version da ist, und nennt den
  passenden Befehl (z. B. *„Update über apt: sudo apt update && sudo apt upgrade“*).
- **Einstellungen → Allgemein** zeigt bei Paket-Installationen einen Hinweis, über welchen Paketmanager die Updates laufen.
- **System → Berechtigungen** meldet den Programmordner bei Paket-Installationen als in Ordnung (er gehört root, das ist richtig so).
- Installationen aus dem tar.gz, unter Windows, macOS und Android aktualisieren sich weiter wie bisher selbst.

**Technik**
- Gebaut werden die Pakete mit [nFPM](https://nfpm.goreleaser.com/) 2.43 aus demselben Flutter-Bundle wie das tar.gz
  (`packaging/nfpm.yaml`, `packaging/linux/build-packages.sh`). Der Linux-Build läuft jetzt auf **Ubuntu 22.04** (glibc 2.35),
  damit Pakete und tar.gz auch auf Debian 12, Ubuntu 22.04 und Mint 21 starten.
- Die Release-Seite listet DEB, RPM, Arch-Paket, PKGBUILD und tar.gz mit Link auf die Anleitung im Portal.
- Neuer Test `test/package_marker_test.dart` (Merkmal-Datei und Update-Befehl je Paketmanager).

## [1.26.0] – 2026-12-02

### 🔒 Kommunikation zwischen N8-Client und N8-Portal nur noch verschlüsselt

**Anlass:** Die Kommunikation zwischen den N8-Systemen soll verschlüsselt sein. Geprüft wurden alle Wege, auf denen der
N8-Client mit einem N8-System spricht:

| Weg | bisher | jetzt |
|---|---|---|
| **N8-Kennung** (`/api/n8/hello`: Rufzeichen, **Login-ID**, Raum, Version) | zuerst HTTPS, bei Fehler **http://server** und **http://server:8080** im Klartext; Umleitungen auch auf `http://` | **nur HTTPS** mit geprüftem Zertifikat, keine Umleitung auf Klartext |
| **Raumübersicht** (`/api/live`) | HTTPS, sonst HTTP | **nur HTTPS**, keine Umleitung auf Klartext |
| Updates (GitHub), Profilbilder (FreeRadioID.net) | HTTPS | unverändert HTTPS |
| Portal ↔ Portal (Master/Backup, N8-Feed) | HTTPS **plus** Ende-zu-Ende-Verschlüsselung mit gemeinsamem Schlüssel | unverändert |
| **FRN** (Anmeldung, Sprache, Chat) | Klartext-TCP, vom FRN-Protokoll vorgegeben | unverändert – sonst könnte sich der Client an keinem FRN-Server mehr anmelden |

Die Login-ID in der N8-Kennung ist für das Portal der Beweis, dass die Meldung wirklich von dieser Station kommt. Im Klartext
hätte sie jeder im selben Netz (offenes WLAN, Router unterwegs) mitlesen und sich damit als diese Station ausgeben können.

**Im Einzelnen**

- **Nur HTTPS:** Der Client sucht das Portal nur noch unter `https://<Portal-Adresse>` und `https://<FRN-Server>`. Die Rückfälle
  auf `http://<server>` und `http://<server>:8080` (seit 1.23.1) sind weg.
- **Eingetragene `http://`-Adressen werden hochgestuft:** `http://portal.example.org` → `https://portal.example.org`;
  die Klartext-Ports 80 und 8080 fallen dabei weg, ein anderer Port (z. B. `:8443`) bleibt.
- **Kein Herabstufen:** Leitet ein Server auf eine `http://`-Adresse um, bricht der Client ab (`nur HTTPS erlaubt`) und
  versucht die nächste Adresse. Umleitungen zwischen HTTPS-Adressen (andere Domain) funktionieren weiter.
- **Zertifikat wird geprüft** wie im Browser (gültig, passender Name, vertrauenswürdige Stelle, mindestens TLS 1.2). Der
  Client kennt keine Ausnahme dafür. Ein festes Zertifikat („Pinning“) gibt es bewusst nicht: Let's Encrypt erneuert
  Zertifikat und Schlüssel alle paar Wochen – ein Pin würde die Erkennung bei jeder Erneuerung brechen.
- **Status in den Einstellungen** zeigt jetzt *🔒 Erkannt über https://… (verschlüsselt)*. Neu: *Das Portal nimmt die Meldung
  nur verschlüsselt an* (Antwort 426 – kommt vor, wenn vor dem Portal ein falsch eingerichteter Proxy sitzt).
- **Gegenstück im Portal (adn-frn-server 2.72.0):** Das Portal nimmt `/api/n8/hello` nur noch über HTTPS an. Über HTTP
  antwortet es mit **426 „HTTPS required“**, glaubt nichts und speichert nichts; die Ablehnung steht für Admins unter
  `/api/admin/n8hello` und im Ereignisprotokoll.
- Hilfetexte in **Konto & Server → Profile & Server** und Anleitung Abschnitt „N8-Kennung“ angepasst.
- Tests: Adressen nur HTTPS (inkl. Hochstufen), Umleitung auf Klartext wird abgelehnt, Raumübersicht nur HTTPS, Antwort 426.

**Hinweis für Betreiber:** Läuft ein Portal ohne HTTPS (nur `http://IP:8080`), wird der N8-Client dort nicht mehr erkannt –
bitte unter *Einstellungen → HTTPS* des Portals Let's Encrypt einschalten. Die FRN-Verbindung selbst ist davon nicht betroffen.
## [1.25.0] – 2026-12-02

### 🔒 Sicherheit verbessert

- **Erkennung im N8-Portal:** Die Meldung beim Portal (`/api/n8/hello`) folgt keiner Umleitung mehr von `https://` auf
  unverschlüsseltes `http://` – was verschlüsselt beginnt, bleibt verschlüsselt. Die nächste Portal-Adresse wird wie bisher versucht.
- Test in `test/n8hello_test.dart`; Anleitung (Abschnitt Portal-Erkennung) ergänzt.

## [1.24.0] – 2026-11-30

### ⚖️ Impressum und Datenschutzerklärung in der App (N8 Legal – gleiche Angaben wie in allen N8schicht-Systemen)

- Unter **Einstellungen → System → Über** gibt es neben *Projekt auf GitHub* und *Lizenzen* die Knöpfe **Impressum** und **Datenschutz**.
  Beide öffnen ein Fenster im N8-Design.
- **Impressum**: Angaben nach § 5 DDG und § 18 Abs. 2 MStV – **Dennis Prohl · info(at)auf-der-nachtschicht.de** (Die N8schicht) –,
  Hinweis, dass für die verbundenen Server deren Betreiber verantwortlich ist (N8-Systeme zeigen dessen Angaben unter `/impressum` und
  `/datenschutz`), und zur Verbraucherschlichtung.
- **Datenschutzerklärung** für die App: alles bleibt **auf dem Gerät**, keine Werbung, kein Tracking, keine Analyse; welche Daten beim
  Verbinden an den FRN-Server gehen; lokaler Zwischenspeicher (verschlüsselbar); **Profilbilder von FreeRadioID.net**; Erkennung im
  **N8-Portal**; **FRN-Passwort anfordern** (System Manager); **Updates über GitHub**; Mikrofon/Bluetooth; Rechte nach Art. 15–21 und 77 DSGVO.
- Die Texte stehen in `lib/core/legal.dart` (gleicher Baustein wie im N8-WalkiTalki und in N8DMR).
- Vorführmodus: `N8_LEGAL=impressum|datenschutz` öffnet das Fenster gleich (für `tool/screenshots.sh`); neue Bilder
  `docs/screenshots/desktop-impressum.png` und `desktop-datenschutz.png`; Anleitung Abschnitt 10 ergänzt; `IMPRESSUM.md` im Repository.

## [1.23.2] – 2026-11-30

### 🔌 Keine Probe-Verbindungen mehr zum FRN-Server

**Anlass:** Im Journal des Java-FRN-Servers stand etwa jede Minute
`WARN - Client behaviour not FRN protocol compliant (no input)! The connection to the client will be terminated.`,
und das N8-Portal hat den FRN-Server mehrmals als „nimmt keine Verbindungen an“ neu gestartet (27.11. 01:18, 29.11. 15:28
und 17:00). Verdacht: der N8-Client.

**Ergebnis der Prüfung**
- Die eigentliche FRN-Verbindung des Clients ist in Ordnung: Gleich nach dem Verbindungsaufbau geht die Anmeldung (`CT:…`)
  hinaus, danach jede Sekunde ein `P`. Neuaufbau mit wachsender Wartezeit (3 → 60 s). Das ist jetzt auch durch einen Test
  abgesichert (jetzt 30 Tests).
- Die minütlichen „no input“-Meldungen und die Neustarts kamen vom **Keep-Alive des Portals** (behoben in
  **adn-frn-server / N8-Portal 2.47.2**, siehe dort).
- Ein kleiner Beitrag kam doch vom Client: Der **Prüfbericht** (*Einstellungen → Berechtigungen & Prüfbericht*, läuft beim Start,
  bei jeder Rückkehr in die App unter Android/iOS und nach „Korrigieren“) hat zur Netzwerkprüfung eine Verbindung zum FRN-Port
  geöffnet und sofort wieder geschlossen – das ergab jedes Mal ein „no input“ im Server-Protokoll.

**Neu in 1.23.2**
- Ist der Client mit dem FRN-Server verbunden, zeigt der Prüfbericht unter *Netzwerk* „verbunden mit Server:Port, Antwortzeit …“
  und baut **keine** zusätzliche Probe-Verbindung mehr auf. Nur ohne bestehende Verbindung wird wie bisher geprüft, ob der Server
  erreichbar ist.
- Test: Jede Verbindung – auch nach einem Hinauswurf durch den Server – sendet innerhalb einer Sekunde die Anmeldung.

## [1.23.1] – 2026-11-29

### 🌙 N8-Kennung kommt an – und man sieht, ob sie angekommen ist

**Der Fehler:** Nach 1.22.0/1.23.0 war weder im Portal noch in der App zu sehen, wer den N8-Client nutzt. Zwei Ursachen:

- **Client:** Die Meldung an `/api/n8/hello` ging nur an `https://<server>` und `http://<server>` und folgte **keiner Umleitung**
  (bei POST tut das die HTTP-Bibliothek nicht von selbst). Leitete der Server um (Port 80 → HTTPS, andere Domain) oder lief das
  Portal unter einem anderen Port, gab der Client still auf – bis zur nächsten Anmeldung. Kam die Station nach 30 Sekunden
  nicht in der Liste des Portals an, gab er ebenfalls auf.
- **Portal (adn-frn-server bis 2.47.0):** Die IP-Adresse einer Anmeldung wurde falsch zugeordnet (siehe Portal 2.47.1); das Portal
  lehnte die Meldung dann als „andere Adresse“ ab.

**Neu in 1.23.1**
- Meldung folgt Umleitungen (301/302/303/307/308, POST bleibt POST) und probiert der Reihe nach: eingetragene Portal-Adresse,
  `https://<verbundener Server>`, `https://<Server aus dem Profil>`, dann `http://…` und `http://…:8080` (Vorgabe des Portals ohne HTTPS).
  Die Adresse, die geantwortet hat, wird gemerkt.
- **Status unter „Am Server als N8-Client erkennbar sein“** (*Konto & Server → Profile & Server*): *Erkannt über … · N Stationen*,
  *Kein N8-Portal erreichbar*, *Das Portal findet diese Station nicht* (mit Rufzeichen, ID und Raum) oder *andere Adresse* – mit Uhrzeit.
- Neues Feld **N8-Portal-Adresse** (leer = automatisch) für Portale unter einer anderen Adresse als der FRN-Server; in *⟲ Standard* enthalten.
- Kein Aufgeben mehr: Findet das Portal die Station nicht, versucht der Client es jede Minute erneut; ist kein Portal erreichbar
  oder lehnt es ab, alle fünf Minuten. Jeder Fehlschlag steht mit Grund im Protokoll.
- **🛡️ Verwalten → Stationen im Raum** zeigt jetzt ebenfalls Rolle (👑/🛡️) und N8-Abzeichen.
- Tests für Adressreihenfolge, Umleitungen und Ausweichen (29 → 31 Tests).
- Gegenstück: **adn-frn-server / N8-Portal 2.47.1**.

## [1.23.0] – 2026-11-29

### 🛡️ Admin-Rechte, Sperren und Zugangsliste funktionieren jetzt wirklich

**Der Fehler:** Stumm schalten, Sperren, Admin-Rechte vergeben und das Aufheben/Entfernen in den Listen kamen beim FRN-Server
nicht an. Der Client schickte die Befehle mit der Kennung im Feld `<IP>…</IP>` (dazu ein Feld `<CMNT>`), der Server sucht die
Station laut [FRN-Protokoll](https://freeradionetwork.eu/frnprotocol.htm) (Abschnitt 2.2.1) aber über `<ID>…</ID>` – die Kennung,
die auch in der Stationsliste steht. Die Befehle wurden deshalb still verworfen.

**Behoben – alle Befehle im Protokollformat:**
- `MC`/`UM` (stumm/aufheben), `BC`/`UC` (sperren/entsperren), `AA`/`DA` (Admin vergeben/entziehen) mit `<ID>` der Station.
  Die Listen *Stumm*, *Gesperrt* und *Admins* nehmen beim Aufheben/Entfernen ebenfalls die `<ID>` (ersatzweise `<IP>`).
- **Zugangsliste:** `AT:<EA>…</EA><NI>-1</NI>` – `-1` heißt „aktueller Raum“. Bisher ging die Position des Raums in der
  Raumliste mit, die nicht dem Raum-Index des Servers entsprechen muss.

**Neu in „Verwalten → Zugangsliste“:**
- **Senderecht geben / Nur hören** je Eintrag oder für eine eingegebene Adresse (`ETX`/`RTX`).
- **Zugangskontrolle an/aus** (`ENA:1`/`ENA:0`): nur Eingetragene dürfen in den Raum.
- **Senderechte-Kontrolle an/aus** (`TXR:1`/`TXR:0`): nur Stationen mit Senderecht dürfen senden.
- Einträge zeigen Rufzeichen und darunter die E-Mail-Adresse; auf dem Handy brechen die Knöpfe sauber um.

**Admin-Rechte nur als Server-Owner:** Das FRN-Protokoll erlaubt `AA`/`DA` nur dem Owner des Servers. Mit Zugang `ADMIN` oder
`NETOWNER` ist der Knopf **Admin** deshalb ausgegraut (Tooltip erklärt warum), im Stations-Fenster fehlt *Zum Admin machen*, und
in der Liste *Admins* steht ein Hinweis statt eines wirkungslosen *Entfernen*.

**Rolle sofort sichtbar:** Mit dem N8-Portal ab **adn-frn-server 2.47.0** erscheint das 🛡️-Abzeichen eines frisch ernannten Admins
sofort in Stationsliste und Stations-Fenster (über `/api/n8/hello`) – vorher erst nach dessen Neuanmeldung.

**Protokoll (System → Protokoll):** Jeder Befehl wird mit Rufzeichen, ID und Befehlskürzel festgehalten, z. B.
*„Admin-Rechte an DL2XYZ gesendet (AA, ID c3)“* – so lässt sich nachvollziehen, was an den Server ging.

**Doku & Bilder:** Anleitung Kapitel 9 (Zugangsliste mit Bild `09b-zugangsliste.webp`), README (Protokollformat), neue Screenshots
`desktop-zugangsliste.png`, `handy-zugangsliste.png`, aktualisiert `desktop-verwalten.png`, `handy-verwalten.png` (als Owner).
Vorführmodus: `N8_ACCESS=OWNER` und `N8_ADMIN_TAB=access` für Screenshots.

**Tests:** Alle Moderations- und Zugangsbefehle werden im Protokollformat geprüft (27 Tests).

## [1.22.0] – 2026-11-29

### 👑 Wer ist Owner, wer Admin – und wer nutzt den N8-Client?

**Stationsliste**: Vor dem Rufzeichen steht jetzt die **Rolle** – gelbes Abzeichen für **Owner** (Besitzer des Servers) und
**Raum-Owner**, blaues Schild für **Admin**. Hinter dem Rufzeichen zeigt das **N8-Abzeichen**, wer ebenfalls den N8-Client
nutzt (Tooltip mit Version). Die eigene Station zeigt beides auch ohne Portal.

**Stations-Fenster** (Station antippen): Chips mit Rolle und **„N8-Client 1.22.0 · Android“** – bei Crosslink/Gateway auch die
Betriebsart, z. B. *N8-Client 1.22.0 · Linux · Gateway*.

**Wie der Client sich zu erkennen gibt – ohne die FRN-Kompatibilität zu brechen**

- Die FRN-Anmeldung (`CT:<VX>2014003</VX>…`) bleibt **unverändert**; jeder FRN-Server nimmt den Client weiter wie bisher an.
  Eine eigene Kennung im Feld `VX`, im Typ `CL` oder in der Beschreibung hätte ältere Server bzw. die Anzeige bei allen
  anderen Clients verändert – darum ein eigener Weg.
- Nach dem Verbinden meldet sich der Client beim **N8-Portal desselben Servers**: `POST https://<server>/api/n8/hello`
  (Header `X-N8: 1`) mit Rufzeichen, der **Kennung aus der Anmeldung** (`<ID>`), Raum, Name, App-Version, System
  (Windows, macOS, Linux, Android, iOS) und Betriebsart (Client, Crosslink, Gateway). HTTPS zuerst, sonst HTTP.
- Das Portal glaubt das nur, wenn **genau diese Station mit dieser Kennung gerade in diesem Raum** angemeldet ist und die
  Anfrage von der Adresse der FRN-Verbindung kommt. Als Antwort liefert es **Rolle und N8-Kennung aller Stationen im
  Raum** – auch wenn das Dashboard nicht öffentlich ist.
- Danach einmal pro Minute auffrischen, bei neuen Stationen im Raum nach 4 Sekunden. Kennt der Server die Anmeldung noch
  nicht, versucht der Client es bis zu sechsmal im Abstand von 5 Sekunden. Server ohne Portal (oder mit älterem Portal)
  werden bis zur nächsten Anmeldung nicht mehr gefragt – dann fehlen nur die Abzeichen.
- Die Rollen kommen vom Server: die eigene aus dem Feld `AL` der Anmeldung (`OWNER`, `NETOWNER`, `ADMIN`), die der anderen
  aus der Antwort des Portals, das sie aus dem Protokoll des Java-FRN-Servers liest.

**Einstellung**: *Konto & Server → Profile & Server* → **Am Server als N8-Client erkennbar sein** (Standard **an**, gehört zu
„⟲ Standard“ des Blocks). Aus: keine Meldung beim Portal, keine Rollen der anderen Stationen.

**Server-Seite**: adn-frn-server / N8-Portal **2.46.0** – Endpunkt `/api/n8/hello`, Rolle und N8-Abzeichen in der
Live-Stationsliste, im Stations-Fenster und im Stationsverzeichnis.

**Technik & Tests**: neu `lib/frn/n8hello.dart` (Meldung, Auswertung der Antwort, Rollen), `AppController.roleOf` /
`n8VersionOf`, Abzeichen `RoleBadge` / `N8Badge` in `lib/ui/pages/live_panels.dart`, neue Einstellung `n8Hello`.
3 neue Tests in `test/n8hello_test.dart` – jetzt 27 Tests. Vorführmodus: `N8_STATION=<Rufzeichen>` öffnet das
Stations-Fenster (Screenshots). Neue Screenshots `desktop-station.png`, `handy-station.png`, Anleitung *Rollen und N8-Kennung*.

## [1.21.0] – 2026-11-29

### 🧹 Cache (SQLite) räumt sich selbst auf, bleibt klein und schnell – Verschlüsselung optional

**Automatische Wartung** – beim Start und danach alle 6 Stunden im Hintergrund (nicht während eines eigenen Durchgangs):

- **Aufräumen**: Durchgänge, Chat und gehörte Stationen älter als die eingestellte Aufbewahrung (Standard 90 Tage) werden
  gelöscht – bisher nur beim Start. Neu: je Unterhaltung höchstens **2000 Nachrichten** (angezeigt werden die letzten 300),
  Avatare ohne eigenes Bild nach 2 Tagen (es wird ohnehin neu gefragt), Avatare mit Bild nach 30 Tagen.
  Ist *Chat-Verlauf speichern* aus, wird schon gespeicherter Verlauf gelöscht; ist *Stammdaten von FreeRadioID.net* aus,
  auch die FreeRadioID-Liste.
- **Verkleinern**: Die Datenbank läuft jetzt mit `auto_vacuum = INCREMENTAL`. Freier Platz (z. B. nach dem täglichen
  Neuladen der FreeRadioID-Liste) geht bei jeder Wartung per `incremental_vacuum` an das System zurück. Einmal pro Woche
  wird die Datei komplett neu geschrieben (`VACUUM`, entfragmentiert), wenn mindestens 10 % ungenutzt sind, spätestens
  nach 30 Tagen. Ältere Caches werden beim ersten Start einmalig umgestellt.
- **Optimieren**: neue Indizes für das Aufräumen (`chat(time)`, `stations(last_seen)`, `avatars(fetched)`),
  `PRAGMA optimize` beim Öffnen, bei jeder Wartung und beim Beenden (aktuelle Statistik für den Abfrageplaner),
  `ANALYZE` nach der Umstellung.
- **WAL bleibt klein**: `wal_checkpoint(TRUNCATE)` nach jeder Wartung, `journal_size_limit` 4 MB; dazu `temp_store = MEMORY`
  und `busy_timeout`. Aufräumen läuft in einer Transaktion.
- **Robust**: Beim Öffnen prüft `quick_check` die Datei. Ist sie beschädigt, wird sie als `n8-cache.sqlite.broken` zur
  Seite gelegt und neu angelegt – es ist nur ein Cache, auf dem Server bleibt alles erhalten. Der Hinweis steht im Log und
  unter *Daten & Cache*.
- **Schema-Version** (`PRAGMA user_version = 2`) für künftige Umstellungen.

**System → Daten & Cache**:

- Neuer Block **Wartung**: was automatisch passiert, wann zuletzt gewartet wurde (entfernte Einträge, frei gewordener
  Platz, ob neu geschrieben), ungenutzter Platz in der Datei und der Knopf **„Jetzt aufräumen & optimieren“**
  (mit vollständigem VACUUM, Meldung vorher → nachher).
- Neuer Block **Verschlüsselung (optional)** – Schalter **„Cache verschlüsseln“**, **Standard: aus**. Eingeschaltet führt ein
  **Assistent in drei Schritten** durch: ① was passiert, ② **Salz** – zufällig erzeugt (32 Byte, empfohlen, „neu würfeln“)
  oder ein eigenes mit mindestens 16 Zeichen, ③ verschlüsseln. Der vorhandene Cache bleibt erhalten.
  - Verschlüsselt wird mit **SQLite3 Multiple Ciphers** (ChaCha20-Poly1305), das jetzt statt der reinen SQLite-Bibliothek
    eingebaut ist. Unverschlüsselte Dateien liest und schreibt sie wie bisher – für alle, die nichts einschalten,
    ändert sich nichts.
  - Der Schlüssel liegt im **Schlüsselbund des Systems** (Android Keystore, iOS/macOS Keychain, Windows Credential
    Manager), unter Linux in einer nur für den eigenen Benutzer lesbaren Datei (`0600`) im Datenordner.
  - Ausschalten über denselben Schalter (mit Rückfrage) entschlüsselt den Cache und löscht den Schlüssel.
  - Passt der Schlüssel nicht mehr (z. B. Schlüsselbund zurückgesetzt), wird der Cache neu angelegt.
- Hilfetexte zu *Aufheben* und *Chat-Verlauf speichern* erklären das Aufräumen.

**Technik & Tests**: `lib/core/cache_db.dart` (Wartung, Umstellung, Verschlüsselung), neu `lib/core/cache_key.dart`
(Schlüssel), `pubspec.yaml` (`hooks: user_defines: sqlite3: source: sqlite3mc`). 5 neue Tests in
`test/cache_db_test.dart` (neuer Cache, Umstellung alter Caches, Aufräumen, Verkleinern, Verschlüsselung ein/aus/falscher
Schlüssel) – jetzt 24 Tests. Keine neuen Einstellungen in `settings.json`; „⟲ Standard“ lässt die Verschlüsselung
bewusst unverändert.

**Doku**: Anleitung (Abschnitt 16) und README, neue Screenshots `desktop-cache-crypt` und `handy-cache`,
aktualisiertes `desktop-cache`.

## [1.20.4] – 2026-11-29

### 🗣️ VOX auch im Client-Betrieb – Senden per Stimme (Standard: aus)

- **Neuer Abschnitt „VOX (Senden per Stimme)“** unter *Einstellungen → PTT & Tasten*, direkt unter *Sendetaste*. Schalter
  **„VOX verwenden“** – **Standard: aus**.
- Eingeschaltet sendet der Client, sobald am Mikrofon gesprochen wird, und beendet den Durchgang nach der Haltezeit.
  Einstellbar: **Schwelle** (Standard −35 dBFS, gemessen am ungeregelten Mikrofonpegel vor Verstärkung und AGC),
  **Ansprechzeit** (120 ms) und **Haltezeit** (1,5 s). Live: Mikrofon-Pegel und die Anzeigen *VOX bereit*,
  *Stimme erkannt*, *Sendet per VOX*.
- **Statusleiste**: „VOX ein“, „VOX Stimme“ bzw. „VOX sendet“, solange die VOX eingeschaltet ist.
- **Schutz**:
  - Löst nicht aus, während jemand anderes spricht und 0,8 s danach – der Lautsprecher kann die VOX so nicht selbst triggern.
  - In QRL/QRT wird nicht gesendet (ohne ständige Wiederholversuche), die **Sendezeitbegrenzung** gilt auch für VOX.
  - Schnelltest und Mikrofontest haben Vorrang; die VOX ruht, solange sie laufen.
  - Nur in der Betriebsart **Client** und nur, solange verbunden – getrennt wird das Mikrofon nicht abgehört.
    Wechsel der Betriebsart, Trennen oder Ausschalten beendet einen laufenden VOX-Durchgang sofort.
  - Die PTT-Taste (Bildschirm, Tastatur, Bluetooth) funktioniert weiter wie gewohnt.
- Gateway und Crosslink behalten ihre eigene VOX unter *Gateway* (v1.20.2).
- **⟲ Standard** im neuen Abschnitt setzt die VOX auf aus und die Werkswerte zurück; auch über *Seite auf Standard*.
- Suche in den Einstellungen findet den Abschnitt über „VOX“, „Sprachsteuerung“, „Stimme“ oder „freihand“.
- **Doku**: Anleitung (Abschnitt 7) und README mit neuem Bild, neue Screenshots `desktop-vox` und `handy-vox`.

## [1.20.3] – 2026-11-29

### ⟲ Zurücksetzen auf Standard – in jedem Abschnitt und auf jeder Seite

- **Knopf „⟲ Standard“** rechts im Kopf jedes Einstellungs-Abschnitts (am Handy nur das Symbol): setzt genau diesen
  Abschnitt auf die Werkseinstellung zurück. Beispiele:
  - **Audio → Wiedergabe**: Lautstärke Empfang 100 %, Freigabeton an, Roger-Piep aus.
  - **Audio → Mikrofon**: Verstärkung 0 dB, automatische Pegelregelung an, Rauschsperre aus (−50 dB), robuster Aufnahmemodus aus.
  - **Audio → Bluetooth-Audio**: Verbindung nur beim Sprechen, Haltezeit.
  - **PTT & Tasten**: Sendetaste (Halten, Sendezeitbegrenzung), Bluetooth-Taste (Verhalten), Status-LEDs, Tastatur & PoC.
  - **Gateway**: Interface, **VOX** (aus, −38 dBFS, 80 ms, 1,2 s), Zeiten & Schutz.
  - **Darstellung**: Stilvorlagen, Funk-Ansicht (Anordnung, Abstand), Farbprofil & Schrift, Inhalt des Funkgeräts, Oberfläche.
  - **Konto & Server**: Verbindungsoptionen (automatisch verbinden, Backup-Server, Raumzahlen), System Manager.
- **„Seite auf Standard“** oben rechts auf jeder Einstellungsseite (am Handy ⟲ in der Titelleiste) setzt die ganze Seite
  zurück – auch Seiten ohne Abschnitte: **Betriebsart**, **Update & Version**, **Daten & Cache**, **Hintergrundbetrieb**.
- **Mit Rückfrage**, und alles gilt **sofort**: Lautstärke und Mikrofon im Audio, Funkgerät-Design und Farben in der
  Anzeige, das Gateway-Interface wird neu geöffnet, LEDs, PoC-Tasten, Hintergrunddienst und Ruhezustand werden neu gesetzt.
  Eingabefelder und Regler zeigen die Standardwerte direkt. Jede Rücksetzung steht im Protokoll.
- **Bleibt immer erhalten**: FRN-Konto und Passwort, Server-Profile, angelernte Bluetooth-Tasten und -Mikrofone, gekoppelte
  Headsets, gespeicherte eigene Anordnungen.
- Neuer Test: Zurücksetzen ändert nur den gewählten Bereich, Konto und Passwort bleiben; jeder Schlüssel existiert.
- **Doku**: Anleitung (Aufbau der Einstellungen) mit Bild, README, neuer Screenshot „Zurücksetzen“.

## [1.20.2] – 2026-11-29

### 🎚️ Gateway: VOX ein- und abschaltbar (Standard: aus)

- **Neuer Schalter „VOX verwenden“** in *Einstellungen → Gateway → VOX*. **Standard: aus** – auch für bestehende
  Installationen. Wer bisher mit VOX gearbeitet hat, schaltet sie dort einmal wieder ein.
- Die VOX wirkt wie bisher nur, wenn **keine Squelch-Leitung** gewählt ist (Interface *Ohne Steuerleitung* oder Squelch
  „keine“ bei COM-Port bzw. CM108). Ist eine Leitung gewählt, steuert immer die Leitung.
- **VOX aus und keine Squelch-Leitung**: Ton aus FRN geht weiterhin zum Funkgerät, nach FRN wird aber **nichts gesendet** –
  ein Hinweis in der VOX-Karte sagt das. Der Client hört die Soundkarte dann **nicht dauerhaft ab** (Mikrofon nur beim
  eigenen Senden offen).
- Schwelle, Ansprechzeit und Haltezeit erscheinen nur bei eingeschalteter VOX; die Kopfzeile der Karte zeigt
  „Aus“, „Aktiv“ oder „Eingeschaltet – wirkt erst ohne Squelch-Leitung“.
- Begriffe angepasst: Interface **„Nur VOX“ heißt jetzt „Ohne Steuerleitung“**, die Squelch-Auswahl „keine (VOX)“ heißt
  „keine“ – die VOX ist ja nicht mehr automatisch dabei. Status und Statusleiste zeigen „ohne Steuerleitung“ bzw. beim Squelch
  „aus (keine Leitung, VOX abgeschaltet)“.
- **Doku**: Anleitung (Abschnitt Gateway) mit neuem Bild der VOX-Karte, README, Screenshots „Gateway“ erneuert.

## [1.20.1] – 2026-11-29

### 🔍 Prüfbericht: alle Funktionen auf Sicherheit, Stabilität und Optik durchgesehen

Komplette Durchsicht des Clients – Quelltext Datei für Datei, automatische Tests, statische Analyse und ein
**Optik-Durchlauf im Debug-Build**: 49 Ansichten (alle Einstellungsseiten, alle Reiter, Senden, Bluetooth-Taste, Bearbeiten,
Menü, Gateway) in Desktop- (1440×900), Tablet- (1024×768), Handy- (412×892), Handy-quer- und PoC-Größen (240×320,
320×480, 480×320). Der Debug-Build meldet dabei jeden Layout-Überlauf und jede Ausnahme – nach den Korrekturen: **keine**.

**Sicherheit**
- **FRN-Befehle abgedichtet**: Chat-Text, Rufzeichen-IDs, Raumnamen und Moderationsziele werden vor dem Senden von
  Steuerzeichen und Zeilenumbrüchen bereinigt (gilt jetzt auch für Stumm/Aufheben, Sperren/Entsperren, Admin vergeben/entfernen
  und die Zugangsliste). Vorher hätte ein Zeilenumbruch in einer Eingabe einen zweiten Server-Befehl erzeugen können.
- **Updates nur echt**: Der Client übernimmt nur Download-Adressen von `https://github.com/dhartmann1979/N8-Client/releases/download/…`
  und prüft jede Datei gegen die **SHA-256-Prüfsumme**, die GitHub zum Release-Paket angibt. Stimmt sie nicht, wird die Datei
  gelöscht und nichts installiert („Prüfsumme stimmt nicht – Download verworfen“).
- **Systembefehle ohne Einschleusen**: Rechte prüfen/korrigieren (Linux, mit und ohne pkexec) übergibt den Programmordner als
  eigenes Argument statt ihn in den Befehlstext einzusetzen; das Selbst-Update lehnt Installationspfade mit Shell-Sonderzeichen
  (`"`, `` ` ``, `$`, `\`) ab.
- **Eigene Dateien privat**: Unter Linux und macOS setzt der Client beim Start Einstellungs-, Datenbank-, Avatar- und
  Protokollordner auf „nur ich“ (`go-rwx`); die Einstellungsdatei mit dem Passwort-Ersatz (Linux ohne Schlüsselbund) bekommt `600`.
- **Zugangsliste** nimmt nur gültige E-Mail-Adressen an.

**Stabilität**
- **Trennen mitten im Empfang** beendet den Durchgang sauber: Anzeige, Statistik und – im Gateway-Betrieb – das **Entasten des
  Funkgeräts**. Vorher konnte das Funkgerät nach einem Trennen getastet bleiben, bis die Höchstdauer griff.
- **Beenden des Clients** (Fenster schließen, App beendet) gibt das Funkgerät frei und schließt COM-Port bzw. USB-Soundkarte.
- **Interface abgezogen**: Verschwindet der USB-Seriell-Adapter oder die CM108-Soundkarte im Betrieb, erkennt der Gateway das
  (Linux hidraw, Windows HID, Android USB, serielle Leitungen), gibt PTT frei, meldet „neuer Versuch alle 5 s“ und öffnet das
  Interface **selbstständig wieder**, sobald es zurück ist.
- **VOX-Abhören** startet jetzt auch direkt beim Programmstart im Gateway-Betrieb (vorher erst nach einem Wechsel der Einstellungen).
- **Wiederverbinden mit Bremse**: Die Wartezeit zwischen Verbindungsversuchen springt nur dann auf 3 s zurück, wenn die letzte
  Sitzung länger als 30 s stand. Wirft ein Server den Client direkt nach der Anmeldung wieder hinaus, wächst die Wartezeit
  wie vorgesehen – kein Dauerfeuer auf den Server.

**Optik**
- **Verwalten am Handy**: Die Knöpfe Stumm · Sperren · Admin stehen auf schmalen Bildschirmen in einer eigenen Zeile unter der
  Station. Vorher lief die Zeile 30 Pixel über den Rand und Rufzeichen wurden zu „DB0…“ gekürzt; jetzt sind Rufzeichen, Ort,
  Band und Typ vollständig lesbar. Auch die Listen Stumm/Gesperrt/Admins brechen um statt abzuschneiden.
- **Zugangsliste**: Eingabefeld und Knopf „Für Raum … eintragen“ brechen auf dem Handy untereinander um.
- Alle übrigen 48 Ansichten ohne Befund.

**Geprüft, ohne Änderungsbedarf**
- Entpacken von Update-Paketen: die verwendete Archiv-Bibliothek verhindert Pfade außerhalb des Zielordners (Zip-Slip).
- Avatare kommen nur von der festen FreeRadioID.net-Adresse; Platzhalterbilder werden erkannt.
- Statische Analyse ohne Befund, alle 17 Tests grün.

**Hinweise**
- FRN ist ein unverschlüsseltes TCP-Protokoll; Passwort und Chat laufen im Klartext – das gibt das Protokoll vor.
- **Empfehlung (noch offen):** die lokale SQLite-Datenbank (Stationen, Durchgänge, Chat) verschlüsseln, wie in den anderen
  N8schicht-Projekten vorgesehen – kommt in einer eigenen Version.

**Doku**: README mit neuem Abschnitt „Sicherheit“ und Handy-Bild „Verwalten“; Anleitung ergänzt um Update-Prüfsumme,
Verhalten beim Abziehen des Gateway-Interfaces und die neue Handy-Ansicht in „Verwalten“.

## [1.20.0] – 2026-11-28

### 📡 Betriebsart und Gateway-Modus, Profilbilder von FreeRadioID.net

**Neue Kategorie „Betriebsart“**
- **Client** (Standard) – am Rechner oder Handy funken; Anmeldung als Client-Typ 2 mit Band „PC Only“.
- **Crosslink** – Verbindung zu einem anderen Netz oder Server; Client-Typ 0, Band „Crosslink“.
- **Gateway** – ein Funkgerät hängt an der Soundkarte; Client-Typ 1, Band aus **Frequenz**, **Betriebsart** (FM/AM/Digital) und **Rufton** (CTCSS, DCS oder ohne), z. B. `446.00625FM CTC88.5` – mit Vorschau.
- Gilt ab der nächsten Anmeldung, **Neu verbinden** übernimmt sofort. Ob ein Konto als Gateway oder Crosslink zugelassen ist, entscheidet der Server.
- **Das Menü passt sich an**: „Gateway“ erscheint nur bei Gateway und Crosslink, im Client-Betrieb nicht. Wechselt man auf Client, während die Gateway-Seite offen ist, springt die Ansicht zur Betriebsart.

**Neue Kategorie „Gateway“**
- **Ablauf**: Empfang aus FRN → Funkgerät tasten (PTT) und den Ton über die gewählte Soundkarte ausgeben; Squelch des Funkgeräts öffnet (COS) → nach FRN senden, solange er offen ist.
- **Interfaces**:
  - **COM-Port** (USB-Seriell, Digirig Mobile, Selbstbau): PTT über **RTS** oder **DTR**, Squelch über **CTS, DSR, DCD** oder **RI**, beides umkehrbar – Windows, macOS, Linux. Direkt über das Betriebssystem angesprochen (kein zusätzliches Plugin, keine Baudrate nötig).
  - **USB-Soundkarte mit CM108/CM119** (URI, AIOC, Digirig Lite, CM108-Selbstbau): PTT über **GPIO 1–4** (üblich GPIO 3), Squelch über die Eingänge „Lautstärke leiser“ (übliche COS-Belegung), „lauter“, „Wiedergabe stumm“ oder „Aufnahme stumm“, umkehrbar – Linux (hidraw), Windows (HID) und **Android per USB-OTG** (USB-Host mit Freigabe-Abfrage).
  - **Nur VOX** – Notlösung ohne Steuerleitungen.
- **VOX** (auch, wenn keine Squelch-Leitung gewählt ist): Schwelle, Ansprechzeit und Haltezeit; gemessen am ungeregelten Eingangspegel (vor Verstärkung und AGC), dafür hört der Client die Soundkarte dauerhaft ab.
- **Schutz**: PTT-Nachlauf am Funkgerät, Squelch-Nachlauf, **Sperre nach eigenem Senden** (kein Rückkoppeln des eigenen Rauschschwanzes), **Höchstdauer** fürs Tasten des Funkgeräts; in QRT wird nicht getastet, in QRL/QRT nicht nach FRN gesendet.
- **Status live**: Interface bereit, Squelch offen, „Sende nach FRN“, „Funkgerät PTT“, Eingangspegel; **PTT testen (2 s)**, Interface neu öffnen, Sprung zur Soundkarten-Wahl.
- **Statusleiste**: im Gateway-Betrieb „Gateway“ mit Interface, „Squelch offen“ oder „Funkgerät sendet“; im Crosslink-Betrieb „Modus Crosslink“.
- **Berechtigungen (Linux)**: COM-Port (Gruppe `dialout`/`uucp`) und USB-Soundkarte (udev-Regel für `/dev/hidraw…`) werden geprüft und mit einem Klick korrigiert – geprüft wird ohne den Port zu öffnen, damit das Funkgerät dabei nicht kurz getastet wird. Das Installationsskript richtet beides ein, wenn es als root läuft, sonst gibt es Hinweise.

**Profilbilder von FreeRadioID.net (Avatare)**
- Statt einer frei einstellbaren Bildadresse lädt der Client die Profilbilder jetzt von der **festen Adresse** `https://freeradioid.net/api/idimg-<DMR-ID>.png` – nicht mehr änderbar, standardmäßig an.
- Nur Rufzeichen, die bei FreeRadioID.net registriert sind (DMR-ID aus der täglich geladenen Liste), werden angefragt. Den grauen Platzhalter, den FreeRadioID für IDs ohne eigenes Bild liefert, erkennt der Client und zeigt stattdessen Initialen.
- Bilder werden auf **192 px** verkleinert (statt ~750 KB nur wenige KB) und in der Datenbank gespeichert; Neuprüfung mit Bild nach 7 Tagen, ohne Bild nach 1 Tag; höchstens drei Abrufe gleichzeitig.
- Schalter unter System → Daten & Cache; Ausschalten löscht die gespeicherten Bilder.

**Doku**
- Anleitung: neuer Abschnitt 18 „Betriebsart und Gateway“ mit Bildern, Fehlerbehebung (Funkgerät wird nicht getastet, sendet dauernd), Profilbilder in Abschnitt 16.
- README, Screenshots (Betriebsart, Gateway am Desktop und Handy).
- Screenshot-Skript räumt zwischen den Aufnahmen auch versteckte Einstellungsordner auf.

## [1.19.5] – 2026-11-28

### 🎙️ Mikrofon startet zuverlässig, OWNER-Konten bleiben verbunden

**Mikrofon (vor allem Android, z. B. Google Pixel)**
- Auf manchen Geräten meldete die Aufnahme über AAudio „gestartet“, lieferte aber keine Daten – oder der Start schlug still fehl, und gesendet wurde Stille. Man musste PTT mehrmals drücken, bis es ging.
- Der Client erkennt das jetzt selbst und öffnet das Mikrofon sofort neu:
  - **Start fehlgeschlagen** – sofort neuer Versuch, ohne erneuten PTT-Druck,
  - **keine Daten** seit 600 ms – neu öffnen (wie bisher, jetzt auch, wenn der erste Start schon scheiterte),
  - **nur exakte Stille** in den ersten 1,5 s (das System hat das Mikrofon stummgeschaltet, z. B. weil ein anderes Programm aufnimmt) – neu öffnen,
  - lässt sich das Mikrofon gar nicht öffnen, versucht es der Wächter weiter, solange PTT gedrückt ist.
- **Robuster Aufnahmemodus (Android)**: Aufnahme über OpenSL mit Sprach-Voreinstellung statt AAudio. Scheitert das Mikrofon zweimal binnen 20 s, schaltet der Client ihn **selbst dauerhaft ein** (Hinweis im Protokoll); unter Audio → Mikrofon auch von Hand schaltbar.
- Jeder Neustart steht mit Grund im Protokoll.

**OWNER-/ADMIN-Konten: keine Trennungen mehr durch Verwaltungslisten**
- Nur OWNER und ADMIN bekommen vom Server die Verwaltungslisten (Admins, Zugangsliste, Sperren, Stummschaltungen, Zugangsmodus). Kam darin etwas in einem unerwarteten Format – Zeilenenden „\n\r“, ein verirrtes Zeilenende, ein unbekannter Pakettyp –, geriet der Datenstrom aus dem Takt und der Client baute die Verbindung neu auf. Mit diesen Konten flog man dadurch immer wieder vom Server.
- Jetzt:
  - Zeilenenden „\n\r“ und verirrte Zeilenenden werden erkannt und überlesen,
  - der Zugangsmodus darf auch nur aus dem Wert bestehen,
  - bei Unverständlichem verwirft der Client das Gepufferte und fragt neu ab („Datenstrom neu synchronisiert“, mit den ersten Bytes im Protokoll zur Fehlersuche) – der Server antwortet auf jede Abfrage mit genau einem Paket, danach passt alles wieder,
  - erst bei mehr als sechs solchen Fehlern in einer Minute wird neu verbunden.
- Neuer Test mit einem OWNER-Konto, abweichenden Listen und unbekanntem Paket.

**Doku**
- Anleitung: robuster Aufnahmemodus (Abschnitt 6), Fehlerbehebung (Mikrofon bleibt stumm, OWNER-Konto fliegt vom Server).

## [1.19.4] – 2026-11-28

### 🌊 Wasserfall zeigt die Lautstärke – wie ein FM-Signal bei OpenWebRX+

- Der Wasserfall zeigt nicht mehr die Tonfrequenzen, sondern die **Lautstärke** – so, wie ein FM-Signal im Wasserfall von OpenWebRX+ aussieht:
  - In der Mitte liegt der **Träger**. Je lauter gesprochen wird, desto **breiter** (wie der Hub, bis etwa ±5,5 kHz) und **heller** schlägt das Signal nach links und rechts aus – leise Cyan/Grün, laut Gelb bis Rot.
  - In Sprechpausen bleibt während des Durchgangs ein schmaler Träger stehen, ohne Durchgang nur der blaue Rauschteppich.
  - Die Ränder sind je Zeile und Seite leicht unruhig wie bei einem echten Signal; schneller Anstieg, ruhigeres Abklingen.
- **Skala und Bereichsklammer entfernt** – der Wasserfall füllt die ganze Anzeige.
- Weniger Rechenaufwand: keine FFT mehr für den Wasserfall, nur der Pegel je Zeile.
- Vorschaubild, Übersicht der Anzeigen, Screenshot, Anleitung und README aktualisiert.

## [1.19.3] – 2026-11-28

### ✨ Kopfzeile: Abstand zwischen den Knöpfen

- Der Knopf **„Anordnung bearbeiten“** klebte direkt an **Verbinden/Trennen**. Die Knöpfe rechts in der Kopfzeile haben jetzt einen festen Abstand: 12 px am Desktop, 8 px am Handy, 6 px auf sehr kleinen Displays (PoC). Gilt für alle Knöpfe dort, auch künftige.
- Screenshots neu.

## [1.19.2] – 2026-11-28

### 🌊 Wasserfall wie OpenWebRX+: Träger in der Mitte, ±8 kHz, feine Auflösung

- **Mitte = Träger (0 Hz), außen ±8 kHz**: Der Ton erscheint wie ein Signal im Wasserfall von OpenWebRX+ als **Band in der Mitte**, das symmetrisch nach links und rechts ausschlägt; rundherum liegt ein ruhiger **Rauschteppich**. FRN überträgt mit 8 kHz Abtastrate, also Ton bis 4 kHz – zwischen 4 und 8 kHz ist deshalb nur Rauschen zu sehen, wie neben einem Signal am SDR.
- **Feiner aufgelöst**: 1024er-FFT mit **7,8 Hz je Band** (vorher 15,6 Hz) – die Obertöne der Stimme sind einzeln zu sehen. Das Bild hat so viele Spalten, wie die Anzeige **physische Pixel** hat (bis 1024); bei schmalen Anzeigen nimmt jede Spalte den Spitzenwert ihrer Bänder, damit feine Linien nicht verwaschen. Eine Bildzeile je Pixel, rund 10 s Verlauf.
- **Farben wie OpenWebRX+**: Rauschen blau mit vereinzelt Cyan, Signale über Cyan und Grün nach Gelb, Orange und Rot. Das Signal hebt sich aus dem Rauschteppich ab – keine Kanten am Bandrand.
- **Skala** wie bei OpenWebRX: grauer Balken, Beschriftung −6k … 0 … 6k (je nach Breite alle 1, 2 oder 4 kHz), Striche alle 200 Hz, Mitte hervorgehoben; **gelbe Klammer** oben für den Sprachbereich (±3 kHz).
- **Ohne Ton** läuft der Wasserfall mit dem Rauschteppich weiter wie ein leeres Band; der Verlauf ist von Anfang an gefüllt.
- Automatische Pegelanpassung neu abgestimmt (Rauschboden am Median, Signal bis Spitze).
- Vorschaubild, Übersicht der Anzeigen, Screenshot und Anleitung aktualisiert.

## [1.19.1] – 2026-11-28

### 🌊 Wasserfall wie bei OpenWebRX+, einheitliches Menü

**Wasserfall im Stil von OpenWebRX+**
- **Lineare Frequenzachse 0–4 kHz** mit **Skala oben** wie am Web-SDR: dunkler Balken, Striche alle 100 Hz, Beschriftung alle 500 Hz (schmale Displays: alle 1 kHz).
- **Gelbe Klammer** für den Durchlassbereich der Sprache (300 Hz – 3 kHz) – wie die Filteranzeige bei OpenWebRX.
- **Farbverlauf des OpenWebRX-Standardthemas**: Schwarz → Blau → Hellblau → Gelb → Rosa → Rot. Rauschen liegt im dunklen Blau, Stimmen und Obertöne heben sich gelb bis rot ab.
- **Automatische Pegelanpassung** („Auto-Adjust“): Rauschboden aus dem Median jeder Zeile, Obergrenze folgt der Spitze (schnell nach oben, langsam zurück) – kein Nachregeln nötig, egal wie laut Mikrofon oder Gegenstation sind.
- **Volle Auflösung**: 256 Spalten à 15,6 Hz (512er-FFT), neue Zeile alle 33 ms, ca. 6 s Verlauf; als Bild gerendert statt aus Tausenden Rechtecken – deutlich weniger Rechenzeit.
- Zeilen werden nach Zeit nachgeholt, so läuft der Wasserfall auch auf langsamen Geräten gleich schnell.
- Beim **Senden** ein dünner magentafarbener Rahmen, damit RX und TX unterscheidbar bleiben.
- **Läuft auch ohne Ton weiter** wie bei OpenWebRX – dann ruhig mit schwachem, dunkelblauem Grundrauschen. Der Pegelbereich bleibt dabei erhalten, der nächste Durchgang erscheint sofort richtig ausgesteuert. Die übrigen Anzeigen (Wellenform, Spektrum, VU-Meter, Oszilloskop) stehen ohne Ton weiterhin still.
- Der Wasserfall zeichnet nur neu, wenn eine neue Zeile fertig ist – nicht 60-mal pro Sekunde.
- Vorschaubild der Anzeige und Übersicht der Anzeigen neu.

**Einstellungen: alle Kategorien gleich groß**
- Im Baum-Menü war die Gruppe **System** kleiner (Großbuchstaben, kleine Schrift) als die übrigen Kategorien. Gruppenköpfe haben jetzt dieselbe Größe, Schrift und Symbolgröße wie die Einträge, der Pfeil zum Aufklappen sitzt rechts; das Symbol leuchtet in der Akzentfarbe, wenn ein Punkt der Gruppe offen ist.

**Doku**
- Anleitung (Abschnitt 15, Anzeigen), README, Screenshots und Vorschaubilder aktualisiert.

## [1.19.0] – 2026-11-28

### 🧭 Aufgeräumte Einstellungen: vier Sammelseiten, Stilvorlagen, Block-Menü, Audio-Schnelltest, Hardware-Infos

**Weniger Menüpunkte – je Bereich eine Seite**
- Aus 15 Unterpunkten in fünf Gruppen werden **vier Sammelseiten** plus *System*:
  - **Konto & Server** (Benutzer & Zugang) – FRN-Konto, **Profile & Server** (Server-Profile anlegen, wechseln, löschen; Server, Port, Backup, Raum), **Passwort anfordern** und **System Manager** auf einer Seite. Die Gruppe *Netz, Ports & Domains* entfällt im N8 Client; ihr Inhalt steht hier.
  - **Audio** – Schnelltest, Wiedergabe, Mikrofon und Bluetooth-Audio auf einer Seite.
  - **PTT & Tasten** – Sendetaste, Bluetooth-Taste, Lautsprechermikrofon (SPP), Status-LEDs, Tastatur/Medientasten/PoC.
  - **Darstellung** – Stilvorlagen, Funk-Ansicht, Farbprofil & Schrift, Inhalt des Funkgeräts, Oberfläche.
- Jede Seite ist in **Abschnittskarten** gegliedert: Symbol, Titel, Kurzbeschreibung, antippen klappt auf/zu. Seltenes (System Manager, Status-LEDs, Feineinstellungen der Darstellung) ist zugeklappt; am Handy zusätzlich alles, was lang ist. Der Zustand bleibt erhalten, solange die App läuft.
- Gruppen mit nur einer Seite stehen im Baum-Menü **direkt als Eintrag** – kein Aufklappen mehr. Am Handy stehen sie zusammen in der Karte **Funkbetrieb**, *System* darunter. Die Leiste oben zeigt bei diesen Seiten die Kurzbeschreibung statt doppeltem Titel.
- Die **Suche** am Handy findet auch Begriffe innerhalb der Sammelseiten (z. B. „Rauschsperre“, „SPP“, „Wasserfall“, „Port“).
- Sprünge auf frühere Einzelpunkte (aus Hinweisen, Screenshots `N8_SETTINGS=password` usw.) öffnen die Sammelseite, klappen den passenden Abschnitt auf und scrollen hin.

**Audio: Schnelltest mit Aufnahme und Wiedergabe**
- Großer runder Knopf **Aufnehmen & abspielen**: nimmt **5 Sekunden** über das gewählte Mikrofon auf (mit Verstärkung, AGC und Rauschsperre wie beim Senden) und spielt sie sofort über die gewählte Wiedergabe ab – Mikrofon, Pegel und Lautsprecher bzw. Headset in einem Schritt geprüft.
  - Fortschrittsbalken rot (Aufnahme) bzw. blau (Wiedergabe), Restsekunden, Live-Pegel von Mikrofon bzw. Wiedergabe.
  - Bewertung nach der Aufnahme: „sehr leise“ (unter −40 dBFS Spitze), „übersteuert“ (über −1 dBFS) oder „in Ordnung“ mit Spitzenpegel.
  - Erneut tippen bricht ab. Empfang oder PTT haben Vorrang und beenden den Test sofort; während Senden/Empfang startet er nicht.
- Dazu **Testton** und **Roger-Piep anhören**.
- Bluetooth-Audio ist ein eigener Abschnitt statt Teil der Wiedergabe.

**Darstellung: kompakt, mit Stilvorlagen und Block-Menü**
- **14 Stilvorlagen** kombinieren Farbprofil, Funkgeräte-Design, Anzeige „Pegel live“ und Schrift – ein Tipp, alles passt zusammen: N8 Nachtschicht, Tiefsee, Polarlicht, Glutnest, Ultraviolett, Funkraum, Tageslicht, Röhrenradio, Leitstelle, Feldeinsatz, Bernstein, Neon-Labor, Küstenfunk, Büro hell. Jede Karte zeigt das Funkgerät als Vorschaubild auf dem Hintergrund des Farbprofils, die Anzeige als kleines Bild, Farbpunkte und die Schrift. Am Handy als wischbare Leiste.
- **Funk-Ansicht**: Geräteklasse wählen, darunter die Anordnung als Vorschau **im aktuellen Farbschema** (Hintergrund und Blockfarben folgen dem Farbprofil, große Blöcke mit Namen).
  - **Block antippen oder lange drücken** öffnet das **Block-Menü** mit Vorschaubildern:
    - **Block tauschen gegen** – jeden anderen Block-Typ; steht er schon in der Ansicht, tauschen beide die Plätze, sonst übernimmt der neue Block Platz und Größe (wächst bei Bedarf auf seine Mindestgröße).
    - beim **Funkgerät**: alle sieben **Designs** als Vorschaubilder, dazu „Inhalt des Funkgeräts …“,
    - bei **Anzeige** und **Anzeige mit PTT** (und beim Funkgerät): die fünf **Anzeigen** als Vorschaubilder,
    - **Block entfernen**.
  - Knöpfe **Vorlagen**, **Frei anordnen** (springt in den Bearbeiten-Modus der Funk-Ansicht) und **Standard**.
- Dasselbe Block-Menü gibt es im **Bearbeiten-Modus der Funk-Ansicht**: Block antippen, lange drücken oder das neue Tausch-Symbol neben ✕. Ziehen und Größe ändern bleiben wie gewohnt.
- Vorschaubilder der Vorlagen-Auswahl nutzen ebenfalls das aktuelle Farbschema.
- Feineinstellungen zugeklappt darunter: **Farbprofil & Schrift**, **Inhalt des Funkgeräts**, **Oberfläche** (Größe, Effekte, Bildschirm an, Chat-Hinweis).

**PTT & Tasten auf einer Seite**
- Abschnitte **Sendetaste**, **Bluetooth-Taste**, **Lautsprechermikrofon (SPP)** (Android), **Status-LEDs** und **Tastatur, Medientasten & PoC** – Lautsprechermikrofon und LEDs stecken nicht mehr unten im Bluetooth-Block.
- Kürzerer Hinweistext zur Bluetooth-Taste.

**Update & Version: Hardware & System**
- Neue Karte **Hardware & System** mit Gerät, System, Prozessor, Architektur, Arbeitsspeicher (gesamt und frei), Bildschirm (Punkte, Pixel, Faktor), Sprache und Dart-Version – mit **Kopieren** für Fehlermeldungen.
  - **Android**: Hersteller, Modell, Gerätename, SoC (Android 12+), ABIs, RAM über den ActivityManager, Sicherheitspatch.
  - **iOS**: Gerätekennung (z. B. iPhone15,2), iOS-Version, RAM, Kerne, Stromsparmodus.
  - **macOS**: Modell, Prozessor, RAM, macOS-Version (sysctl, sw_vers).
  - **Windows**: Hersteller, Modell, Prozessor mit Kernen/Threads, RAM, Windows-Version und Build (CIM über PowerShell).
  - **Linux**: Distribution, Kernel, Prozessor, RAM (/proc), Hersteller/Modell (DMI bzw. Device-Tree beim Raspberry Pi), Desktop und Sitzungsart.
- Keine zusätzlichen Berechtigungen nötig.

**Anzeigen „Pegel live“ stehen still, wenn kein Ton läuft**
- Wellenform, Spektrum, Wasserfall, VU-Meter und Oszilloskop bewegen sich nur noch bei **Empfang, Senden und Schnelltest**. Danach klingen sie 1,5 s aus (Wiedergabe-Verzögerung, fallende Balken und Zeiger) und bleiben dann stehen – der Wasserfall läuft nicht mehr leer weiter, das Oszilloskop zeigt die Nulllinie.
- Ohne Ton wird nicht mehr 60-mal pro Sekunde neu gezeichnet – spart Akku und Rechenzeit, besonders am Handy. Beginnt ein Durchgang, laufen die Anzeigen sofort wieder an.
- Bei der Schnelltest-Aufnahme zeigen sie das Mikrofon, bei der Wiedergabe den Lautsprecher.

**Hinweis zur Menüstruktur**
- Abweichend von der gemeinsamen N8-Struktur (Netz-, Port- und Domain-Einstellungen nur unter „Netz, Ports & Domains“) liegen Server und Ports im N8 Client jetzt unter **Benutzer & Zugang → Konto & Server** – ein Client hat nur eine Handvoll Server-Angaben, die zum Konto gehören. Die anderen N8-Systeme bleiben unverändert.

**Doku**
- Anleitung: Abschnitte 2–4, 6–8, 10, 12, 15 und 17 sowie „Auf dem Handy“ an die neuen Seiten angepasst, neue Bilder (Audio-Schnelltest, Stilvorlagen, Block-Menü, Hardware).
- README, Changelog, Screenshots neu.

## [1.18.0] – 2026-11-28

### 📲 Einstellungen fürs Smartphone, Update-Karte mit fester Größe, nur aktive BT-Geräte im Funkdisplay

**Einstellungen am Smartphone: übersichtlich und gut bedienbar**
- Statt des aufklappbaren Baum-Menüs gibt es am Handy (und auf schmalen Tablets) eine **Übersicht** wie in den System-Einstellungen von Android und iOS:
  - **Suchfeld** „Einstellung suchen …“ – findet Punkte nach Name, Gruppe und Beschreibung,
  - je Gruppe eine Karte mit **großen Zeilen** (mind. 58 px hoch): farbiges Symbol je Gruppe, Name, Kurzbeschreibung bzw. aktueller Stand (Rufzeichen und Name, Server und Port, Version, „Alles in Ordnung“ / „2 Punkte offen“), Kennzeichen „neu“ bzw. „!“ und Pfeil,
  - Texte umbrechen statt abzuschneiden.
- Ein Tipp öffnet die **Seite**; oben eine Leiste mit **Zurück-Knopf**, Gruppe und Titel. Die **Zurück-Taste von Android** führt erst zur Übersicht, dann wie gewohnt zum Funk-Reiter.
- Seiteninhalte am Handy mit etwas weniger Rand – mehr Platz für die Einstellungen.
- Springt der Client gezielt zu einem Punkt (z. B. „Freigabe fehlt → Beheben“, „Update → Details“), öffnet er direkt die Seite.
- Am Desktop bleibt das Baum-Menü links.

**Update- und Download-Anzeige mit fester Größe**
- Neue **Update-Karte** – gleiche Höhe und Breite in jeder Phase (Laden, Entpacken, bereit, Installieren, Fehler), höchstens 820 px breit, oben mittig bzw. in den Einstellungen linksbündig:
  - Ring mit Fortschritt bzw. Häkchen, Titel mit Version, **Prozent** in fester Breite, Fortschrittsbalken,
  - darunter **geladen / gesamt in MB**, **Geschwindigkeit** und **Restzeit** in Ziffern fester Breite – nichts springt mehr,
  - rechts ein Knopf fester Breite: „Jetzt installieren“ bzw. „Details“ (am Handy als Symbol).
- Fortschritt höchstens achtmal pro Sekunde – ruhige Anzeige, weniger Arbeit.
- Die **Änderungen** der neuen Version werden lesbar formatiert (Überschriften, Aufzählungen, fett, Code, Tabellen) statt als rohes Markdown.

**Funkdisplay und PTT-Status: nur aktive Bluetooth-Geräte**
- Die Bluetooth-Zeile im Funkdisplay und der Zustand der BT-Taste zeigen nur noch, was gerade benutzt wird:
  - die verbundene **PTT-Taste** (Signal, Akku),
  - den **Lautsprecher** – das Gerät, über das der Ton gerade läuft,
  - das **Mikrofon** – im Headset-Modus das gewählte Sprechgerät, auch zwischen den Durchgängen.
  - Ein Headset für Ton und Mikrofon erscheint einmal (Headset-Symbol), sonst mit Lautsprecher- bzw. Mikrofon-Symbol.
- Weitere verbundene Geräte, die gerade nichts tun, stehen nur noch in den Einstellungen. Ist nichts aktiv: „kein Bluetooth-Gerät aktiv“.

**Doku**
- Anleitung: Einstellungen am Handy (Übersicht, Suche, Zurück), Update-Karte in Abschnitt 10 mit Bild, aktive BT-Geräte in Abschnitt 12.
- README, Changelog, Screenshots neu (Übersicht, Seite, Update lädt bzw. bereit).

## [1.17.0] – 2026-11-28

### 🎧 Nur aktive Bluetooth-Geräte, sichere Auswahl bei mehreren Geräten, keine abgeschnittenen Texte

**Nur verbundene, aktive Bluetooth-Audio-Geräte**
- Android: Die Liste kommt jetzt aus den **Bluetooth-Profilen** (Freisprechen/HFP, Medien/A2DP, LE-Audio). Es erscheinen nur Geräte, deren Audio-Profil gerade verbunden ist. Vorher zählte jedes gekoppelte Gerät mit Funkverbindung – auch Uhren, Tastaturen oder das Auto.
- Je Gerät ein Eintrag (Adresse), auch wenn es über mehrere Profile verbunden ist; klassisches Freisprechen und LE-Audio desselben Geräts erscheinen nicht mehr doppelt.
- Zu jedem Gerät: Profile, Akku und ob **gerade der Ton** (aktives Medien-Gerät) bzw. **Ton und Mikrofon** (Kommunikationsgerät) darüber laufen.
- Wechsel des aktiven Geräts meldet Android sofort (Profil- und Aktiv-Gerät-Ereignisse).
- iOS: alle verbundenen Bluetooth-Mikrofone (verfügbare Eingänge) plus die aktuelle Route, je Gerät einmal.
- Auch die Liste der **SPP-Lautsprechermikrofone** und die **BLE-Suche** zeigen nur noch verbundene Geräte.

**Mehrere Bluetooth-Audio-Geräte: korrekt auswählbar**
- Ursache der Fehlauswahl: Die Einträge in *Ausgabegerät* und *Mikrofon* hingen an ihrer **Position** in einer Liste, die Android zwischen Anzeige und Antippen neu sortieren kann – dann wurde ein anderes Gerät gewählt. Außerdem gab es für den Medien-Ton nur einen Sammeleintrag.
- Jetzt hängt jeder Eintrag fest an der **Geräteadresse**. Je Gerät gibt es zwei Einträge, zweizeilig mit Name und Rolle:
  - *Medien, beste Tonqualität*,
  - *Freisprechen: Ton und Mikrofon* (im Mikrofon-Menü: *Mikrofon des Geräts*).
- **Freisprechen:** Android 12+ wählt genau dieses Gerät als Kommunikationsgerät, iOS setzt es als bevorzugten Eingang (der Ton folgt auf dasselbe Gerät).
- **Medien:** Android spielt Medien nur über das vom System gewählte aktive Gerät. Ist ein anderes aktiv, öffnet der Client das **Ausgabe-Fenster von Android** (Android 14+ über die Systemoberfläche, ab Android 11 als Einstellungs-Panel, sonst die Bluetooth-Einstellungen) und nennt das anzutippende Gerät. Der Hinweis verschwindet von selbst, sobald es aktiv ist.
- Gewählte Geräte werden gespeichert (`btMediaAddress`, `btVoiceAddress`) und nach dem Wiederverbinden wieder benutzt.

**Bluetooth-Audio: neue Gerätekarten**
- Je Gerät eine Karte mit Name (umbricht statt abzuschneiden), Akku, Profilen, „Ton aktiv“ bzw. „Ton + Mikrofon aktiv“ und den Knöpfen **Ton hier (Medien)** und **Ton + Mikrofon hier**; die gewählte Rolle ist hervorgehoben.
- Ersetzt die bisherige Sprechgerät-Liste. Die Geräteliste unter *Bluetooth-Taste* zeigt dieselben Angaben.

**Keine abgeschnittenen Texte mehr**
- **Auswahllisten**: Einträge zweizeilig (Titel und Rolle); Einträge und angezeigter Wert umbrechen statt mit „…“ zu enden.
- **Kopfmenü**: Passen die Beschriftungen nicht, zeigt das Menü erst nur die des aktiven Reiters, dann nur Symbole (mit Tooltip) – statt „Einstellunge“ am Rand.
- **Statusleiste**, **ZULETZT**, **Bluetooth-Zeile** und **Statistik-Leiste** im Funkgerät: neue Zeile *FitRow* zeigt nur Einträge, die ganz hineinpassen (wichtigste zuerst), statt den letzten am Rand abzuschneiden.
- **Raumname** im Display: am Handy steht der Verbindungsstatus als farbiger Punkt, der Raumname wird notfalls etwas verkleinert statt gekürzt.
- **Kacheltitel** der Grafen und Werte der Qualitätskachel: notfalls kleiner statt gekürzt („Verlust je Durchgang“, „Ø Verlust (Netz)“).
- **Titel der Anzeige** in schmalen Blöcken verkleinert sich; der Ø-Pegel weicht früher.
- **Stationsliste**: Rufzeichen, Name, Ort und Band umbrechen statt mit „…“ zu enden.
- **Chips** umbrechen statt abzuschneiden; Werkzeugleiste „Anordnung“ und Zustand der BT-Taste ohne Kürzung.

**Doku**
- Anleitung Abschnitt 12 mit Gerätekarten, Auswahl bei mehreren Geräten (Freisprechen/Medien) und neuem Bild; Abschnitt 8: nur verbundene Geräte.
- README, Changelog, alle Screenshots neu.

## [1.16.0] – 2026-11-28

### 🛡️ Berechtigungen auf allen Plattformen genau geprüft und korrigiert

**Neue Berechtigungsprüfung (System → Berechtigungen)**
- Eigene Prüf- und Korrektur-Komponente für alle fünf Plattformen. Jeder Punkt zeigt Zustand und Grund, getrennt nach **Nötig** und **Zusatzfunktionen & Hinweise**:
  - grün = in Ordnung, rot = nötig und fehlt, gelb = Zusatzfunktion, blau = Hinweis.
- **Ein Knopf je Punkt** („Freigeben“, „App-Einstellungen“, „Einschalten“, „Rechte korrigieren“ …) behebt ihn oder öffnet genau die richtige Stelle in den Systemeinstellungen.
- **Prüfen und korrigieren** erledigt alles, was ohne Umweg geht – nötige Punkte zuerst –, startet das Audio neu und zeigt, was getan wurde.
- **Automatische Neuprüfung**, sobald man aus den Systemeinstellungen zurückkommt; ist das Mikrofon dann frei, wird es sofort geöffnet.
- **Hinweis in der Kopfzeile** („Freigabe fehlt: … – Beheben“), wenn eine nötige Freigabe fehlt; „Beheben“ springt direkt zur Prüfung. Im Menübaum markiert ein „!“ den Punkt.
- Probleme kommen einmal ins Protokoll (nicht bei jeder Prüfung erneut).

**Android**
- Mikrofon: „abgelehnt“ und „dauerhaft abgelehnt“ werden unterschieden (dann App-Einstellungen statt einer Abfrage, die Android stumm verwirft); vom System stummgeschaltetes Mikrofon wird erkannt.
- **Geräte in der Nähe** (Android 12+) bzw. **Standort und Standortdienst** (bis Android 11 – ohne beides findet Android keine BLE-Tasten; `ACCESS_COARSE_LOCATION` ergänzt).
- **Bluetooth an/aus** mit Einschalt-Dialog.
- Benachrichtigungen (Laufzeit-Freigabe ab Android 13 und System-Schalter), Akku-Optimierung, **Hintergrund-Beschränkung**, **Standby-Gruppe** (selten/eingeschränkt), **Datensparmodus** (sperrt Hintergrunddaten), Energiesparmodus als Hinweis.
- **„Apps aus dieser Quelle“** für Selbst-Updates, mit direktem Weg zur Einstellung.
- Zusatzfunktionen (Bluetooth, Hintergrund) gelten nur als *nötig*, wenn sie auch benutzt werden.

**iOS**
- **Behoben:** Mikrofon und Bluetooth wurden über `permission_handler` geprüft, der auf iOS ohne Podfile-Schalter immer „abgelehnt“ meldet – die Prüfung zeigte dann fälschlich „nicht freigegeben“, und der Mikrofonstart konnte abbrechen. Jetzt direkt über iOS (AVAudioSession bzw. AVAudioApplication, CoreBluetooth), mit Abfrage beim ersten Mal und Weg in die Einstellungen danach.
- Hintergrundmodi (Audio, Bluetooth) werden geprüft; `NSLocalNetworkUsageDescription` für Server im eigenen Netz ergänzt.

**macOS**
- Bluetooth-Freigabe (CoreBluetooth) zusätzlich zum Mikrofon.
- **App-Translokation** erkannt (aus „Downloads“ gestartet – dann sind Updates unmöglich) mit „Im Finder zeigen“ und Anleitung.
- **Quarantäne-Markierung** erkannt und entfernbar; **Schreibrechte fürs Update** prüfbar und einmal mit Administrator-Passwort korrigierbar.
- `NSLocalNetworkUsageDescription` ergänzt (macOS 15+ fragt bei Servern im Heimnetz).

**Windows**
- **Mikrofon-Datenschutz** vollständig: Geräte-Schalter, App-Schalter, „Desktop-Apps“-Schalter und Gruppenrichtlinie. Die Benutzer-Schalter setzt der Client selbst, den Geräte-Schalter mit UAC-Rückfrage; eine Richtlinie wird als solche gemeldet.
- Bluetooth-Zustand, **Schreibrechte im Programmordner** (einmal per UAC für Benutzer freigeben), **Download-Sperre** (Zone.Identifier) entsperren.

**Linux**
- **Audio-Server** (PipeWire/PulseAudio) erkannt und neu startbar; ohne Audio-Server Prüfung der Gruppe `audio` (Hinzufügen per pkexec).
- **Bluetooth**: rfkill-Sperre (soft/hard) und Dienst `bluetoothd`, Entsperren und Starten per Knopf.
- **Programmordner**: Programm ausführbar, Bibliotheken lesbar, Updates möglich (schreibbar oder pkexec) – Rechte per Knopf korrigierbar.
- **Startmenü & Icons**: fehlender Eintrag wird erkannt und mit `install.sh --integrate` eingerichtet.
- **Behoben:** Ohne System-D-Bus bzw. BlueZ (Container, minimale Systeme) warf die Bluetooth-Bibliothek einen unbehandelten Fehler, der als Absturz gemeldet wurde. Der Client fasst Bluetooth dort jetzt gar nicht erst an und meldet „nicht verfügbar“.

**Überall**
- **Datenordner** beschreibbar und **Datenbank** geöffnet (Korrektur der Rechte, Datenbank neu öffnen).
- **Audio-Ein- und -Ausgang** mit Fehlermeldung und „Audio neu starten“.
- **Netzwerk**: Name des Servers auflösbar und Verbindung zum FRN-Port mit Antwortzeit – bei Fehlern mit Unterscheidung DNS bzw. Firewall/Proxy/Server.

**Updates holen sich fehlende Rechte selbst**
- **Windows:** Ist der Programmordner nicht beschreibbar (z. B. unter *Programme*), läuft der Austausch einmal mit UAC-Rückfrage; danach dürfen Benutzer dort ändern. Verknüpfungen entstehen für den angemeldeten Benutzer, der Client startet ohne Administratorrechte.
- **macOS:** Ist *Programme* nicht beschreibbar, einmal mit Administrator-Passwort; danach gehört die App dem Benutzer. Aus „Downloads“ gestartet (Translokation) wird kein Update versucht.
- Linux wie bisher per pkexec.

**Doku**
- Anleitung Abschnitt 10 mit Übersicht „geprüft und korrigiert“ je Plattform, Updates unter Windows/macOS ergänzt.
- README, Changelog, Screenshots neu.

## [1.15.0] – 2026-11-28

### 🧩 Eigene Anordnung: die Funk-Ansicht frei gestalten – Bearbeiten-Modus, Vorlagen, Layout je Gerät

**Funk-Ansicht aus Blöcken**
- Die Funk-Ansicht besteht jetzt aus frei anordenbaren Blöcken in einem Raster von 12 Spalten × 24 Zeilen, das immer genau die Fläche füllt – nichts blättert:
  - **Funkgerät**, **Anzeige mit PTT** (Anzeige *Pegel live* groß, PTT-Taste davor), **Anzeige** allein, **PTT-Taste**,
  - **Chat**, **Räume & Stationen**, **Grafen** (Ping, Jitter, Verlust, Qualität, Heute), **Zuletzt gehört**, **Bluetooth-Taste**.
- **Eigenes Layout je Geräteklasse:** Desktop, Tablet, Handy hochkant und Handy quer werden getrennt gespeichert. PoC-Geräte mit sehr kleinem Display behalten ihre feste Ansicht.
- Das **Funkgerät füllt seinen Block**: Ist er höher als das Gerät, wachsen das Display bzw. das Pegel-Display mit (Sprecher mittig, ZULETZT und Bluetooth unten); ist er niedriger, wird es passend verkleinert. Die natürliche Höhe misst der Client unsichtbar.
- Schmale Blöcke: Die Kopfzeile der Anzeige lässt erst die RX/TX-Legende, dann den Ø-Pegel weg – die Betriebsart bleibt; niedrige PTT-Blöcke ordnen Taste und Hinweise nebeneinander an.

**Bearbeiten-Modus**
- Knopf **„Anordnung bearbeiten“** oben rechts in der Funk-Ansicht (Desktop, Tablet, Handy).
- Werkzeugleiste mit **Vorlagen**, **Block hinzufügen**, **Funkgerät**, **Zurücksetzen** und **Fertig**; am Handy als Symbole.
- Hinter den Blöcken ein **Punktraster**; jeder Block hat einen farbigen Rahmen mit Name und Größe (z. B. „Funkgerät 6×10“), Live-Vorschau des Inhalts.
- **Ziehen** mit einrastendem Ziel: **grün** = frei, **rot** = belegt, **blau** = auf einen anderen Block gezogen → loslassen **tauscht die Plätze**. Der gezogene Block hebt sich mit Schatten ab, Blöcke gleiten animiert an ihren Platz, kurzes haptisches Feedback beim Einrasten.
- **Größe ändern** am runden Griff unten rechts, mit Mindestgröße je Block; **✕** entfernt einen Block (einer bleibt immer).
- **Block hinzufügen** zeigt die fehlenden Blöcke mit Beschreibung und setzt den gewählten in den größten freien Bereich.
- Jede Änderung wird sofort gespeichert; Hinweise (z. B. „Dort ist kein Platz …“) erscheinen kurz unter der Leiste.

**Vorlagen und eigene Layouts**
- Je Geräteklasse fertige Vorlagen mit **Vorschaubild** (farbige Blöcke mit Symbol):
  - Desktop: *Standard*, *Bühne*, *Cockpit*, *Leitstelle*, *Großes Funkgerät*
  - Tablet: *Standard*, *Cockpit*, *Stationen*, *Breit*, *Klassisch*
  - Handy hochkant: *Standard*, *Cockpit*, *Chat-Funk*, *Getrennt*, *Hörer*
  - Handy quer: *Standard*, *Cockpit*, *Chat-Funk*, *Getrennt*
- **Eigene Layouts** unter eigenem Namen speichern und wieder aufrufen bzw. löschen.
- **Kopieren/Einfügen** als Text (`N8-Layout:…`) – so lässt sich eine Anordnung auf ein anderes Gerät übertragen.

**Funkgerät gestalten**
- Ein- und ausschaltbar: **LED-Leiste**, Zeile **ZULETZT**, Zeile **Bluetooth**, **Statistik-Leiste**.
- **Pegel-Display im Funkgerät**: *Automatisch* (nur, wenn kein eigener Anzeige-Block in der Anordnung steht), *Immer* oder *Nie*.
- **Abstand zwischen den Blöcken** (4–28 px; am Handy etwas enger).

**Einstellungen → Darstellung → Anordnung**
- Geräteklasse wählen, Vorlagen und eigene Layouts, Inhalt des Funkgeräts, Abstand, Standard wiederherstellen; „In der Funk-Ansicht bearbeiten“ springt direkt in den Bearbeiten-Modus.

**Sonstiges**
- Liegt der Chat in der Funk-Ansicht, gelten Nachrichten dort als gelesen.
- Ist eine Bluetooth-PTT-Taste verbunden, zeigen *PTT-Taste* bzw. *Anzeige mit PTT* deren Zustand; die Bluetooth-Zeile im Funkgerät entfällt dann.

**Doku**
- Anleitung: neuer Abschnitt 17 *Eigene Anordnung* mit Blocktabelle, Schritt-für-Schritt-Anleitung, Vorlagenübersicht und Bildern (Desktop, Handy, Einstellungen).
- README: neue Funktion und Bilderreihe (Bearbeiten-Modus, Leitstelle, Cockpit am Tablet, Handy-Ansichten), alle Screenshots neu.

## [1.14.0] – 2026-11-28

### 🎙️ Bluetooth-Mikrofone unter Android: zuverlässig senden, jedes Gerät wählbar, PTT über SPP, gekoppelte BLE-Tasten

**Behoben: Bluetooth-Mikrofon unter Android ohne Ton**
- Ursachen:
  1. Mit „Sprachverbindung nur bei Bedarf“ wurde die Bluetooth-Sprachverbindung beim Empfang aufgebaut, die Aufnahme aber nicht neu geöffnet. Drückte man danach (im Nachlauf) PTT, lief das Mikrofon noch an der alten Route – am Gerätemikrofon oder ganz ohne Daten.
  2. Beim Drücken der PTT wartete der Client fest 250 ms und öffnete dann die Aufnahme. Bluetooth braucht oft länger (bis ~1 s), die Aufnahme hing dann noch am Gerätemikrofon.
  3. Ein zweiter Neustart des Mikrofons während eines laufenden wurde verworfen.
  4. Bei mehreren Bluetooth-Geräten nahm Android immer das erste mit Freisprechprofil – nicht unbedingt das Mikrofon in der Hand.
- Behebung:
  - Der Aufbau der Sprachverbindung **meldet sich erst zurück, wenn Android das Headset-Mikrofon wirklich aktiv meldet** (Android 12+: Kommunikationsgerät, ältere: SCO-Eingang; höchstens 3 s). Erst dann wird die Aufnahme neu geöffnet und gesendet – egal ob die Verbindung durch PTT, Empfang oder den Nachlauf entstand.
  - Auf- und Abbau laufen nacheinander, nie gleichzeitig; PTT wartet auf einen laufenden Aufbau.
  - Neustart-Wünsche des Mikrofons während eines Neustarts gehen nicht mehr verloren.
  - Wechsel des Sprachgeräts meldet Android 12+ jetzt sofort (OnCommunicationDeviceChangedListener).
  - Im Headset-Modus ohne Bedarfs-Schaltung stellt PTT eine verlorene Route vor dem Senden wieder her.
  - Protokoll: „Bluetooth-Sprachverbindung steht (Gerät) nach … ms“ bzw. Warnung, wenn sie nicht zustande kam.

**Alle Bluetooth-Mikrofone in der Liste**
- Android 12+: Jedes Gerät mit Freisprechprofil bzw. LE-Audio steht **einzeln** in *Ausgabegerät* und *Mikrofon* – auch wenn die Sprachverbindung gerade nicht steht. Vorher stand nur das erste Gerät da („… (+1)“), und Mikrofone erschienen nur bei aktiver Verbindung.
- Neue Auswahl **Sprechgerät** im Block *Bluetooth-Audio* (bei mehr als einem Gerät): *Automatisch* oder ein bestimmtes Headset/Mikrofon, Kennzeichnung „aktiv“. Die Wahl wird gespeichert und nach dem Wiederverbinden wieder benutzt.

**PTT-Taste klassischer Lautsprechermikrofone über SPP (Android)**
- Neuer Block *PTT & Tasten → Bluetooth-Taste → Lautsprechermikrofon mit PTT (klassisch, SPP)*: gekoppelte Geräte (mit Kennzeichnung SPP/Audio/verbunden) wählen, der Client verbindet sich seriell (RFCOMM, notfalls Kanal 1) und hält die Verbindung mit automatischem Wiederverbinden.
- Erkannte Befehle: `+PTT=P` / `+PTT=R`, `+PTTS=P` / `+PTTS=R` (Zello-Format), `#p` / `#r`, `PTT_DOWN` / `PTT_UP`. Notruftasten (`PTTE`) lösen kein PTT aus.
- „Zuletzt empfangen“ zeigt, was das Mikrofon sendet – hilfreich bei unbekannten Geräten. Status und Befehle stehen im Protokoll.

**BLE-Tasten: gekoppelte Geräte in der Suche**
- Die Suche zeigt jetzt auch im Android-System **gekoppelte BLE- bzw. Dual-Mode-Geräte** (z. B. TIDRADIO „TID-PTT…“) mit „gekoppelt“ – viele Tasten werben nach dem Koppeln nicht mehr und fehlten deshalb.

**TIDRADIO**
- Recherche und Hinweise in der Anleitung: TD-PTT / TD-BL-PTT ist eine BLE-Taste (PTT über *Anlernen*; das eingebaute Mikrofon ist für TIDRADIO-Funkgeräte und die Odmaster-App gedacht). Das Lautsprechermikrofon TD-Q2L ist laut Hersteller Zello- und Smartphone-kompatibel: Ton und Mikrofon über das Freisprechprofil, PTT je nach Gerät über BLE, SPP oder Medientaste.

**Doku**
- Anleitung Abschnitt 8: Tabelle „Welche Art von Bluetooth-Mikrofon?“ (BLE, SPP, Medientaste) und TIDRADIO-Hinweise; Abschnitt 12: mehrere Headsets, Senden über das Bluetooth-Mikrofon; Fehlerbehebung ergänzt.
- README, Screenshots neu.

## [1.13.0] – 2026-11-28

### 📱 Querformat mit Anzeige hinter der PTT-Taste, aufgeräumter Zustand der Bluetooth-Taste, keine doppelten BT-Infos

**Handy quer: Anzeige rechts hinter der PTT-Taste**
- Die Anzeige *Pegel live* (Wellenform, Spektrum, Wasserfall, VU-Meter, Oszilloskop) steht im Querformat jetzt **rechts als großes Display hinter der PTT-Taste** – genau wie hochkant. Beim VU-Meter dreht sich der Zeiger um die Taste.
- Links bleibt das Funkgerät über die volle Höhe: LED-Leiste, Display mit Sprecher, ZULETZT und Bluetooth, unten die Statistik-Leiste. Der Pegel-Streifen im Gehäuse entfällt dort.
- Die rechte Seite ist mit und ohne Bluetooth-Taste gleich breit (44 % der Breite).

**Zustand der Bluetooth-Taste: mehr Ordnung, die Anzeige bleibt frei**
- Statt zweier Kapseln mitten auf der Anzeige steht der Zustand der Taste jetzt **unter der Anzeige**, durch eine Linie abgesetzt, in zwei geordneten Zeilen:
  1. Zustand links – „Bereit · Bluetooth-Taste“, „QRL/QRT · Taste gesperrt“ oder groß **„SENDET 0:13“** in Magenta –, rechts Akku und Signalstärke.
  2. Name der Taste, Tastendrücke und die verbundenen Bluetooth-Headsets mit Akku.
- Die Anzeige wird dadurch nicht mehr verdeckt.
- Quer bekommt die Anzeige knapp zwei Drittel der Höhe, darunter eine Reihe Grafen (Ping, Jitter); hochkant wie bisher gut die Hälfte.
- Auch die Hinweise unter der PTT-Taste („Halten zum Senden · Leertaste halten“ bzw. der Grund bei QRL/QRT) stehen jetzt abgesetzt unter der Anzeige statt darauf.

**Keine doppelten Bluetooth-Infos**
- Ist die Bluetooth-PTT-Taste verbunden und ihr Zustand unter der Anzeige zu sehen, entfällt die Bluetooth-Zeile im oberen Display (Taste und Headsets stehen ja unten). Ohne Bluetooth-Taste bleibt die Zeile wie gewohnt.

**Doku**
- Anleitung *Auf dem Handy*: Querformat und Leistungs-Panel beschrieben, wie es jetzt aussieht.
- README-Bildunterschriften, alle Screenshots und Anleitungsbilder neu.

## [1.12.0] – 2026-11-28

### 🔆 Bessere Kontraste in allen Funkgerät-Designs, Anzeige groß hinter der PTT-Taste, Einstellungs-Menü blättert am Handy

**Kontraste in den Funkgerät-Designs**
- Neue Kontrastregel für alles im Funkdisplay: Der Client misst das Kontrastverhältnis (WCAG) jeder Farbe gegen beide Farben des Display-Verlaufs und dunkelt sie auf hellen Displays ab bzw. hellt sie auf dunklen auf – bei gleichem Farbton.
  - **Schrift:** mindestens 4,5 : 1 (RX/TX-Kennung, „verbunden“/„getrennt“, Ø-Pegel, Akku, Schilder QRL/QRT).
  - **Nebentext** (Uhrzeiten unter ZULETZT, „PC Only“, Signal, Hinweise): mindestens 3,8 : 1 statt bisher nur halbtransparent.
  - **Grafik:** mindestens 3 : 1 für Wellenform, Spektrum, Oszilloskop, VU-Zeiger und -Skala, Pegel-LED-Kette, Verlust-Balken.
- Besonders sichtbar auf den hellen Displays:
  - **Bernstein-LCD:** Wellenform und Spektrum jetzt dunkelblau (Senden dunkles Magenta) statt Hellblau auf Orange; grüne Kapseln „verbunden“ und „Ø dB“ dunkelgrün.
  - **Grün-LCD:** grüne Kapseln und LED-Kette waren auf dem grünen Display kaum zu sehen – jetzt dunkel und klar.
  - **Arktis Weiß:** Nebentext und Pegel deutlich kräftiger.
- **Wasserfall** auf hellen Displays: Verlauf vom Display-Hintergrund zur dunklen Signalfarbe – wie Tinte auf dem LCD.
- **Pegel-LED-Kette** im Display mit eigener Grundfarbe aus dem Design statt der grauen Eingabefarbe.
- **Betriebsart-Knopf (QRV/QRL/QRT)** im hellen Farbprofil *Daylight* und auf dem Display mit ausreichendem Kontrast; auch die Symbole im Auswahlmenü.
- Die Statistik-Seite behält die leuchtenden Originalfarben (dort liegt kein Display dahinter).

**Hochkant: Anzeige „Pegel live“ groß hinter der PTT-Taste**
- Auf Handy und Tablet hochkant steht die gewählte Anzeige (Wellenform, Spektrum, Wasserfall, VU-Meter, Oszilloskop) nicht mehr als 74 px schmaler Streifen im Gehäuse, sondern als **großes Display im Design des Funkgeräts hinter der PTT-Taste** – mit Gehäuse, Schrauben und Display-Einfassung.
- **VU-Meter als Bühne:** Der Zeiger dreht sich um die PTT-Taste wie um eine Nabe, die Skala (−20 … +3 VU, rote Zone) liegt als Bogen um die Taste.
- Oben im Display: Name der Anzeige, RX/TX-Legende, Ø-Pegel und rechts die **Betriebsart (QRV/QRL/QRT)**. Unten die Hinweise zum Senden als Beschriftung auf dem Display; in QRL/QRT bzw. ohne Verbindung steht dort der Grund.
- Die PTT-Taste passt sich der freien Fläche an (88–210 px).

**Mit Bluetooth-PTT-Taste: Zustand der Taste groß auf der Anzeige**
- Das Leistungs-Panel beginnt hochkant mit einem großen Display (gut die Hälfte der Fläche, 160–340 px) mit der gewählten Anzeige als Hintergrund.
- Darauf: „PTT über Bluetooth-Taste“, beim Senden groß **„SENDET · 0:13“** in Magenta, in QRL/QRT „Taste gesperrt“, darunter Akku, Name, Signal und Tastendrücke. Die Betriebsart sitzt oben rechts.
- Darunter wie bisher die Grafen (Ping, Jitter, Verlust, Qualität, Heute), so viele wie Platz ist.
- Quer und auf PoC-Geräten bleibt die Anordnung wie bisher (dort steht die Anzeige schon im Funkgerät).

**Behoben: Einstellungs-Menü am Handy ließ sich nicht blättern**
- Waren im Baum-Menü (Einstellungen → „Menü“) mehrere Gruppen aufgeklappt, lief es unten aus dem Bildschirm, z. B. auf Android. Jetzt nimmt das aufgeklappte Menü die volle Höhe ein und blättert; ein Tipp auf einen Punkt schließt es wieder.

**Doku**
- Anleitung: Kontrastregel in Abschnitt 15, neue Absätze „Anzeige hinter der PTT-Taste“ und „Einstellungen am Handy“ unter *Auf dem Handy*, Leistungs-Panel aktualisiert.
- README: neue Zeile „Kontrast“, Bilderreihe Hochkant (VU-Meter, Oszilloskop beim Senden, BT-Taste, BT-Taste mit Spektrum, Menü).
- Alle Screenshots und Anleitungsbilder neu; neue Bilder `handy-vu`, `handy-oszi-senden`, `handy-bt-spektrum`, `handy-menue`.

## [1.11.0] – 2026-11-27

### 🌈 Wählbare Anzeige im Funkdisplay, SQLite-Cache mit Purge und Mikrofon-Wächter für Bluetooth

**Anzeige „Pegel live“ wählbar (Darstellung → Funkgerät-Design)**
- Neuer Abschnitt *Anzeige „Pegel live“* zwischen Vorschau und Design-Galerie, mit Vorschaubild je Anzeige:

  | Anzeige | Darstellung |
  |---|---|
  | **Wellenform** (Standard) | Lautstärke als laufende Wellenform, ein Balken je 20 ms – wie bisher |
  | **Spektrum-Analyzer** | logarithmische Bänder von 80 Hz bis 3,8 kHz (Anzahl passt sich der Breite an) als LED-Säulen, Spitzenwerte mit Haltezeit und langsamem Fall, Marken bei 300 Hz, 1 kHz und 3 kHz |
  | **Wasserfall** | 96 Frequenzbänder bis 3,9 kHz, laufend von oben nach unten wie am SDR; Farbverlauf für Empfang blau, beim Senden magenta |
  | **VU-Meter** | analoges Zeigerinstrument mit echter VU-Ballistik (0 VU = −18 dBFS, Anstieg ~300 ms), Skala −20 bis +3, rote Zone und Spitzen-LED |
  | **Oszilloskop** | Schwingung der Stimme mit Nulldurchgangs-Trigger (stehendes Bild) und Nachleuchten wie am Röhrenschirm |

- Die Anzeige rechnet mit den echten Audio-Samples (FFT mit Hann-Fenster). Sie zeigt genau das, was gerade **hörbar** ist: beim Empfang synchron zur Wiedergabeverzögerung von 250 ms, beim Senden das Mikrofon.
- Alle Anzeigen übernehmen die Farben des gewählten Funkgerät-Designs (Bernstein, Grün-LCD, OLED, Feldfunk, Arktis, Röhre …) und laufen in allen Ansichten: Desktop, Tablet, Handy hochkant und quer, Live-Vorschau.
- Die Wahl wird gespeichert; das Display behält seine Größe.

**Daten & Cache: lokale SQLite-Datenbank (System → Daten & Cache)**
- Der Client speichert jetzt in einer SQLite-Datenbank im Programmdaten-Ordner:
  - **Stationen** (Rufzeichen, Name, Ort, zuletzt gesehen),
  - **Durchgänge** mit allen Messwerten – *Durchgänge heute* in der Statistik übersteht damit Neustarts und Updates,
  - den **Chat-Verlauf** (abschaltbar) – nach dem Start sind die letzten 300 Nachrichten wieder da,
  - **Avatare** als Bilddaten,
  - die **Stammdaten von FreeRadioID.net** (DMR-ID, Vorname, Ort, Land).
- Die Seite zeigt die Anzahl der Einträge je Bereich, die Dateigröße und den Pfad.
- **Aufbewahrung** für Durchgänge und Chat einstellbar (7–365 Tage, Standard 90); Älteres räumt der Client beim Start selbst auf.
- **Löschen:** einzeln *Avatare*, *Durchgänge*, *Chat-Verlauf*, *Stationen*, *FreeRadioID-Daten* oder **Alles löschen (Purge)** mit Rückfrage. Danach wird die Datei mit VACUUM verkleinert.
- *Chat leeren* löscht auch den gespeicherten Verlauf.
- Die Datenbank läuft im WAL-Modus und blockiert die Oberfläche nicht.

**FreeRadioID.net und Avatare**
- Einmal am Tag lädt der Client die öffentliche Liste der bei FreeRadioID.net registrierten Rufzeichen (abschaltbar, *Jetzt neu laden* für sofort). Bei bekannten Stationen zeigt das Stations-Fenster den Chip **„FreeRadioID · DMR-ID … · Land“**.
- **Avatare:** FreeRadioID.net bietet derzeit **keine Profilbilder** über seine Schnittstelle an. Deshalb gibt es das Feld **Avatar-Quelle** mit den Platzhaltern `{call}` und `{id}` – sobald es eine Bild-Adresse gibt (bei FreeRadioID.net oder einem eigenen Server), wird sie dort eingetragen.
- Gefundene Bilder lädt der Client einmal, speichert sie in der Datenbank (30 Tage, „kein Bild“ wird 7 Tage gemerkt) und zeigt sie rund in der **Stationsliste**, im **Stations-Fenster** (groß) und im **Funkdisplay beim Sprecher**. Ohne Bild bleiben die farbigen Initialen.

**Behoben: Kein Mikrofon-Ton nach Bluetooth-Trennen und -Verbinden**
- Ursache: Beim Trennen bzw. Wiederverbinden eines Bluetooth-Headsets wechselt das Betriebssystem die Audio-Route. Das bereits geöffnete Aufnahmegerät lieferte danach keine Daten mehr; der Client sendete weiter, aber ohne Modulation.
- Behebung:
  - Der Client überwacht die Audio-Route (Bluetooth-Geräte, Eingänge, Sprachverbindung). Ändert sie sich, öffnet er das Mikrofon nach kurzer Entprellung (0,7 s) neu.
  - **Mikrofon-Wächter** beim Senden: Kommen länger als 0,6 s keine Mikrofondaten, startet er die Aufnahme selbst neu und setzt den laufenden Durchgang fort.
  - Im Headset-Modus mit „Sprachverbindung nur bei Bedarf“ öffnet er das Mikrofon nach dem Aufbau der Bluetooth-Sprachverbindung gezielt neu, damit wirklich das Headset-Mikrofon aufnimmt.
  - Das Neuöffnen gibt das alte Aufnahmegerät jetzt immer vollständig frei.
  - Jeder Neustart steht im *Protokoll* („Mikrofon neu gestartet: …“).

**Weitere Korrekturen**
- Die Animation der Wellenform startete in manchen Ansichten nicht (Ticker wurde nie angestoßen) – behoben.

**Doku**
- Anleitung: Abschnitt 15 um die Anzeigen erweitert (Tabelle und Übersichtsbild), neuer Abschnitt 16 *Daten & Cache*, Hinweis zum Mikrofon-Wächter in Abschnitt 12.
- README mit neuen Funktionen und Bildern (Anzeigen-Übersicht, Daten & Cache, Wasserfall am Handy), alle Screenshots neu.
- `tool/skin-thumbs.sh` erzeugt jetzt auch die Vorschaubilder der Anzeigen (`assets/viz`).

## [1.10.0] – 2026-11-27

### 🎚️ Betriebsart QRV · QRL · QRT an der PTT-Taste, Bluetooth-Mikrofone mit LEDs und Sprachverbindung nur bei Bedarf

**Betriebsart QRV / QRL / QRT**
- Der Status sitzt nicht mehr im Kopfzeilen-Menü und nicht mehr unter *Einstellungen → Benutzer & Zugang → Status*. Neuer Ort: ein Knopf **oben rechts an der PTT-Taste**:
  - mit Bluetooth-PTT-Taste rechts in deren Leiste, symmetrisch zum Tasten-Symbol links,
  - auf PoC-Geräten oben rechts über der PTT.
- Auswahlmenü mit Erklärung:
  - **QRV** (grün): Normalbetrieb, hören und senden. Am Server „verfügbar“.
  - **QRL** (gelb): **nur hören**. Die PTT ist gesperrt, egal ob Bildschirm, Tastatur, Bluetooth- oder PoC-Taste, der Ton läuft. Am Server „nicht verfügbar“.
  - **QRT** (rot): **stumm**. Kein Ton, aber Display, Pegel, Wellenform und Statistik laufen weiter („inkognito“), die PTT ist gesperrt. Am Server „abwesend“.
- Ein laufender Durchgang endet beim Wechsel auf QRL/QRT sofort.
- Die PTT-Taste zeigt in QRL/QRT grau ein Ohr bzw. einen durchgestrichenen Lautsprecher mit „QRL“/„QRT“ und einen Hinweis darunter. Das Funkdisplay trägt ein Schild „QRL“/„QRT“, die Statusleiste „Betrieb QRV/QRL/QRT“.

**Bluetooth-Mikrofone und PTT-Tasten mit Status-LEDs**
- Neu unter *PTT & Tasten → Bluetooth-Taste → Status-LEDs (RX / TX)*:
  - **Merkmale suchen** listet alle beschreibbaren GATT-Merkmale der verbundenen Taste,
  - für **Aus**, **RX** und **TX** ist je ein Befehl (Hex) einstellbar,
  - mit **Test RX / TX / Aus** lässt sich das sofort prüfen.
- Der Client setzt die LED automatisch: bei Empfang RX, beim Senden TX, danach Aus. Er schreibt nur bei einer Änderung und ohne Rückantwort, also mit minimalem Funkverkehr. Beim Verbinden wird die LED auf Aus gesetzt.

**Headset-Sprachverbindung nur bei Bedarf (Android)**
- Im Bluetooth-Modus „Headset: Ton + Mikrofon“ baut der Client die Sprachverbindung (SCO bzw. LE-Audio) nur auf, wenn sie gebraucht wird:
  - **Empfang:** Aufbau beim ersten Sprachpaket. Die Wiedergabe startet erst nach dem 250-ms-Vorrat, die Verbindung steht also vorher.
  - **Senden:** Aufbau beim Drücken der PTT. Aufgenommen wird über das Bluetooth-Mikrofon erst, wenn die Verbindung steht, und nur so lange, wie gesendet wird.
  - **Danach:** Trennen nach einstellbarem **Nachlauf** (0,5–10 s, Standard 2 s).
- Zwischen den Durchgängen läuft so kein Bluetooth-Sprachverkehr, was Akku und Funkkanal des Headsets schont.
- Schalter „Sprachverbindung nur bei Bedarf“ (Standard: an) und Nachlauf unter *Audio → Wiedergabe → Bluetooth-Audio*.

**Doku**
- Anleitung: Betriebsart mit Tabelle und Bild (Abschnitt 5), Status-LEDs (Abschnitt 8), Sprachverbindung nach Bedarf (Abschnitt 12).
- README, neue Screenshots (Betriebsart-Menü, QRL am Desktop, QRT am Handy), Changelog.

## [1.9.0] – 2026-11-27

### 📻 Funkgerät-Designs zur Auswahl – näher an echten Funkgeräten

**Neu: Darstellung → Funkgerät-Design**
- Sieben Designs für das Funkgerät:

  | Design | Vorbild |
  |---|---|
  | **N8 Nacht** (Standard) | Glas-Optik der N8-Portale |
  | **Bernstein-LCD** | klassisches Funkgerät mit orange beleuchtetem Display |
  | **Grün-LCD** | Handfunkgerät der 90er mit grün hinterleuchtetem Display |
  | **OLED Schwarz** | modernes Digitalfunkgerät, tiefschwarzes Display, gebürstetes Gehäuse |
  | **Feldfunk Oliv** | olivgrünes Gehäuse, Phosphor-Display mit Rasterzeilen |
  | **Arktis Weiß** | helles Gehäuse, blau-graues Display |
  | **Röhre & Holz** | Nussbaum-Gehäuse, orange glühende Anzeige |

- Auswahl mit **Vorschaubildern** aller Designs und einer **Live-Vorschau** des gewählten Designs mit den aktuellen Werten. Ein Tipp ändert die Funk-Ansicht sofort; die Wahl wird gespeichert.
- Das Design gilt überall: Desktop, Tablet, Handy hochkant und quer, Leistungs-Panel und PoC-Anzeige.

**Mehr Funkgerät-Optik**
- **Gehäuse** mit Struktur je Design (gebürstetes Metall, gummierte Noppen oder Holzmaserung), heller Oberkante und **Kreuzschlitz-Schrauben** in den Ecken.
- **Display** hinter einer Scheibe: dunkle **Einfassung**, **Innenschatten** oben, schräge **Glasreflexion**, Lichthof und Rasterzeilen je nach Design. Leuchtende Displays strahlen leicht ins Gehäuse.
- **7-Segment-Ziffern** (Schrift DSEG7, SIL OFL 1.1) für Uhr und Laufzeit, mit schwach sichtbaren unbeleuchteten Segmenten wie bei einem echten LCD. Das Rufzeichen steht in einer schmalen Display-Schrift.
- Plakette „N8“ und Gehäusebeschriftung in den Farben des Designs.
- Auf hellen Displays sind RX/TX-, Status- und Qualitätsschrift dunkler, damit sie lesbar bleiben. Auf hellem Gehäuse sind LED-Beschriftung und Statistik-Zeile dunkel. Das RX/TX-Feld ist dort zurückhaltender.
- Die Signalfarben bleiben in jedem Design: **Empfang blau, Senden magenta**, Grün/Gelb/Rot nur für Zustände.

**Werkzeuge**
- `tool/skin-thumbs.sh` erzeugt die Vorschaubilder (`assets/skins/*.webp`) und die Übersichtstafel `docs/screenshots/designs.png` aus dem Vorführmodus.
- Neu im Vorführmodus: `N8_SKIN=<id>` (z. B. `amber`, `field`).

**Doku**
- Anleitung: neuer Abschnitt 15 „Funkgerät-Design“ mit Tabelle und Übersichtsbild.
- README: Übersichtstafel aller Designs, Auswahl-Screenshot, Handy-Bilder (Feldfunk Oliv; Röhre & Holz beim Senden). Alle Screenshots neu.
- THIRD_PARTY_NOTICES: Schrift DSEG7.

## [1.8.0] – 2026-11-27

### 📊 Bluetooth-PTT-Taste verbunden: Leistungs-Panel statt Bildschirm-PTT

**PTT-Taste verschwindet, wenn eine Bluetooth-Taste bereit ist**
- Ist eine angelernte Bluetooth-PTT-Taste verbunden, blendet der Client die große PTT-Taste aus. Das gilt auf Handy hochkant, Handy quer (auch auf kleinen 360-px-Handys) und Tablet.
- Trennt sich die Taste, erscheint die Bildschirm-PTT sofort wieder.
- Am Desktop und auf PoC-Geräten mit sehr kleinem Display bleibt die PTT-Taste wie gewohnt.
- Abschaltbar unter *PTT & Tasten → Bluetooth-Taste → „PTT-Taste auf dem Bildschirm ausblenden, solange die Bluetooth-Taste verbunden ist“* (Standard: an).

**Neues Leistungs-Panel an ihrer Stelle**
- **Kopf:** Zustand der Taste mit Name, Signalstärke, Tastendrücken und Akku. Beim Senden wird er **magenta** mit „SENDET“ und Laufzeit; das ersetzt die Rückmeldung der Bildschirm-Taste.
- **Grafen**, so viele wie Platz ist (Kacheln mind. ~112 px hoch, nichts blättert):
  - **Ping**: Antwortzeit des Servers, letzte 40 Messungen,
  - **Jitter** je Durchgang,
  - **Verlust je Durchgang**,
  - **Qualität**: Anteil sauber/hörbar/gestört mit den Werten, die hineinpassen,
  - **Heute**: Durchgänge, Sprechzeit, Ø Verlust.
- Hochkant bis zu fünf Kacheln in zwei Spalten, quer vier (die rechte Spalte ist dafür breiter).

**Verbessert**
- Die Kachel *Sprachqualität* zeigt nur so viele Wertezeilen, wie hineinpassen; vorher wurde Text unten abgeschnitten.
- Instrumente mit kürzeren Titeln für schmale Kacheln.

**Doku**
- Anleitung (Auf dem Handy) und README mit neuen Bildern „Handy mit Bluetooth-PTT-Taste“ (hochkant und quer). Alle Screenshots neu.

## [1.7.1] – 2026-11-27

### 🍎 macOS: Mikrofon-Freigabe wird jetzt angefragt

**Behoben: macOS fragte nie nach dem Mikrofon**
- Der Client fragte die Freigabe über `permission_handler` an. Dieses Plugin hat **keine macOS-Umsetzung**, die Abfrage lief deshalb ins Leere:
  - Der Client öffnete das Mikrofon nie.
  - macOS zeigte nie den Dialog „N8 Client möchte auf das Mikrofon zugreifen“.
  - Der Eintrag erschien nie unter *Datenschutz & Sicherheit → Mikrofon*, man konnte ihn also auch nicht von Hand freigeben.
- Neu: eigene macOS-Anbindung über AVFoundation:
  - liest den Status (freigegeben, abgelehnt, gesperrt, noch nicht gefragt),
  - löst beim ersten Mal den **System-Dialog** aus,
  - öffnet bei Ablehnung direkt *Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon*.
- Die Freigabe wird beim Start angefragt, außerdem beim **Mikrofon-Test** und beim ersten **PTT**. Bisher startete der Test nur, wenn das Mikrofon schon bereit war, und konnte darum keine Freigabe auslösen.
- *System → Berechtigungen* zeigt unter macOS den echten Status mit Erklärung. „Prüfen und korrigieren“ fragt an bzw. öffnet die Einstellungen; neu ist der Knopf **„Mikrofon-Freigabe in macOS öffnen“**.

**Auch für die anderen Systeme**
- PTT ohne bereites Mikrofon holt die Freigabe bzw. das Öffnen des Mikrofons sofort nach. Der nächste Druck auf PTT sendet dann.

**Doku**
- Anleitung (System → Berechtigungen): Mikrofon-Freigabe unter macOS Schritt für Schritt. Screenshots neu.

## [1.7.0] – 2026-11-27

### 🎧 Bluetooth-Audio richtig geroutet, Chat leeren, RX endet sicher, Android-Update mit klaren Meldungen, Querformat

**Bluetooth-Audio (Android, iOS)**
- Behoben: Mit Bluetooth-Headset kam der Ton weiter aus dem Lautsprecher, und das Mikrofon war nicht das des Headsets. Drei Ursachen:
  1. Bei Auswahl des Headsets schaltete der Client Android in den Telefonie-Modus (SCO). Die Wiedergabe lief aber als **Medien**-Stream weiter, und Android gibt Medien in diesem Modus an den Lautsprecher.
  2. Das Mikrofon nutzte das Preset „generic“. Nur mit dem **Voice-Communication**-Preset holt Android das Mikrofon über das Freisprechprofil.
  3. Die Ausgabe lief im **Low-Latency**-Pfad. Dort ignoriert Android die Audio-Attribute, und solche Streams bleiben bei Bluetooth gern am Lautsprecher. Auf Android ist er jetzt aus; der 250-ms-Jitterpuffer macht den Unterschied ohnehin bedeutungslos.
- Neu: **Bluetooth-Modus** mit drei Stufen. Wählbar als Umschalter unter *Audio → Wiedergabe → Bluetooth-Audio* und direkt in den Gerätelisten:
  - **Aus**: das System entscheidet.
  - **Ton (Medien)**: Ton in voller Qualität über A2DP, Mikrofon am Gerät.
  - **Headset: Ton + Mikrofon**: Freisprechprofil. Die Wiedergabe läuft als Sprachanruf (`voiceCommunication`), das Mikrofon mit Sprach-Preset. Kommunikationsgerät ist LE-Audio bzw. SCO, der Lautsprecher-Zwang ist aus.
- Reihenfolge beim Umschalten: erst die Route im System aufbauen, kurz warten, bis die Headset-Verbindung steht, dann Ausgabe und Mikrofon mit den passenden Attributen neu öffnen.
- Anzeige „Aktiv über …“ bzw. ein Hinweis, wenn die Headset-Verbindung noch nicht steht.
- Geht das Headset verloren und kommt zurück, stellt der Client den Headset-Modus selbst wieder her (höchstens alle 5 s).
- **iOS**: Headset-Modus = Audio-Sitzung `voiceChat` mit Freisprechprofil und Headset-Mikrofon. Medien-Modus = nur A2DP.

**Chat leeren**
- Neues Besen-Symbol im Chat mit drei Möglichkeiten:
  - **Diesen Raum-Chat leeren**,
  - **Private Unterhaltung schließen**,
  - **Alle Chats leeren** (mit Rückfrage).
- Das betrifft nur die Anzeige im Client, nicht den Server.

**RX endet zuverlässig**
- Behoben: Ab und zu blieb nach Empfangsschluss „RX“ stehen. Der Sprecher wurde erst am Ende der Empfangsende-Behandlung zurückgesetzt. Warf vorher ein Schritt einen Fehler (Audio-Stopp, Statistik, Hintergrunddienst), blieb die Anzeige hängen.
  - Jetzt wird zuerst der Zustand zurückgesetzt, jeder weitere Schritt ist einzeln abgesichert.
- Zusätzlich beendet der Client einen Durchgang auch, wenn:
  - der Server in der Stationsliste „niemand spricht“ meldet und seit 400 ms kein Sprachpaket kam,
  - ein Wächter jede Sekunde feststellt, dass die Oberfläche noch „RX“ zeigt, der Empfang aber vorbei oder die Verbindung weg ist.

**Android-Selbst-Update**
- Ursache, warum das Update bisher nicht klappte: Solange kein fester Signierschlüssel hinterlegt ist, signiert die CI **jede Version mit einem anderen Test-Schlüssel**. Android lehnt ein Update mit fremdem Schlüssel grundsätzlich ab. Das löst nur der feste Schlüssel (`tool/android-signing.sh` bzw. `.ps1`, siehe `docs/signieren.md`).
- Der Client prüft jetzt vor der Installation Versionscode und Signierschlüssel der geladenen APK gegen die installierte App. Passt der Schlüssel nicht:
  - erklärt er das unter *System → Update* (installierter und neuer Schlüssel),
  - legt die APK unter **Downloads** ab, wo sie auch nach dem Deinstallieren bleibt,
  - bietet **App deinstallieren** an,
  - und versucht es nicht endlos erneut.
- Die Installation läuft jetzt über die **PackageInstaller-Schnittstelle** statt über den einfachen Installer-Aufruf. Der Client bekommt so eine echte Rückmeldung (bestätigen, abgebrochen, Signatur passt nicht, zu wenig Speicher, blockiert …) und zeigt sie an.
  - Ab Android 12 ohne erneute Rückfrage, wenn das System es zulässt; ab Android 14 mit Update-Zuständigkeit.
- Hinweis unter *System → Update*, wenn die installierte App mit dem Test-Schlüssel signiert ist.

**Kopfzeile**
- **Trennen/Verbinden symmetrisch**: auf Handy und PoC ein runder Knopf mit mittigem Symbol (vorher eine breite Pille mit verschobenem Symbol). Am Desktop sind „Verfügbar“ und „Trennen“ gleich hoch (36 px).
- **Tab-Menü zentriert**: am Desktop genau in der Mitte der Kopfzeile, auf Handy und PoC mittig unter dem Titel bzw. in der Zeile. Gleichmäßige Abstände zwischen den Tabs.

**Handy quer**
- Eigene Querformat-Ansicht:
  - links das Funkgerät über die volle Höhe (LED-Leiste, Display mit Raum-Dropdown, Sprecher, ZULETZT, Bluetooth, darunter die Wellenform als Rest der Höhe),
  - rechts eine PTT-Karte, deren Taste genau hineinpasst, mit Hinweisen und Abstand zum Rand.
- Vorher hing das Display klein oben links, darunter war alles leer, und die PTT-Taste war rechts angeschnitten.
- Auf sehr niedrigen Displays (unter 400 px Höhe) entfallen ZULETZT und Bluetooth zugunsten der Wellenform.
- PoC-Geräte quer (z. B. 480×320) behalten ihre kompakte Ansicht.

**Doku**
- Anleitung: Chat leeren, Bluetooth-Modi als Tabelle, Android-Update bei anderem Schlüssel, Handy quer mit Bild.
- README angepasst; alle Screenshots und Anleitungsbilder neu.

## [1.6.0] – 2026-11-27

### 🏠 Raum-Dropdown, weicher Farbverlauf im Funkdisplay, Signieren von APK und EXE

**Raum-Auswahl als Dropdown**
- Die Raumliste in der Funk-Ansicht ist jetzt ein **Dropdown**. Das Feld zeigt:
  - den aktuellen Raum mit der Zahl der Stationen,
  - einen Zähler für ungelesene Nachrichten aus anderen Räumen.
- Ein Klick öffnet die Liste aller Räume mit:
  - Markierung des aktuellen Raums,
  - Stationszahl je Raum (ADN-FRN-Dashboard),
  - ungelesenen Nachrichten.
- Die Stationsliste bekommt dadurch mehr Platz.
- **Im Funkdisplay** ist der Raumname ebenfalls ein Dropdown, als kleines Feld mit Pfeil. Das gilt auch in der kompakten Anzeige auf **PoC-Geräten**.
- Auf dem Handy (Reiter *Stationen*) sitzt dasselbe Dropdown über der Stationsliste.
- Behoben: Der Tooltip mit Server, Codec und Zugang lag über dem Raumnamen und fing den Klick ab. Er sitzt jetzt auf dem eigenen Rufzeichen.

**Weicher Farbverlauf beim Senden und Empfangen**
- Das Sprecherfeld läuft jetzt sanft von Blau (RX) bzw. Magenta (TX) nach rechts aus.
  - Statt zweier Endpunkte folgt der Verlauf einer weichen Kurve.
  - Dazu kommen ein leichter Schein von oben und ein dezenter Rand.
- Behoben: Bei etwa 40 % der Breite hatte der Verlauf eine **harte Kante**.
  - Die Ursache lag im Grafik-Renderer: Der Verlauf wurde dort unstetig gezeichnet, im reinen Skia-Test dagegen sauber.
  - Der Hintergrund wird jetzt aus vielen schmalen, vorab berechneten deckenden Farbstreifen gezeichnet. Das sieht auf jeder Grafikkarte gleich weich aus.
  - Nachgemessen: keine Stufe mehr, ebenso in der kompakten PoC-Anzeige.

**Android: Signatur**
- Die CI prüft jede APK mit `apksigner`. Zertifikat und SHA-256-Fingerabdruck stehen im Job-Protokoll und im Release-Text.
- Ist die APK nur mit dem Debug-Schlüssel signiert, warnt die CI. Ist ein Schlüssel hinterlegt und die APK trotzdem debug-signiert, bricht sie ab.
- Neu: `tool/android-signing.ps1`, das Windows-Gegenstück zu `tool/android-signing.sh`.
  - Erzeugt den festen 4096-Bit-Schlüssel und legt die vier GitHub-Secrets an.
  - Schützt Schlüssel und Passwort mit `icacls`, sodass nur der eigene Benutzer sie lesen kann.

**Windows: Signatur mit öffentlich vertrauenswürdigem Zertifikat**
- Die CI signiert `n8_client.exe` und alle DLLs automatisch, sobald ein Zertifikat hinterlegt ist. Zwei Wege:
  - **SignPath Foundation**: kostenlos für Open-Source-Projekte, Herausgeber „SignPath Foundation“.
  - **Certum Open Source Code Signing** (Cloud/SimplySign, über `ssign`): Herausgeber „Open Source Developer, Name“.
- Jedes Mal mit SHA-256 und Zeitstempel. Die Signatur wird mit `Get-AuthenticodeSignature` geprüft; ist sie ungültig, bricht der Build ab.
- Ohne Zertifikat baut die CI weiter wie bisher und weist im Release-Text auf die SmartScreen-Warnung hin.
- Neu: `docs/signieren.md` mit Schritt-für-Schritt-Anleitung für beide Wege und für Android. Neu ist auch die Signier-Richtlinie `CODE_SIGNING.md`, die SignPath verlangt.
- Jeder Release-Text enthält jetzt einen Abschnitt **Signaturen** (Android und Windows).

**Doku**
- README: Raum-Dropdown, Signieren und SmartScreen-Hinweis. Neuer Screenshot „Raum-Dropdown“.
- Anleitung: Abschnitt 5 und 11 angepasst, neues Bild `05b-raum`.
- Alle Screenshots und Anleitungsbilder sind neu.

## [1.5.0] – 2026-11-26

### 📏 Funkdisplay mit fester Größe, Update setzt Rechte und Icons

**Funkdisplay springt nicht mehr**
- Das Feld für den Sprecher hat jetzt **immer die Höhe der TX-Anzeige** (Senden). Ruhe („BEREIT · RUHE IM RAUM“), Empfang und
  Senden wechseln ohne Größenänderung – auch wenn eine Station keinen Namen oder Ort mitschickt.
  Technik: Eine unsichtbare TX-Vorlage legt die Höhe fest, die aktuelle Anzeige wird darübergelegt. Dadurch passt die Höhe
  auch bei anderer Schrift oder Schriftgröße.
- Die Zeilen **ZULETZT** und **Bluetooth** stehen immer im Display; ohne Inhalt mit Platzhalter („noch niemand gehört“,
  „keine Bluetooth-Taste oder -Headset“). So ändert sich die Höhe auch beim ersten Durchgang oder beim Verbinden eines
  Headsets nicht.
- Gleiches für die kompakte Anzeige auf **PoC-Geräten und kleinen Displays**: BEREIT, Empfang und Senden gleich hoch.
- Geprüft auf 1440×900, 412×892 und 320×480 in allen drei Zuständen.

**Selbst-Update setzt immer Rechte und Icons**
- **Linux:** Nach dem Austausch der Dateien werden bei jedem Update:
  - die Berechtigungen geprüft und korrigiert (Ordner 755, Dateien 644, Programm, Bibliotheken und `install.sh` 755;
    systemweit `root:root`),
  - Startmenü-Eintrag, Icon-Set für GNOME/KDE und AppStream neu eingerichtet (`install.sh --integrate`),
  - die Menü- und Icon-Caches aufgefrischt, bei KDE auch `kbuildsycoca`, dazu der Befehl `n8-client`.
  - Das gilt jetzt **für jede Installation**, auch für einen einfach entpackten Ordner (bisher nur, wenn schon ein
    Menü-Eintrag da war). Alte Einträge (`n8-client.desktop`, `n8-client.png`) werden entfernt.
- **Systemweite Installation (`/opt/n8-client`)** wird jetzt ebenfalls selbst aktualisiert: Das Update läuft über
  **pkexec**, die Arbeitsumgebung fragt einmal nach dem Administrator-Passwort. Danach frischt der Client auch die
  Menü-Caches des Benutzers auf (`install.sh --refresh`, neu).
- Protokoll des Update-Laufs: `~/.cache/de.dien8schicht.n8_client/updates/n8-update.log`.
- **Windows:** hebt die Download-Sperre auf (`Unblock-File`), gibt dem Benutzer Schreibrechte für künftige Updates (`icacls`)
  und legt die **Startmenü-Verknüpfung „N8 Client“ mit Icon** an bzw. erneuert sie, ebenso eine vorhandene Desktop-Verknüpfung.
- **macOS:** setzt die Rechte des Programms, entfernt die Quarantäne und frischt das **Icon in Finder, Dock und Launchpad**
  auf (LaunchServices neu registrieren, Dock neu starten).

**Behoben**
- Das Update scheiterte, wenn im gemeinsamen `/tmp/updates` ein Ordner eines anderen Benutzers lag („Permission denied“).
  Der Download liegt jetzt im eigenen Cache-Ordner des Benutzers (Linux: `~/.cache/de.dien8schicht.n8_client`).

**Getestet** (Linux, echtes Paket über HTTP)
- **Benutzerinstallation:** absichtlich falsche Rechte (640/700/600) und alter Menü-Eintrag → nach dem Selbst-Update alles
  755/644, alter Eintrag weg, 21 Icons, neuer Menü-Eintrag.
- **Systemweite Installation:** gleiches Ergebnis unter `/usr/share`, Besitzer `root`.

**Doku**
- Anleitung (Funkdisplay, System & Updates) und README aktualisiert, Screenshots neu.

## [1.4.0] – 2026-11-26

### 🐧 Icons und Startmenü für GNOME und KDE Plasma

**Vollständiges Icon-Set (freedesktop „hicolor“)**
- PNG in **16, 22, 24, 32, 48, 64, 96, 128, 192, 256 und 512 px**, dazu **HiDPI-Varianten** (`@2`) für 16 bis 256 px.
- **Skalierbares SVG**: die Schrift des Logos ist in Pfade umgewandelt, damit das Icon auch ohne installierte Schriften gleich
  aussieht.
- **Symbolisches Icon** (`…-symbolic.svg`, einfarbig: Mond mit Funkwellen) für die GNOME-Oberleiste, Benachrichtigungen und
  den KDE-Systemabschnitt. Die Arbeitsumgebung färbt es passend zum Hell- oder Dunkelmodus um.
- Erzeugt mit dem neuen `tool/linux-icons.sh` aus dem SVG-Logo; liegt im Repo unter `packaging/linux/icons/` und im Linux-Paket.

**Richtiges Icon in Dock, Taskleiste und Alt+Tab – unter X11 und Wayland**
- Die App-ID `de.dien8schicht.n8_client` ist jetzt überall gleich:
  - Name der Desktop-Datei und des Icons,
  - Fensterklasse unter X11 (`WM_CLASS`, gesetzt über `g_set_prgname`),
  - `app_id` unter Wayland.
- So ordnen GNOME Shell und KWin das laufende Fenster dem Startmenü-Eintrag zu, statt ein Zahnrad- oder Standardsymbol zu zeigen.
- Das Fenster holt sein Symbol aus dem installierten Icon-Theme. Ohne Installation, also direkt aus dem entpackten Ordner, setzt es alle Größen aus dem Paket.
- Geprüft unter X11: `WM_CLASS = de.dien8schicht.n8_client`, `_NET_WM_ICON` in 24 bis 128 px.

**Desktop-Datei und AppStream**
- Neu: `de.dien8schicht.n8_client.desktop` (ersetzt `n8-client.desktop`).
  - Inhalt: englische Übersetzung, `TryExec`, `SingleMainWindow`, `StartupNotify`, Kategorien *Network/HamRadio* und Stichwörter.
  - `desktop-file-validate` meldet keine Fehler.
- Neu: AppStream-Beschreibung `de.dien8schicht.n8_client.metainfo.xml`.
  - Damit erscheint der Client in **GNOME Software** und **KDE Discover** mit Icon, Beschreibung und Screenshots.
  - `appstreamcli validate` meldet keine Fehler.

**install.sh**
- Installiert das komplette Icon-Set, die Desktop-Datei und AppStream.
  - Für den eigenen Benutzer unter `~/.local/share`, mit `sudo` unter `/usr/share`.
  - Entfernt dabei den alten Eintrag `n8-client.desktop`.
- Frischt danach die Caches auf: `gtk-update-icon-cache`, `update-desktop-database`, `xdg-desktop-menu`, bei KDE `kbuildsycoca6`/`kbuildsycoca5`.
- **Prüft und korrigiert die Berechtigungen** auch für Menü- und Icon-Dateien (644, Ordner 755, systemweit `root:root`).
- Neue Optionen:
  - `--integrate` erneuert nur Menü-Eintrag und Icons.
  - `--uninstall` entfernt Programm, Menü-Eintrag und Icons; die Einstellungen bleiben erhalten.
- Hinweis, wenn `~/.local/bin` nicht im `PATH` liegt.
- Behoben: Fehlten die KDE-Werkzeuge, brach das Skript am Ende ohne Meldung ab.

**Selbst-Update**
- Übernimmt Icons, Desktop-Datei und AppStream aus dem neuen Paket und ruft `install.sh --integrate` auf. Bestehende
  Installationen bekommen die neuen Icons und den neuen Menü-Eintrag damit automatisch.

**Doku**
- Anleitung (Installation unter Linux) und README (Download-Tabelle, Selbst bauen) beschreiben Icon-Set, Menü-Eintrag,
  `--uninstall` und `tool/linux-icons.sh`. Screenshots mit neuer Versionsnummer.

## [1.3.0] – 2026-11-26

### 📈 Festes Funkdisplay mit Wellenform, neuer Reiter „Statistik“, Bluetooth-Audio in den Gerätelisten

**Hauptbildschirm fest und aufgeräumt**
- Die Funk-Ansicht **blättert nicht mehr**: oben das Funkdisplay, darunter füllt die **PTT-Taste** den restlichen Platz. Höhen
  und Abstände richten sich nach der Fenstergröße (Desktop, Tablet, Handy, PoC).
- Die Liste „Zuletzt gehört“ und die aufklappbaren Instrumente sind vom Hauptbildschirm verschwunden – die letzten Sprecher
  stehen jetzt **im Funkdisplay** (Zeile *ZULETZT* mit Uhrzeit, Rufzeichen, Dauer), alles Weitere im Reiter Statistik.
- Die Geräte-Karte (BT-Taste, Headset) mit Knöpfen ist vom Hauptbildschirm entfernt. Stattdessen zeigt das Display eine
  **kleine Bluetooth-Zeile ohne Knöpfe**: PTT-Taste mit Verbindungspunkt, Signalstärke und Akku sowie verbundene
  Bluetooth-Audiogeräte mit Akku.

**Pegel live als Wellenform**
- *Pegel live* zeichnet jetzt eine **saubere, gespiegelte Wellenform** – ein Balken je 20-ms-Rahmen, im Takt des Bildschirms
  (Ticker) und damit **so schnell wie die Pegelanzeige**. Grundlage ist ein neuer Verlaufspuffer der Pegelquellen
  (`LevelSource.history`/`recent()`), der beim Empfang die Wiedergabeverzögerung berücksichtigt.

**Einheitliche Farben**
- **RX blau** (#3D9BFF), **TX magenta** (#FF2DD1) – überall: LEDs, Sprecherkarte, Wellenform, PTT-Taste beim Senden,
  „spricht gerade“ in der Stationsliste, Grafen und Tabellen.
- **Grün/Gelb/Rot** nur noch für Zustände: NET, MIC, BT, Verbindungsstatus und Qualitätsbewertung. Die LED *HEADSET* entfällt
  (die Info steht in der Bluetooth-Zeile).

**Neuer Reiter „Statistik“**
- **Heute:** Durchgänge, Sprechzeit, empfangen, gesendet, Ø Verlust.
- **Audio:** Pegel live, **Pegel je Durchgang** (Ø-Pegel als Punkt, Spanne bis zur Spitze, RX/TX farbig, Bereich −30…−9 dB)
  und Kachel mit Live-Pegeln von Mikrofon und Empfang, Ø-Pegeln, höchster Spitze, Ø-Übersteuerung, Codec, AGC/Rauschsperre.
- **Netzwerk:** **Antwortzeit des Servers** als Kurve (neu gemessen: Zeit von der `P`-Abfrage bis zum ersten Antwortbyte,
  letzte 60 Werte), Jitter je Durchgang, **Verbindung** mit Server, Raum/Zugang, verbunden seit, **Neuverbindungen**,
  **empfangenen/gesendeten Daten**, verlorenen Paketen, Server-Version und Backup-Server.
- **Qualität:** Sprachqualität heute, Verlust der letzten Durchgänge und eine Erklärung der Bewertung.
- **Durchgänge heute:** vollständige Tabelle mit Uhrzeit, RX/TX, Rufzeichen und Name, Dauer, Ø-Pegel, Jitter, Verlust bzw.
  Übersteuerung und Qualität – Filter *Alle / Empfangen / Gesendet*. Auf schmalen Bildschirmen ohne Pegel- und Jitter-Spalte.
- Der Reiter ist auf allen Größen im Menü; ein Tipp auf die Statistik-Zeile im Funkdisplay öffnet ihn direkt.

**Bluetooth-Audio in den Gerätelisten**
- In *Audio → Wiedergabe → Ausgabegerät* und *Audio → Mikrofon* stehen verbundene **Bluetooth-Audiogeräte als eigener
  Eintrag** („Bluetooth: Name · Akku x %“). Die Auswahl schaltet die Wiedergabe bzw. das Mikrofon auf das Headset
  (Android: Kommunikationsgerät/SCO, iOS: Audio-Sitzung); am Rechner erscheinen Headsets wie gewohnt als Systemgeräte.

**Doku**
- Anleitung: Abschnitt 11 (Funkdisplay) neu mit Farben, Wellenform, ZULETZT- und Bluetooth-Zeile; neuer Abschnitt 14
  „Statistik“; Bluetooth-Audio in den Gerätelisten; Tabelle der Bildschirmgrößen aktualisiert. Alle Screenshots und
  Anleitungsbilder neu, dazu Handy- und Desktop-Bilder des Statistik-Reiters.

## [1.2.0] – 2026-11-26

### 🔄 Selbst-Update, läuft bei ausgeschaltetem Display weiter, schlankeres Funkdisplay

**Selbst-Update in der App**
- Neue Versionen werden **automatisch geladen und installiert** – ohne Handarbeit. Der Client wartet dafür auf einen ruhigen
  Moment (niemand spricht, nicht senden, zwei Minuten Pause bzw. nicht verbunden), startet danach neu und **verbindet sich
  wieder**, wenn er vorher verbunden war.
- **Windows:** ZIP wird entpackt, ein Hilfsskript wartet auf das Programmende, ersetzt die Dateien (mit Wiederholung, falls
  noch eine Datei gesperrt ist) und startet den Client neu.
- **Linux:** tar.gz wird entpackt, das Hilfsskript ersetzt die Dateien, **prüft und korrigiert die Berechtigungen**
  (Ordner 755, Dateien 644, Programm und Bibliotheken 755) und startet neu. Ist der Installationsordner nicht beschreibbar
  (z. B. systemweit unter /opt), meldet der Client das und bietet den Download an.
- **macOS:** ZIP wird mit `ditto` entpackt, das App-Bundle sicher ersetzt (mit Rückfall auf die alte Version), das
  Quarantäne-Kennzeichen entfernt und die App neu gestartet. Dafür ist die App-Sandbox aus (Verteilung außerhalb des App Store).
- **Android:** APK wird geladen und an den System-Installer übergeben (FileProvider, `REQUEST_INSTALL_PACKAGES`) – Android
  verlangt immer eine Bestätigung; beim ersten Mal führt der Client zur Freigabe „Apps aus dieser Quelle zulassen“.
  Installiert wird nur, wenn die App im Vordergrund ist.
- **iOS:** Apple erlaubt keine Selbst-Updates – dort bleibt der Link zum Release.
- Fortschritt (MB, Balken) unter *System → Update & Version*, Hinweis oben im Fenster, Knopf **„Jetzt installieren und neu
  starten“**; Schalter **„Updates automatisch laden und installieren“** (Standard: an).
- Getestet unter Linux mit einem echten Paket über HTTP: Download, Beenden, Austausch inklusive Rechten, Neustart.
- Neu: `tool/android-signing.sh` erzeugt einmalig einen festen Android-Signierschlüssel und legt die GitHub-Secrets an –
  Voraussetzung dafür, dass sich Android-Updates über die installierte Version installieren lassen.

**Läuft weiter, wenn Display bzw. Monitor ausgehen**
- **Bildschirm anlassen** ist jetzt standardmäßig **aus** – der Bildschirm darf ausgehen, der Client bleibt aktiv.
- **Rechner:** neuer Schalter **„Ruhezustand verhindern, solange verbunden“** (Standard: an). Windows über
  `SetThreadExecutionState`, macOS über eine IOKit-Energiezusicherung, Linux über `systemd-inhibit` – jeweils so, dass der
  **Monitor ausgehen darf**, das System aber nicht einschläft. Endet automatisch beim Trennen.
- **Android:** Vordergrunddienst mit Wake-Lock und WLAN-Sperre ab dem Verbinden (seit 1.1.0); zusätzlich fragt der Client beim
  ersten Verbinden **einmal** nach der Ausnahme von der Akku-Optimierung – ohne sie drosselt Android bei ausgeschaltetem Display.
- **iOS:** Hintergrund-Audio hält den Client bei gesperrtem Bildschirm aktiv.

**Schlankeres Funkdisplay**
- LED-Leiste flacher, ohne Zusatztext; Display mit **einer** Kopfzeile (Rufzeichen, Raum, Stationen, Status, Uhr) – Server,
  Codec und Zugang stehen im Tooltip statt in einer eigenen Zeile.
- Sprecherzeile niedriger (Avatar 36 px, Rufzeichen 20 px), weniger Innenabstand, kleinere Rundungen und Schatten.
- **Pegel live** neben dem Display so hoch wie das Display; auf schmalen Bildschirmen als flacher Streifen (74 px).
- **Statistik einklappbar** (Standard: zu): zugeklappt eine Zeile mit Durchgängen, Sprechzeit, Ø Verlust, Ø Jitter und
  Qualitätszählern; aufgeklappt die Instrumente und Tageswerte. Der Zustand wird gespeichert.
- Das Display ist damit auf dem Desktop rund halb so hoch wie in 1.1.0.

**Doku**
- Anleitung: Selbst-Update, „Bildschirm aus“, neue Bedeutung der Markierungen im Funkdisplay; alle Bilder neu.
- README: neue Funktionen, Android-Signierschlüssel mit Skript, Prüfung des Selbst-Updates.

## [1.1.0] – 2026-11-26

### 📻 Funkgerät-Anzeige wie beim N8-HotSpot, schnelle Pegel, Bluetooth im Blick, PoC-Funkgeräte und jede Bildschirmgröße

**Funkgerät-Anzeige (neu)**
- Die Mitte der Funk-Ansicht ist jetzt ein **Funkgerät im Stil der Live-Ansicht des N8-HotSpot**: Gehäuse mit Plakette
  „N8 · CLIENT · FRN“ und **LED-Leiste** – *RX* (grün, pulsiert beim Empfang), *TX* (rot; gelb blinkend, solange die Freigabe
  fehlt), *NET* (Verbindung; blinkt beim Verbinden), *MIC*, *BT* (Bluetooth-PTT-Taste) und *HEADSET* (Bluetooth-Audio).
- **LCD** mit Rasterzeilen: eigenes Rufzeichen, Server, Raum, Status-Plakette, Uhr; darunter der **Sprecher** mit Richtung
  (▼ RX / ▲ TX), Avatar, Rufzeichen in Display-Schrift, Name · Ort, Band und Typ, Pegel-Balken, **Verlust** (beim Senden:
  Übersteuerung) und Laufzeit; Fußzeile mit Codec (GSM 06.10 · 13 kbit/s), Zugang, Serverversion und Stationen.
  Im Ruhezustand „Bereit · Ruhe im Raum“ mit dem letzten Durchgang.
- **Pegel live**: Verlauf des laufenden bzw. letzten Durchgangs mit Zonen (zu leise / gut / zu laut) und Ø-Pegel.
- **Instrumente**: *Jitter (Netz)* je Durchgang, *Sprachqualität heute* (Anteil grün/gelb/rot, Ø und max. Verlust, Ø Jitter,
  Ø Pegel RX/TX, Pakete empfangen/gesendet, im Netz verloren) und *Letzte Durchgänge · Verlust* als Balken.
- **Tageswerte**: Durchgänge, Sprechzeit, empfangen, gesendet, Ø Verlust.
- **Qualitätsstatistik je Durchgang** (`lib/core/stats.dart`): Paketverlust aus Lücken zwischen den 200-ms-Paketen
  (gebündelt ankommende Pakete gleichen Lücken aus), Jitter der Ankunftszeiten, Ø- und Spitzenpegel, Übersteuerung beim Senden.
  Bewertung: grün unter 2 % Verlust und 90 ms Jitter, gelb bis 8 % / 220 ms, rot darüber.

**Pegelanzeigen schneller**
- Pegel werden jetzt **alle 20 ms** gemessen (vorher einmal je 200-ms-Paket) und mit **60 Bildern/s** gezeichnet:
  sofortiger Anstieg, ruhiger Abfall (28 dB/s), **Spitzenwert hält 1,2 s**, Segmente grün/gelb/rot.
- Der Empfangspegel ist **zeitlich an die Wiedergabe gekoppelt** (Puffer 250 ms) – die Anzeige läuft synchron zum Ton.

**Bluetooth**
- **BLE-PTT-Taste überwacht**: Name (auch aus gekoppelten Geräten und dem GAP-Gerätenamen), Modell (Geräteinformation),
  **Akkustand** (Battery Service, mit Meldungen und Abfrage alle 5 min), **Signalstärke** alle 15 s, Anzahl der Tastendrücke,
  letzter Tastendruck, verbunden seit; Anzeige in der neuen Karte **Geräte**, in der Statusleiste (Akku %) und als LED.
- Beim Suchen erscheinen **schon gekoppelte Tasten** zuerst („gekoppelt“) – auch wenn sie nicht mehr werben.
- Beim Anlernen werden Akku-, Namens- und Info-Dienste ausgeklammert – Akkumeldungen können nicht mehr als Tastendruck gelten.
- **Bluetooth-Audio**: verbundene Headsets/Lautsprecher mit **Akkustand** (Android), Profil und aktueller Ein-/Ausgabe;
  Aktualisierung bei jedem Verbinden/Trennen und jede Minute. Schalter **„Mikrofon und Ton über das Bluetooth-Headset“**
  (Freisprechprofil; Android `setCommunicationDevice`/SCO, iOS bevorzugter Eingang). Am Rechner werden Bluetooth-Geräte in
  den Gerätelisten erkannt.

**Hintergrundbetrieb verbessert**
- Android: Der Vordergrunddienst startet **beim Verbinden** (solange die App im Vordergrund ist – nur so darf er das Mikrofon
  nutzen) und bleibt auch während eines **Verbindungsneuaufbaus**; vorher startete er erst nach erfolgreicher Anmeldung und
  konnte nach einem Abbruch im Hintergrund nicht mehr starten. Die Benachrichtigung zeigt, **wer gerade spricht**.
- Android: **„Zurück“ schickt die App in den Hintergrund**, statt sie zu beenden (vorher wurde die Verbindung dabei getrennt);
  aus anderen Reitern führt „Zurück“ zuerst zum Funk-Reiter.
- iOS: Audio-Sitzung *Wiedergabe + Aufnahme* mit Bluetooth, Lautsprecher und Mischbetrieb wird beim Start und nach dem
  Einrichten des Mikrofons gesetzt – Voraussetzung für Hintergrund-Audio und Bluetooth-Headsets.

**PoC-Funkgeräte und jede Bildschirmgröße**
- **PTT-Taste von PoC-Geräten**: Der Client hört auf die üblichen PTT-Nachrichten (Inrico, Sonim, Runbo, Hytera, Caltta,
  Zello-kompatible u. a.) – **auch im Hintergrund**; eigene Nachrichtennamen unter *PTT & Tasten → Tastatur & Medientasten*,
  zuletzt empfangene Nachricht wird angezeigt.
- **Vier Ansichten** je nach Fenstergröße: groß (drei gleich hohe Spalten mit allen Instrumenten), Tablet (Funkgerät + Chat),
  Handy (Reiter, PTT unten als kompakte Leiste) und **PoC/kleine Displays ab 240×320** (einzeilige Kopfzeile, kompaktes
  Display mit LEDs, Raum, Uhr, Akku der BT-Taste, Sprecher, Pegel und Zeit, PTT füllt den Rest; Querformat nebeneinander).
- **Effekte reduzieren** (Glas-Unschärfe aus) für schwache Geräte; bei sehr kleinen Displays automatisch.
- Sichtbarer **Fokus** für Bedienung per Steuerkreuz/Tastatur.

**Optik**
- Neue Geräte-Karte mit Akkusymbol (Farbe nach Füllstand) und Signalbalken.
- PTT-Bereich auf dem Handy als Leiste (Taste links, Hinweise rechts) – mehr Platz für die Anzeige.
- Statusleiste zeigt Akku der BT-Taste und das Bluetooth-Audiogerät.

**Doku**
- Anleitung um „Funkgerät-Anzeige lesen“, „Bluetooth-Audio“ und „PoC-Funkgeräte und kleine Displays“ erweitert, neue Bilder
  (großer Bildschirm, Tablet, Handy quer, PoC 240×320 / 320×480 / quer); README mit neuen Funktionen und Bildern.

## [1.0.0] – 2026-11-26

### 🎉 Erste Version: FRN-Client für Windows, macOS, Linux, Android und iOS im Die-N8schicht-Design

**Sprechen**
- Große **PTT-Taste** auf dem Bildschirm – wahlweise *halten zum Senden* oder *umschalten (an/aus)*.
- **Tastatur-PTT** mit frei anlernbarer Taste (Standard: Leertaste; beim Tippen im Chat wird die Leertaste nicht als PTT gewertet).
  Auch Fußschalter, Headset-Tasten und Fernbedienungen, die sich als Tastatur oder Medientaste melden.
- **Bluetooth-PTT-Tasten (BLE)**: suchen, anlernen (gedrückt/losgelassen werden automatisch erkannt), automatisch wieder verbinden;
  eigenes Verhalten halten/umschalten.
- Sendewunsch mit Vorhalt: was vor der Freigabe gesprochen wird, geht nicht verloren (bis 10 s). Ohne Freigabe nach 3 s
  Hinweis „Raum belegt oder stumm geschaltet“.
- **Sendezeitbegrenzung** (Standard 180 s, einstellbar bis 10 min oder aus), **Freigabeton** und optionaler **Roger-Piep**.

**Hören**
- Aktiver Sprecher mit Rufzeichen, Name, Ort, Band, Laufzeit und Pegel; Karte grün beim Empfang, rot beim Senden – wie die
  Slots im DMR-Dashboard.
- Puffer von 250 ms gegen Netz-Schwankungen, Sprecherwechsel ohne Pause wird erkannt.
- **Zuletzt gehört** mit Uhrzeit und Dauer.

**Audio**
- **Mikrofon und Lautsprecher wählbar** auf allen Systemen (miniaudio), Geräte neu einlesen.
- Mikrofon-Verstärkung (±20 dB), **automatische Pegelregelung** (Ziel −18 dBFS), **Rauschsperre** mit Schwelle, weicher Begrenzer.
- Empfangslautstärke bis 200 %, Pegelanzeigen für Mikrofon und Empfang, **Mikrofon-Test**, Testton.

**Chat**
- Raum-Chat und **private Nachrichten** (Station antippen → „Private Nachricht“), eigene Reiter je Unterhaltung,
  Zähler für ungelesene Nachrichten im Menü und bei den Räumen, Server-Meldungen hervorgehoben.

**Räume & Stationen**
- Alle Räume des Servers, Wechsel mit einem Klick (automatisches Ab- und Anmelden).
- Stationszahl je Raum über das Dashboard eines ADN-FRN-Servers (`/api/live`), alle 30 s aktualisiert.
- Stationsliste mit Status (verfügbar / nicht verfügbar / abwesend), Typ (PC, Gateway, Crosslink), Band, stumm geschaltet,
  Sprecher hervorgehoben, eigene Station markiert. Eigener Status oben in der Kopfzeile wählbar.

**Verwalten (für ADMIN, OWNER, NETOWNER)**
- Stationen **stumm schalten / aufheben**, **sperren / entsperren**, **Admin-Rechte vergeben / entziehen**.
- Listen des Servers: Stumm, Gesperrt, Admins, **Zugangsliste** (E-Mail für den aktuellen Raum eintragen/entfernen).
- Rückfragen vor Sperren und Admin-Vergabe, alles im Protokoll.

**FRN-Konto (Benutzer & Zugang)**
- Rufzeichen, Name, E-Mail, Passwort, Ort („Ort - Ortsteil“), Land, Band, Beschreibung.
- Passwort im **Schlüsselbund** des Systems (Windows, macOS, Android, iOS); unter Linux verschleiert in den Benutzereinstellungen,
  weil libsecret ohne laufenden Secret Service das Programm abbrechen würde.
- **Passwort anfordern** beim FRN System Manager (wie `frn-register` von SvxLink bzw. N8 Crosslink) mit Prüfung der Angaben
  und verständlichen Antworten (angenommen, bereits registriert, abgelehnt).

**Netz, Ports & Domains**
- Mehrere **Server-Profile** (Name, Domain/IP, Port, Backup-Server und -Port, Standard-Raum); vorbelegt mit
  `frn.auf-der-nachtschicht.de` und `frn-backup.auf-der-nachtschicht.de`.
- Automatischer **Neuaufbau** der Verbindung mit steigender Wartezeit, abwechselnd Haupt- und Backup-Server;
  ein vom Server gemeldeter Backup-Server hat Vorrang. Falsches Passwort und Sperre werden erkannt und nicht endlos wiederholt.
- Netz-, Port- und Domain-Einstellungen gibt es ausschließlich in dieser Rubrik (wie in allen N8-Systemen).

**Design (gleich wie die N8-Portale)**
- Glas-Optik mit farbigen Lichthöfen, **Kopfzeile mit Menü und Statusleiste** nach Vorbild des ADN-FRN-Servers, immer die ganze
  Fensterbreite, symmetrische gleich hohe Blöcke.
- Einstellungen mit **Baum-Menü links**, Gruppen standardmäßig zugeklappt; auf dem Handy als aufklappbares „Menü“.
- Die **7 Farbprofile** (N8 Night, Ocean, Aurora, Ember, Violet, Graphite, Daylight) und **6 Schriften** (IBM Plex Sans,
  Inter, Barlow, Exo 2, Rajdhani, System; Zahlen in JetBrains Mono) der Portale, Größe der Oberfläche 80–140 %.
- Eigenes Logo im Stil von DMR Die N8schicht (Nachthimmel, Mond, „N8“, Handfunkgerät, Pille „CLIENT“) und **vollständiges
  Icon-Set** für alle Plattformen (Android-Mipmaps, iOS- und macOS-AppIcon, Windows-ICO, Linux-PNG, Favicon/Apple-Touch).
- Anpassung an die Bildschirmbreite: breit drei Spalten (Räume & Stationen · Aktiv, PTT, zuletzt gehört · Chat),
  schmal eigene Reiter Funk, Chat und Stationen mit großer PTT-Taste unten.

**Hintergrundbetrieb**
- **Android:** Vordergrunddienst (Typen mediaPlayback, microphone, connectedDevice) mit Benachrichtigung
  „N8 Client verbunden · Raum … · Stationen“, hält Prozess, WLAN und CPU wach; startet beim Verbinden, endet beim Trennen.
  Akku-Optimierung wird beim Einschalten zum Abschalten angefragt; Zustand unter *System → Berechtigungen*.
- **iOS:** Hintergrundmodi „audio“ und „bluetooth-central“ – verbunden bleiben, hören und BLE-PTT im Hintergrund.
- **Desktop:** läuft minimiert weiter. Schalter unter *System → Hintergrundbetrieb*.

**System**
- **Update-Prüfung** stündlich zur vollen Stunde über die GitHub-Releases, „Jetzt aktualisieren“ lädt das passende Paket,
  Änderungen werden angezeigt; Hinweis in der Statusleiste und im Menübaum.
- **Berechtigungen prüfen und korrigieren** (Mikrofon, Bluetooth, Benachrichtigungen, Audioausgabe) mit Neustart des Audios.
- **Absturzerkennung**: Fehler werden mit Stacktrace festgehalten und beim nächsten Start als Fenster gemeldet.
- Protokoll mit Kopieren-Knopf, Lizenzseite.
- **Vorführmodus** ohne Server (`N8_DEMO=1`) für Schulungen und Screenshots.

**Technik**
- Flutter 3.50 / Dart 3.14 – eine Codebasis für alle fünf Systeme; Android compileSdk 37, minSdk 24 (Android 7).
- **GSM 06.10 in reinem Dart**, portiert von libgsm (TU Berlin) inklusive WAV49-Rahmenformat; **bit-genau identisch** mit
  libgsm (Test mit Referenzdaten aus `tool/make_gsm_fixtures.py`). Rund 1,5 ms je 200-ms-Paket – keine native Codec-Bibliothek nötig.
- FRN-Protokoll nach SvxLink QsoFrn, N8 Crosslink und dem Java-FRN-Server 4.x (Befehlsformat der Moderation aus dessen
  Anfrage-Klassen), getestet gegen einen Test-Server (`test/frn_client_test.dart`).
- **Ausführbare Pakete im Release**: Windows-ZIP, macOS-ZIP, Linux-tar.gz mit Installer, Android-APK, iOS-IPA (unsigniert).
- **GitHub Actions** baut bei jedem Push Windows, macOS, Linux, Android und iOS (unsigniert) und veröffentlicht automatisch
  ein Release, sobald eine neue Version aus `pubspec.yaml` auf `main` landet (oder per Tag `v*`) – mit allen Paketen und
  diesem Changelog-Abschnitt. Optional eigener Android-Signierschlüssel über Secrets.
- Linux-Paket mit `install.sh` (Benutzer oder systemweit), der die **Berechtigungen prüft und korrigiert** und fehlenden
  Audiozugriff meldet, plus Startmenü-Eintrag und Symbol.

**Doku**
- README mit Funktionen, Bildern (Desktop und Handy), Installation je System, Selbst-Bauen, Aufbau und Protokoll-Kurzfassung.
- Bebilderte **Anleitung** in `docs/anleitung/de/` mit gelben, nummerierten Markierungen (Installieren, Konto, Passwort anfordern,
  Server, Funken, Audio, Tasten, Bluetooth, Verwalten, System, Handy, Fehlerbehebung).
