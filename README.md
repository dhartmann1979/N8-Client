<p align="center">
  <img src="assets/brand/icons/n8-client-256.png" width="150" alt="N8 Client Logo">
</p>

<h1 align="center">N8 Client</h1>
<p align="center"><b>FreeRadioNetwork (FRN) zum Sprechen, Chatten und Verwalten – im Die-N8schicht-Design.</b><br>
Ein Programm für <b>Windows · macOS · Linux · Android · iOS</b>.</p>

<p align="center">
  <a href="https://github.com/dhartmann1979/N8-Client/releases/latest">⬇️ Download</a> ·
  <a href="docs/anleitung/de/README.md">📘 Anleitung</a> ·
  <a href="CHANGELOG.md">📝 Änderungen</a> ·
  <a href="#selbst-bauen">🛠️ Selbst bauen</a>
</p>

<p align="center">
  <img src="docs/screenshots/desktop-funk.png" width="900" alt="N8 Client – Funk-Ansicht am Desktop: Räume und Stationen, aktiver Sprecher, PTT-Taste, Chat">
</p>

Der N8 Client ist der FRN-Client der N8schicht-Familie ([DMR Die N8schicht](https://dmr.die-n8schicht.de),
[ADN FRN Server](https://github.com/dhartmann1979/adn-frn-server), [N8 Crosslink](https://github.com/dhartmann1979/N8Crosslink),
[N8-HotSpot](https://github.com/dhartmann1979/N8-HotSpot)). Er sieht aus wie die Portale – Glas-Optik, Kopfzeile mit Statusleiste,
Baum-Menü in den Einstellungen, dieselben Farbprofile und Schriften – und läuft auf dem Rechner genauso wie auf dem Handy.
Jeder Einstellungs-Abschnitt und jede Seite lässt sich mit **⟲ Standard** auf die Werkseinstellung zurücksetzen.

---

## Funktionen

| | |
|---|---|
| 📻 **Funkgerät-Anzeige** | Wie beim N8-HotSpot, fest und ohne Blättern: LED-Leiste (RX, TX, NET, MIC, BT), LCD mit Sprecher, Pegel und Verlust, **Pegel live als Wellenform** im 20-ms-Takt, **letzte Sprecher**, kleine **Bluetooth-Info** mit Akku. RX blau, TX magenta |
| 📈 **Statistik** | Eigener Reiter mit Grafen zu **Audio** (Wellenform, Pegel je Durchgang), **Netzwerk** (Antwortzeit, Jitter, Neuverbindungen, Datenmenge) und **Qualität** sowie allen Durchgängen des Tages mit Messwerten |
| 🎙️ **Sprechen** | Große PTT-Taste (halten oder umschalten), auf Wunsch **VOX – Senden per Stimme** (PTT & Tasten, Standard: aus) mit **Betriebsart QRV / QRL (nur hören) / QRT (stumm, inkognito)** direkt an der Taste, Tastatur-PTT mit frei anlernbarer Taste, **Bluetooth-PTT-Tasten** (BLE anlernen; Tasten, die als Tastatur/Medientaste melden, über „Tastatur & Medientasten“ – unter Android ab 1.81.0 auch Headset-Medientasten im Hintergrund, kurzer Druck = Senden an/aus, und „Zuletzt empfangen“ zeigt jede Bluetooth-Taste) |
| 🔊 **Audio** | Mikrofon und Lautsprecher **wählbar**, Verstärkung, automatische Pegelregelung (AGC), Rauschsperre, Lautstärke, schnelle Pegelanzeigen (20 ms, Spitzenwert), Mikrofon-Test, **Schnelltest: 5 s aufnehmen und sofort abspielen** mit Pegelbewertung, Freigabeton und Roger-Piep – alles auf einer Seite |
| 🎧 **Bluetooth** | **Überwachte BT-PTT-Taste** mit Name, Modell, **Akku**, Signalstärke und Tastendrücken – ist sie verbunden, ersetzt auf Handy und Tablet ein **Leistungs-Panel** mit Grafen (Ping, Jitter, Verlust, Qualität, Heute) die PTT-Taste; **Status-LEDs** (RX/TX) an Bluetooth-Mikrofonen; **Lautsprechermikrofone mit PTT über SPP** (`+PTT=P/R`, Zello-Format) und im System gekoppelte BLE-Tasten (z. B. TIDRADIO TID-PTT); **nur verbundene, aktive Bluetooth-Audio-Geräte**, je Gerät eine Karte mit Profilen, Akku, „Ton aktiv“ und den Knöpfen *Ton hier* / *Ton + Mikrofon hier* – bei mehreren Geräten trifft die Auswahl über die Geräteadresse immer das richtige; Senden erst, wenn das Headset-Mikrofon wirklich aktiv ist; Headset-Sprachverbindung **nur bei Bedarf** (wenig Bluetooth-Verkehr); **Bluetooth-Headsets** mit Akku (Android) direkt in den Gerätelisten; Modus **Ton (Medien, A2DP)** oder **Headset: Ton + Mikrofon** (Freisprechprofil, Wiedergabe als Sprachanruf, Mikrofon am Headset) |
| 📟 **PoC & jede Bildschirmgröße** | Eigene Ansichten für Desktop, Tablet, Handy hochkant und **quer** und **PoC-Funkgeräte** ab 240×320; **PoC-Geräte werden erkannt** (Hersteller, Modell, PTT-Taste, PoC-App; übersteuerbar) – große PTT-Schaltfläche weg, Infos nach Displaygröße, auf Touch-PoCs (z. B. Hytera P50) **flache PTT-Leiste** (ab 1.80.0); **Hytera-Profil** (PNC/PDC/PTC/P50/P60: Nachrichten + Tastencode 634), **Motorola-LEX-Profil** (ab 1.77.0), Taste anlernen (auch Tasten ohne Keycode über den Scancode, z. B. `s744`), Bedienung per Steuerkreuz; **Mini-Ansicht 160×128** (ELINK YM-258) im **N8-GD-88-Stil** mit dB-Meter aus dem Audiopegel (ab 1.63.0) und MIC-Pegel beim Senden, Statuszeile mit WLAN- und Mobilfunk-Empfang, Akku (ab 1.74.0 live vom Kernel) und Uhr, FRN und QRV als Kästchen im Funkdisplay, jeder Zustand mit Klartext, was los ist und was zu tun ist (ab 1.72.0), PIN fürs Programmieren bildschirmfüllend, ganz ohne Touch mit Seiten, Menü und Konto-Eingabe, **Vollbild** ohne Android-Leisten, **als Startbildschirm (Home-App)** einrichtbar; **Status-LED** des Funkgeräts (rot senden, grün empfangen, Bereitschaft – Farben/Muster je Zustand, Auto-Erkennung, LED-Test, ab 1.58.0 Farbe je LED von Hand zuordnen und einzeln testen, ab 1.69.0 auf ELINK-Geräten über die Firmware (Rot senden, Grün empfangen), rote Lade-Anzeige erkennen, Diagnose kopieren; ab 1.71.0 **gelb blinkend bei Benachrichtigungen**); **Tastenbeleuchtung** glimmt beim Laden, leuchtet bei vollem Akku und faded nach Tastendruck aus, **Mini-Menü „Display“** mit Helligkeit und Schoner-Helligkeit (ab 1.71.0) und **Zeit bis Display aus** (ab 1.76.0, auch in der CPS); **PTT-Taste ersetzt Zello** – sendet auch im Hintergrund oder bei geschlossenem Client (Bedienungshilfe, Zello-kompatible Nachrichten), Autostart; **Beenden** im Mini-Menü, in der vollen Ansicht und in der Benachrichtigung – auch auf PoCs ohne App-Übersicht (ab 1.66.0); **Bluetooth-PTT-Knopf im Mini-Menü suchen und anlernen** (ab 1.82.0, z. B. Hytera P50) |
| 🚦 **Kuando Busylight** | USB-Statuslicht **Busylight Alpha/Omega** (Linux, Windows, ab 1.79.0): Farbe und Muster je Zustand (Senden, Empfang, Bereit, **ungelesene Nachricht**, Verbindet, Getrennt), **Klingeltöne bei Ereignissen** (private Nachricht, Nachricht im Raum, Empfang, Verbindung verloren, Verbunden) mit Dauer und Lautstärke, Helligkeit, alles mit ▶ am Gerät testbar; erkennt das Busylight beim Einstecken, Keep-alive, Licht aus beim Beenden; udev-Regel in Paketen, install.sh und *Berechtigungen* |
| 🚗 **Android Auto** | Ab 1.83.0 als Audio-App im Auto: **selbst gezeichnetes Funkbild** im N8-Design (Stile *Funkdisplay*, *Großes Rufzeichen*, *N8-Karte*; Akzentfarbe, Hintergrund, Inhalte wählbar), Sprecher, Kanal, Zustand, Pegel, roter Rahmen beim Senden; **Lenkrad Play/Pause = Senden**, Weiter/Zurück = Kanal; eigene Knöpfe (Senden, QRV/QRL/QRT, Heimkanal, Verbinden, APRS-Bake) und Reiter (Kanäle, Räume, Stationen, Gehört) in eigener Reihenfolge; Sendedauer begrenzt; Live-Vorschau in den Einstellungen, im Codeplug |
| 🛠️ **Gerät programmieren (CPS)** | Am Rechner PoC-Geräte einrichten wie mit einer Funkgeräte-CPS: per **USB (ADB)** oder **WLAN** lesen und schreiben (Bestätigung am Gerät), **Kanalliste**, **Tastenbelegung kurz/lang** (Kanal ±, Tastensperre, Taschenlampe, App …), **Drehknopf** für Kanal oder Lautstärke, **Profile** (.n8cp) und FRN-Daten aus dem Desktop-Client übernehmen; **Status-LED** einstellen und am Gerät testen, **LED-Schnittstellen der Firmware per USB suchen** bzw. die LED im Rechte-Check **für den Client freigeben** (Root, ab 1.69.0); **Gerät einrichten**: auslesen (Modell, Android, Display, Apps, Startbildschirm, PTT-Empfänger, Zello-Reste) und mit einem Klick PTT, Startbildschirm und Rechte auf den N8 Client legen; **Fernwartung** mit Live-Bild, Klicks, Tasten, Text und PTT sowie **Berechtigungs-Check** (alle Rechte prüfen und per ADB korrigieren). Ab 1.45.0 holt der Rechner den Client am Gerät selbst nach vorn, die Bestätigung weckt das Display und geht auch mit den Softtasten. Ab 1.47.0 **alle Einstellungen** des Clients und die **Mini-Ansicht** (Seiten, Bausteine, Reihenfolge) mit Live-Vorschau 160×128. Ab 1.68.0 **findet der Client die Geräte im WLAN selbst** (Liste statt IP abtippen) und **programmiert auch am Smartphone/Tablet** (Android/iOS, über WLAN mit PIN) |
| 📐 **Echte Displayauflösung** | Unter Android wählt der Client die Ansicht (Mini, PoC, Handy, Tablet) nach den **Pixeln und der Diagonale, die das System meldet** – auch wenn ein PoC-Gerät eine unpassende Pixeldichte angibt (ab 1.45.0) |
| 💬 **Chat** | Raum-Chat und **private Nachrichten** an einzelne Stationen, Zähler für ungelesene Nachrichten, Server-Meldungen, **Chat leeren** (Raum, privat oder alle) |
| 🏠 **Räume** | Raum-Auswahl als **Dropdown** – links über der Stationsliste und direkt im Funkdisplay (Raumname antippen), Stationszahl je Raum (bei Servern mit ADN-FRN-Dashboard), ungelesene Nachrichten anderer Räume |
| 👥 **Stationen** | Rufzeichen, Name, Ort, Band, Typ (PC/Gateway/Crosslink), Status, stumm geschaltet, wer gerade spricht; **Rolle (Owner, Raum-Owner, Admin)** und **N8-Abzeichen** für Stationen mit N8-Client – in der Liste und im Stations-Fenster sowie unter 🛡️ Verwalten (Server mit N8-Portal ab 2.46, zuverlässig ab 2.47.1); ob die Kennung angekommen ist, zeigt *Konto & Server* |
| 🛡️ **Verwalten** | Für Admins/Owner: Stationen **stumm schalten / aufheben, sperren / entsperren**, **Admins vergeben / entziehen** (Owner, Raum-Owner und Admins; ab 1.34.0 mit Bestätigung oder klarer Fehlermeldung; ab 1.35.0 Abzeichen 👑 ⭐ 🛡️ nach der Admin-Liste des FRN-Servers), Zugangsliste und **Senderechte** pflegen, **Zugangs- und Senderechte-Kontrolle** ein/aus |
| 🛰️ **APRS-Position** | Mit GPS meldet der Client die Position **smart** (SmartBeaconing: im Stand selten, in Fahrt und Kurven öfter) an APRS-IS – voreingestellt `aprs.die-n8schicht.de`, Server wählbar – mit **FRN-Raum, Server, Gerät und Version** als Status; SSID, Symbol, Kommentar, Passcode, Verschleierung der Position; GPS über Android-GPS (auch ohne Google-Dienste), CoreLocation, Windows-Standortdienst oder gpsd; ab 1.65.0 Rufzeichen aus dem FRN-Konto, Ortung zusätzlich über WLAN/Bluetooth/Mobilfunk und Standort einschalten (PoC mit Root); Standard aus (ab 1.56.0) |
| 🔑 **FRN-Konto** | Rufzeichen, Name, E-Mail, Passwort (im Schlüsselbund), Ort, Land, Band – und **Passwort anfordern** direkt beim FRN System Manager |
| 🌐 **Konto & Server** | Unter *Benutzer & Zugang* auf einer Seite: mehrere **Server-Profile**, Port, **Backup-Server** mit automatischem Ausweichen, automatischer Neuaufbau der Verbindung, Passwort anfordern, System Manager |
| 📻 **Funkgerät-Designs** | 7 Designs nach Vorbild echter Funkgeräte – N8 Nacht, Bernstein-LCD, Grün-LCD, OLED Schwarz, Feldfunk Oliv, Arktis Weiß, Röhre & Holz – mit Gehäusestruktur, Schrauben, Display-Einfassung, Glasreflexion und 7-Segment-Ziffern; Auswahl mit Vorschaubildern und Live-Vorschau |
| 🧩 **Eigene Anordnung** | Funk-Ansicht aus Blöcken frei gestalten – **Bearbeiten-Modus** mit Ziehen, Tauschen, Größe am Griff, einrastendem Raster und Live-Vorschau; **Block antippen oder lange drücken** öffnet ein Menü mit Vorschaubildern (Block tauschen, Design des Funkgeräts, Anzeige); eigenes Layout je **Desktop, Tablet, Handy hochkant und quer**; **Vorlagen** mit Vorschaubild (Cockpit, Leitstelle, Chat-Funk …), eigene Layouts speichern, kopieren und einfügen; Inhalt des Funkgeräts wählbar |
| 🌈 **Anzeige wählbar** | Funkdisplay als **Wellenform**, **Spektrum-Analyzer**, **Wasserfall** (wie ein FM-Signal bei OpenWebRX+: Träger in der Mitte, die Lautstärke schlägt nach links und rechts aus), **VU-Meter** oder **Oszilloskop** – hörsynchron, in den Farben des Designs, bewegt sich nur bei Ton (der Wasserfall läuft ruhig weiter); am Handy hochkant **groß als Hintergrund der PTT-Taste** bzw. des Zustands der Bluetooth-Taste |
| 🔆 **Kontrast** | Alle Schriften, Zeiger, Balken und Statusfarben im Display werden je Design auf mindestens 4,5 : 1 (Text) bzw. 3 : 1 (Grafik) gebracht – auch auf Bernstein-, Grün- und Arktis-Displays gut lesbar |
| 🗄️ **Daten & Cache (SQLite)** | Stationen, Durchgänge, Chat-Verlauf, **Profilbilder von FreeRadioID.net** (je DMR-ID, feste Adresse, 192 px) und FreeRadioID-Stammdaten lokal gespeichert; Aufbewahrung einstellbar, einzeln löschbar oder **Purge**; **räumt sich selbst auf** (alle 6 h: alte Einträge, auto_vacuum, Indizes, `PRAGMA optimize`, bei Bedarf VACUUM) und lässt sich **optional verschlüsseln** (SQLite3 Multiple Ciphers, Assistent mit Salz, Standard aus) |
| 🎙️ **Mikrofon-Wächter** | Nach Bluetooth-Trennen/-Verbinden öffnet der Client das Mikrofon selbst neu – keine stummen Durchgänge mehr |
| 🎨 **Darstellung** | **14 Stilvorlagen** (Farbprofil + Funkgerät-Design + Anzeige + Schrift in einem Griff), die 7 Farbprofile der N8-Portale (N8 Night, Ocean, Aurora, Ember, Violet, Graphite, Daylight), 6 Schriften, Größe der Oberfläche – alles auf einer kompakten Seite |
| 📡 **Betriebsart & Gateway** | **Client**, **Crosslink** oder **Gateway** – mit passendem Client-Typ und Band (z. B. `446.00625FM CTC88.5`). Im Gateway-Betrieb hängt ein Funkgerät an der Soundkarte: Empfang aus FRN tastet das Funkgerät, öffnet dessen Squelch, wird nach FRN gesendet. PTT und Squelch über **COM-Port** (RTS/DTR, CTS/DSR/DCD/RI), **USB-Soundkarte mit CM108/CM119** (GPIO, z. B. URI, AIOC, Digirig Lite – auch an Android per USB-OTG) oder **VOX** als Notlösung (ein-/abschaltbar, Standard: aus); Nachlauf, Sperre gegen Rückkopplung, Höchstdauer, Live-Status |
| 🖥️ **Hardware-Infos** | Unter *Update & Version*: Gerät, System, Prozessor, Arbeitsspeicher, Bildschirm – auf allen Plattformen, zum Kopieren für Fehlermeldungen |
| 🌙 **Hintergrund** | Bleibt verbunden, gibt Durchgänge wieder und reagiert auf die Bluetooth-Taste, auch wenn die App nicht im Vordergrund ist – Android über einen Vordergrunddienst mit Benachrichtigung, iOS über Hintergrund-Audio, am Desktop minimiert |
| 🔄 **Selbst-Update** | Lädt neue Versionen selbst und installiert sie in einer ruhigen Minute, startet neu und verbindet sich wieder – Windows, macOS, Linux ohne Zutun, Android mit einer Bestätigung. Setzt dabei immer **Rechte und Icons** neu (Linux: Startmenü und Icon-Set für GNOME/KDE, systemweite Installationen per pkexec; Windows: Startmenü-Verknüpfung; macOS: Dock-Icon). Fehlt die Startmenü-Verknüpfung oder das Icon, repariert der Client das ab 1.33.0 bei jedem Start selbst. Ab 1.42.0 standardmäßig **nur über WLAN oder LAN** – über Mobilfunk oder Handy-Hotspot wartet das Update, bis wieder WLAN da ist |
| 📦 **Paket-Installationen** | Erkennt, ob der Client über eine Paketquelle installiert wurde – apt/dpkg, dnf/rpm, pacman, AUR, Flatpak, Snap, Nix, Homebrew, MacPorts, Mac App Store, Microsoft Store, winget, Chocolatey, Scoop, Google Play, F-Droid u. a. Dann ist das Selbst-Update gesperrt, der System-Paketmanager bringt die Updates, und *Update & Version* nennt den passenden Befehl |
| 🌙 **Display aus** | Läuft weiter, wenn Bildschirm/Monitor ausgehen: Android-Vordergrunddienst, iOS-Hintergrund-Audio, am Rechner wird der Ruhezustand verhindert (Monitor darf aus) |
| ⚙️ **System** | Update-Prüfung stündlich zur vollen Stunde, Protokoll, Absturzerkennung mit Hinweis beim nächsten Start |
| 🛡️ **Berechtigungen** | Genaue Prüfung auf **allen fünf Plattformen** – Mikrofon, Bluetooth, Hintergrund, Datenschutz-Schalter, Programm- und Datenordner, Download-Sperre, Netzwerk zum Server – getrennt nach *nötig* und *Zusatzfunktion*, mit Knopf zum Beheben je Punkt, automatischer Neuprüfung nach den Systemeinstellungen und Hinweis in der Kopfzeile, wenn etwas Nötiges fehlt; Updates holen sich fehlende Schreibrechte selbst (pkexec, UAC, Administrator-Passwort) |

**Technik:** Flutter (Dart) – eine Codebasis für alle fünf Systeme. Der FRN-Sprachcodec **GSM 06.10** ist in reinem Dart
umgesetzt und **bit-genau identisch mit libgsm** (Test gegen Referenzdaten), daher braucht der Client keine native Codec-Bibliothek.
Audio läuft über miniaudio (flutter_soloud / flutter_recorder), Bluetooth über universal_ble.

## Bilder

**Funkgerät-Designs** (Darstellung → Stilvorlagen bzw. Block-Menü des Funkgeräts):

<p align="center"><img src="docs/screenshots/designs.png" width="900" alt="Alle Funkgerät-Designs"></p>

**Anzeigen „Pegel live“** – Wellenform, Spektrum, Wasserfall, VU-Meter, Oszilloskop:

<p align="center"><img src="docs/screenshots/anzeigen.png" width="900" alt="Die fünf Anzeigen"></p>

| Daten & Cache (SQLite) | Wasserfall am Handy (OLED) |
|---|---|
| <img src="docs/screenshots/desktop-cache.png" width="520" alt="Daten und Cache"> | <img src="docs/screenshots/handy-wasserfall.png" width="170" alt="Wasserfall"> |

| Auswahl mit Vorschaubildern | Handy: Feldfunk Oliv | Handy: Röhre & Holz beim Senden |
|---|---|---|
| <img src="docs/screenshots/desktop-design.png" width="440" alt="Funkgerät-Design wählen"> | <img src="docs/screenshots/handy-design.png" width="170" alt="Feldfunk Oliv"> | <img src="docs/screenshots/handy-design-tx.png" width="170" alt="Röhre und Holz"> |

| Desktop | |
|---|---|
| <img src="docs/screenshots/desktop-status.png" width="440" alt="Betriebsart QRV QRL QRT"><br>Betriebsart QRV · QRL · QRT an der PTT-Taste | <img src="docs/screenshots/handy-qrt.png" width="170" alt="QRT"><br>Handy in QRT (stumm) |
| <img src="docs/screenshots/desktop-station.png" width="440" alt="Stations-Fenster"><br>Stations-Fenster: Rolle und N8-Client | <img src="docs/screenshots/handy-station.png" width="170" alt="Station am Handy"><br>Dasselbe am Handy |
| <img src="docs/screenshots/desktop-raum.png" width="440" alt="Raum-Dropdown"><br>Raum wechseln über das Dropdown | <img src="docs/screenshots/desktop-senden.png" width="440" alt="Senden"><br>Senden – TX magenta, Wellenform und Zeit |
| <img src="docs/screenshots/desktop-verwalten.png" width="440" alt="Verwalten"><br>Verwalten – stumm, sperren, Admin | <img src="docs/screenshots/desktop-gross.png" width="440" alt="1920×1080"><br>Großer Bildschirm (1920×1080) |
| <img src="docs/screenshots/desktop-konto.png" width="440" alt="FRN-Konto"><br>Einstellungen → Konto & Server | <img src="docs/screenshots/desktop-server.png" width="440" alt="Server"><br>Konto & Server → Profile & Server |
| <img src="docs/screenshots/desktop-vox.png" width="440" alt="VOX"><br>PTT & Tasten → VOX (Senden per Stimme) | <img src="docs/screenshots/desktop-zuruecksetzen.png" width="440" alt="Zurücksetzen"><br>⟲ Standard: Abschnitt auf Werkseinstellung |
| <img src="docs/screenshots/desktop-audio.png" width="440" alt="Audio"><br>Audio mit Schnelltest (aufnehmen & abspielen) | <img src="docs/screenshots/desktop-bluetooth.png" width="440" alt="Bluetooth"><br>PTT & Tasten → Bluetooth-Taste |
| <img src="docs/screenshots/desktop-darstellung.png" width="440" alt="Darstellung"><br>Darstellung – Stilvorlagen und Funk-Ansicht | <img src="docs/screenshots/desktop-daylight.png" width="440" alt="Daylight"><br>Farbprofil „Daylight“ |
| <img src="docs/screenshots/desktop-betriebsart.png" width="440" alt="Betriebsart"><br>Betriebsart: Client, Crosslink, Gateway | <img src="docs/screenshots/desktop-gateway.png" width="440" alt="Gateway"><br>Gateway: COM-Port, CM108, VOX, Live-Status |
| <img src="docs/screenshots/desktop-impressum.png" width="440" alt="Impressum"><br>System → Über → ⚖️ Impressum | <img src="docs/screenshots/desktop-datenschutz.png" width="440" alt="Datenschutz"><br>System → Über → Datenschutzerklärung der App |
| <img src="docs/screenshots/desktop-status-led.png" width="440" alt="Status-LED"><br>PTT & Tasten → Status-LED des Geräts (PoC) | <img src="docs/screenshots/desktop-cps-led.png" width="440" alt="CPS Status-LED"><br>Programmieren → Status-LED mit Suche per USB |
| <img src="docs/screenshots/desktop-cps-einrichten.png" width="440" alt="Gerät einrichten"><br>Programmieren → Gerät einrichten (Zello ersetzen) | <img src="docs/screenshots/desktop-cps-rechte.png" width="440" alt="Fernwartung"><br>Programmieren → Fernwartung mit Live-Bild und Berechtigungs-Check |

| PoC-Funkgeräte & kleine Displays | | | |
|---|---|---|---|
| <img src="docs/screenshots/poc-240x320.png" width="150" alt="240×320"> | <img src="docs/screenshots/poc-320x480.png" width="170" alt="320×480"> | <img src="docs/screenshots/poc-senden-320x480.png" width="170" alt="Senden"> | <img src="docs/screenshots/poc-quer-480x320.png" width="250" alt="Querformat"> |
| 240×320 | 320×480 | Senden | Querformat |
| <img src="docs/screenshots/poc-hytera-240x320.png" width="150" alt="Hytera 240×320"> | <img src="docs/screenshots/poc-hytera-320x480.png" width="170" alt="Hytera 320×480"> | <img src="docs/screenshots/poc-hytera-360x640.png" width="170" alt="Hytera 360×640"> | <img src="docs/screenshots/poc-hytera-quer-480x320.png" width="250" alt="Hytera quer"> |
| Hytera erkannt: knapp | mittel | ausführlich | quer |
| <img src="docs/screenshots/mini-ym258-funk.png" width="240" alt="YM-258 Funk"> | <img src="docs/screenshots/mini-ym258-senden.png" width="240" alt="YM-258 Senden"> | <img src="docs/screenshots/mini-ym258-raeume.png" width="240" alt="YM-258 Räume"> | <img src="docs/screenshots/mini-ym258-menue.png" width="240" alt="YM-258 Menü"> |
| ELINK YM-258 (160×128): Empfang | Senden | Kanäle (OK wechselt) | Menü (Startbildschirm, Apps, Konto) |
| <img src="docs/screenshots/mini-ym258-bereit.png" width="240" alt="YM-258 Bereit"> | <img src="docs/screenshots/mini-ym258-kanal.png" width="240" alt="YM-258 Kanal-Vorwahl"> | <img src="docs/screenshots/mini-ym258-info.png" width="240" alt="YM-258 Info"> | <img src="docs/screenshots/mini-ym258-qrl.png" width="240" alt="YM-258 QRL"> |
| Bereit mit Kanalnummer | Kanal-Vorwahl ▲▼ + OK | Info-Seite | QRL, schwacher Akku |

| Reiter Statistik – Audio, Netzwerk, Qualität | Tablet (1024×768) |
|---|---|
| <img src="docs/screenshots/desktop-statistik.png" width="520" alt="Statistik-Reiter mit Grafen zu Audio, Netzwerk und Qualität"> | <img src="docs/screenshots/tablet.png" width="360" alt="Tablet"> |

| Handy | | | | | |
|---|---|---|---|---|---|
| <img src="docs/screenshots/handy-funk.png" width="170" alt="Funk"> | <img src="docs/screenshots/handy-senden.png" width="170" alt="Senden"> | <img src="docs/screenshots/handy-chat.png" width="170" alt="Chat"> | <img src="docs/screenshots/handy-stationen.png" width="170" alt="Stationen"> | <img src="docs/screenshots/handy-statistik.png" width="170" alt="Statistik"> | <img src="docs/screenshots/handy-verwalten.png" width="170" alt="Verwalten"> |
| Funk | Senden | Chat | Räume & Stationen | Statistik | Verwalten (Admins) |

| Handy quer – Anzeige rechts hinter der PTT-Taste | Handy quer mit Bluetooth-PTT-Taste – Zustand unter der Anzeige |
|---|---|
| <img src="docs/screenshots/handy-quer.png" width="440" alt="Handy quer: Funkgerät links, PTT rechts"> | <img src="docs/screenshots/handy-quer-bt.png" width="440" alt="Handy quer mit BT-Taste: Leistungs-Panel statt PTT"> |

**Eigene Anordnung** – Bearbeiten-Modus und Vorlagen:

<p align="center"><img src="docs/screenshots/desktop-bearbeiten.png" width="900" alt="Anordnung bearbeiten"></p>

**Block-Menü** – Block antippen oder lange drücken: tauschen, Design und Anzeige mit Vorschaubildern:

<p align="center"><img src="docs/screenshots/desktop-design.png" width="900" alt="Block-Menü des Funkgeräts mit Designs und Anzeigen"></p>

| Leitstelle (Desktop) | Cockpit (Tablet, Bernstein) |
|---|---|
| <img src="docs/screenshots/desktop-leitstelle.png" width="440" alt="Vorlage Leitstelle"> | <img src="docs/screenshots/tablet-cockpit.png" width="360" alt="Vorlage Cockpit am Tablet"> |

| Bearbeiten am Handy | Cockpit | Chat-Funk (OLED) | Handy quer: Chat-Funk |
|---|---|---|---|
| <img src="docs/screenshots/handy-bearbeiten.png" width="170" alt="Bearbeiten am Handy"> | <img src="docs/screenshots/handy-cockpit.png" width="170" alt="Cockpit"> | <img src="docs/screenshots/handy-chatfunk.png" width="170" alt="Chat-Funk"> | <img src="docs/screenshots/handy-quer-chat.png" width="380" alt="Quer: Chat-Funk"> |

**Hochkant: die Anzeige groß hinter der PTT-Taste** – bzw. hinter dem Zustand der Bluetooth-Taste:

| VU-Meter | Oszilloskop beim Senden (Röhre & Holz) | Mit BT-Taste | Mit BT-Taste, Spektrum (Bernstein) | Einstellungen: Übersicht mit Suche |
|---|---|---|---|---|
| <img src="docs/screenshots/handy-vu.png" width="170" alt="VU-Meter hinter der PTT-Taste"> | <img src="docs/screenshots/handy-oszi-senden.png" width="170" alt="Oszilloskop beim Senden"> | <img src="docs/screenshots/handy-bt.png" width="170" alt="Handy mit BT-Taste"> | <img src="docs/screenshots/handy-bt-spektrum.png" width="170" alt="BT-Taste mit Spektrum"> | <img src="docs/screenshots/handy-menue.png" width="170" alt="Einstellungen am Handy: Übersicht mit Suche"> |

## Download & Installation

Fertige Pakete stehen bei jedem Release unter **[Releases](https://github.com/dhartmann1979/N8-Client/releases/latest)**
(gebaut von GitHub Actions, siehe `.github/workflows/build.yml`):

| System | Datei | Installation |
|---|---|---|
| Windows 10/11 (x64) | `N8-Client-…-windows-x64.zip` | Entpacken (ganzen Ordner behalten), `n8_client.exe` starten. Solange das Paket nicht signiert ist, warnt SmartScreen: *Weitere Informationen → Trotzdem ausführen* (siehe [Signieren](docs/signieren.md)). Ab 1.54.0 liegt die C++-Laufzeit im Paket – ein Redistributable ist nicht mehr nötig. Ist die **Intelligente App-Steuerung** eingeschaltet, blockiert Windows das unsignierte Paket ohne Rückfrage. Startet der Client nicht, steht der Grund in `%APPDATA%\Die N8schicht\N8 Client\start.log`. |
| macOS 12+ | `N8-Client-…-macos.zip` | Entpacken, „N8 Client“ in *Programme* ziehen. Da nicht notarisiert: beim ersten Start **Rechtsklick → Öffnen**. Mikrofon-Freigabe bestätigen. |
| Linux DEB / RPM / Arch | `n8-client_…_amd64.deb`, `n8-client-….x86_64.rpm`, `n8-client-…-x86_64.pkg.tar.zst`, `N8-Client-…-PKGBUILD` | Mit dem Paketmanager installieren oder die **signierte Paketquelle der N8schicht** einbinden (apt, dnf/zypper, pacman) – Anleitung je Distribution unter [N8-Software → N8-Client](https://www.auf-der-nachtschicht.de/software/client). Updates kommen dann mit den System-Updates. Arch/CachyOS/Manjaro auch aus dem **AUR**: `yay -S n8-client-bin` ([docs/aur.md](docs/aur.md)). |
| 🍓 Linux ARM64 (Raspberry Pi 4/5 mit 64-Bit-System, ARM-Notebooks) | `n8-client_…_arm64.deb`, `n8-client-….aarch64.rpm`, `n8-client-…-aarch64.pkg.tar.zst`, `N8-Client-…-arm64-linux.tgz` | wie bei x64 – auch über die Paketquelle (apt, dnf und pacman nehmen die passende Architektur). |
| 🪟 Windows 11 ARM64 | `N8-Client-…-arm64-win.zip` | wie Windows x64 |
| Linux x64 (alle anderen) | `N8-Client-…-linux-x64.tar.gz` | Entpacken, `./install.sh` (für den eigenen Benutzer) oder `sudo ./install.sh` (systemweit). Der Installer prüft und korrigiert die Berechtigungen und richtet Startmenü-Eintrag, **Icon-Set für GNOME und KDE** (PNG 16–512 px, HiDPI, SVG, symbolisch) und AppStream-Beschreibung ein. `./install.sh --uninstall` entfernt alles wieder. Gestartet wird über `n8-client` – ein Starter, der vor jedem Start Programm und Prozessor-Architektur prüft und eine beschädigte Installation selbst repariert (vorherige Version zurück oder passendes Paket neu laden; `n8-client --reparieren` erzwingt es). Fehlen Startmenü-Eintrag oder Icons, richtet der Starter sie vor dem Start neu ein (`n8-client --menue` nur das). |
| Android 7+ | `N8-Client-…-android.apk` | APK öffnen, „Installation aus unbekannten Quellen“ für den Browser/Dateimanager erlauben. |
| iOS 15+ | `N8-Client-…-ios-unsigned.ipa` | Unsigniert: mit eigenem Apple-Konto signieren (z. B. Sideloadly, AltStore oder Xcode). Für TestFlight/App Store braucht es ein Apple-Entwicklerkonto. |

Details und Bilder zu jedem Schritt: **[Anleitung](docs/anleitung/de/README.md)**.

## Schnellstart

1. **Einstellungen → Konto & Server → FRN-Konto**: Rufzeichen, Name, E-Mail, Passwort, Ort („Ort - Ortsteil“), Land eintragen.
   Noch kein Konto? **Passwort anfordern** – das Passwort kommt per E-Mail.
2. **Konto & Server → Profile & Server**: Server und Port (vorbelegt: `frn.auf-der-nachtschicht.de:10024` mit Backup), Standard-Raum.
3. Oben **Verbinden**. Links erscheinen die Räume, darunter die Stationen.
4. **PTT** halten (Maus, Finger, Leertaste oder Bluetooth-Taste) und sprechen – loslassen zum Hören.

## Bedienung in Kürze

- **Kopfzeile**: Logo, Menü (Funk · Verwalten · Einstellungen; auf dem Handy zusätzlich Chat und Stationen), eigener Status und Verbinden/Trennen.
- **Statusleiste** darunter: FRN-Verbindung, Raum, Stationszahl, Zugang (OK/ADMIN/OWNER), Server, Mikrofon, Bluetooth-Taste, Version und Update.
- **Station antippen**: private Nachricht – als Admin zusätzlich stumm schalten, sperren, Admin-Rechte vergeben.
- **Raum wechseln**: Raum in der Liste antippen (FRN kennt pro Verbindung einen Raum; der Client meldet sich kurz ab und im neuen Raum wieder an).

## Selbst bauen

**Entwicklungsstand, Aufbau und offene Punkte** (Übergabe für die Weiterarbeit): [docs/entwicklung.md](docs/entwicklung.md)

Voraussetzung: [Flutter](https://docs.flutter.dev/get-started/install) **3.50** (stable) und die Werkzeuge der Zielplattform
(Visual Studio mit „Desktop development with C++“ für Windows, Xcode für macOS/iOS, Android Studio/SDK für Android).

```bash
git clone https://github.com/dhartmann1979/N8-Client.git
cd N8-Client
flutter pub get
flutter test                      # GSM-Codec (bit-genau gegen libgsm) und FRN-Protokoll
flutter run                       # im Debug-Modus starten

flutter build windows --release   # bzw. macos | linux | apk | ios --no-codesign
```

Linux braucht zusätzlich: `sudo apt install libasound2-dev libgtk-3-dev ninja-build clang cmake pkg-config libsecret-1-dev`

Die Linux-Pakete baut `packaging/linux/build-packages.sh <bundle> <version> <ziel>` mit nFPM (`packaging/nfpm.yaml`).
Das Linux-Icon-Set (`packaging/linux/icons/hicolor`) entsteht mit `tool/linux-icons.sh` aus `assets/brand/n8-client-icon.svg` (braucht `rsvg-convert`).

**Vorführmodus** ohne Server (für Schulungen und Screenshots): `N8_DEMO=1 ./n8_client` – optional `N8_TAB=admin|settings|chat`,
`N8_SETTINGS=<Abschnitt>`, `N8_PRESET=daylight`, `N8_DEMO_TX=1`. Die Bilder in `docs/screenshots` erzeugt `tool/screenshots.sh`, die markierten Bilder der Anleitung danach `tool/guide-images.sh`.

**Signieren** – alles in **[docs/signieren.md](docs/signieren.md)**:
- *Android:* einmal `tool/android-signing.sh` (Linux/macOS) bzw. `tool\android-signing.ps1` (Windows) ausführen – erzeugt den
  festen Schlüssel und legt die Secrets an. Ohne ihn signiert die CI mit einem Debug-Schlüssel und Updates verlangen eine
  Neuinstallation.
- *Windows:* die CI signiert `n8_client.exe` und alle DLLs (x64 und ARM64) automatisch, sobald ein öffentlich vertrauenswürdiges
  Zertifikat hinterlegt ist – kostenlos über die **SignPath Foundation** (Open Source), mit einem **Certum Open Source Code Signing**-Zertifikat
  (Cloud), über **Azure Artifact Signing** oder eine eigene **PFX-Datei**. Einrichten von Linux aus: `tool/windows-signing.sh`
  (auch mit Testzertifikat zum Probieren). Ohne Secrets wird nicht signiert und nichts bricht. Richtlinie: [CODE_SIGNING.md](CODE_SIGNING.md).
- Jeder Release-Text nennt unter *Signaturen*, womit die Pakete signiert sind.

**Selbst-Update prüfen**: `N8_UPDATE_TEST=<URL eines Pakets> ./n8_client` lädt das Paket sofort und installiert es.

**Für Paketbetreuer** (Flatpak, Snap, Homebrew, winget, Chocolatey, Scoop, eigene Distributionspakete …): Der Client schaltet sein
Selbst-Update ab, sobald er erkennt, dass eine Paketverwaltung ihn installiert hat (`lib/core/install_source.dart`). Am sichersten
ist die Kennzeichen-Datei `.n8-paket` neben der Programmdatei (macOS: `N8 Client.app/Contents/Resources/.n8-paket`), Inhalt
= Paketart, z. B. `deb`, `rpm`, `arch`, `aur`, `flatpak`, `snap`, `nix`, `homebrew`, `macports`, `winget`, `chocolatey`, `scoop`,
`msstore` (unbekannte Werte gelten als „Paket“). Ohne Kennzeichen greifen Laufzeitumgebung (Flatpak, Snap), Installationspfad
(`/nix/store`, Caskroom, `WindowsApps`, `WinGet\Packages`, `chocolatey\lib`, `scoop\apps`), Paketdatenbank (`dpkg-query -S`,
`rpm -qf`, `pacman -Qqo`) und unter Android die installierende App. Ausprobieren: `N8_PAKET=deb ./n8_client`.

**Release veröffentlichen**: Version in `pubspec.yaml` erhöhen und im `CHANGELOG.md` beschreiben, auf `main` pushen.
GitHub Actions baut alle fünf Plattformen und legt – wenn es für diese Version noch kein Release gibt – automatisch das Release
`vX.Y.Z` mit allen ausführbaren Paketen und dem Changelog-Abschnitt an (ein Tag `vX.Y.Z` funktioniert ebenso).

## Aufbau

```
lib/
├─ frn/        gsm610.dart (Codec), frn_client.dart (Protokoll), sysman.dart (Passwort anfordern),
│              dashboard.dart (Stationszahlen je Raum), models.dart, byte_reader.dart
├─ audio/      audio_engine.dart – Mikrofon 8 kHz, Wiedergabe-Strom, AGC, Rauschsperre, Töne
│              level.dart (Pegel je 20 ms), bt_audio.dart (Bluetooth-Audio, PoC-Nachrichten)
├─ ptt/        ble_ptt.dart – Bluetooth-Tasten suchen, anlernen, verbinden
├─ core/       app_controller.dart (Steuerung), settings.dart, stats.dart (Verlust/Jitter/Qualität),
│              background.dart (Hintergrunddienst), log.dart (Absturzerkennung), updater.dart,
│              poc_device.dart (PoC-Erkennung, Hersteller-Profile wie Hytera/ELINK, Informationsgrad, Mini-Display),
│              device_led.dart + led_controller.dart (Status-LED: sysfs, Eingabe-LED, Benachrichtigungs-LED, Hersteller-Nachrichten)
├─ theme/      n8_theme.dart – Farbprofile und Schriften der N8-Portale
└─ ui/         widgets/n8_widgets.dart (Glas, Kopfzeile, Statusleiste, Baum-Menü …), widgets/radio_panel.dart
               (Funkgerät-Anzeige), widgets/poc_panel.dart (Infos statt PTT auf PoC-Geräten), pages/mini_shell.dart (Mini-Ansicht 160×128), pages/
android/…/MainActivity.kt   Bluetooth-Audio mit Akku, Audio-Route, PoC-PTT-Nachrichten und -Tastencodes, PoC-Erkennung, Status-LED (ledProbe/ledSet), Zurück = Hintergrund
android/…/PttHub.kt + PttAccessibilityService.kt   PTT im Hintergrund/bei geschlossenem Client (Zello-Ersatz), Autostart
ios/Runner/AppDelegate.swift  Audio-Sitzung (Hintergrund, Bluetooth-Headset), Route
test/          gsm610_test.dart, frn_client_test.dart (+ Referenzdaten aus tool/make_gsm_fixtures.py)
```

### FRN-Protokoll (Kurzfassung)

Anmeldung mit `CT:<VX>2014003</VX><EA>…</EA><PW>…</PW><ON>Rufzeichen, Name</ON><CL>2</CL><BC>PC Only</BC>…<NT>Raum</NT>`.
Danach fragt der Client mit `P` ab; der Server antwortet mit einem Typ-Byte (0 nichts, 1 Sendefreigabe, 2 Sprache mit 325 Byte
GSM, 3 Stationsliste, 4 Text, 5 Räume, 6–10 Moderationslisten, 11 Senderechte-Modus). Senden: `TX0` → Freigabe → je 200 ms `TX1` + 325 Byte → `RX0`.
Ab 1.86.0 läuft das Mikrofon nach dem Loslassen nach, bis der Block mit dem letzten Gesprochenen da ist (das Mikrofon
liefert 256-ms-Blöcke), erst dann folgt `RX0`; beim Empfang wird ein leer gelaufener Puffer ausgespielt, sobald die
Stationsliste „niemand spricht“ meldet – das Ende eines Durchgangs stottert nicht mehr.
Text: `TM:<ID>…</ID><MS>…</MS>`. Moderation: `MC`/`UM`, `BC`/`UC`, `AA`/`DA` (ab 1.32.0 für OWNER, NETOWNER und ADMIN, der Server entscheidet) mit der Client-ID aus der
Stationsliste in `<IP>…</IP>` – so liest sie der Java-FRN-Server, mit nur `<ID>` wie im [Protokoll](https://freeradionetwork.eu/frnprotocol.htm)
trennt er den Absender („clientId is null“) –, zusätzlich `<ID>…</ID>`, `MC`/`BC` mit `<CMNT></CMNT>`; Zugangsliste `AT:<EA>…</EA><NI>-1</NI>`/`DT`, Senderecht
`ETX`/`RTX` (`<EA>`, `<NI>`), Zugangskontrolle `ENA:0|1`, Senderechte-Kontrolle `TXR:0|1`. Ab 1.29.0 steht jeder dieser
Befehle wörtlich im Protokoll; trennt der Server binnen 10 s, meldet der Client das mit Befehl, Zugang und den Paketen danach
(Server-Seite: N8-Portal `/api/admin/moderation` ab 2.74).
Jede Verbindung sendet sofort die Anmeldung; der Java-FRN-Server trennt Verbindungen ohne Eingabe und protokolliert sie als
„not FRN protocol compliant (no input)“. Deshalb öffnet der Client keine Probe-Verbindungen zum FRN-Port, solange er verbunden ist
(Prüfbericht, seit 1.23.2).
Während des eigenen Durchgangs schickt der FRN-Server dem Sprecher nichts (auch keine Antwort auf `P`). Ab 1.36.0 fragt der
Client dann nicht ab und wertet gesendete Sprache als Lebenszeichen (wie SvxLink): eine Verbindung gilt erst als tot, wenn 30 s
lang weder etwas kam noch etwas hinausging – lange Durchgänge trennen nicht mehr nach 30 s.
Android-Hintergrund (ab 1.37.0): Der Vordergrunddienst wird **ohne** `stopWithTask`-Option gestartet – *flutter_foreground_task* 11
beendet den Dienst damit bei jedem Display-aus (Activity pausiert), die App fror ein und die Verbindung lief in die
Zeitüberschreitung. Ein Wächter prüft den Dienst alle 15 s, ein ausgesetzter Lesetakt (> 10 s) gilt als „App angehalten“ und
führt sofort zum Neuaufbau; Socket-Fehler (errno 103) werden nicht mehr als Absturz gemeldet.
Kommentierte Beschreibung im Kopf von [`lib/frn/frn_client.dart`](lib/frn/frn_client.dart).

## Sicherheit

- **Updates**: nur von den GitHub-Releases dieses Repos (`https://github.com/dhartmann1979/N8-Client/releases/download/…`),
  jede Datei wird gegen die **SHA-256-Prüfsumme** des Release-Pakets geprüft – stimmt sie nicht, wird nichts installiert.
- **FRN-Befehle**: Text aus Chat, Rufzeichen, Raumnamen und Moderation wird vor dem Senden von Steuerzeichen und
  Zeilenumbrüchen bereinigt – eine Chat-Nachricht kann keinen zweiten Server-Befehl „einschmuggeln“.
- **Systembefehle** (Rechte korrigieren, Update installieren) bekommen Pfade nur als eigene Argumente, nie in den Befehlstext
  eingesetzt; Installationspfade mit Shell-Sonderzeichen werden abgelehnt.
- **Eigene Daten** (Einstellungen, Datenbank, Avatare, Protokoll) sind unter Linux und macOS nur für den eigenen Benutzer
  lesbar (`chmod go-rwx` beim Start). Das FRN-Passwort liegt im Schlüsselbund des Systems (Windows, macOS, Android, iOS);
  unter Linux ohne Schlüsselbund in den Einstellungen mit Rechten `600`.
- **Verbindungen zu N8-Systemen nur verschlüsselt** (seit 1.26.0): N8-Kennung (`/api/n8/hello`) und Raumübersicht
  (`/api/live`) gehen ausschließlich über **HTTPS mit geprüftem Zertifikat** – kein Rückfall auf HTTP, keine Umleitung auf
  Klartext, `http://`-Adressen werden auf `https://` hochgestuft. Das N8-Portal (ab 2.72) nimmt die Kennung über HTTP nicht an.
  Updates (GitHub) und Profilbilder (FreeRadioID.net) laufen ebenfalls über HTTPS.
- **APRS** (ab 1.56.0, Standard aus): Position, Rufzeichen und Passcode gehen wie bei allen APRS-IS-Programmen im Klartext
  über TCP an den eingestellten APRS-Server – die Position ist danach öffentlich. Ohne Rufzeichen sendet der Client
  nichts; Kennungen ohne Amateurfunk-Rufzeichen (z. B. CB) gehen ab 1.65.0 nur an eigene Server, nie an das weltweite APRS-IS.
- **FRN selbst** ist ein unverschlüsseltes TCP-Protokoll (so vom Server vorgegeben) – Passwort und Chat gehen im Klartext
  über die Leitung. Das kann der Client nicht ändern.

## Bekannte Einschränkungen

- **Hintergrund auf dem Handy**: Unter Android hält ein Vordergrunddienst die Verbindung ab dem Verbinden (auch während eines
  Neuaufbaus), „Zurück“ schickt die App in den Hintergrund; Akku-Optimierung für den Client abschalten (fragt der Client nach).
  Wird die App in der Übersicht weggewischt, endet sie – wie jede Android-App. Unter iOS bleibt die App über Hintergrund-Audio aktiv; wird sie in der App-Übersicht
  weggewischt, endet die Verbindung. Medientasten kommen unter iOS im Hintergrund nicht an – dafür eine BLE-PTT-Taste verwenden (Android: ab 1.81.0 auch im Hintergrund, wenn unter *Taste anlernen* angelernt).
- **Akku von Bluetooth-Headsets** zeigt nur Android (iOS gibt ihn Apps nicht weiter, am Rechner fehlt eine einheitliche Schnittstelle).
- **Bluetooth-Tasten** melden sich je nach Hersteller unterschiedlich; Tasten mit eigener Hersteller-App, die nur verschlüsselt
  funken, lassen sich nicht anlernen. Unter iOS kommen Medientasten nur im Vordergrund an; unter Android (ab 1.81.0) auch im Hintergrund, solange eine Medientaste als PTT angelernt ist – der Client nimmt dann dem Musikplayer die Play/Pause-Taste ab.
- **macOS/iOS** sind nicht signiert bzw. notarisiert (siehe Installation).
- Moderationsbefehle richten sich nach dem Java-FRN-Server von freeradionetwork.de (4.x); ältere Server kennen evtl. nicht alle Listen.

## Lizenz

GNU GPL v3 – siehe [LICENSE](LICENSE). Fremde Bestandteile (libgsm, Schriften, Pakete): [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

---

⚖️ [Impressum](IMPRESSUM.md) · Datenschutz: in der App unter *System → Über*
