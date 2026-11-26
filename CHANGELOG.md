# Changelog

Alle Änderungen am N8 Client. Versionierung nach [SemVer](https://semver.org/lang/de/).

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
