# N8 Client – Anleitung

Schritt für Schritt vom Download bis zum ersten Durchgang. Gelbe Rahmen mit Ziffern zeigen, wo man klickt:
**①** ist meistens der Punkt im Menü links, **②** der Bereich, um den es geht. Die Ziffern im Text gehören dazu.

**Aufbau der Einstellungen:** vier Seiten für den Funkbetrieb – **Konto & Server**, **Audio**, **PTT & Tasten**,
**Darstellung** – und darunter **System**. Jede Seite ist in **Abschnitte** gegliedert (Karte mit Symbol, Titel und
Kurzbeschreibung); ein Tipp auf den Kopf klappt den Abschnitt auf oder zu.

**Auf Standard zurücksetzen:** Jeder Abschnitt mit Einstellungen hat rechts im Kopf den Knopf **⟲ Standard** (am Handy nur
das Symbol) – er setzt genau diesen Abschnitt auf die Werkseinstellung zurück, z. B. *Wiedergabe* (Lautstärke, Töne),
*Mikrofon* (Verstärkung, Pegelregelung, Rauschsperre) oder *VOX*. **Seite auf Standard** oben rechts (am Handy ⟲ in der
Titelleiste) setzt die ganze Seite zurück. Vorher fragt der Client nach. **Erhalten bleiben** immer: Konto und Passwort,
Server-Profile, angelernte Bluetooth-Tasten sowie gekoppelte Headsets und Mikrofone. (*Tastatur & PoC* stellt die
Tastatur-PTT wieder auf die Standard-Taste.) Nach dem Zurücksetzen gilt alles sofort und steht im Protokoll.

![Zurücksetzen auf Standard](../../screenshots/desktop-zuruecksetzen.png)

**Inhalt:** [1 Installieren](#1-installieren) · [2 FRN-Konto](#2-frn-konto-eintragen) · [3 Passwort anfordern](#3-noch-kein-konto-passwort-anfordern) ·
[4 Server](#4-server-und-raum) · [5 Verbinden & Funken](#5-verbinden-und-funken) · [6 Audio](#6-mikrofon-und-lautsprecher) ·
[7 Tastatur & Medientasten](#7-tastatur-und-medientasten) · [8 Bluetooth-Taste](#8-bluetooth-ptt-taste-anlernen) ·
[9 Verwalten](#9-verwalten-nur-admins) · [10 System & Updates](#10-system-berechtigungen-und-updates) ·
[11 Funkgerät-Anzeige](#11-die-funkgerät-anzeige-lesen) · [12 Bluetooth-Audio](#12-bluetooth-audio-headsets) ·
[13 PoC-Funkgeräte](#13-poc-funkgeräte-und-kleine-displays) · [14 Statistik](#14-statistik) ·
[15 Funkgerät-Design](#15-funkgerät-design) · [16 Daten & Cache](#16-daten--cache) · [17 Eigene Anordnung](#17-eigene-anordnung) · [18 Betriebsart & Gateway](#18-betriebsart-und-gateway) · [19 Gerät programmieren](#19-gerät-programmieren-n8-cps) · [20 Busylight](#20-kuando-busylight) · [21 Android Auto](#21-android-auto) · [Handy & Tablet](#auf-dem-handy) ·
[Fehlerbehebung](#fehlerbehebung)

---

## 1. Installieren

Das passende Paket unter **[Releases](https://github.com/dhartmann1979/N8-Client/releases/latest)** laden:

- **Windows:** ZIP entpacken (den ganzen Ordner behalten) und `n8_client.exe` starten. Intel/AMD-Rechner brauchen
  `…-windows-x64.zip`, Snapdragon-Rechner `…-arm64-win.zip`. Ab 1.54.0 bringt das Paket die C++-Laufzeit selbst mit, ein
  *Visual C++ Redistributable* ist nicht mehr nötig. Startet der Client nicht, siehe *Probleme und Lösungen* →
  „Windows: Der Client startet nicht“.
- **macOS:** ZIP entpacken, *N8 Client* in den Ordner *Programme* ziehen. Beim ersten Start **Rechtsklick → Öffnen**
  (die App ist nicht notarisiert) und den Zugriff aufs Mikrofon erlauben.
- **Linux mit Paket (empfohlen):** `.deb` für Debian, Ubuntu und Mint (`sudo apt install ./n8-client_…_amd64.deb`), `.rpm` für
  Fedora und openSUSE (`sudo dnf install ./n8-client-….x86_64.rpm`), `.pkg.tar.zst` für Arch und CachyOS (`sudo pacman -U …`)
  oder das `PKGBUILD` (`makepkg -si`) – bzw. direkt aus dem AUR: `yay -S n8-client-bin`. Noch bequemer ist die **Paketquelle der N8schicht** – dann kommen Updates mit den
  System-Updates. Die Anleitung je Distribution steht im Portal unter [N8-Software → N8-Client](https://www.auf-der-nachtschicht.de/software/client).
  Bei Paket-Installationen aktualisiert sich der Client nicht selbst, sondern nennt den passenden Update-Befehl.
- **ARM64** (Raspberry Pi 4/5 mit 64-Bit-System, Snapdragon-Notebooks): dieselben Pakete gibt es als `…_arm64.deb`,
  `….aarch64.rpm`, `…-aarch64.pkg.tar.zst`, `…-arm64-linux.tgz` und `…-arm64-win.zip` (bis 1.30.0 hießen die beiden letzten
  `…-linux-arm64.tar.gz` und `…-windows-arm64.zip`). `uname -m` zeigt, welche passt
  (`x86_64` oder `aarch64`). 32-Bit-Systeme werden nicht unterstützt.
- **Linux (alle anderen):** `tar xzf N8-Client-…-linux-x64.tar.gz && cd n8-client && ./install.sh` – installiert für den eigenen Benutzer
  (mit `sudo ./install.sh` systemweit nach `/opt/n8-client`). Das Skript prüft und korrigiert dabei die Dateirechte und
  meldet, falls der Zugriff aufs Audio fehlt. Danach im Startmenü „N8 Client“ oder `n8-client` im Terminal.
  Für **GNOME, KDE Plasma**, XFCE, Cinnamon und MATE legt das Skript den Startmenü-Eintrag und das komplette **Icon-Set** an
  (16 bis 512 px, HiDPI, skalierbares SVG und ein einfarbiges *symbolisches* Icon für die GNOME-Oberleiste) und frischt die
  Menü- und Icon-Caches auf (bei KDE auch `kbuildsycoca`). Dock, Taskleiste und Alt+Tab zeigen so das N8-Logo – unter X11
  und Wayland. GNOME Software und KDE Discover finden zusätzlich eine Beschreibung (AppStream).
  Ein Update ist dasselbe: neues Paket entpacken, `./install.sh` – die Einstellungen bleiben erhalten. Das Selbst-Update in
  der App erneuert Menü-Eintrag und Icons automatisch. Entfernen: `./install.sh --uninstall`.
  `n8-client` ist ein **selbstheilender Starter**: Er prüft vor jedem Start, ob das Programm zu diesem Rechner passt. Ist die
  Installation beschädigt, holt er die vorherige Version zurück oder lädt das passende Paket neu – `n8-client --reparieren`
  erzwingt das.
- **Android:** Die APK auf dem Handy öffnen und die Installation aus dieser Quelle erlauben. Beim ersten Start nach
  Mikrofon (und für Bluetooth-Tasten nach „Geräte in der Nähe“) fragen lassen.
- **iOS:** Die IPA ist unsigniert und muss mit einem eigenen Apple-Konto signiert werden (z. B. Sideloadly, AltStore oder Xcode).

## 2. FRN-Konto eintragen

![FRN-Konto](bilder/01-konto.webp)

Beim ersten Start öffnet sich die Seite automatisch. Sonst: **Einstellungen → Konto & Server ①**, Abschnitt **FRN-Konto**.

In **②** eintragen:

| Feld | Beispiel | Hinweis |
|---|---|---|
| Rufzeichen | `DO1ABC` | nur Großbuchstaben – Kleinbuchstaben werden beim Tippen umgewandelt, Leerzeichen entfernt (auch im Mini-Konto und in der CPS) |
| Name | `Daniel` | FRN zeigt „Rufzeichen, Name“ |
| E-Mail | `daniel@example.org` | die E-Mail des FRN-Kontos |
| FRN-Passwort | aus der FRN-E-Mail | liegt im Schlüsselbund (Windows, macOS, Android, iOS) |
| Ort - Ortsteil | `Minden - JO42` | Form „Ort - Ortsteil“ mit Bindestrich und Leerzeichen |
| Land | `Germany` | |
| Band / Kanal | `PC Only` | so bleiben lassen |

Alles wird sofort gespeichert. Mit **③ Verbinden** geht es gleich los – oder erst den Server prüfen (Schritt 4).

## 3. Noch kein Konto? Passwort anfordern

![Passwort anfordern](bilder/02-passwort.webp)

**Konto & Server ①**, Abschnitt **Passwort anfordern ②** (ist noch kein Konto eingetragen, steht er offen). Die Felder sind
dieselben wie beim Konto. „Passwort per E-Mail anfordern“
schickt die Registrierung an den FRN System Manager; das Passwort kommt per E-Mail (auch im Spam-Ordner nachsehen).
Meldet der System Manager „Bereits registriert“, gibt es das Konto schon – dann das alte Passwort verwenden.

## 4. Server und Raum

![FRN-Server](bilder/04-server.webp)

**Konto & Server ①**, Abschnitt **Profile & Server ②** – Server und Ports gehören im N8 Client zum Konto, eine eigene
Rubrik „Netz, Ports & Domains“ gibt es hier nicht. Vorbelegt ist der Server der NachtSchicht mit Backup:

- **Server** `frn.auf-der-nachtschicht.de`, **Port** `10024`
- **Backup-Server** `frn-backup.auf-der-nachtschicht.de` – wird genommen, wenn der Hauptserver nicht antwortet.
  Meldet der Server selbst einen Backup-Server, hat dieser Vorrang.
- **Standard-Raum** – in diesen Raum geht es beim Verbinden; danach lassen sich alle Räume links wählen.

Über **Neu** legt man weitere **Server-Profile** an, wechselt oben im Feld *Server-Profil* zwischen ihnen und entfernt sie mit
**Löschen**. Der Abschnitt **System Manager** (zugeklappt) ist nur nötig, wenn euer Netz einen eigenen betreibt. Schalter darunter: automatisch verbinden beim
Start, auf Backup ausweichen, Stationszahl je Raum vom Dashboard holen (für Server mit ADN-FRN-Dashboard) und
**Am Server als N8-Client erkennbar sein** (Standard an, siehe [Rollen und N8-Kennung](#rollen-und-n8-kennung)).

### Rollen und N8-Kennung

![Stations-Fenster mit Rolle und N8-Client](bilder/05d-station.webp)

Ein Tipp auf eine Station öffnet ihr Fenster. Unter dem Bild stehen, wenn bekannt:

- **Rolle** – 👑 *Server-Owner* (Besitzer des Servers, gelb), ⭐ *Raum-Owner* (Besitzer dieses Raums, orange) oder 🛡️ *Admin*
  (blau). Dieselben Abzeichen zeigen das N8-Portal und das DMR-Dashboard.

**Woher die Rollen kommen (ab 1.35.0):**

| Rolle | Quelle |
|---|---|
| Server-Owner, Raum-Owner | eigene: FRN-Anmeldung (*Zugang* in der Statusleiste) · andere: N8-Portal, das sie aus der `server.properties` des FRN-Servers liest |
| Admin | die **Admin-Liste des FRN-Servers** für diesen Raum – der Client bekommt sie selbst, wenn er Admin oder Owner ist, das N8-Portal (ab 2.77) liest sie aus `AdminListNN.xml`; die jüngere Quelle gilt |

Die *Zugang*-Angabe der Anmeldung stimmt nach einer Admin-Vergabe oder einem Entzug während der Sitzung nicht mehr – deshalb
zählt für Admins die Liste. Stationen werden über ihre Kennung oder ihr Rufzeichen gefunden. Ein **blasses Abzeichen mit
Sanduhr** heißt: Admin gerade vergeben oder entzogen, der FRN-Server hat es noch nicht in seine Liste geschrieben. Bestätigt er
es nicht innerhalb von 20 s, zeigt das Portal wieder den Stand der Liste und schreibt den Grund ins Ereignisprotokoll.
- **N8-Client** mit Version, System und – bei Crosslink/Gateway – Betriebsart, z. B. *N8-Client 1.22.0 · Linux · Gateway*.

**Wie der Client sich zu erkennen gibt:** Die FRN-Anmeldung bleibt unverändert, der Client funktioniert also weiter an jedem
FRN-Server. Zusätzlich meldet er sich nach dem Verbinden beim Portal desselben Servers (`https://<server>/api/n8/hello`,
🔒 seit 1.26.0 **nur verschlüsselt** über HTTPS mit geprüftem Zertifikat) mit
Rufzeichen, der Kennung aus der Anmeldung, Raum, App-Version, System und Betriebsart – und frischt das einmal pro Minute auf.
Das Portal nimmt die Meldung nur an, wenn genau diese Station gerade in diesem Raum angemeldet ist; als Antwort kommen die
Rollen und N8-Kennungen aller Stationen im Raum. Server ohne Portal antworten nicht – dann fehlen nur die Abzeichen.
Seit 1.25.0 folgt die Meldung keiner Umleitung von `https://` auf unverschlüsseltes `http://` – was verschlüsselt beginnt, bleibt verschlüsselt.
Wer das nicht möchte, schaltet unter *Konto & Server → Profile & Server* **Am Server als N8-Client erkennbar sein** aus;
dann sieht man auch die Rollen der anderen nicht mehr (die eigene schon).

![Status der N8-Kennung in den Einstellungen](bilder/04c-n8-kennung.webp)

**Ist die Kennung angekommen?** (seit 1.23.1) Direkt unter dem Schalter steht, was das Portal geantwortet hat:

- ✅ *🔒 Erkannt über https://… (verschlüsselt) · 7 Stationen im Raum* – alles in Ordnung, die Abzeichen erscheinen in der Stationsliste,
  im Stations-Fenster und unter **🛡️ Verwalten**.
- *Kein N8-Portal erreichbar* – unter der Adresse des FRN-Servers antwortet kein Portal. Läuft das Portal unter einer anderen
  Adresse (z. B. `https://www.example.org`), diese ins Feld **N8-Portal-Adresse** eintragen. Leer sucht der Client
  `https://<server>`. Seit 1.26.0 **nur HTTPS**: Eine eingetragene `http://`-Adresse wird auf `https://` umgestellt, eine
  Umleitung auf `http://` wird nicht befolgt. Läuft das Portal ohne HTTPS (nur `http://IP:8080`), dort Let's Encrypt
  einschalten – vorher kann der Client sich nicht melden.
- *Das Portal nimmt die Meldung nur verschlüsselt an* – das Portal (ab 2.72) hat die Anfrage nicht als HTTPS erkannt, meist
  ein Proxy davor, der `X-Forwarded-Proto` nicht setzt. Der Client versucht es alle 5 Minuten erneut.
- *Das Portal findet diese Station nicht* – Rufzeichen, Kennung und Raum stehen dabei; das Portal muss mindestens 2.47.1 sein.
  Der Client versucht es jede Minute erneut.

Admins sehen auf dem Server unter `/api/admin/n8hello` die letzten Meldungen mit Ergebnis; abgelehnte stehen im Ereignisprotokoll.

### APRS-Position melden (ab 1.56.0)

Läuft der N8-Client auf einem Gerät mit GPS (PoC-Funkgerät, Handy, Tablet, Laptop mit GPS-Maus), meldet er auf Wunsch
deine Position ins APRS-Netz – zusammen mit dem **FRN-Raum**, dem **Server**, dem **Gerät** und der **Client-Version**.
Einschalten unter *Einstellungen → Konto & Server → **APRS-Position*** (Standard: aus).

![APRS-Position in den Einstellungen](bilder/desktop-aprs.webp)

- **Server:** voreingestellt `aprs.die-n8schicht.de`, Port `14580` – jeder andere APRS-IS-Server geht auch.
- **Rufzeichen:** kommt aus dem FRN-Konto (ab 1.65.0 auch Kennungen wie `13DE123` – die gehen nur an den N8-Server, nie
  ins weltweite APRS-IS). Soll APRS anders heißen, das Feld **APRS-Rufzeichen** ausfüllen. **SSID** automatisch
  (Handy/PoC `-9`, Rechner `-10`) oder fest wählen. Den **Passcode** rechnet der Client selbst aus; nur eintragen, wenn
  dein Server einen anderen verlangt.
- **Ortung** (ab 1.65.0): *GPS + WLAN/Bluetooth/Mobilfunk* (Standard) nimmt drinnen oder beim Start die Position aus
  WLAN, Bluetooth und Mobilfunk; sobald GPS empfangen wird, hat GPS Vorrang. *Nur GPS* meldet ausschließlich GPS.
- **Standort einschalten** (ab 1.65.0): Ist der Standort am Gerät aus, schaltet ihn der Client auf PoC-Funkgeräten mit Root
  selbst ein (dazu WLAN- und Bluetooth-Suche). Sonst steht im Status der Knopf **Standort einschalten**. In der
  Fernwartung prüft *Standort an (GPS, WLAN- und Bluetooth-Ortung)* das Gerät und schaltet es per „Korrigieren“ ein.
- **SmartBeaconing:** im Stand alle 30 Minuten, ab 90 km/h jede Minute, dazwischen passend zum Tempo – und in Kurven
  zusätzlich. Die Werte stehen unter *SmartBeaconing* (aufklappen).
- **Raumwechsel:** Wechselst du Raum oder Kanal, geht sofort eine neue Meldung mit dem neuen Raum raus.
- **Datenschutz:** Die Position ist danach öffentlich (z. B. auf aprs.fi). Mit **Genauigkeit der Position** lässt sie sich auf
  ~200 m bis ~100 km verschleiern. *Nur melden, solange mit FRN verbunden* ist Standard. Ungenaue Positionen (schlechter als
  ±50 m, einstellbar) werden nicht gesendet.
- **Status:** Der Kasten unter dem Schalter zeigt GPS, Position, Server-Anmeldung (mit *bestätigt*, wenn der Passcode passt),
  die letzte Meldung mit Grund und das gesendete Paket. **Jetzt melden** schickt sofort.

![APRS-Position am Handy](bilder/handy-aprs.webp)

![Standort aus: Knopf „Standort einschalten“](bilder/desktop-aprs-standort.webp)

**GPS je System:** Android liest direkt den GPS-Empfänger (auch ohne Google-Dienste). Beim ersten Einschalten fragt Android
nach dem Standort, das bitte erlauben. iOS und macOS nutzen CoreLocation, Windows den Standortdienst (*Einstellungen →
Datenschutz → Standort → Desktop-Apps* erlauben). Unter Linux muss **gpsd** laufen (`sudo apt install gpsd`), dann
erkennt der Client den Empfänger selbst.

**Am PoC-Funkgerät ohne Touch** (Mini-Ansicht, ab 1.62.0): *Menü → APRS* – an/aus, Jetzt melden, Genauigkeit und Raum
senden direkt am Gerät, dazu GPS- und Server-Zustand. Ab 1.65.0 auch **Ortung** und **Standort einschalten**.

![APRS im Menü der Mini-Ansicht](bilder/13k-mini-aprs.webp)

Am Rechner lässt sich APRS für ein PoC-Gerät auch im CPS einstellen: *Programmieren → Alle Einstellungen → APRS & Position*.

![APRS im CPS](bilder/desktop-cps-aprs.webp)

## 5. Verbinden und Funken

![Funk-Ansicht](bilder/03-verbinden.webp)

Oben rechts **Verbinden ①**. Die Statusleiste **②** zeigt dann *FRN Verbunden*, den Raum, die Zahl der Stationen, den eigenen
Zugang (OK, ADMIN, OWNER …), die **Betriebsart**, den Server und ob das Mikrofon bereit ist.

**Betriebsart QRV · QRL · QRT** – der Knopf sitzt **oben rechts an der PTT-Taste** (mit Bluetooth-PTT-Taste rechts in deren
Leiste, gegenüber dem Tasten-Symbol):

![Betriebsart wählen](bilder/05c-status.webp)

| Betriebsart | Bedeutung | Am Server |
|---|---|---|
| **QRV** (grün) | Normalbetrieb: hören und senden | verfügbar |
| **QRL** (gelb) | **nur hören** – PTT gesperrt (Bildschirm, Tastatur, Bluetooth- und PoC-Taste), Ton läuft | nicht verfügbar |
| **QRT** (rot) | **stumm** – kein Ton, Display, Pegel und Statistik laufen weiter („inkognito“), PTT gesperrt | abwesend |

In QRL/QRT zeigt die PTT-Taste das Ohr bzw. den durchgestrichenen Lautsprecher, das Funkdisplay ein Schild „QRL“/„QRT“.

![Räume, PTT und Chat](bilder/05-funk.webp)

![Raum-Dropdown](bilder/05b-raum.webp)

- **① Raum und Stationen:** Der Raum wird über ein **Dropdown** gewählt – oben links das Feld mit dem aktuellen Raum und der
  Zahl der Stationen antippen, dann den Raum aus der Liste wählen (mit Stationszahl je Raum und ungelesenen Nachrichten).
  Genauso öffnet ein Tipp auf den **Raumnamen im Funkdisplay** die Liste – praktisch auf dem Handy und auf PoC-Geräten.
  Station antippen für eine private Nachricht (Admins: Moderation).
  Ein grüner Rahmen zeigt, wer gerade spricht; das Mikrofon-Symbol mit Strich: stumm geschaltet.
  Vor dem Rufzeichen steht die **Rolle** (👑 gelb: Server-Owner, ⭐ orange: Raum-Owner, 🛡️ blau: Admin), dahinter das
  **N8-Abzeichen**, wenn die Station ebenfalls den N8-Client nutzt – mehr unter [Rollen und N8-Kennung](#rollen-und-n8-kennung).
- **② PTT:** gedrückt halten und sprechen, loslassen zum Hören. Die Taste füllt den Platz unter dem Funkdisplay und wird beim
  Senden **magenta**; „Warte auf Freigabe“ heißt, der Server hat noch nicht freigegeben (z. B. weil gerade jemand spricht).
  Statt der Maus geht auch die **Leertaste** (nicht beim Tippen im Chat) oder eine Bluetooth-Taste.
  Nach dem Loslassen nimmt das Mikrofon noch einen Wimpernschlag (0,15–0,45 s) auf, damit das letzte Wort vollständig
  ankommt (ab 1.86.0); wer gleich wieder drückt, sendet ohne neue Freigabe weiter.
- **③ Chat:** Nachricht an den Raum; private Unterhaltungen erscheinen als eigene Reiter mit Zähler. Das Besen-Symbol oben
  rechts im Chat leert den offenen Raum-Chat, schließt eine private Unterhaltung oder leert alle Chats (mit Rückfrage) –
  nur hier im Client, auf dem Server bleibt alles erhalten.
- Die Funk-Ansicht blättert nicht: Funkdisplay oben, PTT darunter. Die letzten Sprecher stehen direkt im Display (Zeile
  *ZULETZT*), die vollständige Liste aller Durchgänge im Reiter **Statistik** (Abschnitt 14).

## 6. Mikrofon und Lautsprecher

![Audio mit Schnelltest](bilder/06-audio.webp)

**Audio ①** – alles auf einer Seite: **Schnelltest ②**, **Wiedergabe ③**, **Mikrofon** und **Bluetooth-Audio** (Abschnitt 12).

**Schnelltest ②:** den runden Knopf **Aufnehmen & abspielen** tippen und ein paar Worte sprechen. Der Client nimmt
**5 Sekunden** über das gewählte Mikrofon auf – mit Verstärkung, AGC und Rauschsperre wie beim Senden – und spielt sie sofort
über die gewählte Wiedergabe ab. Der Balken läuft rot (Aufnahme) und dann blau (Wiedergabe), daneben der Pegel. Danach steht
dort die Bewertung: *in Ordnung* mit Spitzenpegel, *sehr leise* (Verstärkung erhöhen, näher ans Mikrofon) oder *übersteuert*
(Verstärkung verringern). Noch einmal tippen bricht ab; kommt Empfang oder drückt man PTT, endet der Test sofort.
**Testton** und **Roger-Piep anhören** prüfen nur die Wiedergabe.

![Mikrofon](bilder/06b-mikrofon.webp)

Darunter:

- Gerät wählen (oder „Standard des Systems“). „Geräte neu einlesen“, wenn ein Headset später angesteckt wurde.
- **Mikrofon-Test** starten und normal sprechen: gut sind −24 bis −12 dBFS. Mit der **Verstärkung** nachhelfen;
  die **AGC** gleicht unterschiedliche Lautstärken aus, die **Rauschsperre** blendet Lüfter- und Raumrauschen aus.
- **Robuster Aufnahmemodus (Android):** nimmt über OpenSL mit Sprach-Voreinstellung auf statt über AAudio. Hilft, wenn das
  Mikrofon ab und zu stumm bleibt (z. B. bei Google Pixel). Der Client erkennt das selbst – startet die Aufnahme nicht,
  kommen keine Daten oder nur Stille, öffnet er das Mikrofon sofort neu; klappt das zweimal kurz hintereinander nicht,
  schaltet er den robusten Modus dauerhaft ein (Hinweis im Protokoll).
- Unter *Wiedergabe*: Lautstärke (bis 200 %), **Freigabeton** (kurzer Ton bei Sendefreigabe), **Roger-Piep** (nur lokal).

## 7. Tastatur und Medientasten

![Tastatur & Medientasten](bilder/07-tasten.webp)

**PTT & Tasten ①**, Abschnitt **Tastatur, Medientasten & PoC ②**. Dort „Anlernen“ wählen und die gewünschte Taste drücken – das kann
eine Taste der Tastatur sein, ein Fußschalter, eine Headset-Taste oder eine Bluetooth-Fernbedienung, die sich als Tastatur bzw.
Medientaste meldet. Im Abschnitt **Sendetaste** oben auf derselben Seite stellt man ein, ob gehalten oder umgeschaltet wird, und die
Sendezeitbegrenzung (Standard 180 s). Weitere Abschnitte: **Bluetooth-Taste** (Abschnitt 8), **Lautsprechermikrofon (SPP)**
und **Status-LEDs**.

**VOX – Senden per Stimme:** Im Abschnitt **VOX (Senden per Stimme)** lässt sich die VOX mit *VOX verwenden* einschalten
(Standard: **aus**). Dann sendet der Client, sobald am Mikrofon gesprochen wird – ohne Taste. Die Schwelle stellt man am
**Mikrofon-Pegel** darunter ein: deutlich über dem Raumgeräusch, unter der Stimme. **Ansprechzeit** (Standard 120 ms)
verhindert Auslösen durch Klicks, **Haltezeit** (Standard 1,5 s) überbrückt Sprechpausen. Anzeigen: *VOX bereit*,
*Stimme erkannt*, *Sendet per VOX*; in der Statusleiste steht **VOX** mit „ein“, „Stimme“ oder „sendet“.

- Gilt nur in der Betriebsart **Client** und nur, solange verbunden; im Gateway-Betrieb gibt es die eigene VOX unter *Gateway*.
- Während jemand anderes spricht und 0,8 s danach löst die VOX **nicht** aus – sonst würde der Lautsprecher sie selbst auslösen.
  In QRL/QRT wird nicht gesendet, die Sendezeitbegrenzung gilt auch für VOX-Durchgänge.
- Am besten mit Headset. Die PTT-Taste funktioniert weiterhin. Solange die VOX an ist, hört der Client das Mikrofon dauerhaft ab.

![VOX – Senden per Stimme](../../screenshots/desktop-vox.png)

## 8. Bluetooth-PTT-Taste anlernen

![Bluetooth-Taste](bilder/08-bluetooth.webp)

**PTT & Tasten ①**, Abschnitt **Bluetooth-Taste ②**. Für BLE-Tasten (Zello-kompatible Tasten, Lenkrad-PTT, Handmikrofone mit BLE):

1. Taste einschalten, **Geräte suchen**.
2. Beim richtigen Gerät **Anlernen** wählen.
3. Wenn „PTT-Taste jetzt drücken …“ erscheint: Taste drücken, halten, loslassen.
4. Der Client merkt sich, welche Meldung „gedrückt“ und welche „losgelassen“ bedeutet, und verbindet sich ab jetzt
   automatisch (auch nach einem Verbindungsabbruch). Schalter „Bluetooth-Taste verwenden“ ein/aus.

Verhalten der Taste: halten oder umschalten – getrennt von der Bildschirm-Taste einstellbar.

**Bluetooth-Mikrofone mit Status-LEDs:** Viele Hand- und Ansteck-Mikrofone (Remote Speaker Mics) haben eine LED für
Empfang und Senden. Im Abschnitt **Status-LEDs** (PTT & Tasten) einmal **Merkmale suchen**, das beschreibbare Merkmal wählen und die
Befehle (Hex) für *Aus*, *RX* und *TX* eintragen – sie stehen in der Anleitung des Geräts oder lassen sich mit einer BLE-App
wie nRF Connect ermitteln. Mit **Test RX / Test TX / Test Aus** sieht man sofort, ob die LED reagiert. Danach schaltet der
Client die LED bei Empfang auf RX, beim Senden auf TX und danach aus – nur bei Änderung und ohne Rückantwort, also mit
minimalem Funkverkehr. Ton und Mikrofon des Geräts laufen über den Bluetooth-Modus „Headset“ (Abschnitt 12).

Die Liste der Lautsprechermikrofone (SPP) und die Suche nach BLE-Tasten zeigen ebenfalls **nur verbundene** Geräte.

**Welche Art von Bluetooth-Mikrofon?** Bluetooth-Mikrofone mit PTT melden die Taste auf drei verschiedene Arten. Der Ton
läuft bei allen über das Freisprechprofil (Abschnitt 12) – die PTT-Taste ist davon getrennt:

| Art | Beispiele | Einrichten im N8 Client |
|---|---|---|
| **BLE-Taste** | TIDRADIO TD-PTT / TD-BL-PTT („TID-PTT…“), Pryme PTT-Z, IASUS, Lenkrad-PTT | **Geräte suchen** → *Anlernen*. Im Android-System schon gekoppelte Tasten stehen oben mit „gekoppelt“, auch wenn sie nicht mehr werben. |
| **Seriell (SPP)** | viele Zello-kompatible Handmikrofone (Inrico B01, Anysecu, Savox, AINA, BlueParrott) | Gerät in den Android-Bluetooth-Einstellungen koppeln, dann im Abschnitt **Lautsprechermikrofon (SPP)** wählen. Erkannt werden `+PTT=P`/`+PTT=R`, `+PTTS=P`/`+PTTS=R` und `#p`/`#r`; „Zuletzt empfangen“ zeigt, was das Gerät sendet. Nur Android. |
| **Medientaste / Tastatur** | einfache Headsets, deren Taste Play/Pause sendet; Bluetooth-Knöpfe mit Tastaturprofil (HID) | Android: *Tastatur, Medientasten & PoC* → **Taste anlernen** und die Taste drücken (wirkt auch im Hintergrund). Ein kurzer Druck schaltet Senden ein, der nächste aus; meldet die Taste echtes Halten, endet das Senden beim Loslassen. Ab 1.81.0 übernimmt auch *Bluetooth-Taste → Anlernen* solche Tasten automatisch. |

**TIDRADIO:** Die kleine Taste **TD-PTT** (Name „TID-PTT…“) ist eine BLE-Taste – PTT funktioniert über *Anlernen*. Ihr
eingebautes Mikrofon ist für TIDRADIO-Funkgeräte (TD-H3 Plus, TD-H8 3. Gen.) und die Odmaster-App gedacht; als
Telefon-Mikrofon meldet sie sich nach den Herstellerangaben nicht, daher spricht man dann ins Handy oder ein Headset. Das
Lautsprechermikrofon **TD-Q2L** ist laut TIDRADIO mit Zello und Smartphones kompatibel: Ton und Mikrofon über das
Freisprechprofil (Bluetooth-Modus „Headset“, Gerät als *Sprechgerät* wählen), die PTT-Taste je nach Gerät über BLE-Suche,
SPP oder Medientaste – im Zweifel alle drei probieren und im Protokoll nachsehen.

**Kommt die Bluetooth-PTT überhaupt an?** (ab 1.81.0, Android) Unter *PTT & Tasten → Tastatur, Medientasten & PoC* steht
neben **Taste anlernen** „Zuletzt empfangen“. Dort erscheint jede nicht belegte Taste eines Bluetooth- oder USB-Geräts mit
Code und Gerätename (z. B. „Taste 85 (Play/Pause) von „BT-PTT“ – nicht als PTT belegt“). Bleibt die Zeile beim Drücken
leer, meldet die Taste sich nicht als Taste: dann *Bluetooth-Taste → Geräte suchen → Anlernen* (BLE) oder
*Lautsprechermikrofon (SPP)* probieren.

## 9. Verwalten (nur Admins)

![Verwalten](bilder/09-verwalten.webp)

Wer auf dem FRN-Server als **ADMIN, OWNER oder NETOWNER** eingetragen ist, sieht im Menü **Verwalten ①**. In **②**:

- **Stationen:** stumm schalten / aufheben, sperren, **Admin** vergeben bzw. bei einer Station, die schon Admin ist, **Admin entziehen**.
  Ab 1.32.0 dürfen das Owner, Raum-Owner (`NETOWNER`) und Admins – bis 1.31.0 war der Knopf nur mit Zugang `OWNER` aktiv. Lehnt der
  Server ab, steht das im Protokoll.
- **Stumm, Gesperrt, Admins:** Listen des Servers mit Aufheben, Entsperren bzw. Entfernen.

**Ab 1.35.0:** Oben steht deine Rolle mit Abzeichen (*„Du bist Admin“*). Server-Owner und Raum-Owner sind in der Stationsliste
als *„nicht moderierbar“* gekennzeichnet – der Server lehnt Befehle gegen sie ab (der Server-Owner darf Raum-Owner moderieren).
Stumm, Aufheben und Sperren bestätigen das Senden unten sofort. Unter **Admins** stehen die Admins dieses Raums laut FRN-Server,
mit *„im Raum“*, wenn sie gerade da sind; **Entfernen** fragt nach und wartet auf die Bestätigung des Servers.

![Admins des Raums](../../screenshots/desktop-admins.png)

Die neue Rolle sieht die Station sofort mit 🛡️ in der Stationsliste, wenn der Server das N8-Portal ab 2.47 nutzt; der FRN-Server
selbst meldet sie ihr sonst erst bei der nächsten Anmeldung.

**Ab 1.34.0 mit Rückmeldung:** Nach „Ja, ausführen“ erscheint unten sofort *„Admin-Rechte für … gesendet – warte auf
Bestätigung …“*, der Knopf an der Station zeigt **„Admin wartet …“** (im Stations-Fenster *„Wartet auf Bestätigung …“*). Der
Client fragt die Rollen beim N8-Portal dann alle 3 s neu ab. Kommt die Bestätigung, meldet er *„… ist jetzt Admin.“* und das
🛡️ erscheint. Bleibt sie 15 s aus, sagt eine rote Meldung, dass der FRN-Server den Befehl nicht angenommen hat (manche Server
lassen nur den Server-Owner Admins ernennen) bzw. dass das Portal nicht erreichbar ist. Einzelheiten stehen im Ereignisprotokoll
und im N8-Portal unter `/api/admin/moderation`.

![Admin wartet auf Bestätigung](../../screenshots/desktop-admin-wartet.png)

![Zugangsliste](bilder/09b-zugangsliste.webp)

**Zugangsliste ①** – gilt für den Raum, in dem du gerade bist:

- **②** **Zugangskontrolle an/aus**: Ist sie an, dürfen nur eingetragene E-Mail-Adressen in den Raum. **Senderechte-Kontrolle an/aus**:
  Ist sie an, dürfen nur Stationen mit Senderecht senden, alle anderen nur hören.
- **③** E-Mail-Adresse eingeben und **Eintragen** bzw. **Senderecht geben**. Eingetragen werden nur gültige Adressen (`name@domain.tld`).
- **④** je Eintrag: **Senderecht** geben, **Nur hören** (Senderecht entziehen) oder **Entfernen**.

Ob der Server einen Befehl übernommen hat, zeigen die Listen, sobald er sie neu schickt; jeder gesendete Befehl steht im Protokoll.

Auf dem Handy stehen die Knöpfe **Stumm · Sperren · Admin** in einer eigenen Zeile unter Rufzeichen und Ort – Rufzeichen,
Ort und Band werden dort nicht mehr abgeschnitten.

![Verwalten am Handy](../../screenshots/handy-verwalten.png) ![Rollen am Handy](../../screenshots/handy-admin-rollen.png) ![Zugangsliste am Handy](../../screenshots/handy-zugangsliste.png)

Sperren und Admin-Rechte fragen vorher nach. Alles landet im Protokoll (System → Protokoll): ab 1.29.0 jeder Befehl wörtlich
(z. B. `MC:<IP>…</IP><ID>…</ID><CMNT></CMNT>`), und trennt der Server kurz danach, steht dort, dass **der Server** die Verbindung nach genau diesem Befehl
beendet hat. Mit dem N8-Portal ab 2.74 zeigt `/api/admin/moderation` dazu die Zeilen des Server-Logs.

## 10. System, Berechtigungen und Updates

![Berechtigungen](bilder/10-system.webp)

**System ①**:

- **Berechtigungen ②:** prüft **alles, was der Client braucht**, getrennt nach **Nötig** und **Zusatzfunktionen & Hinweise**.
  Jeder Punkt zeigt Zustand und Grund (grün = in Ordnung, rot = nötig und fehlt, gelb = Zusatzfunktion, blau = Hinweis) und –
  wenn etwas fehlt – einen eigenen Knopf, der es behebt oder direkt die richtige Stelle in den Systemeinstellungen öffnet.
  **Prüfen und korrigieren** erledigt alles, was ohne Umweg geht, und startet das Audio neu. Kommt man aus den
  Systemeinstellungen zurück, prüft der Client von selbst noch einmal und öffnet das Mikrofon neu. Fehlt eine nötige Freigabe,
  steht oben in der App ein Hinweis mit **Beheben**.

  | Plattform | geprüft und korrigiert |
  |---|---|
  | **Android** | Mikrofon (auch „dauerhaft abgelehnt“ → App-Einstellungen; vom System stummgeschaltet), *Geräte in der Nähe* (Android 12+) bzw. Standort und Standortdienst (bis Android 11, für die BLE-Suche), Bluetooth an, Benachrichtigungen, Akku-Optimierung, Hintergrund-Beschränkung, Standby-Gruppe, Datensparmodus, Energiesparmodus, „Apps aus dieser Quelle“ für Updates |
  | **iOS** | Mikrofon und Bluetooth direkt über iOS, Hintergrund-Audio, Hinweis zum lokalen Netzwerk |
  | **macOS** | Mikrofon und Bluetooth (Datenschutz & Sicherheit), **App-Translokation** (aus „Downloads“ gestartet → in „Programme“ ziehen), Download-Sperre (Quarantäne), Schreibrechte für Updates (einmal mit Administrator-Passwort korrigierbar), Hinweis zum lokalen Netzwerk |
  | **Windows** | Mikrofon-Datenschutz für Gerät, Apps und Desktop-Apps sowie Gruppenrichtlinie (Benutzer-Schalter setzt der Client selbst, den Geräte-Schalter mit UAC-Rückfrage), Bluetooth, Schreibrechte im Programmordner (einmal mit UAC korrigierbar), Download-Sperre (Zone.Identifier) |
  | **Linux** | Audio-Server (PipeWire/PulseAudio, neu starten), Gruppe `audio` ohne Audio-Server, Bluetooth (rfkill entsperren, `bluetoothd` starten), Rechte im Programmordner (Programm und Bibliotheken, ggf. per pkexec), Startmenü-Eintrag und Icons |
  | **überall** | Datenordner beschreibbar und Datenbank geöffnet, Audio-Ein- und -Ausgang, Netzwerk: Name des Servers auflösbar und Verbindung zum FRN-Port mit Antwortzeit (seit 1.23.2 ist der Client schon verbunden, zählt die bestehende Verbindung – es wird keine zusätzliche Probe-Verbindung zum Server aufgebaut) |

  **macOS:** Beim ersten Start (spätestens beim Mikrofon-Test oder beim ersten PTT) fragt macOS „N8 Client möchte auf das
  Mikrofon zugreifen“ – *Erlauben* wählen. Wurde das einmal abgelehnt, fragt macOS nicht erneut: dann beim Punkt *Mikrofon*
  **Systemeinstellungen** tippen und unter *Datenschutz & Sicherheit → Mikrofon* den Schalter bei *N8 Client* einschalten.
- **Update & Version:**

  ![Hardware & System](bilder/10-version.webp)

  Oben steht die Karte **Hardware & System** ① – Gerät, System, Prozessor, Architektur, Arbeitsspeicher,
  Bildschirm, Sprache und Dart-Version. **Kopieren** legt alles samt Client-Version in die Zwischenablage, praktisch für
  Fehlermeldungen. Darunter: Der Client prüft stündlich zur vollen Stunde, ob es eine neue Version gibt. Mit **„Updates automatisch laden und
  installieren“** (Standard: an) lädt der Client die neue Version selbst und installiert sie in einem ruhigen Moment – niemand
  spricht, zwei Minuten Pause. Danach startet er neu und verbindet sich wieder; man muss nichts tun.
  **③ „Updates nur über WLAN oder LAN laden“** (Standard: an, ab 1.42.0) schont das Datenvolumen: Über **Mobilfunk**,
  Bluetooth-Tethering oder eine **getaktete Verbindung** (Handy-Hotspot, im System als „getaktet“ markiertes Netz,
  LTE-Stick) lädt der Client kein Update. Der Status zeigt dann *„Version … verfügbar – wartet auf WLAN oder LAN“*, ein Chip
  nennt die erkannte Verbindung. Sobald wieder WLAN oder LAN da ist (geprüft jede Minute), lädt und installiert er das Update
  von selbst. Die Suche nach neuen Versionen läuft weiter – sie braucht nur wenige Kilobyte. **Jetzt aktualisieren** fragt
  über Mobilfunk nach (mit Paketgröße): *Auf WLAN warten* oder *Trotzdem laden*. Erkannt wird die Verbindung unter Android
  (WLAN/LAN/Mobilfunk/getaktet), Linux (NetworkManager) und Windows (Verbindungsprofil, „getaktete Verbindung“); auf macOS
  und bei unbekannter Verbindung lädt der Client wie bisher. Der Schalter lässt sich auch in der CPS
  (*Programmieren → System*) für PoC-Geräte setzen.

  ![Update wartet auf WLAN](bilder/10-update-wlan.webp)

  ① Status: neue Version gefunden, Download wartet · ② erkannte Verbindung · ③ der Schalter · ④ **Jetzt aktualisieren**
  fragt vor dem Laden über Mobilfunk nach.
  **② „Startmenü-Verknüpfung mit Icon reparieren“** (Standard: an, ab 1.33.0) prüft bei jedem Start, ob der Client im Menü
  steht und sein Icon hat, und legt fehlende Teile selbst neu an:
  - **Linux:** Menü-Eintrag für GNOME, KDE Plasma, XFCE & Co., Programm im Eintrag startbar (zeigt er ins Leere, blendet
    das Menü ihn aus) und **komplettes Icon-Set** (PNG 16–512 px, HiDPI, SVG, symbolisch). Repariert wird über
    `install.sh --integrate` aus dem Programmordner; ohne Skript richtet der Client Eintrag und Icons selbst ein. Auch der
    Starter `n8-client` prüft das vor jedem Start; `n8-client --menue` richtet nur Menü und Icons neu ein.
  - **Windows:** Verknüpfung „N8 Client“ im Startmenü mit Icon – fehlt sie oder zeigt sie ins Leere, entsteht sie neu. Eine
    kaputte Desktop-Verknüpfung wird mit repariert, neue legt der Client nicht ungefragt an.
  - **macOS:** Hinweis, wenn die App nicht unter *Programme* liegt (dann fehlt sie im Launchpad).
  - Bei **Paket-Installationen** (deb, rpm, AUR, Flatpak, Snap, winget, Store …) fasst der Client das Menü nicht an.
  Unter dem Schalter steht das Ergebnis der letzten Prüfung; jede Reparatur steht im Protokoll. Von Hand geht es unter
  *Berechtigungen* → *Startmenü & Icon* → **Reparieren**.
  **Echtheit:** Der Client lädt Updates nur von `https://github.com/dhartmann1979/N8-Client/releases/download/…` und prüft
  jede Datei gegen die **SHA-256-Prüfsumme**, die GitHub zum Release-Paket angibt. Stimmt sie nicht, wird der Download
  verworfen und nichts installiert (im Protokoll: *Prüfsumme stimmt nicht – Download verworfen*). Ebenso verworfen wird ein
  Paket für eine andere **Prozessor-Architektur** (z. B. ARM64 auf einem x64-PC): *Paket ist für arm64, dieser Rechner ist x64*.
  Laden, Entpacken, „bereit“ und Installieren zeigt eine **Update-Karte mit fester Größe** oben in der App und auf der Seite
  *Update & Version*: Ring und Balken mit Fortschritt, Prozent, geladene und gesamte Megabyte, Geschwindigkeit und
  Restzeit – in Ziffern fester Breite, damit nichts springt. „Jetzt installieren“ bzw. „Details“ rechts; die
  Änderungen der neuen Version stehen darunter lesbar formatiert.

  ![Update wird geladen](bilder/10-update.webp)

  Windows, macOS und Linux tauschen die Dateien selbst aus und setzen dabei jedes Mal **Rechte und Icons** neu:
  - **Linux:** Die neue Version wird zuerst vollständig neben der alten aufgebaut und geprüft (Programmdatei, Bibliotheken,
    **Prozessor-Architektur**), erst dann werden die Ordner getauscht – ein halbes oder falsches Update gibt es nicht mehr. Die
    bisherige Version bleibt als `…/n8-client.vorher` liegen; der Starter `n8-client` greift darauf zurück, falls die neue
    nicht startet. Berechtigungen prüfen und korrigieren, dazu Startmenü-Eintrag und das Icon-Set für GNOME, KDE & Co. samt
    Menü- und Icon-Caches. Liegt der Client systemweit (z. B. `/opt`), fragt die Arbeitsumgebung einmal nach dem
    Administrator-Passwort (pkexec).
  - **Windows:** Download-Sperre der Dateien aufheben, Schreibrechte für künftige Updates, Startmenü-Verknüpfung „N8 Client“
    (und eine vorhandene Desktop-Verknüpfung) mit Icon anlegen bzw. erneuern. Liegt der Client unter *Programme* und ist der
    Ordner nicht beschreibbar, fragt Windows einmal per UAC nach Administratorrechten; danach dürfen Benutzer dort ändern und
    künftige Updates laufen ohne Rückfrage. Die Verknüpfungen entstehen immer für den angemeldeten Benutzer, und der Client
    startet danach **ohne** Administratorrechte.
  - **macOS:** Quarantäne-Kennzeichen entfernen, Rechte setzen, Icon in Finder, Dock und Launchpad auffrischen. Ist *Programme*
    für den Benutzer nicht beschreibbar (Standardbenutzer), fragt macOS einmal nach dem Administrator-Passwort; danach gehört
    die App dem Benutzer. Aus „Downloads“ gestartet (App-Translokation) ist kein Update möglich – die Berechtigungsprüfung
    weist darauf hin.
  Android zeigt einmal den System-Dialog „Installieren“ (beim ersten Mal „Apps aus dieser Quelle zulassen“ erlauben);
  der Client meldet danach, ob die Installation geklappt hat oder warum nicht. Android installiert ein Update nur, wenn es mit
  **demselben Schlüssel** signiert ist wie die installierte App. Ist das nicht so (z. B. beim Wechsel vom Test-Schlüssel auf den
  festen N8-Schlüssel), erklärt der Client das, legt die neue APK unter *Downloads* ab und bietet **App deinstallieren** an –
  danach die APK aus *Downloads* installieren. Das ist nur einmal nötig.
  **Ab 1.51.0 ganz ohne Dialog:** Steckt der Client als privilegierte System-App im Gerät (`/system/priv-app` mit
  Freigabe für `INSTALL_PACKAGES`, z. B. auf dem ELINK YM-258 mit N8-Einrichtung), installiert Android Updates still im
  Hintergrund. *System & Update* im Mini-Menü zeigt dann *Updates: ohne Rückfrage*. Auf normalen Handys bleibt der Dialog.
  **Ab 1.73.0** fragt der Dialog je Update nur einmal: Solange er offen ist oder die Installation läuft, startet der Client
  keinen zweiten Versuch. Nach *Abbrechen* fragt er für diese Version nicht mehr von selbst – **Jetzt installieren** holt es
  nach, die nächste Version kommt wieder automatisch.
  **Kommt trotzdem der Dialog?** (ab 1.55.0) Dann ist die Kopie in `/system/priv-app` älter als 1.51.0 – Android 8/9
  erteilt das Recht nur, wenn auch sie es anfordert. *System & Update* zeigt *Updates: mit Rückfrage – System-Kopie alt*.
  Abhilfe am Rechner: *Programmieren → Gerät & Wartung → Fernwartung → Rechte-Check → Updates ohne Rückfrage →
  korrigieren* (braucht Root über ADB). Der Client ersetzt die System-Kopie durch die installierte Version, sichert die
  alte nach `/data/local/tmp/n8-system-vorher` und startet das Gerät neu. Einmal nötig – danach laufen Updates still.
  iOS erlaubt keine Selbst-Updates – dort bleibt der Link. **Jetzt installieren** erzwingt das Update sofort.

  **Über eine Paketquelle installiert?** Dann aktualisiert sich der Client **nicht selbst** – das übernimmt der
  System-Paketmanager zusammen mit den übrigen Programmen. Sonst würde das Selbst-Update Dateien austauschen, die dem
  Paketmanager gehören, und beim nächsten System-Update wieder überschrieben werden. Seit 1.28.0 erkennt der Client das auf
  allen Plattformen:

  | Plattform | erkannt werden | Update über |
  |---|---|---|
  | **Linux** | DEB (apt/dpkg), RPM (dnf, zypper), Arch-Paket (pacman), **AUR** (`n8-client-bin`, yay/paru), Flatpak, Snap, Nix, Homebrew | `sudo apt update && sudo apt upgrade`, `sudo dnf upgrade --refresh n8-client`, `sudo pacman -Syu`, `yay -Syu`, `flatpak update`, `sudo snap refresh` … |
  | **macOS** | Homebrew (Cask), MacPorts, Mac App Store | `brew update && brew upgrade`, `sudo port upgrade outdated`, App Store |
  | **Windows** | Microsoft Store, winget, Chocolatey, Scoop | Store, `winget upgrade --all`, `choco upgrade all`, `scoop update *` |
  | **Android** | Google Play, F-Droid (auch Droid-ify, Neo Store), Galaxy Store, Amazon, AppGallery, Aurora Store, Obtainium | die jeweilige App |
  | **iOS** | immer App Store bzw. TestFlight | App Store |

  Woran der Client das erkennt (das Erste, was zutrifft): die **Kennzeichen-Datei** `.n8-paket`, die alle Pakete der
  N8schicht mitbringen, die Laufzeitumgebung (Flatpak, Snap), der Installationsort (z. B. `/nix/store`, Homebrew-Caskroom,
  `WindowsApps`, `WinGet\Packages`) und unter Linux die **Paketdatenbank** – gehört die Programmdatei einem Paket
  (`dpkg-query -S`, `rpm -qf`, `pacman -Qqo`), gilt das auch ohne Kennzeichen, etwa für selbst gebaute AUR-Pakete. Unter
  Android fragt der Client das System, welche App ihn installiert hat; eine von Hand installierte APK aktualisiert sich weiter
  selbst.

  ![Paket-Installation: Update über apt](bilder/10-update-paket.webp)

  Auf *Update & Version* steht dann oben, dass eine neue Version da ist, samt Befehl ①. Der Schalter **„Updates automatisch
  laden und installieren“** ist gesperrt ② und der blaue Hinweis ③ nennt die Paketquelle, woran sie erkannt wurde und wie man
  von Hand aktualisiert. *Jetzt prüfen* und die stündliche Suche bleiben – der Client sagt also weiter Bescheid, installiert
  aber nichts. Unter *Berechtigungen* gilt der Programmordner als in Ordnung (er gehört der Paketverwaltung).

  <img src="bilder/handy-update-paket.webp" alt="Handy: über Flatpak installiert" width="260">
- **Protokoll:** Verbindungen, Abbrüche, Moderation, Fehler – mit „Kopieren“ für Fehlermeldungen.
- **Über:** Version, Lizenzen.

- **Bildschirm aus:** Der Client läuft weiter, wenn Display oder Monitor ausgehen. *Bildschirm anlassen* ist standardmäßig aus.
  Am Rechner verhindert *Ruhezustand verhindern, solange verbunden* (Standard: an), dass Windows, macOS oder Linux einschlafen –
  der Monitor darf trotzdem ausgehen. Android fragt beim ersten Verbinden einmal nach der Ausnahme von der Akku-Optimierung.
- **Hintergrundbetrieb:** „Im Hintergrund verbunden bleiben“ (Standard: an). Android startet beim Verbinden einen Dienst mit der
  Benachrichtigung *N8 Client verbunden · Raum …* (beim Empfang: *DL2XYZ spricht*); antippen öffnet die App. Er bleibt auch
  während eines Verbindungsneuaufbaus und bei ausgeschaltetem Display bestehen (ab 1.37.0; der Client prüft alle 15 s, ob er
  noch läuft, und startet ihn sonst neu). Die **Zurück-Taste** schickt den Client in den Hintergrund, statt ihn zu beenden. Beim Einschalten fragt Android, ob die Akku-Optimierung für den
  N8 Client abgeschaltet werden darf – bitte erlauben. iOS hält die App über Hintergrund-Audio aktiv. Am Rechner läuft der
  Client minimiert einfach weiter (Tastatur-PTT nur mit Fokus, im Hintergrund die Bluetooth-Taste nutzen).

Stürzt der Client einmal ab, wird der Fehler festgehalten und beim nächsten Start in einem Fenster gezeigt.

### ⚖️ Impressum & Datenschutz

Unter **System → Über** öffnen die Knöpfe **Impressum** und **Datenschutz** die Angaben zur App. Für die FRN-Server, mit denen du dich
verbindest, ist deren Betreiber verantwortlich – N8-Systeme zeigen dessen Impressum und Datenschutzerklärung unter
`https://<server>/impressum` und `/datenschutz`.

<img src="../../screenshots/desktop-impressum.png" width="640" alt="Impressum in der App">

## 11. Die Funkgerät-Anzeige lesen

![Funkgerät-Anzeige](bilder/11-funkgeraet.webp)

Die Mitte sieht aus wie ein Funkgerät – wie die Live-Ansicht des N8-HotSpot. Der Raumname in der obersten Zeile ist ein
Dropdown zum Wechseln des Raums. Beim Empfangen und Senden läuft das Sprecherfeld in einem weichen Verlauf von Blau bzw.
Magenta nach rechts aus. Das Display hat immer dieselbe Größe
(die des Sendens): Ruhe, Empfang und Senden wechseln, ohne dass etwas springt; *ZULETZT* und die Bluetooth-Zeile stehen immer
da, notfalls mit einem Platzhalter. **Farben:** Empfang (RX) ist immer **blau**,
Senden (TX) immer **magenta**; Grün, Gelb und Rot stehen nur für Zustände (verbunden, Qualität, Warnungen).

- **① LEDs:** *RX* leuchtet blau und pulsiert beim Empfang, *TX* magenta beim Senden (gelb blinkend, solange der Server die
  Freigabe noch nicht erteilt hat), *NET* zeigt die Verbindung zum FRN-Server, *MIC* das Mikrofon, *BT* die Bluetooth-PTT-Taste.
- **② Display (LCD):** eigenes Rufzeichen, Raum, Verbindungsstatus und Uhr (Server, Codec und Zugang beim Darüberfahren).
  Darunter, wer gerade spricht – mit Richtung (▼ RX / ▲ TX), Rufzeichen, Name und Ort, Band und Typ, **Pegel**,
  **Verlust** (beim Senden: Übersteuerung) und Laufzeit.
- **③ Pegel live:** saubere **Wellenform** im 20-ms-Takt – genauso schnell wie die Pegelanzeige, Empfang blau, Senden magenta.
  Oben rechts der Ø-Pegel des Durchgangs.
- **④ ZULETZT:** die letzten Sprecher mit Uhrzeit, Rufzeichen und Dauer.
- **⑤ Bluetooth (klein, ohne Knöpfe):** PTT-Taste mit Verbindungspunkt, Signalstärke und Akku sowie verbundene
  Bluetooth-Audiogeräte mit Akku. Eingestellt wird das alles unter *Einstellungen*.
- **⑥ Statistik-Zeile:** Durchgänge, Sprechzeit, Ø Verlust, Ø Jitter und die Zahl grüner, gelber und roter Durchgänge.
  Ein Tipp darauf öffnet den Reiter **Statistik**.

So wird die Qualität bewertet: **grün** unter 2 % Verlust und unter 90 ms Jitter, **gelb** bis 8 % bzw. 220 ms, **rot** darüber.
Der Verlust ergibt sich aus Lücken zwischen den 200-ms-Sprachpaketen des Servers.

## 12. Bluetooth-Audio (Headsets)

<img src="bilder/12-bt-audio.webp" width="300" alt="Bluetooth-Audio mit zwei Geräten" align="right">

Unter **Audio → Bluetooth-Audio** zeigt der Abschnitt **nur verbundene, aktive Bluetooth-Audio-Geräte** – also
Geräte, deren Audio-Profil gerade verbunden ist. Nur gekoppelte, ausgeschaltete Geräte, Uhren, Tastaturen oder ein Auto ohne
Audio-Verbindung erscheinen nicht. Jedes Gerät hat eine eigene Karte mit:

- **Name** und **Akkustand** (Android; iOS gibt den Akku an Apps nicht weiter),
- seinen **Profilen**: *Medien* (A2DP, beste Tonqualität), *Freisprechen* (Ton und Mikrofon), *LE-Audio*,
- was **gerade darüber läuft**: *Ton aktiv* bzw. *Ton + Mikrofon aktiv*,
- den Knöpfen **Ton hier (Medien)** und **Ton + Mikrofon hier** – die gewählte Rolle ist hervorgehoben (✓).

Darunter der **Bluetooth-Modus**:

| Modus | Ton | Mikrofon | Wann |
|---|---|---|---|
| **Aus** | Android/iOS entscheidet (mit Headset meist darüber) | Gerät | Standard |
| **Ton (Medien)** | Headset in voller Qualität (A2DP) | Gerät | Kopfhörer, Lautsprecher, Autoradio |
| **Headset: Ton + Mikrofon** | Headset (Freisprechprofil, Telefonqualität) | **Headset** | Sprechen übers Headset, Hände frei |

**Sprachverbindung nur bei Bedarf** (Android, Standard: an): Im Headset-Modus baut der Client die Sprachverbindung (SCO bzw.
LE-Audio) zum Headset bzw. Bluetooth-Mikrofon erst beim **ersten Empfangspaket** auf – also bevor die Wiedergabe beginnt, die
mit 250 ms Vorrat startet – oder beim **Drücken der PTT**; aufgenommen wird über das Bluetooth-Mikrofon nur, solange gesendet
wird. Nach dem Durchgang trennt er die Verbindung nach einem einstellbaren **Nachlauf** (Standard 2 s) wieder. So läuft
zwischen den Durchgängen kein Bluetooth-Sprachverkehr – das schont Akku und Funkkanal des Headsets.

**Mehrere Bluetooth-Geräte gleichzeitig:** Jedes verbundene Gerät steht einzeln in den Listen *Ausgabegerät* (als *Medien*
und – mit Mikrofon – als *Freisprechen: Ton und Mikrofon*) und *Mikrofon*, zweizeilig mit Name und Rolle. Die Auswahl hängt
fest an der **Geräteadresse**, nicht an der Position in der Liste – sie trifft also immer genau das angetippte Gerät, auch
wenn sich die Liste zwischendurch ändert. Gewählte Geräte bleiben gespeichert und werden nach dem Wiederverbinden wieder benutzt.

- **Ton + Mikrofon (Freisprechen):** Android 12+ und iOS schalten genau auf das gewählte Gerät (iOS über den bevorzugten
  Eingang; der Ton folgt auf dasselbe Gerät).
- **Ton als Medien:** Android spielt Medien immer über *ein* aktives Medien-Gerät, das nur das System umschalten darf. Ist ein
  anderes aktiv, öffnet der Client das **Ausgabe-Fenster von Android** (bzw. die Bluetooth-Einstellungen) und sagt, welches
  Gerät dort anzutippen ist; der Hinweis verschwindet, sobald es aktiv ist.

**Senden über das Bluetooth-Mikrofon (Android):** Der Client baut die Sprachverbindung auf und **wartet, bis Android das
Headset-Mikrofon wirklich aktiv meldet** (meist 0,3–1 s, höchstens 3 s), erst dann öffnet er die Aufnahme neu und sendet.
Das gilt auch, wenn die Verbindung gerade durch einen Empfang aufgebaut wurde. Im Protokoll steht z. B.
„Bluetooth-Sprachverbindung steht (TIDRADIO Q2L) nach 420 ms“ bzw. ein Hinweis, wenn sie nicht zustande kam.

Im Headset-Modus zeigt der Block, ob die Headset-Verbindung aktiv ist („Aktiv über …“). Geht das Headset kurz verloren und
kommt zurück, stellt der Client den Modus selbst wieder her. Dieselben Modi stehen auch direkt in den Gerätelisten
**Ausgabegerät** („Bluetooth-Ton: … – Medien“, „Bluetooth-Headset: … – Ton und Mikrofon“) und **Mikrofon**
(„Bluetooth-Headset: … – Mikrofon am Headset“). Am Rechner erscheinen Bluetooth-Headsets als normale Audiogeräte in beiden
Listen. Auf dem Hauptbildschirm steht nur die kleine Info-Zeile im Funkdisplay.

**Mikrofon nach Bluetooth-Wechsel:** Wird ein Headset getrennt und wieder verbunden, wechselt das System die Audio-Route.
Der Client erkennt das, öffnet das Mikrofon neu und setzt eine laufende Sendung fort. Zusätzlich wacht er beim Senden über
den Mikrofon-Datenstrom: Kommen länger als 0,6 s keine Daten, startet er die Aufnahme selbst neu. Jeder Neustart steht im
*Protokoll* („Mikrofon neu gestartet: …“).

**Im Funkdisplay und im Zustand der BT-Taste** stehen nur die **aktiven** Bluetooth-Geräte: die verbundene **PTT-Taste**, der
**Lautsprecher** (über den der Ton gerade läuft) und das **Mikrofon** – ein Headset für beides erscheint einmal. Weitere
verbundene Geräte, die gerade nichts tun, stehen nur in den Einstellungen.

Bei **Bluetooth-PTT-Tasten** (Schritt 8) liest der Client zusätzlich den Gerätenamen, das Modell und den **Akkustand**
(Battery Service), misst alle 15 s die Signalstärke und zählt die Tastendrücke. Schon gekoppelte Tasten stehen beim Suchen oben
mit „gekoppelt“ – auch wenn sie nicht mehr werben.

## 13. PoC-Funkgeräte und kleine Displays

![PoC-Displays](bilder/12-poc.webp)

Der N8 Client passt sich an jede Bildschirmgröße an:

| Bildschirm | Ansicht |
|---|---|
| ab ca. 1180 px Breite | drei gleich hohe Spalten: Räume & Stationen · Funkdisplay und PTT · Chat; Statistik als eigener Reiter |
| Tablet (ab 760 px) | Funkgerät und PTT links, Chat rechts; Stationen als eigener Reiter |
| Handy | Reiter Funk, Chat, Stationen, Statistik; große PTT-Taste füllt den Platz unter dem Display |
| Mini-Displays bis ca. 200×280, z. B. 160×128 (ELINK YM-258) | eigene **Mini-Ansicht** im Funkgerät-Stil mit Seiten Funk, Gehört, Kanäle, Stationen, Info – ganz ohne Touch bedienbar (siehe 13.1) |
| PoC-Funkgeräte, sehr kleine Displays (unter 380 px Breite oder 560 px Höhe, z. B. 240×320, 320×480) | einzeilige Kopfzeile, kompaktes Display mit LEDs, Raum, Uhr, Akku der BT-Taste, Sprecher, Pegel und Zeit – der Rest des Bildschirms ist die PTT-Taste; im Querformat nebeneinander. Auf erkannten PoC-Funkgeräten statt der Taste Infos nach Displaygröße (siehe unten) |

**Echte Displayauflösung (ab 1.45.0, Android):** Welche Ansicht passt, entscheidet unter Android die **Auflösung, die das
System meldet** – Pixel, Pixeldichte (dpi) und daraus die Diagonale –, nicht mehr nur die Fenstergröße in logischen Punkten.
Viele preiswerte PoC-Geräte melden nämlich eine unpassende Dichte: Ein 240×320-Display mit Dichte 1,5 wäre nur 160×213
Punkte groß und bekam bisher fälschlich die Mini-Ansicht; ein 160×128-Display mit sehr niedriger Dichte dagegen keine.

![Gleiches Gerät: nach Dichte falsch Mini-Ansicht, nach Pixeln richtig PoC-Ansicht](bilder/13g-display-dichte.webp)

| echte Auflösung | gewählte Ansicht |
|---|---|
| bis 176×240 Pixel (z. B. 160×128, 128×160, 176×220) | **Mini-Ansicht** mit Tastenbedienung (13.1) |
| bis 480×640 Pixel (240×320, 320×480, 480×640) oder kleines Display unter 3,6″ bis 540×960 | **PoC-Ansicht** (kompakte Kopfzeile, Informationsgrad nach Pixeln) |
| größer, unter 600 dp bzw. unter 7″ | **Handy** |
| ab 600 dp kürzere Seite oder ab 7″ | **Tablet** |

![Erkanntes Display in den Einstellungen](bilder/13f-display.webp)

Unter *Darstellung → Oberfläche* steht, was das System meldet **①** (z. B. „Display: 240 × 320 px · 240 dpi · 1,7″ – Vom System
gelesen → PoC-Display“). Der **Informationsgrad ②** und die **Mini-Ansicht ③** richten sich bei *Automatisch* danach;
*Knapp/Mittel/Ausführlich* bzw. *Immer/Nie* übersteuern wie bisher. Auch die CPS am Rechner zeigt das Display des
verbundenen Geräts (Kapitel 19, Seite *Gerät*). Am Desktop und unter iOS bleibt es bei der Fenstergröße.

Auf kleinen Displays schaltet der Client die Glas-Unschärfe automatisch ab (*Darstellung → Oberfläche → Effekte reduzieren*, auch
manuell für schwache Geräte). Mit Steuerkreuz bzw. Tastatur lässt sich die Oberfläche über den hervorgehobenen Fokus bedienen.

**PoC-Funkgerät erkennen (ab 1.38.0):** Auf Android erkennt der N8 Client PoC-Funkgeräte (Handfunkgeräte mit eigener
PTT-Taste) beim Start selbst – am Hersteller (Hytera, Inrico, Sonim, Runbo, Caltta, Kirisun, RugGear …), am Modell (bei Hytera
PNC, PDC, PTC, MNC, P50/P60), an einer PTT-Taste der eingebauten Eingabegeräte und an installierten PoC-Diensten (z. B. Hytera
HyTalk). Dann

- **verschwindet die große runde PTT-Schaltfläche** – gesendet wird mit der Taste am Gerät. Der freie Platz zeigt – je nach
  Displaygröße – die letzten Durchgänge, Tageswerte und Stationen;
- **ab 1.80.0 auf Geräten mit Touchscreen** (z. B. Hytera P50): unten eine **flache PTT-Leiste** über die ganze Breite,
  rechts daneben die Betriebsart (QRV/QRL/QRT). Antippen und halten sendet – zusätzlich zur Taste am Gerät. Beim Senden
  steht darin „SENDET 0:14“, bei QRL/QRT „gesperrt“. Das Funkdisplay darüber bleibt unverändert. Geräte ohne Touchscreen
  zeigen statt der Leiste den Zustand der Gerätetaste („PTT-Taste bereit“);
- schaltet sich die Glas-Unschärfe ab (schont schwache Grafik und Akku);
- hört der Client zusätzlich auf die **Tastencodes und Nachrichten des Herstellers** (siehe Hytera unten).

![Hytera-PoC: 240×320, 320×480, Senden, 360×640, quer](bilder/12b-poc-hytera.webp)

**Informationsgrad nach Displaygröße** (*Darstellung → Oberfläche → Informationsgrad kleiner Displays*, Standard *Automatisch*):

| Display | Stufe | zu sehen |
|---|---|---|
| bis ca. 240×320 / 320×240 | knapp | Funkdisplay, Zustand der PTT-Taste, höchstens zwei letzte Durchgänge |
| ca. 320×480 / 480×320 | mittel | dazu so viele letzte Durchgänge, wie hineinpassen (quer: rechts daneben) |
| ab ca. 360×640 | ausführlich | dazu Tageswerte (Durchgänge, Sprechzeit, eigene Sendezeit) und die Stationen im Raum |

Mit *Knapp*, *Mittel* oder *Ausführlich* lässt sich die Stufe fest einstellen. Es wird nie geblättert – jede Liste zeigt so viele
Zeilen, wie Platz ist.

![PoC-Einstellungen](bilder/07b-poc-tasten.webp)

**Einstellungen** unter *PTT & Tasten → Tastatur, Medientasten & PoC → PoC-Funkgeräte (Android)*:

- **①** Ergebnis der Erkennung mit Begründung (z. B. „Erkannt: Hytera PNC380 – Hersteller Hytera, Modell PNC380, PTT-Taste
  (Code 634)“) und ob das Hytera-Profil aktiv ist.
- **②** *Automatisch* (Standard), *Immer PoC* oder *Nie PoC* übersteuert die Erkennung – etwa für ein Gerät, das nicht erkannt
  wird, oder ein Handy, das fälschlich als PoC gilt. Der Schalter *PTT-Schaltfläche auf PoC-Geräten ausblenden* holt die
  große runde Bildschirm-Taste bei Bedarf zurück. Darunter (ab 1.80.0) *PTT-Leiste am Touchscreen trotzdem zeigen*
  (Standard an) – aus, wenn nur mit der Gerätetaste gesendet werden soll. Beides gibt es auch in der CPS (*System*).
- **③** *Zusätzliche PTT-Tastencodes* und **Taste anlernen**: „Taste anlernen“ wählen und die PTT-Taste am Gerät drücken – der
  Code wird eingetragen. Tasten ohne Android-Keycode (z. B. Motorola LEX L11) erscheinen als **`s` + Scancode**, etwa
  `s744`; so lassen sie sich auch von Hand eintragen. Tastencodes wirken im Vordergrund und – mit der Bedienungshilfe
  *N8 Client – PTT-Taste* – auch im Hintergrund; Systemnachrichten (Felder darüber) immer auch im Hintergrund. Kommt beim
  Anlernen 15 s lang nichts an, erinnert der Client an die Bedienungshilfe. Der zuletzt empfangene Name bzw. Code steht neben den Knöpfen, auch Nachrichten, deren Richtung der
  Client nicht erkennt (mit ihren Zusatzangaben – hilfreich, um sie einzutragen).

**Hytera (PNC360/370/380/550/560, PDC550/680/760, P50/P60 u. a.):** Je nach Modell und Firmware kommt die PTT-Taste als
Systemnachricht (`android.intent.action.PTT_DOWN`/`_UP`, `com.hytera.ptt.down`/`up` und weitere Hytera-Varianten – auch im
Hintergrund) oder als Tastencode **634** (seitliche PTT, z. B. P60). Das Hytera-Profil hört auf beides. Belegt die Hytera-App
**HyTalk** die Taste fest, in HyTalk die PTT-Taste für andere Apps freigeben bzw. HyTalk beenden. Meldet ein Gerät die Taste
anders: mit *Taste anlernen* den Code übernehmen oder den angezeigten Namen der Nachricht eintragen.

**Motorola LEX L10/L11/L11e (ab 1.77.0):** Die LEX-Firmware gibt die PTT-Taste nicht an die App im Vordergrund weiter und
meldet sie je nach Version ohne Keycode. PTT geht deshalb nur mit eingeschalteter Bedienungshilfe *N8 Client – PTT-Taste*
(Einstellungen › Bedienungshilfen, oder per USB *Programmieren › Gerät einrichten*). Danach *Taste anlernen* und PTT drücken –
eingetragen wird z. B. `s744`. Einen früher von Hand eingetragenen Code, der nicht passt, vorher aus dem Feld löschen.

### 13.1 Mini-Ansicht 160×128 – ELINK YM-258 und PoC ohne Touch (ab 1.39.0, neues Display-Layout ab 1.49.0)

Für PoC-Funkgeräte mit Mini-Display ohne Touch hat der Client eine eigene Ansicht im Stil eines Funkgeräts. Seit 1.48.0
sieht sie aus wie das Display des **N8-GD-88**: blaue Statuszeile, großer Sprecher, Kennzeichen-Kästchen und ein
**Pegel** (ab 1.49.1 Voice-Pegel **VP**), der beim Senden zum **MIC-Pegel** wird. Sie gilt automatisch auf dem ELINK YM-258 und auf jedem Display bis
etwa 200×280 Punkte (auch hochkant 128×160; größere Mini-Displays werden mitskaliert). Welche Module die Funk-Seite in
welcher Reihenfolge zeigt, stellst du am Rechner unter *Programmieren* ein (siehe unten, *Anordnung*).

**Ab 1.49.0** folgt die Funk-Seite dem Display-Entwurf (durchgehend Monospace-Schrift, Pegel unten in eigenem Feld,
Fußzeile „OK Menü * Status“), ab **1.49.1** steht in Ruhe **zZz**, der Pegel heißt **VP** (Voice-Pegel), es gibt einen
**Bildschirmschoner**, und kleine PoC-Geräte **ohne Touch** (z. B. 240×320) bekommen dieselbe Ansicht mit Tastenmenü.

#### Das Display erklärt

![Display der Mini-Ansicht mit Nummern (Empfang)](bilder/13e-mini-display.webp)

| Nr. | Element | Bedeutung |
|---|---|---|
| ① | **Zustand** | **zZz** (blau auf schwarz, nichts los), **RX** (grün, jemand spricht), **TX** (rot, du sendest); getrennt **AUS**, beim Verbinden **···**. Seit 1.61.0 ein Kästchen mit fester Größe – beim Wechsel verschiebt sich nichts. |
| ② | **FRN** | Netz-Kennung als Kästchen **im Funkdisplay**, immer vorn in der Kästchenzeile ⑧ (ab 1.63.0; 1.61.0 oben in der Statuszeile). Ob der Client verbunden ist, zeigt ① (getrennt **AUS**, beim Verbinden **···**). |
| ③ | **Betriebsart** | Kästchen im Funkdisplay direkt hinter FRN (ab 1.63.0): **QRV** grün, **QRL** gelb (nur hören), **QRT** rot (stumm); ✱ schaltet um. FRN und Betriebsart stehen in Ruhe, Empfang und Senden immer an derselben Stelle. Ein **Schloss** oben hinter ① = Tastensperre an. |
| ④ | **WLAN, Mobilfunk, Akku, Uhr** | rechts von links nach rechts (ab 1.59.0, Uhr ganz rechts): ab 1.67.0 zuerst **Standort** (Nadel, gefüllt = Position da, hohl = sucht – nur solange APRS den Standort abfragt) und **Bluetooth** (ᛒ, nur solange ein BT-Gerät benutzt wird), dann **WLAN** als Fächer (0–4 Bögen) – nur wenn WLAN eingeschaltet ist, durchgestrichen = nicht verbunden –, **Mobilfunk** mit Netzart (2G–5G) und vier Balken – nur mit SIM-Karte –, **Akku** mit Prozent dicht daneben (ab 1.63.0 eine Einheit; rot ab 15 %, grün beim Laden; ab 1.74.0 wirklich live – alle 5 s direkt vom Kernel-Treiber gelesen, siehe *Menü › System › Akku-Quelle*), **Uhrzeit** des Geräts. WLAN, Mobilfunk, Akku und Uhr stehen ab 1.64.0 mit gleichen Abständen in einer Reihe, alle Symbole gleich hoch, auf ganze Pixel gezeichnet (die Android-Statusleiste ist im Vollbild ausgeblendet). Jedes Element lässt sich unter *Programmieren › Mini-Ansicht* abschalten. |
| ⑤ | **Kanalzeile** | blaue Kanalnummer und Kanal (Raum). In Ruhe steht hier der **Server**, weil der Kanal groß darunter steht; bei der Kanalwahl gelb. |
| ⑥ | **Hauptanzeige** | Empfang: **Rufzeichen** des Sprechers; Senden: **dein Rufzeichen**; Ruhe: **Nummer und Kanalname**; Kanalwahl: gewählter Kanal in Gelb. |
| ⑦ | **Detailzeile** | Empfang: Name und QTH; Senden: „→ Kanal“; Ruhe: Stationen im Kanal; Kanalwahl: Server. |
| ⑧ | **Kästchen** | Immer zuerst **FRN** ② und die **Betriebsart** ③, dahinter: Empfang: Gerät (z. B. *PC Only*, *Android*), Band, Land; Senden: Stationen im Kanal (ab 1.72.0 ohne eigenes TOT-Kästchen – die Restzeit steht in ⑩); Ruhe: *SPERRE*, wenn die Tastensperre an ist. Ohne Verbindung sind FRN und Betriebsart grau (ab 1.72.0). Die Lautstärke steht nicht mehr im Display. |
| ⑨ | **Zustand in Worten** | **Empfang** (grün), **SPRICHT** (rot), **KANALWAHL** (gelb); in Ruhe ab 1.72.0 **Bereit · PTT frei** (grün), **PTT gesperrt** (gelb), **QRL · nur hören** (gelb) oder **QRT · stumm** (rot); ohne Verbindung, was zu tun ist (siehe *Alle Zustände auf einen Blick*). Darüber ggf. der **Hinweis** in Gelb: „Update 1.72.0 · Menü›System“ oder „! Mikrofon · Menü“. |
| ⑩ | **Zusatzzeile** | Empfang: wann die Station heute zuletzt zu hören war und wie oft; Senden: Restzeit („2:47 übrig von 3:00“); Kanalwahl: „wechselt gleich“ bzw. „OK wechseln · Zurück nein“. |
| ⑪ | **Zuletzt** | die zuletzt gehörte andere Station mit Name und „vor 2 min“; noch niemand: „Noch keine Rufe gehört“. |
| ⑫ | **dB-Meter / MIC** | Empfang: **dB** – Pegel der Sprache in dBFS (ab 1.63.0 Standard, ab 1.67.0 mit schnellerem Abfall, Skala −60 −40 −20 0, grün, laut gelb/rot; wahlweise Voice-Pegel **VP** mit Skala 1 3 5 7 9 +40), weiße Marke = Spitzenwert der letzten Sekunde. Senden: **MIC** mit Skala −30 … 0 dB – **blau** gut, **gelb** laut, **rot** übersteuert. |
| ⑬ | **Kanalposition** | Kanal x von y („1/5“). |
| ⑭ | **Dauer** | Dauer des laufenden Durchgangs (Empfang oder Senden). |
| ⑮ | **Pegelwert** | Empfang in dBFS (z. B. **−9 dB**, ohne Signal „–“), beim Senden **−12 dB**; mit Skala *Voice-Pegel* (am Rechner) als Stufe (z. B. **9+9**). |
| ⑯–⑱ | **Fußzeile** | Funk-Seite: **OK Menü  * Status**, rechts die Seite („1/5“). Andere Seiten: Menü · Seitenname · Funk. Menü: Wählen · Zurück. Kurze Rückmeldungen erscheinen in der Mitte 3 s lang in Gelb. |

#### Alle Zustände auf einen Blick (ab 1.72.0)

Auf Wunsch von Daniel („alle Zustände des Funkdisplays auf ordentliche, professionelle Darstellung und Informationsgehalt
prüfen“) sagt das Funkdisplay seit 1.72.0 in jedem Zustand, **was los ist** und **was zu tun ist** – ohne doppelte Angaben.

![Funkdisplay: alle zwölf Zustände](bilder/13j-mini-zustaende.webp)

| Zustand | ① | Groß ⑥ | Detail ⑦ | Zustand ⑨ / Zusatz ⑩ |
|---|---|---|---|---|
| Ruhe | zZz | Kanalnummer + Name | Stationen im Kanal | **Bereit · PTT frei** (grün) |
| Empfang | RX | Rufzeichen | Name · QTH | **Empfang** + Dauer, „zuletzt … · 4× heute“ |
| Senden | TX | dein Rufzeichen | → Kanal | **SPRICHT** + Dauer, „2:47 übrig von 3:00“ |
| QRL | zZz | Kanal | Stationen | **QRL · nur hören** (gelb), „✱ Betriebsart wechseln“ |
| QRT | zZz | Kanal | Stationen | **QRT · stumm** (rot), „✱ Betriebsart wechseln“ |
| Kanalwahl | zZz | gewählter Kanal (gelb) | Server | **KANALWAHL**, „wechselt gleich“ |
| Verbinden | ··· | **Verbinde …** | Serveradresse | **Bitte warten …** |
| Anmeldung | ··· | **Anmeldung** | Serveradresse | **Rufzeichen wird geprüft** |
| Getrennt | AUS | **Getrennt** | Nicht verbunden | **Anruf-Taste: verbinden** |
| Abgelehnt | AUS | **Abgelehnt** (rot) | Zugang abgelehnt | **Anruf-Taste: verbinden**, „Konto prüfen: Menü › FRN-Konto“ |
| Kein Konto | AUS | **Kein Konto** | Rufzeichen fehlt | **OK › Menü › FRN-Konto** |
| Update | zZz | Kanal | Stationen | gelbe Zeile „Update x.y.z · Menü›System“ über dem Zustand |

**Was ist der Voice-Pegel (VP)?** FRN überträgt keine Feldstärke, ein S-Meter gibt es also nicht. Wie beim N8-GD-88 zeigt
der Client stattdessen den **Pegel der empfangenen Sprache** in S-Meter-ähnlichen Stufen: 1 = −66 dBFS, je Stufe 6 dB,
9 = −18 dBFS, darüber 9+10 … 9+18 (0 dBFS). Leise Stationen stehen niedrig, laute oder übersteuernde hoch – genau das,
was man zum Einstellen braucht. Darum heißt die Anzeige seit 1.49.1 **VP** statt S. **Ab 1.63.0** (Wunsch Daniel: „S-Meter auf
PoC ist dann ein dB-Meter“) zeigt die Mini-Ansicht den Pegel standardmäßig direkt in **dB** (dBFS, −60 … 0); ältere
Einstellungen werden einmalig umgestellt. Die Stufen-Anzeige VP lässt sich am Rechner unter *Programmieren › Mini-Ansicht* wieder wählen.

![ELINK YM-258: Ruhe, Empfang, Senden, Ruhe mit Update-Hinweis](bilder/13b-mini-ym258.webp)

#### Die fünf Seiten

| Seite | Inhalt |
|---|---|
| **1 Funk** | die Anzeige oben – Sprecher, Senden oder Kanal |
| **2 Gehört** | letzte Durchgänge: ▼ gehört (blau) / ▲ gesendet (magenta), Rufzeichen, Dauer, Uhrzeit |
| **3 Kanäle** | alle Räume mit Kanalnummer **01, 02 …** und Stationszahl; der aktuelle Kanal ist grün und fett, **OK wechselt** |
| **4 Stationen** | Stationen im Kanal mit QTH; ◉ blau = spricht gerade, × rot = stummgeschaltet |
| **5 Info** | Rufzeichen, Server, Kanal, Durchgänge und Sprechzeit heute, eigene Sendezeit, Akku, Betriebsart, Version |

Listen zeigen so viele Zeilen, wie Platz ist; die Auswahl ist ein heller Balken mit Farbkante, rechts zeigt eine schmale Leiste,
wo in der Liste du bist, oben rechts steht die Position („3/7“).

![ELINK YM-258: Menü oben, Menü unten, Berechtigungen, System & Update](bilder/13c-mini-ym258-menue.webp)

#### Tasten

| Taste | Wirkung |
|---|---|
| ◀ ▶ | Seite wechseln |
| ▲ ▼ | Funk: **Kanal vorwählen** · Listen und Menü: Auswahl |
| OK | Funk: vorgewählten Kanal übernehmen, sonst Menü · Kanäle: wechseln · Menü: ausführen |
| Menü / linker Softkey / # | Menü öffnen oder schließen |
| Zurück / rechter Softkey | Vorwahl verwerfen, Menü schließen bzw. zur Funk-Seite |
| 1 – 5 | Seite direkt |
| ✱ | Betriebsart QRV → QRL → QRT |
| Anruftaste | Verbinden |
| PTT (Seitentaste) | Senden |
| belegte Tasten, Drehknopf | was am Rechner unter *Programmieren* eingestellt ist (Kapitel 19) |
| Lautstärketasten | Lautstärke des Geräts (System) |

**Kanalwechsel wie am Funkgerät:** Auf der Funk-Seite wählt ▲ ▼ den nächsten bzw. vorigen Kanal vor – die Anzeige wird
gelb und zeigt Nummer, Namen, Server und Stationszahl, darunter **KANALWAHL**, unten „Kanal wechseln?“. **OK** übernimmt, **Nein**/Zurück verwirft; ohne
Bestätigung verfällt die Vorwahl nach 6 s. So wechselt niemand versehentlich den Raum.

![ELINK YM-258: Kanal-Vorwahl, Gehört, Info, Ruhe](bilder/13d-mini-ym258-kanal.webp)

#### Anordnung: Module, Seiten und Optionen (ab 1.48.0)

Geräte ohne Touch stellst du am Rechner ein: *Programmieren → Mini-Ansicht* (Kapitel 19). Gespeichert wird das als
Einstellung **miniLayout** im Codeplug, die Vorschau dort zeigt genau die Darstellung des Geräts (Bereit, Empfang, Senden).

| Modul der Funk-Seite | Inhalt | Standard |
|---|---|---|
| **Kanalzeile** | Kanalnummer, Name, Position | an, 1. |
| **Sprecher** | großes Rufzeichen, Detailzeile, Kennzeichen, Zustand und Zeit | an, 2. |
| **Pegel / MIC** | Sprachpegel in dB (oder VP), beim Senden MIC – steht immer unten | an, 3. |
| **Zuletzt gehört** | „Zuletzt … vor 2 min“ in der Mitte | an, 4. |
| **Heute** | Feld **H**: Durchgänge, Sprechzeit, eigene Sendezeit | aus |
| **Tastenhinweise** | „▲▼ Kanal OK Menü ◀▶ Seite“ | aus |

- **Seiten:** Gehört, Kanäle, Stationen und Info lassen sich ausblenden und umsortieren; *Funk* ist immer die erste Seite.
  ◀ ▶ und die Zifferntasten 1–5 folgen der eingestellten Reihenfolge, ausgeblendete Seiten werden übersprungen.
- **Optionen:** Standort und Bluetooth (ab 1.67.0), WLAN, Mobilfunk (ab 1.57.0), Akku und Uhr in der Statuszeile, QRV-Kästchen im Funkdisplay, **dB-Meter** (dBFS, Standard ab 1.63.0) oder **Voice-Pegel** (Stufen), **Spitzenwert-Marke**, **Bildschirmschoner** (Wartezeit und Stil, siehe unten).
- Passen zu viele Module nicht aufs Display, verkleinert die Ansicht den Inhalt, statt etwas abzuschneiden.

![Stand 1.48.0: Kanalwahl, QRL mit schwachem Akku, eigene Anordnung mit dB-Skala und Feld H, Info](bilder/13i-mini-gd88.webp)

#### Bildschirmschoner (ab 1.49.1)

Nach einer einstellbaren Zeit **in Ruhe ohne Taste** (kein Empfang, nicht senden, kein Menü offen) wechselt die Mini-Ansicht
auf einen schwarzen Schoner. Empfang, Senden und **jede Taste** wecken sofort; die weckende Taste löst nichts aus – du
wechselst also nicht versehentlich den Kanal. Uhr und zZz wandern jede Minute ein Stück, damit nichts einbrennt. **Ab 1.67.0** stellt der
Schoner die **Beleuchtung auf 10 %** (nur für den N8 Client, Android); beim Aufwecken gilt wieder die eingestellte Helligkeit.
**Ab 1.71.0** ist die Schoner-Helligkeit im *Menü → Display → Schoner-Hell.* einstellbar (1, 5, 10, 20, 30 oder 50 %).

| Stil | Anzeige |
|---|---|
| **Uhr** (Standard) | große Uhrzeit, Wochentag und Datum, darunter „zZz · Kanal · Akku“ |
| **zZz** | nur ein wanderndes „zZz“ |
| **Schwarz** | ganz dunkel |

Wartezeit: **aus, 30 s, 1, 2 (Standard), 5 oder 10 min**. Einstellen am Gerät im *Menü → Display → Schoner* (jedes OK die
nächste Zeit) und *Schoner-Stil*, am Rechner unter *Programmieren → Mini-Ansicht → Bildschirmschoner* – dort zeigt die
Vorschau rechts mit **Schoner** genau das Bild des Geräts. Darüber steht ab 1.76.0 der Abschnitt **Display** mit
*Display aus nach* und *Helligkeit* (wie *Menü → Display* am Gerät, siehe unten).

![Bildschirmschoner: Uhr und zZz](bilder/13j-mini-schoner.webp)

#### Display, Tastenlicht und Hinweis-LED (ab 1.71.0)

![Mini-Ansicht: Menü Display](bilder/13l-mini-display.webp)

Im *Menü → Display* liegt alles, was das Display und die Beleuchtung betrifft. Jedes OK schaltet eine Zeile weiter:

| Zeile | Wirkung |
|---|---|
| **Helligkeit** | **System** (Standard, wie in Android eingestellt) oder 10 … 100 %. Gilt für das ganze Gerät, wenn der Client die Systemhelligkeit ändern darf (System-App oder Rechte-Check *Display-Helligkeit und Abschaltzeit*), sonst nur im Client. |
| **Display aus** (ab 1.76.0) | Zeit ohne Bedienung, nach der das Display ausgeht: **System** (Standard, unverändert – zeigt den Wert aus Android, z. B. „System 30 s“), 15 s, 30 s, 1, 2, 5, 10, 30 min oder **nie**. Stellt die Android-Abschaltzeit für das ganze Gerät ein. Zurück auf *System* stellt den Wert von vor der ersten Änderung wieder her. Fehlt das Recht, steht gelb **Gesperrt · CPS › Rechte** darunter. Geht das Display früher aus, als der Schoner startet, steht gelb **Hinweis · kein Schoner** da. |
| **Schoner / Schoner-Stil** | wie bisher, siehe *Bildschirmschoner* |
| **Schoner-Hell.** | Helligkeit, solange der Schoner läuft: 1, 5, **10** (Standard), 20, 30 oder 50 % |
| **Vollbild** | Auto → Immer → Nie (siehe *Vollbild*) |
| **Tastenlicht** | an (Standard) / aus – der Client steuert die Tastenbeleuchtung selbst (siehe unten) |
| **Licht-Art** | **Glimmen** (Standard): schwaches Glimmen und weiches Ausfaden · **Pulsieren**: kein schnelles Takten, beim Laden langsames Blinken, nach dem Nachleuchten hart aus |
| **Nachleuchten** | wie lange das Tastenlicht nach dem letzten Tastendruck voll leuchtet: 3, **5**, 10, 20 oder 30 s, danach faded es aus |
| **Laden** | nur beim Laden: zeigt „lädt · glimmt“ bzw. „voll · leuchtet“ |
| **Hinweis-LED** | **gelb blinkt** (Standard) / aus – bei ungelesenen Benachrichtigungen blinken Rot und Grün zusammen (gelb) |
| **Test: Senden / Empfang / Hinweis / Tastenlicht** | ab 1.75.0: zeigt Rot, Grün, gelbes Blinken bzw. Tastenlicht an + Ausfaden für 4–6 s – zum Prüfen am Gerät |
| **LED-Steuerung: N8-Firmware** | ab 1.75.0: erscheint, wenn der Firmware-Dienst `n8-chargeled` die LEDs schaltet (siehe unten) |

**Tastenbeleuchtung:**
- **Laden:** Die Tastenbeleuchtung **glimmt**, solange das Kabel steckt. Ist der Akku **voll (100 %)**, leuchtet sie durch.
  (Der Kernel des YM-258 meldet „voll“ schon ab ca. 50 % – der Client zählt deshalb nur den Ladestand.)
- **Taste:** Jeder Tastendruck schaltet sie voll an. Nach der Nachleuchtzeit faded sie aus – sofort, sobald das Display
  dunkler wird (Schoner) oder ausgeht.
- Die Tastenbeleuchtung des YM-258 kennt nur **an oder aus**. Glimmen und Faden entstehen, indem der Client sie sehr schnell
  ein- und ausschaltet (100-mal pro Sekunde). Flackert das sichtbar, *Licht-Art → Pulsieren* wählen.
- Ohne Client-Steuerung schaltet die ELINK-Firmware das Licht bei jedem Tastendruck für etwa 4 Sekunden an. Das bleibt so,
  solange der Client das Tastenlicht nicht selbst hält (z. B. bei Tastendruck in einer anderen App).

**Hinweis-LED:** Liegt eine **ungelesene Benachrichtigung** vor (z. B. verpasster Anruf, SMS, Nachricht einer anderen App),
blinkt die Status-LED **gelb** (Rot + Grün zusammen, 0,4 s an, 1,6 s aus). Laufende Anzeigen wie die FRN-Verbindung zählen
nicht. Beim Senden und Empfang hat die Anzeige für Senden/Empfang Vorrang. Der Client zählt nur die Benachrichtigungen, er
liest keine Inhalte.

**N8-Firmware (ab 1.75.0):** Auf YM-258 mit N8-Firmware schaltet der Root-Dienst `n8-chargeled` Rot, Grün und die
Tastenbeleuchtung – sonst niemand, auch nicht die ELINK-Firmware (keine rote Lade-Anzeige mehr). Der Client meldet ihm
seinen Zustand (Senden, Empfang, Hinweis, Tastendruck, Einstellungen) über die Datei `files/n8-led` in seinem
Datenordner; Tastendrücke erkennt der Dienst zusätzlich selbst, auch wenn eine andere App vorne ist. Damit gilt:
Senden = **rot**, Empfang = **grün**, Hinweis = **gelb blinkend**. Freigaben im Rechte-Check sind dort nicht nötig (der
Dienst nimmt sie ohnehin zurück) – der Rechte-Check bietet sie dann auch nicht an.

**Welche Hinweise blinken gelb?** Ab 1.75.0 die eigenen Hinweise des Clients: **ungelesene Chat-Nachrichten** und ein
**verfügbares Update** (im Display-Menü steht dann „blinkt (Anzahl)“). Benachrichtigungen anderer Apps kommen nur dazu,
wenn Android den Benachrichtigungszugriff erlaubt – auf dem YM-258 nicht (Gerät mit wenig Speicher, `ro.config.low_ram`).

**Ohne N8-Firmware – einmal freigeben (Rechner, USB):** *Programmieren → Gerät & Wartung → Fernwartung → Rechte-Check*:
**Tastenlicht & Hinweis-LED freigeben** (Root, dauerhaft über `/system/etc/init/n8-keylight.rc`),
**Benachrichtigungszugriff (Hinweis-LED)** und **Display-Helligkeit und Abschaltzeit** – jeweils *korrigieren* (19.12). Fehlt
etwas, steht es gelb im Display-Menü („Tastenlicht gesperrt“, „Hinweise: Zugriff fehlt“ – OK öffnet die Android-Einstellung).

#### Sperrbildschirm (ab 1.50.0)

Der Bildschirmschoner kann das Gerät zugleich **sperren** – wie der Sperrbildschirm eines Handys, nur mit Tasten. Gesperrt
wird, sobald der **Schoner startet** oder das **Display ausgeht** (Ein/Aus-Taste), außerdem über *Menü → Jetzt sperren*.
**PTT und Empfang bleiben immer frei:** Wer gesperrt ist, hört weiter mit und kann jederzeit senden; nur Menü, Kanalwahl,
Drehknopf und belegte Tasten sind gesperrt.

| Sperre | Entsperren |
|---|---|
| **aus** (Standard) | keine Sperre – der Schoner verhält sich wie bisher |
| **OK lang** | **OK 1,2 s halten** – der blaue Balken läuft voll. Alternativ eine Taste mit der Funktion *Tastensperre*. |
| **PIN** | 4-stellige PIN: Taste drücken, dann je Stelle mit **Drehknopf oder ▲ ▼** die Ziffer wählen und **OK** (Zifferntasten gehen auch). ◀ bzw. Zurück geht eine Stelle zurück. Nach **5 falschen PINs** 30 s Pause. |

Die erste Taste weckt nur (zeigt den Sperrbildschirm mit Uhr, Datum und **GESPERRT**); nach 10 s ohne Taste geht es zurück
in den Schoner. Eingegebene Stellen erscheinen als ●, nur die aktuelle Ziffer ist zu sehen.

**Einstellen am Gerät:** *Menü → Sperre: aus* – jedes OK schaltet *aus → OK lang → PIN*. Ist noch keine PIN festgelegt,
fragt der Client sie beim Umschalten auf PIN ab (**NEUE PIN**, Ziffern mit ▲ ▼ bzw. Drehknopf, OK weiter; nach der
4. Stelle gespeichert). *PIN ändern* legt eine neue fest, *Jetzt sperren* sperrt sofort.
**Am Rechner:** *Programmieren → Mini-Ansicht → Sperrbildschirm* (keine Sperre / OK lang / PIN und das PIN-Feld); die
Vorschau rechts zeigt mit **Sperre** das Bild des Geräts. Im Codeplug: `miniLayout.options.lock` (`off`, `key`, `pin`) und
`lockPin`.

> **Tipp:** Mit dem N8-Mini-Android (eigene Firmware für das YM-258, siehe N8-PoC) ist die Android-eigene Bildschirmsperre
> ausgeschaltet – die Sperre des Clients ist dann die einzige.

![Sperre: OK lang, PIN-Eingabe, falsche PIN, Menü, neue PIN festlegen](bilder/13l-mini-sperre.webp)

![Sperrbildschirm auf 240×320](bilder/13m-sperre-240x320.webp)

#### Kleine PoC-Geräte ohne Touch (ab 1.49.1)

Die Mini-Ansicht mit Tastenmenü gilt bei *Mini-Ansicht: Automatisch* jetzt auch für **PoC-Funkgeräte mit kleinem Display
(bis 480×640) ohne Touchscreen**. Der Client fragt Android, ob ein Touchscreen da ist (Systemmerkmal *und* Eingabegerät);
fehlt einer, steht unter *PoC-Funkgeräte* „ohne Touch“ in der Erkennung. Die Ansicht wächst mit dem Display mit
(z. B. 1,5-fach auf 240×320). Mit Touch bleibt es bei der normalen PoC-Oberfläche; *Mini-Ansicht: Immer* erzwingt sie.

![PoC-Gerät 240×320 ohne Touch: Ruhe, Empfang, Senden, Menü, System](bilder/13k-poc-240x320.webp)

#### Vollbild (ab 1.48.0)

Auf PoC-Geräten mit kleinem Display blendet der Client die **Android-Statusleiste und Navigationsleiste aus**, damit das
ganze Display für die Anzeige da ist. Holt eine Wischgeste, ein Dialog oder die Home-Taste die Leisten zurück, verschwinden
sie nach 2 Sekunden wieder; ebenso, wenn der Client wieder in den Vordergrund kommt.

| Einstellung | Wirkung |
|---|---|
| **Automatisch** (Standard) | Vollbild auf erkannten PoC-Geräten mit kleinem Display und in der Mini-Ansicht |
| **Immer** | Vollbild auf jedem Android-Gerät |
| **Nie** | Leisten bleiben sichtbar |

Einstellen: am Gerät *Menü → Vollbild* (jedes OK schaltet Auto → Immer → Nie), in der vollen Ansicht *Darstellung →
Oberfläche → Vollbild* oder am Rechner im Codeplug (*Programmieren*).

#### Menü (Software-Optionen)

| Eintrag | Wirkung |
|---|---|
| **Verbinden / Trennen** | FRN-Verbindung auf- bzw. abbauen (rot = Trennen, grün = Verbinden; ohne Konto „FRN-Konto einrichten“) |
| **Kanal wechseln** | springt auf die Seite Kanäle |
| **Betriebsart: QRV** | jedes OK schaltet QRV → QRL → QRT |
| **Lautstärke 100 %** | jedes OK +10 % (bis 200 %, dann wieder ab 0 %) – Wiedergabe des Clients, unabhängig von der Systemlautstärke |
| **Apps** | nur als Startbildschirm: alle anderen Apps und die Android-Einstellungen |
| **Als Startbildschirm / Startbildschirm: aktiv** | Client als Home-App anbieten bzw. Auswahl der Home-App öffnen (siehe unten) |
| **Startbildschirm aus** | Angebot zurückziehen (nur solange er nicht gewählt ist) |
| **FRN-Konto** | Rufzeichen, Name, E-Mail, Passwort, QTH und Land am Gerät eintragen |
| **Berechtigungen** | ab 1.49.0: alle Prüfpunkte mit ✓ / ! (Mikrofon, Bluetooth, Benachrichtigungen, Akku-Optimierung, Updates installieren …). Erste Zeile **Alles beheben** bzw. **Neu prüfen**, OK auf einem Punkt behebt ihn (oder zeigt die Erklärung). Fehlen nötige Rechte, steht die Zahl im Eintrag („Berechtigungen (2!)“). |
| **APRS: aus / an · GPS ok** | ab 1.62.0: Untermenü *APRS-Position* – **APRS melden** an/aus, **Jetzt melden**, **Genauigkeit** (genau → ~200 m → ~2 km → ~20 km → ~100 km), **Raum senden** an/aus, **Ortung** (ab 1.65.0), **Standort einschalten** (nur wenn aus); darunter Rufzeichen mit SSID, GPS, Position, Server-Anmeldung, letzte Meldung. Gelb, solange APRS an ist, aber noch kein GPS-Empfang da ist. Alles Weitere unter *APRS-Position melden* (Abschnitt 4). |
| **System & Update** | ab 1.49.0: oben **Auf Update prüfen** → bei neuer Version **Update laden x.y.z** → **Installieren x.y.z**; darunter Version, neueste Version, Prüfstatus, **Auto-Update** (OK schaltet an/aus), Gerät, Android-Version, Display, PoC-Erkennung, Akku, Berechtigungen. |
| **Display** | ab 1.71.0: Untermenü mit **Helligkeit** (System → 10 … 100 %), **Schoner**, **Schoner-Stil**, **Schoner-Hell.**, **Vollbild** (Auto → Immer → Nie), **Tastenlicht**, **Licht-Art**, **Nachleuchten** und **Hinweis-LED** – siehe *Display, Tastenlicht und Hinweis-LED* |
| **Sperre: aus** | ab 1.50.0: jedes OK aus → OK lang → PIN (beim ersten Mal PIN festlegen), siehe *Sperrbildschirm* |
| **PIN ändern** | ab 1.50.0, nur bei Sperre PIN: neue 4-stellige PIN festlegen |
| **Jetzt sperren** | ab 1.50.0, nur mit Sperre: sofort sperren |
| **Volle Ansicht** | normale Oberfläche mit allen Einstellungen (auf 160×128 sehr eng; Zurück führt in die Mini-Ansicht) |
| **Schließen** | Menü zu |

**Einstellungen in der vollen Ansicht**, die die Mini-Ansicht betreffen:
- *Darstellung → Oberfläche → Mini-Ansicht*: **Automatisch** (Standard: YM-258 und Displays bis ca. 200×280), **Immer**, **Nie**.
- *Darstellung → Oberfläche → Vollbild*: **Automatisch**, **Immer**, **Nie**.
- *PTT & Tasten → Tastatur, Medientasten & PoC → PoC-Funkgeräte*: Erkennung (Chip „Mini-Display 160×128“), PoC-Modus,
  PTT-Tastencodes und *Taste anlernen*, Schalter **Als Startbildschirm (Home-App) anbieten**.
- *PTT & Tasten → PTT-Modus*: **Sendezeitbegrenzung** – die Restzeit steht beim Senden in der Anzeige.

#### Erste Einrichtung ohne Touch

Ohne Konto zeigt die Funk-Seite „Kein Konto“ – **OK** öffnet *FRN-Konto*. Mit ▲ ▼ ein Feld wählen, **OK** öffnet die
Texteingabe des Geräts (Mehrfachtipp), **OK** speichert und geht zum nächsten Feld, Zurück bricht ab. „Fertig › Verbinden“
verbindet. Pflichtfelder, die noch fehlen, sind gelb.

#### Als Startbildschirm (Home-App) einrichten

1. *Menü → Als Startbildschirm* wählen (oder in der vollen Ansicht *PTT & Tasten → PoC-Funkgeräte → Als Startbildschirm
   (Home-App) anbieten*).
2. Android öffnet die Auswahl der Startbildschirm-App: **N8 Client** und **Immer** wählen. Bei manchen Geräten steht die
   Auswahl unter *Einstellungen → Apps → Standard-Apps → Startbildschirm-App*.
3. Fertig: Nach dem Einschalten und mit der Home-Taste erscheint direkt die Funk-Seite. Andere Apps öffnet *Menü → Apps*.

Zurücknehmen: in den Android-Einstellungen eine andere Startbildschirm-App wählen und danach im Client *Startbildschirm aus*
bzw. den Schalter ausschalten. Auf normalen Handys bietet sich der Client nie von selbst als Startbildschirm an.

**N8-Mini-Android (ab 1.50.0):** In der eigenen Firmware für das YM-258 steckt der Client als System-App, und die Firmware
meldet sich mit `ro.n8.firmware=1`. Dann bietet sich der Client beim Start **selbst** als Startbildschirm an, die Firmware
setzt ihn beim ersten Einschalten als Standard – Schritte 1 und 2 entfallen. Unter *System & Update* steht dann *Firmware: N8-Mini-Android*.

**Andere PoC-Geräte:** Inrico, Sonim, Runbo, Caltta, RugGear, Zello-kompatible … melden die seitliche PTT-Taste meist als
Systemnachricht; die üblichen Namen kennt der Client. Geräte, deren PTT-Taste als normale Taste meldet, funktionieren auch mit
*Anlernen* der Tastatur-PTT oben.

#### Bluetooth-PTT-Knopf am Gerät anlernen (ab 1.82.0)

![Bluetooth-PTT im Mini-Menü: Menüpunkt, Untermenü, gefundener Knopf](bilder/13n-mini-btptt.webp)

PoC-Geräte ohne Touch (z. B. Hytera P50 in der Mini-Ansicht, ELINK YM-258) richten den Bluetooth-PTT-Knopf direkt im
**Menü → BT-PTT** ein. Der Menüpunkt zeigt den Zustand (*aus*, *verbunden*, *nicht erreichbar* oder die angelernte Taste).

1. Den Knopf einmal drücken, damit er aufwacht. Das Untermenü sucht beim Öffnen 8 s lang, **Suchen** sucht erneut.
2. Den gefundenen Knopf (unten in der Liste) wählen und **OK** drücken, dann die PTT-Taste drücken, halten und loslassen.
   Meldet sich der Knopf als BLE-Taste, verbindet sich der Client ab jetzt selbst mit ihm. Meldet er sich als Tastatur- oder
   Headset-Taste, übernimmt der Client den Tastencode als PTT-Taste.
3. **Benutzen** schaltet den Knopf an und aus, **Verhalten** wechselt zwischen *Halten* und *Umschalten*.
4. **Taste lernen** lernt eine Tastatur- oder Headset-Taste ohne Suche an. **Angelernt** und **Zuletzt** zeigen, was der
   Client kennt bzw. zuletzt empfangen hat.

Findet die Suche nichts: Bluetooth einschalten, den Knopf von anderen Handys entkoppeln bzw. zurücksetzen und erneut suchen.

### 13.2 Status-LED des Funkgeräts (ab 1.44.0)

![Status-LED](bilder/13f-status-led.webp)

Viele PoC-Funkgeräte haben oben eine LED. Der N8 Client schaltet sie wie bei einem Handfunkgerät: **rot beim Senden, grün
beim Empfang**, kurz grün aufblitzen in Bereitschaft, gelb blinkend beim Verbinden, rot aufblitzend, wenn die Verbindung weg
ist. Einstellen unter *Einstellungen → PTT & Tasten → Status-LED des Geräts*:

① Der aktuelle Zustand, die Farbe und der Weg, über den der Client die LED gerade schaltet.
② **Ansteuerung**: *Automatisch* nimmt den ersten Weg, der am Gerät geht. Fest wählbar: *LED-Treiber (sysfs)*,
*Tasten-/Eingabe-LED*, *Benachrichtigungs-LED*, *Hersteller-Nachricht* oder *Aus*. *Nur auf PoC-Funkgeräten* (Standard)
lässt normale Handys in Ruhe.
③ **Farbe und Muster je Zustand** (Dauerlicht, Blinken, schnell blinken, kurz aufblitzen); die LED links führt es vor, die
Zeile des aktuellen Zustands ist hervorgehoben. ▶ zeigt die Einstellung 3 s lang am Gerät.
④ **Hersteller-Nachrichten**: eigene Vorlagen, mehrere mit `;` getrennt, z. B.
`com.hersteller.LED color={color} on={on} @com.hersteller.dienst`. Platzhalter: `{state}` (tx, rx, idle, connecting, offline),
`{color}` (red, green, yellow …), `{on}` (1/0), `{r}` `{g}` `{b}` (0–255), `{argb}`, `{pattern}`, `{onMs}`, `{offMs}`.

Darunter: **LED testen (alle Farben)**, jeden Weg einzeln testen und **Gerät neu prüfen**. Die **Diagnose** listet alle LEDs
des Treibers (✓ schaltbar, ✗ gesperrt) und die letzte Rückmeldung von Android.

**Falsche Farbe? (ab 1.58.0)** Der Client erkennt die Farbe einer LED an ihrem Namen im Treiber. Leuchtet sie z. B. beim
Empfang rot statt grün, in der **Diagnose** jede LED mit 🔦 einzeln testen (3 s an, danach wie vorher) und bei *Farbe dieser
LED* die echte Farbe wählen: *Rot*, *Grün*, *Blau*, *Weiß/einfarbig* oder *nicht benutzen* (*automatisch* = aus dem Namen).
Die Zuordnung gilt sofort und steht als `ledMap` auch im Codeplug. *Zuletzt geschrieben* zeigt, was der Client zuletzt an
die LED geschickt hat.

**ELINK-Geräte (YM-258 u. a., ab 1.69.0):** Hier schaltet die **Firmware** die LED selbst – Rot beim Laden, Grün bei
vollem Akku. Der Client nimmt deshalb automatisch den Weg *Funkgerät-Firmware (ELINK)* und meldet ihr Senden, Empfang und
Verbindung (`android.ptt.send.start/over`, `android.ptt.recv.start/over`, `android.ptt.online/offline`). Die Firmware zeigt
dann **Rot beim Senden und Grün beim Empfang**, danach wieder ihre eigene Anzeige. Die Farben und Muster der Tabelle oben
gelten dort nicht – die bestimmt die Firmware. **Am Ladekabel** leuchtet die LED in Ruhe und nach dem Senden rot – das ist
die Lade-Anzeige der Firmware, kein Fehler; beim Empfang wird sie trotzdem grün. Ohne Kabel ist sie in Ruhe aus.

**Rot, obwohl Grün eingestellt ist? (ab 1.69.0)** Häufigste Ursache ist die **Lade-Anzeige**: Viele Geräte lassen die rote
LED vom Kernel steuern (Trigger `battery-charging`), solange ein Kabel steckt – etwa beim Programmieren per USB. Die
Diagnose zeigt das jetzt direkt an den LEDs (*Kernel: battery-charging*) und darunter als Hinweis:

![Hinweise in der LED-Diagnose](bilder/13g-led-hinweise.webp)

① Hinweis, warum eine andere Farbe leuchten kann: Kernel-Trigger an einer LED, Gerät lädt (die Benachrichtigungs-LED wird
dann oft von der roten Lade-LED überdeckt) oder Benachrichtigungs-LED bei eingeschaltetem Display. Darf der Client den
Trigger selbst lösen, macht er das beim Einschalten der Status-LED und gibt ihn beim Ausschalten zurück. Sonst am Rechner
*Programmieren → Gerät & Wartung → Fernwartung → Rechte-Check → Status-LED freigeben* (19.12, Root über USB).
② **Diagnose kopieren** legt alle Angaben (LEDs, Rechte, Trigger, Zuordnung, zuletzt geschrieben, Rückmeldungen, Hinweise)
als Text in die Zwischenablage – zum Einfügen in eine Nachricht.

| Weg | Wie | Wann er geht |
|---|---|---|
| LED-Treiber (sysfs) | schreibt in `/sys/class/leds/…/brightness` | wenn die Firmware die Dateien für Apps freigibt (bei einfachen PoC-Geräten häufig, bei Markenhandys selten) |
| Tasten-/Eingabe-LED | Leuchten an Eingabegeräten | ab Android 12, wenn das Tastenfeld LEDs meldet |
| Benachrichtigungs-LED | stille Benachrichtigung mit Lichtfarbe | Geräte mit Benachrichtigungs-LED; meist nur bei dunklem Display |
| Hersteller-Nachricht | Systemnachricht an die Firmware | wenn man ihren Namen kennt – siehe 19.7a *LED-Schnittstellen suchen* |
| Funkgerät-Firmware (ELINK) | PTT-Nachrichten `android.ptt.*` an die ELINK-Firmware, die selbst Rot/Grün schaltet | ELINK-Geräte (YM-258, YM-N58, XW-792) – dort automatisch (ab 1.69.0) |

**Gut zu wissen:** Android gibt Apps offiziell keinen Zugriff auf die Geräte-LED; ob es klappt, entscheidet die Firmware.
Leuchtet beim Test nichts, am Rechner unter *Programmieren → Status-LED* per USB **LED-Schnittstellen suchen**. Die
Benachrichtigungs-LED kann in der Benachrichtigungsleiste den Eintrag „Status-LED“ zeigen – das ist gewollt.

### 13.3 PTT-Taste, wenn der Client nicht vorne ist (ab 1.46.0)

Früher war auf vielen PoC-Geräten Zello die PTT-App. Jetzt **übernimmt der N8 Client** die Seitentaste – auch wenn eine andere
App vorne ist oder der Client geschlossen wurde:

- **Nachrichten der Firmware** (z. B. `com.zello.ptt.down`/`up`, `android.intent.action.PTT_DOWN` und weitere) empfängt der
  Client immer – im laufenden Client direkt, sonst über einen fest eingetragenen Empfänger (Android 7 immer; ab Android 8,
  wenn die Firmware die Nachricht dafür freigibt).
- **Tastencodes** gibt Android nur an die App im Vordergrund. Damit die Taste im Hintergrund sendet, gibt es die
  Bedienungshilfe **„N8 Client – PTT-Taste“** (Einstellungen → Bedienungshilfen). Sie wertet nur die PTT-Tasten aus und liest
  keine Bildschirminhalte. Am Rechner schaltet *Programmieren → Gerät einrichten* sie per USB ein.
- **Client geschlossen?** Die Taste startet ihn. Bleibt sie gedrückt, sendet er, **sobald die Verbindung steht** (höchstens
  30 s). Auch sonst gilt: PTT vor dem Verbinden wird nicht verworfen, sondern gesendet, sobald der Client verbunden ist.

![PTT im Hintergrund](bilder/13h-ptt-hintergrund.webp)

**Einstellungen → PTT & Tasten → PoC-Funkgeräte:** ① Zustand – Bedienungshilfe an/aus, ob der Client von selbst nach vorne
kommen darf; ② *Bedienungshilfe öffnen*, *Über anderen Apps erlauben*; ③ **Bei PTT nach vorne holen** (gesendet wird so oder
so), **Geschlossenen Client mit PTT starten**, **Nach dem Einschalten starten (Autostart)**.

**Startbildschirm (Home-App):** Ist der Client Startbildschirm, schickt „Zurück“ ihn nicht mehr in den Hintergrund – er bleibt
stehen. Nach einem Update startet er wieder von selbst, wenn Autostart an ist.

### 13.4 Client beenden (ab 1.66.0)

„Zurück“ schickt den Client nur in den Hintergrund – die Verbindung bleibt, der Hintergrunddienst läuft weiter. Viele
PoC-Funkgeräte haben keine Übersicht der letzten Apps zum Wegwischen (oder der Vollbildmodus blendet die Leisten aus). Dafür
gibt es **Beenden** an drei Stellen:

![Mini-Ansicht: Menü mit Beenden](bilder/13i-beenden.webp)


- **Mini-Ansicht:** *Menü → Beenden* (vorletzter Eintrag, rot). Das erste OK fragt nach („Nochmal OK = Beenden“), ein zweites
  OK innerhalb von 4 Sekunden beendet.
- **Volle Ansicht (Android):** Knopf mit dem Ausgangs-Symbol oben rechts neben *Verbinden/Trennen*, mit Rückfrage.
- **Benachrichtigung** „N8 Client verbunden …“: Knopf **Beenden** – geht auch, wenn eine andere App vorne ist.

Beenden meldet vom FRN-Server ab, bricht ein laufendes Senden ab, stoppt Gateway, APRS, Bluetooth-Taste und den
Hintergrunddienst und schließt das Fenster samt Eintrag in der App-Übersicht. Ist die Bedienungshilfe *PTT-Taste* an,
bleibt nur sie im Speicher; steht **Geschlossenen Client mit PTT starten** an, öffnet die PTT-Taste den Client wieder.
Ist der Client **Startbildschirm**, würde Android ihn sofort neu öffnen – dort heißt der Eintrag *Beenden (nur trennen)*:
er meldet ab und beendet den Hintergrunddienst, bleibt aber sichtbar.

## 14. Statistik

![Statistik](bilder/14-statistik.webp)

Der Reiter **Statistik** (Kopfzeile bzw. Symbol mit Kurve) sammelt alles, was früher unter dem Funkdisplay stand:

- **① Heute:** Durchgänge, Sprechzeit, empfangen, gesendet, Ø Verlust.
- **② Audio:** *Pegel live* als Wellenform, *Pegel je Durchgang* (Punkt = Ø-Pegel, Strich bis zur Spitze; RX blau, TX magenta,
  gestrichelt −9 und −30 dB als guter Bereich) und die Kachel *Audio* mit Live-Pegel von Mikrofon und Empfang, Ø-Pegeln,
  höchster Spitze, Übersteuerung, Codec sowie AGC/Rauschsperre.
- **③ Netzwerk:** *Antwortzeit des Servers* (Zeit von der Abfrage bis zur ersten Antwort, letzte 60 Messungen), *Jitter* je
  Durchgang und *Verbindung* mit Server, Raum und Zugang, verbunden seit, Neuverbindungen, empfangenen und gesendeten Daten,
  verlorenen Paketen, Server-Version und Backup-Server.
- **④ Qualität:** Anteil sauberer, hörbarer und gestörter Durchgänge, Verlust der letzten Durchgänge und die Bewertungsregeln.
- **Durchgänge heute:** darunter die komplette Liste mit Uhrzeit, RX/TX, Rufzeichen und Name, Dauer, Ø-Pegel, Jitter, Verlust
  (beim Senden: Übersteuerung) und Qualität – filterbar nach *Alle*, *Empfangen* und *Gesendet*.

## 15. Funkgerät-Design

![Darstellung mit Stilvorlagen](bilder/15-stil.webp)

**Darstellung ①** ist eine kompakte Seite mit fünf Abschnitten:

- **Stilvorlagen ②** – 14 fertige Kombinationen aus Farbprofil, Funkgerät-Design, Anzeige „Pegel live“ und Schrift. Jede
  Karte zeigt das Funkgerät auf dem Hintergrund des Farbprofils, die Anzeige als kleines Bild und die Farbpunkte; ein Tipp
  übernimmt alles auf einmal (✓ = aktiv). Am Handy eine wischbare Leiste.

  | Vorlage | Farbprofil | Funkgerät | Anzeige | Schrift |
  |---|---|---|---|---|
  | N8 Nachtschicht | N8 Night | N8 Nacht | Wellenform | IBM Plex Sans |
  | Tiefsee | Ocean | Arktis Weiß | Wasserfall | Inter |
  | Polarlicht | Aurora | Grün-LCD | Spektrum | Exo 2 |
  | Glutnest | Ember | Bernstein-LCD | VU-Meter | Barlow |
  | Ultraviolett | Violet | OLED Schwarz | Oszilloskop | Exo 2 |
  | Funkraum | Graphite | Feldfunk Oliv | VU-Meter | Rajdhani |
  | Tageslicht | Daylight | Arktis Weiß | Wellenform | Inter |
  | Röhrenradio | Ember | Röhre & Holz | VU-Meter | Barlow |
  | Leitstelle | Graphite | OLED Schwarz | Wasserfall | IBM Plex Sans |
  | Feldeinsatz | Aurora | Feldfunk Oliv | Oszilloskop | Rajdhani |
  | Bernstein | Graphite | Bernstein-LCD | Spektrum | Rajdhani |
  | Neon-Labor | Violet | N8 Nacht | Spektrum | Exo 2 |
  | Küstenfunk | Ocean | Grün-LCD | Wellenform | Barlow |
  | Büro hell | Daylight | N8 Nacht | Spektrum | IBM Plex Sans |

- **Funk-Ansicht ③** – die Anordnung je Geräteklasse als Vorschau (Abschnitt 17). **Block antippen oder lange drücken**
  öffnet das Block-Menü; beim **Funkgerät** wählt man dort das **Design**, bei Anzeigen die **Anzeige** – siehe unten.
- **Farbprofil & Schrift**, **Inhalt des Funkgeräts** und **Oberfläche** (Größe, Effekte, Bildschirm an, Chat-Hinweis) –
  zugeklappt, für Feineinstellungen einzeln.

![Block-Menü des Funkgeräts](bilder/15-design.webp)

Das **Block-Menü** des Funkgeräts **①** zeigt die **Designs ②** und die **Anzeigen ③** als Vorschaubilder, darunter
**Block tauschen gegen ④**. Antippen genügt, die Funk-Ansicht ändert sich sofort.

**Anzeige „Pegel live“ ③** – wie der Ton im rechten Display des Funkgeräts erscheint:

| Anzeige | Was man sieht |
|---|---|
| **Wellenform** (Standard) | Lautstärke als laufende Wellenform, ein Balken je 20 ms |
| **Spektrum-Analyzer** | Frequenzbänder 80 Hz – 3,8 kHz als LED-Säulen mit fallenden Spitzenwerten, Marken bei 300 Hz, 1 kHz, 3 kHz |
| **Wasserfall** | wie ein FM-Signal bei OpenWebRX+: in der Mitte der Träger, die **Lautstärke** bestimmt, wie breit und hell das Signal nach links und rechts ausschlägt (leise Cyan/Grün, laut Gelb bis Rot); in Sprechpausen ein schmaler Träger, ohne Durchgang ein blauer Rauschteppich. Neueste Zeile oben, läuft ohne Ton ruhig weiter, beim Senden magentafarbener Rahmen |
| **VU-Meter** | analoges Zeigerinstrument mit VU-Ballistik (0 VU = −18 dBFS), roter Zone und Spitzen-LED |
| **Oszilloskop** | die Schwingung der Stimme, getriggert, mit Nachleuchten |

Die Anzeigen bewegen sich nur, solange Ton läuft – bei Empfang, beim Senden und beim Audio-Schnelltest. Danach klingen sie
kurz aus und stehen still. Ausnahme ist der **Wasserfall**: Er läuft wie bei OpenWebRX ruhig weiter (blauer Rauschteppich). Alle Anzeigen zeigen genau das, was gerade **hörbar** ist (beim Empfang mit der Wiedergabeverzögerung synchron, beim Senden
das Mikrofon) und übernehmen die Farben des gewählten Designs.

![Die fünf Anzeigen](bilder/15-anzeigen.png)

**Designs ②:**

| Design | Vorbild |
|---|---|
| **N8 Nacht** | Glas-Optik der N8-Portale, cyanfarbenes Display (Standard) |
| **Bernstein-LCD** | klassisches Funkgerät mit orange beleuchtetem Display und 7-Segment-Ziffern |
| **Grün-LCD** | Handfunkgerät der 90er mit grün hinterleuchtetem Display |
| **OLED Schwarz** | modernes Digitalfunkgerät, tiefschwarzes Display, gebürstetes Gehäuse |
| **Feldfunk Oliv** | robustes Feldfunkgerät, olivgrünes Gehäuse, Phosphor-Display mit Rasterzeilen |
| **Arktis Weiß** | helles Mobilgerät mit blau-grauem Display |
| **Röhre & Holz** | Nostalgie: Nussbaum-Gehäuse und orange glühende Anzeige |

Die Geräte-Designs haben ein Gehäuse mit Struktur (gebürstetes Metall, gummierte Noppen oder Holzmaserung), Schrauben in
den Ecken und ein Display hinter einer Scheibe – mit Einfassung, Innenschatten und Glasreflexion. Uhr und Laufzeit stehen
dort in **7-Segment-Ziffern** mit schwach sichtbaren unbeleuchteten Segmenten, das Rufzeichen in einer schmalen
Display-Schrift. Die Signalfarben bleiben in jedem Design gleich: **Empfang blau, Senden magenta**, Grün/Gelb/Rot nur für
Zustände. Damit sie auf jedem Display gut lesbar sind, passt der Client ihre Helligkeit je Design an: Schrift hat mindestens
4,5 : 1 Kontrast zum Display, Balken, Zeiger und Linien mindestens 3 : 1 – auf hellen Displays (Bernstein, Grün-LCD, Arktis)
also dunkles Blau bzw. Magenta wie Tinte auf dem LCD, auf dunklen Displays leuchtende Farben. Das Design gilt überall – Desktop, Tablet, Handy hochkant und quer sowie PoC-Geräte.

![Alle Designs](bilder/15-designs.png)

## 16. Daten & Cache

![Daten und Cache](bilder/16-cache.webp)

Unter **System → Daten & Cache ①** verwaltet man die lokale **SQLite-Datenbank** des Clients. Sie liegt im
Programmdaten-Ordner des Benutzers (Pfad steht unter den Zahlen) – nichts davon verlässt das Gerät.

- **② Inhalt:** Anzahl gespeicherter Stationen, Durchgänge, Chat-Nachrichten, Avatare, FreeRadioID-Einträge und die Größe der Datei.
- **③ Wartung & Einstellungen:**
  - **Durchgänge und Chat aufheben** (7–365 Tage, Standard 90). Ältere Einträge löscht der Client bei der Wartung selbst.
    Die Statistik *Durchgänge heute* übersteht so Neustarts und Updates.
  - **Chat-Verlauf speichern** – aus: Nachrichten gibt es nur bis zum Beenden, schon gespeicherter Verlauf wird bei der
    nächsten Wartung gelöscht. *Chat leeren* löscht auch den gespeicherten Verlauf.
  - **Stammdaten von FreeRadioID.net laden** – einmal am Tag die öffentliche Liste der bei FreeRadioID.net registrierten
    Rufzeichen (DMR-ID, Vorname, Ort, Land). Bei bekannten Stationen steht im Stations-Fenster dann
    „FreeRadioID · DMR-ID … · Land“. *Jetzt neu laden* holt sie sofort.
  - **Profilbilder von FreeRadioID.net** (Standard: an) – für Rufzeichen, die bei FreeRadioID.net registriert sind, lädt
    der Client das Profilbild ihrer DMR-ID von der festen Adresse `https://freeradioid.net/api/idimg-<DMR-ID>.png`,
    verkleinert es auf 192 px und speichert es in der Datenbank. Mit Bild wird nach 7 Tagen neu nachgefragt, ohne eigenes
    Bild (FreeRadioID liefert dann einen grauen Platzhalter, den der Client erkennt) nach 1 Tag. Nicht registrierte
    Rufzeichen werden nie angefragt, höchstens drei Bilder gleichzeitig geladen. Angezeigt in der Stationsliste, im
    Stations-Fenster und im Funkdisplay beim Sprecher; ohne Bild farbige Initialen. Die Adresse ist nicht änderbar; der
    Schalter braucht die FreeRadioID-Liste (sonst ist die DMR-ID unbekannt). Ausschalten löscht die gespeicherten Bilder.
- **Wartung** (automatisch, oben in ③): Beim Start und danach alle 6 Stunden räumt der Client selbst auf – alte Einträge
  (Aufbewahrung, höchstens 2000 Nachrichten je Unterhaltung, alte Avatare), freien Platz an das System zurückgeben,
  Abfragen optimieren, das Protokoll (WAL) kürzen. Einmal pro Woche wird die Datei bei Bedarf komplett neu geschrieben.
  Der Block zeigt, wann zuletzt gewartet wurde und was es gebracht hat; **Jetzt aufräumen & optimieren** macht es sofort.
  Ist die Datei beschädigt, legt der Client sie zur Seite (`n8-cache.sqlite.broken`) und beginnt neu.
- **④ Verschlüsselung (optional, Standard aus):** Der Schalter **Cache verschlüsseln** öffnet einen Assistenten mit drei
  Schritten – was passiert, **Salz** (zufällig erzeugt oder ein eigenes mit mindestens 16 Zeichen) und Verschlüsseln.
  Der Inhalt bleibt erhalten. Der Schlüssel liegt im Schlüsselbund des Systems, unter Linux in einer nur für dich lesbaren
  Datei im Datenordner. Ausschalten über denselben Schalter entschlüsselt wieder.

  ![Verschlüsselungs-Assistent](../../screenshots/desktop-cache-crypt.png)
- **Löschen** (ganz unten): einzeln *Avatare*, *Durchgänge*, *Chat-Verlauf*, *Stationen*, *FreeRadioID-Daten* oder mit
  **Alles löschen (Purge)** die ganze Datenbank (mit Rückfrage). Die Datei wird danach verkleinert.

## 17. Eigene Anordnung

![Anordnung bearbeiten](bilder/17-bearbeiten.webp)

Die Funk-Ansicht besteht aus **Blöcken**, die sich frei anordnen lassen – jeder gestaltet sie, wie er mag. Jede
Geräteklasse hat ihre eigene Anordnung: **Desktop**, **Tablet**, **Handy hochkant** und **Handy quer** (PoC-Geräte mit
sehr kleinem Display bleiben fest).

| Block | Inhalt |
|---|---|
| **Funkgerät** | Display mit Sprecher, LED-Leiste, ZULETZT, Bluetooth, Statistik-Leiste – füllt seinen Block, ist er kleiner, wird es verkleinert |
| **Anzeige mit PTT** | die Anzeige *Pegel live* groß, PTT-Taste davor (mit Bluetooth-Taste: deren Zustand darunter) |
| **Anzeige** | Wellenform, Spektrum, Wasserfall, VU-Meter oder Oszilloskop allein |
| **PTT-Taste** | große Sendetaste mit Betriebsart und Hinweisen (bei niedrigem Block quer angeordnet) |
| **Chat**, **Räume & Stationen**, **Zuletzt gehört** | wie in den eigenen Reitern |
| **Grafen** | Ping, Jitter, Verlust, Qualität, Heute – so viele, wie Platz ist |
| **Bluetooth-Taste** | Zustand, Akku, Signal und Tastendrücke der BT-PTT-Taste |

**So geht's:**

1. In der Funk-Ansicht oben rechts auf **„Anordnung bearbeiten“ ①** tippen. Die Werkzeugleiste **②** erscheint, hinter den
   Blöcken ein Punktraster (12 Spalten × 24 Zeilen, es füllt immer genau den Bildschirm – nichts blättert).
2. **Block ziehen ③**: Das Ziel rastet ein und leuchtet **grün** (frei) bzw. **rot** (belegt). Zieht man ihn **auf einen
   anderen Block**, leuchtet dieser **blau** – loslassen **tauscht die Plätze**.
3. **Größe ändern ④**: am runden Griff unten rechts ziehen. Jeder Block hat eine Mindestgröße.
4. **✕** oben rechts entfernt einen Block, **Block hinzufügen** setzt einen fehlenden in den größten freien Bereich.
   **Block antippen**, **lange drücken** oder das **Tausch-Symbol ⇄** neben ✕ öffnet das **Block-Menü**: gegen einen anderen
   Block tauschen (steht er schon in der Ansicht, tauschen beide die Plätze), beim Funkgerät das Design, bei Anzeigen die
   Darstellung wählen – jeweils mit Vorschaubildern.
5. **Vorlagen**: fertige Anordnungen mit Vorschaubild – antippen übernimmt, danach weiter anpassen. Dort lässt sich die
   aktuelle Anordnung auch **unter eigenem Namen speichern**, als Text **kopieren** und auf einem anderen Gerät
   **einfügen**.
6. **Funkgerät**: festlegen, was im Funkgerät steht – LED-Leiste, ZULETZT, Bluetooth-Zeile, Statistik-Leiste, Pegel-Display
   (*Automatisch*: nur ohne eigenen Anzeige-Block) – und den **Abstand zwischen den Blöcken**.
7. **Zurücksetzen** stellt den Standard der Geräteklasse wieder her, **Fertig** beendet das Bearbeiten. Jede Änderung ist
   sofort gespeichert.

| Vorlage | Desktop | Tablet | Handy hochkant | Handy quer |
|---|---|---|---|---|
| Standard | Stationen · Funkgerät + PTT · Chat | Funkgerät + Anzeige/PTT · Chat | Funkgerät · Anzeige mit PTT | Funkgerät · Anzeige mit PTT |
| weitere | Bühne, Cockpit, Leitstelle, Großes Funkgerät | Cockpit, Stationen, Breit, Klassisch | Cockpit, Chat-Funk, Getrennt, Hörer | Cockpit, Chat-Funk, Getrennt |

![Anordnung am Handy](bilder/17-handy.webp)

Dasselbe gibt es in den Einstellungen unter **Darstellung → Funk-Ansicht ①**: Geräteklasse wählen **②**, darunter die
Anordnung als Vorschau **③** – im aktuellen Farbschema, große Blöcke mit Namen. Einen Block **antippen oder lange drücken**
öffnet das Block-Menü. **Vorlagen** zeigt fertige und eigene Layouts, **Frei anordnen** springt direkt in den
Bearbeiten-Modus der Funk-Ansicht, **Standard** stellt die Anordnung der Geräteklasse wieder her.

![Einstellungen: Anordnung](bilder/17-anordnung.webp)

Liegt der **Chat** in der Funk-Ansicht, gelten Nachrichten dort als gelesen. Ist eine **Bluetooth-PTT-Taste** verbunden,
zeigen die Blöcke *PTT-Taste* bzw. *Anzeige mit PTT* deren Zustand statt der Bildschirm-Taste, und die Bluetooth-Zeile im
Funkgerät entfällt – nichts steht doppelt.

## 18. Betriebsart und Gateway

![Betriebsart](bilder/18-betriebsart.webp)

Unter **Einstellungen → Betriebsart ①** legt man fest, wie sich der Client am FRN-Server anmeldet **②**:

| Betriebsart | Wofür | Anmeldung (Client-Typ · Band) |
|---|---|---|
| **Client** | am Rechner oder Handy funken – Mikrofon, Lautsprecher, PTT-Taste (Standard) | 2 · „PC Only“ |
| **Crosslink** | Verbindung zu einem anderen Netz oder Server | 0 · „Crosslink“ |
| **Gateway** | ein Funkgerät hängt an der Soundkarte und verbindet FRN mit einer Frequenz | 1 · Frequenz, z. B. `446.00625FM CTC88.5` |

Beim Gateway trägt man **Frequenz**, **Betriebsart** (FM/AM/Digital) und **Rufton** (CTCSS, DCS oder ohne) ein; daraus
entsteht die Band-Angabe, die andere Stationen in der Liste sehen. Die Betriebsart gilt ab der nächsten Anmeldung –
**Neu verbinden** übernimmt sie sofort. Ob ein Konto als Gateway oder Crosslink zugelassen ist, entscheidet der Server.

![Gateway](bilder/18-gateway.webp)

Das Menü richtet sich nach der Betriebsart: **Gateway** erscheint nur bei *Gateway* und *Crosslink*, im Client-Betrieb
fehlt es.

Unter **Einstellungen → Gateway ①** wird das Funkgerät angebunden. Ton läuft über die Soundkarte, die unter **Audio**
gewählt ist (Wiedergabe = zum Funkgerät, Mikrofon = vom Funkgerät). So arbeitet das Gateway:

- **Empfang aus FRN** → das Funkgerät wird **getastet (PTT)** und sendet den Ton; nach dem Ende bleibt es noch den
  *PTT-Nachlauf* lang getastet, damit nichts abgeschnitten wird. In QRT wird nicht getastet.
- **Squelch des Funkgeräts öffnet (COS)** → der Client **sendet nach FRN**, solange der Squelch offen ist (plus
  *Squelch-Nachlauf*). Während das Funkgerät selbst sendet und kurz danach (*Sperre nach eigenem Senden*) wird der
  Squelch ignoriert – so gibt es keine Rückkopplung.

**Status ②** zeigt live: Interface bereit, Squelch offen, „Sende nach FRN“, „Funkgerät PTT“ und den ungeregelten
Eingangspegel. **PTT testen** tastet das Funkgerät zwei Sekunden lang.

**Interface ③** – womit PTT und Squelch geschaltet werden:

| Interface | PTT | Squelch (COS) | Plattformen |
|---|---|---|---|
| **COM-Port** (USB-Seriell-Adapter, Digirig Mobile, Selbstbau mit Optokoppler) | RTS oder DTR | CTS, DSR, DCD oder RI | Windows, macOS, Linux |
| **USB-Soundkarte mit CM108/CM119** (URI, AIOC, Digirig Lite, CM108-Selbstbau) | GPIO 1–4 (üblich GPIO 3) | Eingang „Lautstärke leiser“ (üblich), „lauter“, „Wiedergabe stumm“ oder „Aufnahme stumm“ | Windows, Linux, Android (USB-OTG) |
| **Ohne Steuerleitung** (Notlösung) | – (Funkgerät per VOX) | VOX am Eingang (muss eingeschaltet sein) | alle |

PTT und Squelch lassen sich jeweils **umkehren**, falls das Interface andersherum schaltet.

**VOX** ist **ein- und abschaltbar** (*VOX verwenden*, Standard: **aus**). Sie wirkt nur, wenn keine Squelch-Leitung
gewählt ist (Interface *Ohne Steuerleitung* oder Squelch „keine“): Liegt der Eingangspegel länger als die *Ansprechzeit*
über der *Schwelle*, gilt der Squelch als offen; nach dem Abfallen hält die *Haltezeit* Sprechpausen zusammen. Die Schwelle
stellt man am Pegel im Status ein – knapp über dem Rauschen. Für VOX sollte der Squelch des Funkgeräts geschlossen sein.
Ist die VOX aus und keine Squelch-Leitung gewählt, geht nur Ton aus FRN zum Funkgerät – nach FRN wird nichts gesendet, und
der Client hört die Soundkarte nicht dauerhaft ab.

![VOX ein- und ausschalten](../../screenshots/gateway-vox.png)

**Zeiten & Schutz:** PTT-Nachlauf, Squelch-Nachlauf, Sperre nach eigenem Senden und die **Höchstdauer**, die das
Funkgerät getastet werden darf (Schutz für Sender und Frequenz). Die Sendezeitbegrenzung nach FRN steht wie bisher unter
*PTT & Tasten*.

**Rechte:** Unter Linux braucht der COM-Port die Gruppe `dialout` und die USB-Soundkarte eine udev-Regel für
`/dev/hidraw…` – beides prüft und korrigiert **System → Berechtigungen** (und das Installationsskript, wenn es als root
läuft). Unter Android fragt das System beim ersten Öffnen der USB-Soundkarte nach der Freigabe.

**Interface abgezogen?** Verschwindet der USB-Seriell-Adapter oder die USB-Soundkarte im Betrieb (Kabel, USB-Hub,
Energiesparen), gibt der Client sofort PTT frei, meldet *„… – neuer Versuch alle 5 s“* und öffnet das Interface von
selbst wieder, sobald es zurück ist – ohne Neustart. Beim Trennen von FRN und beim Beenden des Clients wird das Funkgerät
immer entastet, auch mitten in einem Durchgang.

In der Statusleiste oben steht im Gateway-Betrieb **Gateway** mit dem Zustand: Interface-Name, „Squelch offen“ oder
„Funkgerät sendet“.

![Gateway am Handy](bilder/handy-gateway.webp)

## 19. Gerät programmieren (N8 CPS)

*Ab 1.41.0 am Rechner (Windows, macOS, Linux), ab 1.68.0 auch am Handy und Tablet (Android/iOS, nur über WLAN – siehe 19.15).* Wie mit der Programmier-Software (CPS) eines Funkgeräts richtest du
hier ein Android-Gerät mit N8 Client ein – vor allem PoC-Funkgeräte ohne Touch wie das **ELINK YM-258**: FRN-Konto, Server,
**Kanäle**, **Tastenbelegung**, **Drehknopf** und Systemeinstellungen. Ablauf wie am Funkgerät: **vom Gerät lesen →
bearbeiten → aufs Gerät schreiben**. Fertige Einstellungen speicherst du als **Profil** und spielst sie auf weitere Geräte.

![Gerät programmieren – Aufbau](bilder/19a-cps.webp)

| Nr. | Bereich | Bedeutung |
|---|---|---|
| ① | **Programmieren** | Reiter im Hauptmenü (am Rechner im breiten Fenster; am Handy einschaltbar, 19.15) |
| ② | **Werkzeugleiste** | **Neu** (leerer Codeplug mit Standardwerten) · **Profile** (gespeicherte laden/löschen) · **Als Profil speichern** · **Aus diesem Client** (FRN-Daten dieses Rechners übernehmen) · **Vom Gerät lesen** · **Aufs Gerät schreiben** · **Tasten lernen** · **Verbinden / Trennen** |
| ③ | **Seiten** | Gerät & Verbindung · WLAN · FRN-Konto · Server · Kanäle · Tasten · Drehknopf & Kanalwechsel · Status-LED · Anzeige · Mini-Ansicht · System · **Alle Einstellungen** (19.13) |
| ④ | **Einstellungen der Seite** | wie unten beschrieben |
| ⑤ | **Statuszeile** | Verbindung (USB/WLAN, Gerät, Client-Version), geladenes Profil, gelb **Nicht geschrieben**, solange Änderungen noch nicht auf dem Gerät sind |

### 19.1 Verbinden

![Mit Gerät verbinden](bilder/19b-cps-verbinden.webp)

**USB-Kabel (empfohlen, ①):** geht ohne WLAN und ohne Tippen am Gerät – ideal für die Ersteinrichtung.
1. Am Gerät einmal **USB-Debugging** einschalten (*Einstellungen → Über das Telefon → 7× auf „Build-Nummer“*, dann
   *Entwickleroptionen → USB-Debugging*). Bei vielen PoC-Geräten ist es ab Werk an.
2. Kabel anstecken, im Client **Verbinden**. Beim ersten Mal fragt Android am Gerät „USB-Debugging zulassen?“ – mit OK
   bestätigen. Steht in der Liste „am Gerät USB-Debugging erlauben“, fehlt genau diese Bestätigung. **Neu suchen** ②.
3. Für USB braucht der Rechner **ADB** aus den kostenlosen *Android SDK Platform-Tools* von Google. Der Client sucht es im
   Android-SDK, im PATH und an den üblichen Orten; fehlt es, bietet der Dialog den Download und ein Feld für den Pfad.
4. Der Rechner **holt den N8 Client am Gerät nach vorn** (startet ihn, falls er nicht läuft, auch wenn er Startbildschirm
   ist) und schaltet das Display ein. Dann wartet er bis zu 25 Sekunden, bis der Programmier-Dienst antwortet. Ist der
   Client nicht installiert oder älter als 1.41, sagt der Client das.

**WLAN – Geräte im Netz (③, ab 1.68.0):** Gerät und Rechner im selben Netz. Vorher am Gerät **„Programmieren über WLAN
erlauben“** einschalten (Seite *System* per USB, oder direkt am Gerät in der vollen Ansicht unter *PTT & Tasten →
PoC-Funkgeräte*). Beim Öffnen von **Verbinden** sucht der Client sofort: Er ruft per UDP-Rundruf (Port 47800) ins Netz,
jedes Gerät mit erlaubtem WLAN-Programmieren antwortet; bleibt das stumm (Gastnetz, Mesh mit Client-Isolation), fragt er
anschließend jede Adresse im eigenen Netz ab. Die Liste zeigt **Gerätename** (Seite *Gerät*), Modell, IP-Adresse und
Client-Version – **Verbinden** daneben. Geräte mit ausgeschaltetem WLAN-Programmieren erscheinen absichtlich nicht.
Findet die Suche nichts, die IP-Adresse unter **Adresse von Hand (④)** eingeben → **Verbinden**.

**Bestätigung am Gerät – immer:** Auf dem Gerät erscheint **„Gerät programmieren?“** mit dem Namen des Rechners.
**Ablehnen** ist vorausgewählt; mit ◀ ▶ auf **Erlauben** gehen und OK drücken – oder ab 1.45.0 direkt die **linke
Softtaste** (Erlauben) bzw. **rechte Softtaste**/Zurück (Ablehnen). Die Anfrage schaltet das Display ein, erscheint auch
über dem Sperrbildschirm und holt den Client nach vorn, wenn er im Hintergrund lief. Danach meldet das Gerät kurz
„Gerät programmieren: … verbunden“, nach dem Schreiben „Einstellungen vom Rechner übernommen“. Über WLAN zeigt der Dialog zusätzlich eine
**6-stellige PIN** (schon im Titel der Anfrage). Ab 1.47.1 steht sie nach „Erlauben“ zusätzlich **groß im Display**, bis du sie am Rechner eingegeben hast (3 Versuche, 3 Minuten gültig; auch in der Mini-Ansicht unter *Info*). **Ab 1.72.0** zeigt die Mini-Ansicht (160×128) die PIN bildschirmfüllend mit großen Ziffern in Kästchen statt im Android-Dialog, der auf das kleine Display nicht passte; *Zurück* blendet sie aus. Ohne Bestätigung kommt niemand an die Einstellungen.

![YM-258: PIN fürs Programmieren über WLAN](bilder/19u-mini-pin.webp)
Das **FRN-Kennwort** wird nur über USB gelesen und geschrieben – nie über WLAN. Eine Sitzung endet nach 10 Minuten ohne
Zugriff oder mit **Trennen**.

Nach dem Verbinden liest der Client den Codeplug sofort vom Gerät. **Letzten Stand zurückholen** (Seite Gerät) stellt den
Stand vor dem letzten Schreiben wieder her.

### 19.2 Profile und „Aus diesem Client“

![Profile](bilder/19h-cps-profile.webp) ![Aus diesem Client übernehmen](bilder/19i-cps-uebernehmen.webp)

- **Als Profil speichern:** legt eine Datei `Name.n8cp` im Ordner *Dokumente/N8-CPS* an – z. B. „YM-258 Auto“ oder
  „Einsatz Gruppe 2“. Das Kennwort steht nur darin, wenn *FRN-Konto → Kennwort im Profil mitspeichern* an ist.
- **Profile:** zeigt alle gespeicherten Profile – **Laden** übernimmt eins in den Editor, 🗑 löscht, **Ordner öffnen** zeigt
  die Dateien (zum Sichern oder Weitergeben). Ein Profil kann auf beliebig viele Geräte geschrieben werden.
- **Aus diesem Client:** kopiert die FRN-Daten des N8 Client auf diesem Rechner – **FRN-Konto**, auf Wunsch das
  **Kennwort** und die **Server**. Hinweis: Ein FRN-Konto kann nur einmal gleichzeitig angemeldet sein; für Rechner und
  Gerät gleichzeitig braucht es zwei Konten.

### 19.3 FRN-Konto und Server

![FRN-Konto](bilder/19c-cps-konto.webp)

| Option | Bedeutung |
|---|---|
| Rufzeichen, Name, E-Mail | Anmeldung beim FRN-Server (wie *Einstellungen → Konto & Server* am Gerät) |
| Kennwort | leer = Kennwort am Gerät bleibt; geht nur über USB aufs Gerät |
| Ort – Ortsteil, Land, Band, Beschreibung | erscheinen bei den anderen Stationen |
| Kennwort im Profil mitspeichern | Standard aus |
| **Server** | Name, Adresse, Port, Ersatzserver mit Port, **Raum beim Start**; **Als Start** wählt den Server, mit dem das Gerät startet; **Server aus diesem Client** kopiert die Liste |
| Ersatzserver verwenden | bei Ausfall des Hauptservers automatisch auf den Ersatz |

### 19.4 Kanäle (Räume)

![Kanäle](bilder/19d-cps-kanaele.webp)

Wie Speicherplätze am Funkgerät: Die Liste ① legt fest, welche Räume (auch auf verschiedenen Servern) unter welcher
**Kanalnummer** erscheinen. Drehknopf, die Tasten *Kanal + / Kanal −*, ▲ ▼ und die Seite *Kanäle* der Mini-Ansicht
benutzen genau diese Reihenfolge. **Leer** = wie bisher alle Räume des aktuellen Servers.

| Spalte / Knopf | Bedeutung |
|---|---|
| Nr. | Kanalnummer (01, 02 …) – steht am Gerät als **CH01** in der Statusleiste |
| Name | Anzeigename, höchstens 12 Zeichen (passt auf 160×128) |
| Server, Raum | wohin der Kanal führt; ein Kanal auf einem anderen Server meldet beim Wechsel dort an |
| Überspringen ② | Kanal bleibt in der Liste, wird beim Weiterschalten aber ausgelassen |
| Heim ③ | **Heimkanal** – die Funktion *Heimkanal* springt dorthin |
| ↑ / × | nach oben schieben / entfernen |
| Räume vom Server holen ④ | trägt alle Räume des Startservers ein (über dessen Dashboard) |

### 19.5 Tasten

![Tasten](bilder/19e-cps-tasten.webp)

① Beim YM-258 zeigt ein Gerätebild die Tasten – ein Klick wählt sie aus. ② Liste aller belegten Tasten mit Android-Keycode,
Funktion **kurz** und **lang** (ab 0,8 s gedrückt). ③ Belegung der gewählten Taste. ④ **Tasten am Gerät lernen**: Taste am
Gerät drücken, sie erscheint mit Code im Dialog und lässt sich übernehmen. **Vorschlag fürs Gerät** füllt die Liste für
bekannte Geräte (YM-258, Hytera). Tasten, die hier nicht stehen, behalten ihre normale Aufgabe in der Mini-Ansicht.

![Tasten lernen](bilder/19j-cps-lernen.webp)

| Funktion | Wirkung am Gerät |
|---|---|
| PTT (Senden) | senden, solange gedrückt (immer kurz, auch bei Tastensperre) |
| Kanal + / Kanal − | nächster / voriger Kanal (wie unter 19.6 eingestellt) |
| Kanal N direkt | springt sofort auf Kanal 1–16 |
| Heimkanal | springt sofort auf den Heimkanal |
| Lauter / Leiser | Wiedergabe ±10 % |
| Ton aus/an | Empfang stumm und wieder an |
| Status QRV → QRL → QRT | Betriebsart weiterschalten |
| Verbinden / Trennen | FRN-Verbindung auf- bzw. abbauen |
| Zuletzt gehört | Seite *Gehört* der Mini-Ansicht |
| Nächste / Vorige Seite, Menü, Zurück | wie ◀ ▶, Menü- und Zurück-Taste der Mini-Ansicht; Zurück verwirft auch eine Kanal-Vorwahl |
| Tastensperre | alle Tasten außer PTT gesperrt, 🔒 in der Statusleiste; dieselbe Taste (gleich gedrückt) entsperrt |
| Taschenlampe | Kamera-Licht an/aus, falls das Gerät eins hat |
| App starten … | startet die App mit dem angegebenen Paketnamen (z. B. `com.android.settings`) |

### 19.6 Drehknopf & Kanalwechsel

![Drehknopf](bilder/19f-cps-drehknopf.webp)

| Option | Bedeutung |
|---|---|
| Drehknopf verwenden ① | an: Knopf wechselt Kanal oder Lautstärke |
| Code rechts / links herum | Android-Keycodes des Knopfs; **0** = der Knopf meldet sich als Scrollrad (viele Geräte). **Am Gerät drehen und lernen**: einmal rechts, einmal links drehen → wird eingetragen |
| Drehknopf ändert ② | **Kanal / Raum** oder **Lautstärke** (±10 % je Schritt) |
| Kanalwechsel ③ | **sofort** – jeder Schritt wechselt den Raum · **nach Pause** (Standard) – der Kanal wird gelb vorgewählt und erst übernommen, wenn so lange nichts gedreht wird (0,3–3 s), so betritt man beim schnellen Durchdrehen nicht jeden Raum · **mit OK** – Vorwahl, OK übernimmt, Zurück oder 6 s verwirft |
| Nach dem letzten Kanal wieder bei 1 | Umlauf statt Anschlag |

Die Kanalwechsel-Art gilt auch für die Tasten *Kanal + / −*. ▲ ▼ in der Mini-Ansicht wählt immer mit OK. Während gesendet
wird, ändert der Drehknopf nichts.

### 19.7 Anzeige und System

| Seite | Option | Bedeutung |
|---|---|---|
| Gerät | Gerätename | eigener Name, erscheint in der Geräteliste |
| Anzeige | Mini-Ansicht | automatisch (YM-258 und kleine Displays) · immer · nie |
| Anzeige | Anordnung der Mini-Ansicht | Module der Funk-Seite, Seiten, Optionen (siehe 13.1) |
| Anzeige | Vollbild | automatisch (PoC mit kleinem Display) · immer · nie |
| Anzeige | Informationsgrad | wie viel kleine Displays zeigen: nach Größe · knapp · mittel · ausführlich |
| Anzeige | Display bleibt an | aus: Display geht nach der Zeit des Geräts aus, der Client funkt weiter |
| Anzeige | Effekte reduzieren | ohne Glas-Unschärfe, schont schwache Geräte |
| System | Betriebsart | QRV, QRL oder QRT beim Start |
| System | Sendezeit höchstens | Sendezeitbegrenzung 1–10 min (Restzeit steht beim Senden im Display) |
| System | Lautstärke | Wiedergabe 0–200 % |
| System | Beim Start automatisch verbinden | – |
| System | N8 Client als Startbildschirm | Home-App; Android fragt beim Schreiben einmal nach der Startbildschirm-App |
| System | Freigabeton, Roger-Beep | Töne beim Senden |
| System | PoC-Funkgerät, zusätzliche PTT-Codes, PTT-Schaltfläche ausblenden, PTT-Leiste am Touchscreen | wie *PTT & Tasten → PoC-Funkgeräte* |
| System | Als N8 Client am Portal melden | Rollen-Abzeichen (siehe Kapitel 4) |
| System | Programmieren über WLAN erlauben | Standard aus; USB geht immer |
| Status-LED | Ansteuerung, Farben/Muster, Hersteller-Nachrichten | wie *PTT & Tasten → Status-LED des Geräts* (13.2) |

### 19.7a Status-LED

![Status-LED in der CPS](bilder/19k-cps-led.webp)

① *Bedienung → Status-LED*. ② Ansteuerung, Farbe und Muster je Zustand wie am Gerät (13.2) – ▶ zeigt die Farbe sofort am
verbundenen Gerät. ③ **Am Gerät prüfen** zeigt, welche LEDs der Treiber hat und ob der Client sie schalten darf; darunter
*Alle Farben zeigen* und jeden Weg einzeln testen. ④ **LED-Schnittstellen suchen (USB)** liest per ADB aus der Firmware,
auf welche Nachrichten mit „led“, „light“ oder „indicator“ im Namen sie hört, dazu die Rechte der LED-Dateien.
⑤ *übernehmen* trägt eine gefundene Nachricht als Vorlage ein (Feldnamen sind ein Vorschlag) – danach mit ▶ am Gerät testen
und *Aufs Gerät schreiben*. Die Beispielnamen im Bild („com.beispiel…“) sind Vorführdaten.
Ab 1.58.0 steht unter *Am Gerät prüfen* bei jeder LED die Auswahl *Farbe dieser LED* und 🔦 für den Einzeltest am
verbundenen Gerät (wie 13.2).

### 19.8 Aufs Gerät schreiben

![Aufs Gerät schreiben](bilder/19g-cps-schreiben.webp)

① Vor dem Schreiben zeigt der Client, was sich gegenüber dem Gerät ändert (Konto, Server, Kanäle, Tasten, Drehknopf,
Anzeige, System, Startbildschirm). ② **Schreiben** überträgt alles; das Gerät sichert vorher seinen alten Stand, übernimmt
die Werte sofort und meldet sich neu an, wenn sich Konto oder Server geändert haben. Danach liest der Client zur Kontrolle
noch einmal.

### 19.9 Was das Display am Gerät zeigt

Die Anzeige der Mini-Ansicht ist in [13.1](#131-mini-ansicht-160128--elink-ym-258-ab-1390-im-n8-gd-88-stil-ab-1480) mit
①–⑫ erklärt. Durch die Programmierung kommt hinzu:
- **CH01 …** in der Statusleiste und **KANAL 01** auf der Funk-Seite sind die Nummern aus deiner Kanalliste; die Seite
  *Kanäle* zeigt die Kanalnamen.
- **Kanal-Vorwahl (gelb)** erscheint auch beim Drehen am Knopf bzw. mit *Kanal + / −*; bei „nach Pause“ steht unten
  „gleich“, bei „mit OK“ „OK: wechseln“.
- **🔒** in der Statusleiste: Tastensperre an. Gedrückte Tasten zeigen kurz „Tasten gesperrt“.
- Kurze Rückmeldungen wie „Lautstärke 80 %“, „Ton aus“ oder „Tastensperre an“ erscheinen unten in Gelb.

### 19.10 WLAN einrichten (ab 1.43.0)

Unter **Gerät → WLAN** gibst du dem Gerät die WLAN-Zugangsdaten mit – praktisch für Geräte ohne Touch und ohne
Tastatur wie das ELINK YM-258. Das wirkt **sofort am Gerät** und gehört nicht zum Codeplug (kein „Schreiben“ nötig).

- **Am Gerät** links: WLAN an/aus, verbundenes Netz, IP-Adresse, Signal, Band und Kanal, ob das Gerät nur 2,4 GHz kann,
  und die gespeicherten Netze (✕ vergisst ein Netz am Gerät).
- **Netz einrichten** rechts: SSID, Sicherheit (WPA/WPA2, WPA3 ab Android 10, WEP, offen), Kennwort, verstecktes Netz.
  **Am Gerät verbinden** legt das Netz an, verbindet und wartet bis zu 25 s auf eine IP-Adresse. Ein gleichnamiges Netz
  wird ersetzt (neues Kennwort).
- **Netze in Reichweite des Geräts**: „Aktualisieren“ lässt das Gerät suchen (bis 10 s). Ein Klick trägt das Netz oben
  ein. Reine 5-GHz-Netze sind ausgegraut – **das YM-258 kann nur 2,4 GHz**. Bei Dualband-Routern mit getrennten Namen
  den 2,4-GHz-Namen nehmen.
- **Nur über USB:** Das WLAN-Kennwort geht wie das FRN-Kennwort nie über WLAN; über WLAN verbunden lässt sich das WLAN
  nur ansehen.
- **Android 10 und neuer:** Dort dürfen Apps kein WLAN mehr fest anlegen. Der Client hinterlegt einen **WLAN-Vorschlag**;
  Android verbindet, sobald das Netz in Reichweite ist (eventuell erst nach Bestätigung einer Mitteilung).

**Am Gerät selbst:** *Menü → WLAN* zeigt das verbundene Netz, schaltet WLAN an/aus, sucht Netze und verbindet mit
**gespeicherten (★) oder offenen** Netzen per OK. Netze mit Kennwort (**PW**) richtest du am Rechner ein, ein Kennwort
lässt sich auf 160 × 128 ohne Tastatur nicht sinnvoll tippen. **5G** steht bei Netzen, die das Gerät nicht nutzen kann.
Die Seite *Info* zeigt zusätzlich das WLAN.

### 19.11 Gerät einrichten – Zello ersetzen (ab 1.46.0)

Viele PoC-Funkgeräte (z. B. ELINK YM-258) kamen mit **Zello** als PTT-App: Die Firmware schickte die Seitentaste an Zello,
Zello war Startbildschirm oder startete mit dem Gerät. Ist Zello entfernt, geht die PTT-Taste **ins Leere**.
**Gerät & Wartung → Gerät einrichten** legt alles auf den N8 Client – per USB, ohne Programmier-Sitzung am Gerät
(der N8 Client muss nur installiert sein).

![Gerät einrichten](bilder/19l-cps-einrichten.webp)

① **Gerät wählen:** USB-Geräte erscheinen automatisch; *Verbinden* nimmt ein Gerät mit **ADB über WLAN** (IP eintragen),
*ADB über WLAN einschalten* stellt ein per USB verbundenes Gerät dafür um (danach geht es ohne Kabel).
② **Gerät auslesen:** Modell, Android-Version, Firmware, Displayauflösung und -dichte, N8-Client-Version, wer
**Startbildschirm** ist, Anzahl der Apps und ob **Zello** noch installiert ist.
③ **Zeigt alles auf den N8 Client?** – die Prüfliste: Startbildschirm, PTT-Taste systemweit (Bedienungshilfe),
PTT-Nachrichten der Firmware, darf bei PTT nach vorne kommen, Akku-Optimierung, Mikrofon, keine Zello-Verweise mehr.
④ **Auf den N8 Client umstellen:** *Alles umstellen* erledigt alle offenen Punkte in einem Rutsch; jeder Schritt lässt sich
auch einzeln *Ausführen*. Unter jedem Schritt steht der genaue ADB-Befehl:

| Schritt | Was am Gerät passiert |
|---|---|
| Startbildschirm = N8 Client | Home-Eintrag des Clients einschalten und als Standard setzen (`pm enable …/.HomeAlias`, `cmd package set-home-activity`, ab Android 10 zusätzlich `cmd role add-role-holder android.app.role.HOME`) – Home-Taste und Einschalten führen in den Client |
| PTT-Taste systemweit | Bedienungshilfe **„N8 Client – PTT-Taste“** einschalten – vorhandene Bedienungshilfen bleiben an |
| Bei PTT nach vorne kommen | „Über anderen Apps einblenden“ erlauben (`appops … SYSTEM_ALERT_WINDOW allow`) |
| Akku-Optimierung aus | Android beendet den Client im Hintergrund nicht (`dumpsys deviceidle whitelist +…`) |
| Rechte erteilen | Mikrofon, ab Android 12/13 Bluetooth und Benachrichtigungen – ohne Rückfrage am Gerät |
| Zello-Verweise umstellen | Systemeinstellungen der Firmware, die noch `com.loudtalks` nennen, zeigen danach auf den N8 Client |
| N8 Client starten | Öffnet den Client am Gerät |

Ist Zello **noch installiert**, bietet die Seite *Entfernen* an (mit Rückfrage; System-Apps werden nur deaktiviert).

**Weiter unten – Was die Firmware mit der PTT-Taste macht:** alle Empfänger von PTT-/Tasten-Nachrichten (aus `dumpsys package r`),
Einstellungen mit Zello-Verweis (alt → neu), weitere PTT-/Tasten-Einstellungen und passende Systemwerte (`getprop`).
Systemwerte `persist.*` lassen sich ohne Root nicht ändern – die Bedienungshilfe fängt die Taste trotzdem ab.

![Nach dem Umstellen](bilder/19m-cps-eingerichtet.webp)

**Autostart:** Als Startbildschirm startet der Client ohnehin mit dem Gerät. Sonst **System → Nach dem Einschalten
starten** im Codeplug einschalten und aufs Gerät schreiben.

### 19.12 Fernwartung (ab 1.46.0)

**Gerät & Wartung → Fernwartung** zeigt den Bildschirm des Geräts **live** am Rechner und steuert es – per USB oder ADB über
WLAN, ohne App am Gerät dafür.

![Fernwartung](bilder/19n-cps-fernwartung.webp)

① **Live** holt etwa 2–3 Bilder pro Sekunde (`screencap`), *Bild holen* ein einzelnes. Rechts oben Auflösung und Bildrate.
② **Ins Bild klicken** = am Gerät tippen, **ziehen** = wischen. Mit dem Bild im Fokus gehen **Pfeiltasten, Enter (OK),
Esc/Rücktaste (Zurück), Pos1 (Home), F1/F2 (Softkeys)** ans Gerät – so bedienst du auch ein Gerät ohne Touch wie das YM-258.
③ **Rechte-Check** (ab 1.52.0, siehe unten): alle Rechte des Clients prüfen und fehlende korrigieren.
④ **Tasten:** Steuerkreuz mit OK, Softkeys, Zurück, Home, Menü, Lautstärke, Wecken, Apps, Ein/Aus, Ziffern, * und #.
Darunter (scrollen): **PTT am Gerät** – gedrückt halten = der N8 Client am Gerät sendet über dessen Mikrofon (wie die
Seitentaste), zum Testen der Funkstrecke aus der Ferne – und **Text eingeben**, das Text ans Gerät schickt.

#### Berechtigungs-Check (ab 1.52.0)

Oben rechts in der Fernwartung prüft **Rechte-Check → Prüfen** per ADB alle Rechte, die der N8 Client am PoC-Gerät
braucht, und zeigt sie mit ✓ (in Ordnung), ✗ (fehlt, nötig) oder ⚠ (fehlt, empfohlen):

![Berechtigungs-Check](bilder/19r-cps-rechte.webp)

| Recht | Wofür | Korrektur per ADB |
|---|---|---|
| Mikrofon | Senden | `pm grant … RECORD_AUDIO` |
| Benachrichtigungen (ab Android 13) | Hintergrundbetrieb, Status-LED | `pm grant … POST_NOTIFICATIONS` |
| Bluetooth (ab Android 12) | Headsets, Lautsprechermikrofone, BT-PTT | `pm grant … BLUETOOTH_CONNECT/SCAN` |
| Standort (WLAN-Suche) – empfohlen | Netze in Reichweite anzeigen | `pm grant … ACCESS_FINE_LOCATION` |
| PTT-Taste systemweit | Seitentaste sendet im Hintergrund | Bedienungshilfe einschalten |
| Über anderen Apps einblenden | bei PTT nach vorne kommen | `appops … SYSTEM_ALERT_WINDOW allow` |
| Akku-Optimierung aus | Client wird nicht beendet | `dumpsys deviceidle whitelist +…` |
| Im Hintergrund laufen | keine Hintergrund-Sperre | `appops … RUN_ANY_IN_BACKGROUND allow` |
| Updates installieren – empfohlen | Selbst-Update | `appops … REQUEST_INSTALL_PACKAGES allow` |
| Updates ohne Rückfrage – empfohlen | Selbst-Update ohne Bestätigung (System-App) | System-Kopie auffrischen (Root) |
| Status-LED freigeben – empfohlen (ab 1.69.0, nicht bei ELINK) | Client schaltet die LED selbst, keine rote Lade-Anzeige dazwischen | Root: Trigger `none`, Rechte `0666` für `brightness`/`trigger`, dauerhaft über `/system/etc/init/n8-led.rc` |
| Tastenlicht & Hinweis-LED freigeben – empfohlen (ab 1.71.0, Geräte mit Tastenbeleuchtung) | Tastenlicht glimmt beim Laden, faded nach Tastendruck aus; Status-LED blinkt gelb bei Benachrichtigungen | Root: Rechte `0666` für `brightness` von `button-backlight`, `red`, `green` (Trigger bleiben), dauerhaft über `/system/etc/init/n8-keylight.rc` |
| Benachrichtigungszugriff (Hinweis-LED) – empfohlen (ab 1.71.0) | gelbes Blinken bei ungelesenen Benachrichtigungen | `cmd notification allow_listener …/.N8NotifyListener` |
| Display-Helligkeit und Abschaltzeit – empfohlen (ab 1.71.0, Abschaltzeit ab 1.76.0) | Helligkeit und „Display aus“ aus dem Mini-Menü gelten fürs ganze Gerät | `appops … WRITE_SETTINGS allow` (System-App: schon erlaubt) |
| Startbildschirm – empfohlen | Home-Taste, Einschalten | wie „Gerät einrichten“ |
| Client läuft | – | `am start` |

**Korrigieren** setzt alle fehlenden Rechte in einem Schritt, *korrigieren* hinter einer Zeile nur dieses; danach wird
automatisch neu geprüft. Fährt man mit der Maus über eine Zeile, zeigt der Hinweis die genauen Befehle. Lässt sich ein Recht
per ADB nicht setzen (manche Firmware sperrt das), sagt der Check es – dann am Gerät über das Live-Bild von Hand erlauben.
Ergebnis und Befehle stehen auch im Protokoll unter *Gerät einrichten*.

![Nach dem Korrigieren](bilder/19s-cps-rechte-ok.webp)

**Fehlerhilfe**
- *Kein Gerät am USB:* anderes Kabel (manche laden nur), USB-Debugging an? Am Gerät „USB-Debugging zulassen“ bestätigt?
- *ADB nicht gefunden:* Platform-Tools laden, entpacken und den Pfad zu `adb` (`adb.exe`) eintragen.
- *Gerät nicht erreichbar über WLAN:* „Programmieren über WLAN erlauben“ am Gerät an? Gleiches Netz? Gast-WLANs trennen Geräte oft voneinander.
- *Am Gerät abgelehnt:* im Dialog war „Ablehnen“ gewählt oder 60 s vergangen – neu verbinden.
- *PTT geht ins Leere (früher Zello):* „Gerät einrichten“ → *Alles umstellen*; in der Prüfliste müssen „PTT-Taste systemweit“ und „Empfängt PTT-Nachrichten“ grün sein.
- *Fernwartung zeigt kein Bild:* Manche Geräte liefern bei ausgeschaltetem Display ein schwarzes Bild – *Wecken* drücken.
- *Taste tut nichts:* Code mit „Tasten lernen“ prüfen; manche Geräte melden die seitliche PTT nur als Systemnachricht (dann *PoC-Funkgeräte* nutzen).
- *WLAN: keine Netze gefunden:* Android liefert Suchergebnisse nur mit Standort-Berechtigung für den Client (und bei manchen Geräten nur mit eingeschaltetem Standort).
- *WLAN: gespeichert, aber keine Verbindung:* Kennwort und Sicherheit prüfen; sendet das Netz nur auf 5 GHz? Das YM-258 kann nur 2,4 GHz.
- *WLAN: Netz lässt sich nicht vergessen:* Netze, die eine andere App oder die Einstellungen angelegt haben, darf der Client unter Android 8/9 meist nicht löschen.

---

### 19.13 Alle Einstellungen (ab 1.47.0)

![Alle Einstellungen in der CPS](bilder/19o-cps-alle.webp)

Ein PoC-Gerät ohne Touch lässt sich am Gerät kaum durch die Einstellungen bedienen. Darum enthält die CPS **alle Einstellungen
des Clients** – in derselben Ordnung wie im Client unter *Einstellungen*:

| Seite ① | enthält |
|---|---|
| Verbindung | Beim Start verbinden, Ersatzserver, Stationszahlen, N8-Kennung und Portal-Adresse, Status nach dem Verbinden, Sysman |
| Audio | Lautstärke, Freigabeton, Roger-Piep, Mikrofon-Verstärkung, Pegelregelung, Rauschsperre, robuster Aufnahmeweg, Bluetooth-Headset |
| PTT & Senden | Halten/Umschalten, Sendezeit, VOX mit Schwelle und Zeiten, Bluetooth-Taste, PoC-Modus, PTT-Codes und -Nachrichten |
| Betriebsart | Client, Crosslink, Gateway mit Frequenz und Ton, Gateway-VOX und -Zeiten |
| Darstellung | Farbprofil, Schrift, Funkgerät-Design, Pegel-Anzeige, Inhalt des Funkgeräts, Größe, Effekte, Bildschirm, Informationsgrad, Mini-Ansicht, Gerätename |
| System | Updates (auch „nur über WLAN“), Daten & Cache, Hintergrund, Programmieren über WLAN |

Was vom zuletzt gelesenen Stand des Geräts **abweicht**, ist gelb markiert ③; oben steht, wie viele Werte das sind ②.
„Nur Android“ steht bei Einstellungen, die nur auf Android wirken. Nicht in der CPS ist, was an einem einzelnen Rechner oder
einer Kopplung hängt (Audiogeräte, Bluetooth-Kopplungen, COM-Port, Fenster). **Aufs Gerät schreiben** listet die geänderten
Gruppen, bevor es schreibt. Profile (.n8cp) enthalten alle diese Einstellungen.

### 19.14 Mini-Ansicht gestalten (ab 1.47.0)

![Mini-Ansicht in der CPS](bilder/19p-cps-mini.webp)

*Einstellungen → Mini-Ansicht* legt fest, was das Gerät mit Mini-Display (160×128, z. B. ELINK YM-258) zeigt:

- **① Seiten:** Funk, Gehört, Kanäle, Stationen, Info – ein-/ausschalten und mit ▲ ▼ ordnen. Am Gerät blättert man mit ◀ ▶
  durch die eingeschalteten Seiten. Die Funk-Seite bleibt immer an.
- **② Bausteine der Funk-Seite:** *Kanalzeile* (Nummer, Raum, RX/TX), *Sprecher* (Rufzeichen groß, Name, QTH – beim Senden
  eigenes Rufzeichen und Restzeit; immer dabei), *Voice-Pegel/MIC* (Empfang: Sprachpegel VP, Senden:
  Mikrofonpegel; steht ab 1.49.0 immer unten), *Zuletzt gehört* (zweites Feld wie Kanal B), *Tageswerte*, *Tastenhinweise*. Haken = angezeigt, ▲ ▼ =
  Reihenfolge von oben nach unten. Darunter die **Statusleiste** (WLAN, Mobilfunk, Akku, Uhr; QRV-Kästchen im Funkdisplay) und die Skala des Pegels
  (dB – Standard ab 1.63.0 – oder Voice-Pegel 1…9+), ab 1.48.0 auch die **Spitzenwert-Marke** am Pegel, ab 1.49.1 der
  **Bildschirmschoner** (Wartezeit aus/30 s/1/2/5/10 min, Stil Uhr/zZz/Schwarz), ab 1.50.0 der **Sperrbildschirm**
  (keine Sperre / OK lang / PIN mit PIN-Feld).
- **③ Vorschau:** das Display in 160×128 (doppelt groß), sofort mit jeder Änderung – umschaltbar zwischen **Bereit**,
  **Empfang**, **Senden**, ab 1.49.1 **Schoner** und ab 1.50.0 **Sperre** (Vorführdaten; die Wahl eines Schoner-Stils schaltet die Vorschau
  dorthin). Ab 1.48.0 zeigt sie die Funk-Seite mit **demselben Code wie das Gerät**
  (N8-GD-88-Stil, siehe 13.1) – was hier steht, steht genau so auf dem Display.
- **Vollbild** (Android-Leisten ausblenden, ab 1.48.0) steht unter *Einstellungen → Anzeige*.

![Vorschau beim Senden](bilder/19q-cps-mini-senden.webp)

Ältere Clients übergehen die Anordnung; unbekannte Bausteine (aus einer neueren CPS) lässt das Gerät einfach weg.

### 19.15 Am Handy programmieren (ab 1.68.0)

![Programmieren am Handy: Übersicht, Geräte im Netz, Kanäle](bilder/19t-cps-handy.webp)

Am Smartphone oder Tablet (Android, iOS) programmierst du PoC-Geräte **über WLAN** – praktisch unterwegs oder im Auto,
wenn kein Rechner dabei ist.

1. Reiter einschalten: *Einstellungen → Darstellung → Anzeige → **Reiter „Programmieren“ zeigen***. Danach steht
   🛠 **Programmieren** im Hauptmenü. (Auf dem PoC-Gerät selbst gibt es den Reiter nicht.)
2. Handy und Funkgerät ins **selbe WLAN** (oder das Funkgerät in den Hotspot des Handys). Am Funkgerät muss
   „Programmieren über WLAN erlauben“ an sein.
3. **Übersicht** (links im Bild): oben die Verbindungs-Karte → **Suchen**. Die gefundenen Geräte erscheinen nach und nach
   (Mitte); antippen.
4. Am Funkgerät **Erlauben**, dann die **PIN** vom Display am Handy eingeben. Der Codeplug wird gelesen.
5. Seite in der Übersicht wählen, bearbeiten (rechts: Kanäle als Karten), oben **⤒ Aufs Gerät schreiben**. **‹** bzw. die
   Zurück-Taste führt zurück zur Übersicht. Unter **⋮**: Neu, Profile, Als Profil speichern, Aus diesem Client, Tasten
   lernen.

Nicht am Handy: alles, was USB braucht – **FRN-Kennwort** und **WLAN-Kennwort** übertragen (gehen nie über WLAN),
*Gerät einrichten*, *Fernwartung* und die Suche nach LED-Schnittstellen. Das erledigt der Rechner per Kabel.

## 20. Kuando Busylight

![Busylight](bilder/20-busylight.webp)

Ab 1.79.0 steuert der Client ein **Kuando Busylight** (Alpha oder Omega, USB) am Rechner unter **Linux und Windows**: Das
Licht zeigt, was am Funk los ist, und bei wichtigen Ereignissen klingelt es. Einstellen unter *Einstellungen → PTT & Tasten →
Busylight (Kuando)*:

① Seite **PTT & Tasten**. ② **Gerät und Zustand:** welches Busylight erkannt ist und was es gerade zeigt (z. B. *Bereit → Grün · Dauerlicht*), bei einem
laufenden Ton zusätzlich ♪. Das Busylight wird beim Einstecken automatisch erkannt (alle 5 s), auch nach Abziehen.
③ **Busylight verwenden**, **Töne bei Ereignissen**, **Helligkeit** (10–100 %) und **Lautstärke** (1–7; nach dem Loslassen
klingt ein kurzer Probeton).
④ **Licht je Zustand:** Senden, Empfang, Bereit, **Ungelesene Nachricht** (nur in Ruhe), Verbindet und Getrennt. Die Kachel
des aktuellen Zustands ist hervorgehoben (*jetzt*). Antippen öffnet die Auswahl mit Farbtupfern und Muster (Dauerlicht,
Blinken, schnell blinken, kurz aufblitzen) – das Busylight zeigt jede Wahl sofort 3 s lang. ▶ zeigt die Einstellung am Gerät.
⑤ **Töne bei Ereignissen:** private Nachricht, Nachricht im Raum, Empfang beginnt, **Verbindung verloren** (nur bei einem
Abbruch, nicht beim Trennen oder Raumwechsel) und Verbunden. Je Ereignis einer der neun Klingeltöne des Busylight und die
Dauer (1–10 s), danach ist wieder Ruhe. Gleiche Ereignisse klingeln höchstens alle 4 s.

![Farbe wählen](bilder/20b-busylight-farbe.webp) ![Ton wählen](bilder/20c-busylight-ton.webp)

**Werkseinstellung:** Senden rot, Empfang gelb, Bereit grün, ungelesene Nachricht blau blinkend, Verbindet gelb blinkend,
Getrennt aus; Ton bei privater Nachricht (*Leise*, 2 s) und bei Verbindungsverlust (*Summer*, 1 s). **⟲ Standard** stellt
das wieder her.

Darunter: **Alle Farben testen**, **Ton stoppen** und **Neu suchen**. Beim Beenden geht das Licht aus; stürzt der Client ab,
geht es nach spätestens 15 s von selbst aus (das Busylight braucht regelmäßig ein Lebenszeichen).

**Linux:** Das Busylight braucht eine udev-Regel, sonst darf nur root es schalten. Die Pakete (deb, rpm, AUR) und
`install.sh` bringen sie mit (`/usr/lib/udev/rules.d/99-n8-busylight.rules`). Fehlt sie, zeigt der Abschnitt *gefunden –
kein Zugriff* mit dem Knopf **Freigeben** (Admin-Kennwort); dasselbe steht unter *System → Berechtigungen*. Danach das
Busylight einmal ab- und anstecken. **Windows** braucht keinen Treiber. Unter macOS, Android und iOS gibt es den Abschnitt
nicht.

## 21. Android Auto

![Android Auto](bilder/21-auto.webp)

Ab 1.83.0 läuft der N8 Client im Auto unter **Android Auto** – er steht dort bei den Audio-Apps. Einstellen unter
*Einstellungen → Android Auto* (nur am Android-Handy):

① Gruppe **Android Auto** im Menü. ② **Vorschau:** oben, ob das Auto gerade verbunden ist; daneben der Zustand der Vorschau
(*Live* zeigt, was gerade los ist, *Bereit*, *Empfang*, *Senden*, *Getrennt* zeigen Beispiele) und *Wiedergabe* bzw. *Menü*.
③ Das **Funkbild** – genau dieses Bild geht ins Auto. ④ **Play/Pause, Kanal ⏮ ⏭ und die eigenen Knöpfe** (hier *Senden*,
*QRV/QRL/QRT*, dahinter *…*). Knöpfe, Titel und Listen zeichnet im Auto das Fahrzeug selbst; Schrift und Form sehen dort
etwas anders aus, das Funkbild ist 1:1.

**Bedienen im Auto:**

- **Senden:** Lenkradtaste Play/Pause (ein, nochmal = aus) oder der rote Mikrofon-Knopf. Das Bild bekommt einen roten
  Rahmen, der Knopf wird zu *Senden beenden*. Nach spätestens 2 Minuten (einstellbar) hört der Client von selbst auf.
- **Kanal wechseln:** Lenkrad Weiter/Zurück, ⏮ ⏭ auf dem Display oder im Menü (☰) unter *Kanäle* antippen.
- **Ton aus/an:** Play/Pause auf dem Display.
- **Menü:** Reiter *Kanäle*, *Räume*, *Stationen* (wer im Kanal ist), *Gehört* (letzte Durchgänge).

![Senden](bilder/21-auto-senden.webp)
![Menü](bilder/21-auto-menue.webp)

**Funkbild gestalten:**

![Funkbild](bilder/21b-auto-funkbild.webp)

① **Stil:** *Funkdisplay* (wie ein Funkgerät), *Großes Rufzeichen* (nur das Wichtigste, riesig) oder *N8-Karte*.
② **Akzentfarbe** – *wie Farbprofil* folgt der Darstellung des Clients. ③ **Hintergrund** Dunkel, Schwarz (OLED) oder Hell.
④ **Was das Bild zeigt:** Kanal, Name und Ort, Zustand mit Zeit, Pegel, zuletzt gehört, Uhrzeit, Betriebsart, Stationen.
Dazu *Rufzeichen extra groß* und *Roter Rahmen beim Senden*.

![Großes Rufzeichen](bilder/21-auto-gross.webp)
![N8-Karte](bilder/21-auto-karte.webp)
![Hell](bilder/21-auto-hell.webp)

**Knöpfe und Lenkrad:**

![Knöpfe und Lenkrad](bilder/21c-auto-knoepfe.webp)

① **Knöpfe neben Play/Pause** – ↑ schiebt nach vorne, ⊖ blendet aus, ⊕ blendet ein (höchstens 4): *Senden*,
*QRV / QRL / QRT*, *Heimkanal*, *Verbinden / Trennen*, *APRS-Bake* (nur mit eingeschaltetem APRS). Mit ⏮ ⏭ für den Kanal
passen meist 2 Knöpfe in die Leiste, der Rest liegt unter *…*. ② **Play/Pause am Lenkrad** (Senden ein/aus, Ton aus/an oder
nichts), **Weiter/Zurück** (Kanal oder frei – dann passen bis zu 4 Knöpfe) und **Senden endet spätestens nach** 30 s bis 5 min.

Unter **Menü & Verbindung:** *Android Auto verwenden*, *Beim Start von Android Auto verbinden* und die **Reiter im Menü**
(Reihenfolge, höchstens 4). Alles steht auch im Codeplug (*Gerät programmieren → Alle Einstellungen*).

**Einrichtung am Handy (einmalig):** Android Auto zeigt von sich aus nur Apps aus dem Play Store.
1. *Einstellungen → Android Auto* öffnen, ganz unten zehnmal auf **Version** tippen (Entwicklermodus).
2. Oben rechts ⋮ → **Entwicklereinstellungen** → **Unbekannte Quellen** einschalten.
3. Handy mit dem Auto verbinden – der N8 Client steht bei den Apps (sonst unter *Launcher anpassen* einblenden).

Gesprochen wird über das **Mikrofon des Handys** (Handy in der Halterung, nicht in der Tasche). Das Auto-Mikrofon gibt
Android Auto nur an Telefonie-Apps.

## Auf dem Handy

<p>
<img src="bilder/handy-funk.webp" width="200" alt="Funk">
<img src="bilder/handy-chat.webp" width="200" alt="Chat">
<img src="bilder/handy-stationen.webp" width="200" alt="Stationen">
<img src="bilder/handy-statistik.webp" width="200" alt="Statistik">
</p>

Auf schmalen Bildschirmen gibt es eigene Reiter für **Funk** (Funkdisplay und große PTT-Taste, ohne Blättern),
**Chat**, **Stationen** (Räume und Stationen) und **Statistik**; die Reiter stehen mittig unter dem Titel.

**Hochkant: Anzeige hinter der PTT-Taste.** Die gewählte Anzeige *Pegel live* (Wellenform, Spektrum, Wasserfall,
VU-Meter oder Oszilloskop, siehe [Abschnitt 15](#15-funkgerät-design)) steht nicht mehr als schmaler Streifen im Gehäuse,
sondern füllt als großes Display im Design des Funkgeräts die ganze Fläche hinter der PTT-Taste. Beim VU-Meter dreht sich
der Zeiger um die Taste, als wäre sie die Nabe. Oben im Display: Name der Anzeige, Ø-Pegel und die Betriebsart
(QRV/QRL/QRT); unter der Anzeige, durch eine Linie abgesetzt, die Hinweise zum Senden.

<p>
<img src="bilder/handy-vu.webp" width="200" alt="VU-Meter hinter der PTT-Taste">
<img src="bilder/handy-oszi-senden.webp" width="200" alt="Oszilloskop beim Senden, Design Röhre und Holz">
</p>

**Quer gehalten** zeigt das Handy links das Funkgerät über die volle Höhe (Display mit Sprecher, ZULETZT und Bluetooth,
unten die Statistik-Leiste) und rechts – wie hochkant – die Anzeige *Pegel live* als großes Display mit der PTT-Taste
davor; beim VU-Meter dreht sich der Zeiger um die Taste. Auf sehr niedrigen Displays (unter 400 px Höhe) entfallen die
Zeilen ZULETZT und Bluetooth.

<img src="bilder/handy-quer.webp" width="620" alt="Handy quer">

**Mit Bluetooth-PTT-Taste:** Ist eine angelernte Bluetooth-Taste verbunden, verschwindet auf Handy und Tablet die PTT-Taste
vom Bildschirm – gesendet wird ja über die Taste. An ihrer Stelle zeigt der Client ein **Leistungs-Panel**: oben – hochkant
auf gut der Hälfte der Fläche, quer auf knapp zwei Dritteln – die Anzeige *Pegel live* und **darunter**, abgesetzt
und ohne die Anzeige zu verdecken, der Zustand der Taste: „Bereit“, in QRL/QRT „Taste gesperrt“ bzw. beim Senden groß
**„SENDET“ mit Laufzeit** in Magenta, rechts Akku und Signal, in der zweiten Zeile Name der Taste, Tastendrücke und
verbundene Bluetooth-Headsets mit Akku. Die Bluetooth-Zeile im oberen Display entfällt dann – nichts steht doppelt.
Darunter so viele Grafen, wie
Platz ist – **Ping** (Antwortzeit des Servers), **Jitter**, **Verlust je Durchgang**, **Qualität** und **Heute**
(Durchgänge, Sprechzeit, Ø Verlust). Hochkant sind es bis zu fünf Kacheln, quer eine Reihe. Trennt sich die Taste, ist die
PTT-Taste sofort wieder da. Abschalten: *PTT & Tasten → Bluetooth-Taste → PTT-Taste auf dem Bildschirm ausblenden …*

<p>
<img src="bilder/handy-bt.webp" width="200" alt="Handy mit Bluetooth-PTT-Taste: Leistungs-Panel statt PTT-Taste">
<img src="bilder/handy-bt-spektrum.webp" width="200" alt="Mit Bluetooth-Taste und Spektrum im Design Bernstein">
<img src="bilder/handy-quer-bt.webp" width="420" alt="Handy quer mit Bluetooth-PTT-Taste">
</p> Auf dem Tablet stehen Funkgerät und Chat nebeneinander:

![Tablet](bilder/13-tablet.webp)


<p>
<img src="bilder/handy-menue.webp" width="200" alt="Einstellungen am Handy: Übersicht">
<img src="bilder/handy-einstellung-seite.webp" width="200" alt="Einstellungen am Handy: Seite mit Zurück-Knopf">
</p>

**Einstellungen am Handy (und auf schmalen Tablets):** Statt des Baum-Menüs gibt es eine **Übersicht** wie in den
System-Einstellungen von Android und iOS:

- oben ein **Suchfeld** („Einstellung suchen …“) – findet Seiten nach Name, Beschreibung und Begriffen aus ihren
  Abschnitten (z. B. „Rauschsperre“, „Port“, „Wasserfall“),
- oben die Karte **Funkbetrieb** mit Konto & Server, Audio, PTT & Tasten und Darstellung, darunter **System** –
  jeweils **große, tippbare Zeilen**: farbiges Symbol, Name und eine kurze Beschreibung bzw. der aktuelle
  Stand (z. B. Rufzeichen, Server, „Alles in Ordnung“, „Neue Version verfügbar“), Hinweis-Kennzeichen „neu“ bzw. „!“,
- ein Tipp öffnet die **Seite** mit Gruppe und Titel oben und einem **Zurück-Knopf**; auch die Zurück-Taste von Android führt
  erst zur Übersicht.

<p>
<img src="bilder/handy-audio.webp" width="200" alt="Audio am Handy mit Schnelltest">
<img src="bilder/handy-ptt.webp" width="200" alt="PTT & Tasten am Handy">
<img src="bilder/handy-darstellung.webp" width="200" alt="Darstellung am Handy mit Stilvorlagen als Leiste">
</p>

Die Seiten selbst sind in **aufklappbare Abschnitte** gegliedert – am Handy ist Langes zunächst zugeklappt. Unter
**Darstellung** stehen die Stilvorlagen als wischbare Leiste, darunter die Funk-Ansicht zum Antippen.

Der Client darf in den Hintergrund: unter Android bleibt er über die Benachrichtigung *N8 Client verbunden* aktiv,
unter iOS über Hintergrund-Audio (siehe [System](#10-system-berechtigungen-und-updates)). Zum Senden im Hintergrund eine
Bluetooth-PTT-Taste verwenden.

## Fehlerbehebung

| Meldung / Problem | Lösung |
|---|---|
| Programmieren → Fernwartung: Bildbereich bleibt leer, auch mit Gerät | Behoben in 1.78.0 – bitte aktualisieren. Ältere Versionen konnten den Bildbereich wegen eines Layout-Fehlers nicht zeichnen. |
| Update bleibt bei „Lade Version …“ stehen | Ab 1.78.0 bricht ein Download ab, wenn 60 s keine Daten kommen (Funkloch, WLAN weg), und wird bei der nächsten Prüfung neu versucht. Vorher wartete er unbegrenzt – Client neu starten hilft. |
| PoC (240 px breit): Knöpfe oder Geräteliste ragen rechts aus dem Bild | Behoben in 1.78.0: Knopfzeilen brechen um, Empfang und Akku stehen unter dem Gerätenamen. |
| Protokoll zeigt „Absturz: … SocketException“ bei eingeschaltetem APRS | Ab 1.78.0 nicht mehr: Schreibfehler einer bereits getrennten APRS- bzw. gpsd-Verbindung sind kein Absturz, die Verbindung baut sich bei der nächsten Meldung neu auf. |
| Programmieren: „Der N8 Client auf dem Gerät antwortet nicht“ | Am Gerät N8 Client ab 1.41 installiert und einmal geöffnet? Display entsperren, Kabel neu stecken, *Neu suchen*. Ab 1.45.0 holt der Rechner den Client selbst nach vorn und wartet bis zu 25 s. Steht „am Gerät USB-Debugging erlauben“ in der Liste, am Gerät die USB-Debugging-Abfrage mit OK bestätigen. |
| Programmieren über WLAN: keine PIN auf dem Gerät / PIN nicht lesbar | Ab 1.72.0 steht die PIN in der Mini-Ansicht bildschirmfüllend. Ab 1.47.1 (auf dem Gerät) steht die PIN nach „Erlauben“ groß im Display und in der Mini-Ansicht unter *Info*. Ältere Versionen zeigen sie nur im Titel bzw. Text der Anfrage – vor „Erlauben“ ablesen. Ohne PIN geht es per USB-Kabel. |
| Programmieren: „Am Gerät abgelehnt“, obwohl niemand etwas gedrückt hat | Die Anfrage am Gerät wartet 60 Sekunden und lehnt dann ab. Am Gerät *Erlauben* wählen (◀ ▶ + OK oder linke Softtaste). |
| Kleines PoC-Gerät zeigt die falsche Ansicht | *Darstellung → Oberfläche* zeigt, welche Auflösung das System meldet und welche Ansicht daraus folgt. Mit *Mini-Ansicht: Immer/Nie* bzw. *Informationsgrad* fest einstellen. |
| „FRN-Anmeldung abgelehnt: E-Mail oder Passwort falsch“ | E-Mail und Passwort genau wie in der FRN-E-Mail eintragen; Rufzeichen und Name müssen zum Konto passen. |
| „Konto ist auf dem Server gesperrt“ | Den Betreiber des Servers ansprechen. |
| Verbindet und trennt ständig | Läuft das Konto schon auf einem anderen Gerät? FRN erlaubt jedes Konto nur einmal. |
| Nach etwa 30 s Senden trennt und verbindet der Client neu | Behoben in 1.36.0 – bitte aktualisieren (System → Update & Version). Ursache: der FRN-Server schweigt gegenüber dem Sprecher, ältere Versionen hielten das für eine tote Verbindung. Wie lange ein Durchgang dauern darf, legt *PTT & Tasten → Sendezeitbegrenzung* fest (Standard 180 s). |
| Android: Verbindung bricht ab, wenn das Display ausgeht („Zeitüberschreitung“, früher zusätzlich „Absturz: SocketException … errno 103“) | Behoben in 1.37.0 – bitte aktualisieren. Ältere Versionen beendeten den Hintergrunddienst bei Display aus. Hält Android die App trotzdem an, steht im Protokoll „Android hat den N8 Client … s angehalten“: dann in den App-Einstellungen *Akku → Nicht eingeschränkt* wählen und *Im Hintergrund verbunden bleiben* einschalten. |
| „Keine Sendefreigabe …“ | Ab 1.37.0 steht der Grund dabei: *Raum belegt – … spricht*, *stumm geschaltet*, *Server antwortet nicht* (Verbindung gestört), *App war angehalten* oder *keine Freigabe innerhalb 3 s* (Raum nur lesend bzw. Senden nur mit Freigabe). |
| Abzeichen passt nicht zum Raum | Ab 1.35.0 gilt die Admin-Liste des FRN-Servers. Ohne eigene Admin-Rechte kommen die Rollen vom N8-Portal (ab 2.77, liest dieselbe Liste) – *Konto & Server* → N8-Kennung muss „Erkannt“ zeigen. Im Portal zeigt `/api/admin/moderation` unter `roles`, welche Admin-Listen und Rollen es sieht. |
| „Admin“ angetippt, aber die Station wird kein Admin | Ab 1.34.0 meldet der Client nach 15 s, wenn keine Bestätigung kam. Dann hat der FRN-Server den Befehl nicht angenommen (Zugang prüfen – manche Server erlauben das nur dem Server-Owner) oder das N8-Portal ist nicht erreichbar (*Konto & Server* → N8-Kennung). Details: Ereignisprotokoll, N8-Portal `/api/admin/moderation`. |
| Der Client fehlt im Startmenü oder hat kein Icon | Ab 1.33.0 repariert der Client das beim nächsten Start selbst (System → Update & Version: *Startmenü-Verknüpfung mit Icon reparieren*). Sofort: System → Berechtigungen → *Startmenü & Icon* → **Reparieren**, unter Linux auch `n8-client --menue`. KDE zeigt neue Einträge manchmal erst nach dem Ab- und Anmelden. |
| Android-Smartphone: „Diese App aktualisieren?“ kommt nach *Aktualisieren* oder *Abbrechen* immer wieder | Behoben in 1.73.0. Bis dahin: *System → Update & Version* → „Updates automatisch laden und installieren“ aus, dann **Jetzt installieren** tippen und bestätigen; danach den Schalter wieder an. Ursache: Die Rückkehr aus dem Dialog startete sofort einen neuen Versuch und verwarf dabei die bestätigte Installation. |
| PoC (YM-258) fragt bei jedem Update „Installieren?“ | Die System-Kopie in `/system/priv-app` ist älter als 1.51.0. *Programmieren → Fernwartung → Rechte-Check → Updates ohne Rückfrage → korrigieren* frischt sie auf (Root über ADB, Neustart). |
| PoC hängt nach einem Update beim Hochfahren (Bootanimation läuft immer wieder) | Firmware-Fehler des YM-258: Watchdog-Neustart der Oberfläche, danach startete das WLAN zu früh. Die N8-Firmware schaltet das WLAN seit 09.12.2026 auch bei jedem Neustart der Oberfläche erst nach dem Hochfahren ein. Akuthilfe per ADB (Root): `settings put global wifi_on 0` bzw. in `/data/system/users/0/settings_global.xml`, dann `setprop ctl.restart zygote`. |
| PoC-Funkgerät zeigt „! Mikrofon · Menü“, obwohl Senden geht | Bis 1.52.0 wertete der Client die globale Mikrofon-Stummschaltung von Android als Fehler. PoC-Geräte wie das YM-258 setzen sie außerhalb des Sendens immer. Ab 1.53.0 gilt nur noch die Freigabe; die Stummschaltung steht als Hinweis unter *Berechtigungen → Mikrofon*. |
| PoC-Gerät: Status-LED bleibt dunkel | *PTT & Tasten → Status-LED des Geräts → Gerät neu prüfen*: Steht bei allen LEDs ✗ und „keine Benachrichtigungs-LED“, sperrt die Firmware die LED für Apps. Dann am Rechner *Programmieren → Status-LED → LED-Schnittstellen suchen (USB)* und eine gefundene Nachricht übernehmen. Die Benachrichtigungs-LED leuchtet bei vielen Geräten nur bei dunklem Display. |
| PoC-Gerät: Status-LED zeigt die falsche Farbe (z. B. rot beim Empfang) | *PTT & Tasten → Status-LED des Geräts → Diagnose*: jede LED mit 🔦 testen und bei *Farbe dieser LED* die echte Farbe einstellen (ab 1.58.0, 13.2). Leuchtet nur Rot, hat das Gerät nur eine rote LED oder die Firmware schaltet selbst – Diagnose-Text schicken. |
| YM-258/ELINK: LED rot beim Empfang | Ab 1.69.0 meldet der Client der ELINK-Firmware Senden/Empfang, sie schaltet dann selbst Rot/Grün (*Ansteuerung: Automatisch* oder *Funkgerät-Firmware (ELINK)*). Diagnose zeigt „Funkgerät-Firmware: ELINK“. |
| YM-258: Tastenlicht glimmt nicht beim Laden / geht nach 4 s hart aus | Tastenlicht ist für den Client noch gesperrt (*Menü → Display* zeigt „Tastenlicht gesperrt“). Am Rechner *Fernwartung → Rechte-Check → Tastenlicht & Hinweis-LED freigeben* (ab 1.71.0, Root über USB). Flackert das Glimmen, *Menü → Display → Licht-Art → Pulsieren*. |
| YM-258: Senden nicht rot, Empfang nicht grün (ab N8-Firmware mit `n8-chargeled`) | Der Firmware-Dienst sperrt Rot/Grün für alle anderen. Ab Client 1.75.0 und der passenden N8-Firmware meldet der Client ihm den Zustand. *Menü → Display → Test: Senden/Empfang* prüft die LED direkt. Leuchtet beim Test nichts, ist die Firmware noch alt. |
| YM-258: LED blinkt nicht gelb bei Benachrichtigungen | *Menü → Display* zeigt „Hinweise: Zugriff fehlt“ → OK und *N8 Client – Benachrichtigungs-LED* erlauben, oder am Rechner *Rechte-Check → Benachrichtigungszugriff*. Außerdem muss *Tastenlicht & Hinweis-LED freigeben* erledigt sein. |
| PoC-Gerät: LED leuchtet rot, solange das Kabel steckt | Lade-Anzeige des Kernels (Trigger `battery-charging`). Diagnose zeigt *Kernel: …* (13.2). Freigeben am Rechner: *Fernwartung → Rechte-Check → Status-LED freigeben* (ab 1.69.0, Root über USB) – danach schaltet nur noch der Client die LED. Bei SELinux „Enforcing“ geht das nicht; dann bleibt die Benachrichtigungs-LED. |
| Mikrofon „nicht bereit“ | System → Berechtigungen → *Prüfen und korrigieren*; unter Linux PipeWire/PulseAudio bzw. Gruppe `audio` prüfen. |
| Bluetooth-Taste wird nicht gefunden | Taste einschalten und ggf. aus der Kopplung einer anderen App lösen; unter Android „Geräte in der Nähe“ erlauben. Im System gekoppelte BLE-Tasten stehen mit „gekoppelt“ oben in der Liste. Klassische Mikrofone (SPP) unter *Lautsprechermikrofon mit PTT* wählen. |
| Gateway: Funkgerät wird nicht getastet | Gateway → Status → **PTT testen**. Bleibt es stumm: andere Leitung (RTS/DTR) bzw. anderen GPIO wählen oder **PTT umkehren**; unter Linux System → Berechtigungen (Gruppe `dialout` bzw. udev-Regel). |
| Gateway: sendet dauernd nach FRN | Squelch des Funkgeräts schließen; bei Squelch-Leitung **Squelch umkehren** probieren; bei VOX die **Schwelle** anheben. |
| Mikrofon bleibt ab und zu stumm (z. B. Google Pixel) | Ab 1.19.5 öffnet der Client das Mikrofon selbst neu, wenn die Aufnahme nicht startet, keine Daten oder nur Stille liefert – PTT muss nicht mehrmals gedrückt werden. Passiert es öfter, schaltet er den **robusten Aufnahmemodus** ein (Audio → Mikrofon, auch von Hand). Im Protokoll stehen die Gründe („keine Mikrofondaten“, „nur Stille“). |
| Mit OWNER-/ADMIN-Konto fliegt man vom Server | Ab 1.19.5 bringen Verwaltungslisten in abweichendem Format die Verbindung nicht mehr durcheinander: der Client verwirft das Unverständliche und fragt neu ab („Datenstrom neu synchronisiert“ im Protokoll). Kommt die Trennung weiter vor, steht im Protokoll der Grund – „Verbindung geschlossen“ heißt, der Server selbst hat getrennt (z. B. weil dasselbe Konto zweimal angemeldet ist). |
| Stumm schalten/Sperren wirkt nicht, der Client verbindet kurz neu | Bis 1.28.0 ein Fehler im Befehlsformat (der Server meldete „clientId is null“) – ab 1.29.0 behoben. Kommt es weiter vor: im Protokoll nach „FRN-Befehl gesendet“ und „hat die Verbindung … nach … beendet“ sehen: dann hat der FRN-Server den Befehl abgelehnt. Den Grund zeigt das N8-Portal unter `/api/admin/moderation` (ab 2.74) bzw. das Log des FRN-Servers zur selben Uhrzeit. |
| Windows: Der Client startet nicht (kein Fenster, nichts passiert) | Ab 1.54.0 schreibt der Client bei jedem Start `%APPDATA%\Die N8schicht\N8 Client\start.log` (Adresse in den Explorer kopieren) und zeigt bei einem Absturz ein Fenster mit dem Grund. Im Protokoll steht u. a.: **Intelligente App-Steuerung: EIN** → Windows blockiert das unsignierte Paket (Windows-Sicherheit → App- & Browsersteuerung; bis das Paket signiert ist, hilft nur Ausschalten – Achtung: auf älteren Windows-Ständen lässt sie sich danach nur per Neuinstallation wieder einschalten, neuere Builds erlauben das Wiedereinschalten). **falsches Paket** → passende ZIP laden (Intel/AMD = `windows-x64`). **Dateien FEHLEN** → ZIP komplett entpacken, nicht aus dem ZIP heraus starten. **C++-Laufzeit** aus `C:\Windows\System32` statt aus dem Programmordner → bis 1.53.0 nutzte der Client die Laufzeit des Systems; ab 1.54.0 liegt sie im Paket. Eine Installation des *Visual C++ Redistributable* (Fehler 0x80070666 = schon installiert) ist nicht nötig. |
| Nach einem Update startet der Client nicht: „Exec format error“ bzw. unter fish „the file could not be run by the operating system … interpreter directive (#! line) is broken?“ | Clients bis 1.29 haben beim Update auf 1.30.0 das ARM64-Paket installiert. Einmal von Hand reparieren: `cd /tmp && curl -LO https://github.com/dhartmann1979/N8-Client/releases/latest/download/N8-Client-1.31.0-linux-x64.tar.gz && tar xzf N8-Client-1.31.0-linux-x64.tar.gz && ./n8-client/install.sh` (Windows: `…-windows-x64.zip` über den Programmordner entpacken). Ab 1.31.0 kann das nicht mehr passieren, und der Starter `n8-client` repariert sich selbst. |
| Bluetooth-Mikrofon sendet keinen Ton | Audio → Bluetooth-Audio → Bluetooth-Modus **„Headset: Ton + Mikrofon“** und das Gerät als Sprechgerät wählen (im Modus „Aus“ oder „Ton (Medien)“ nimmt Android immer das Gerätemikrofon). Im Protokoll nach „Bluetooth-Sprachverbindung“ sehen. Geräte, die nur BLE können, haben kein Telefon-Mikrofon. |
| Medientaste reagiert auf dem Handy nicht | Funktioniert nur, solange der N8 Client im Vordergrund ist – im Hintergrund eine BLE-PTT-Taste nutzen. |
| Android trennt im Hintergrund | System → Hintergrundbetrieb → *Akku-Optimierung abschalten*; bei manchen Herstellern zusätzlich „Autostart/Im Hintergrund erlauben“. |

Ausführliche Technik und das Bauen aus den Quellen: [README](../../../README.md).
