# N8 Client – Entwicklungsstand (Übergabe)

Kompakte Notizen für die Weiterarbeit. Stand: **v1.22.0 (Build 33), 29.11.2026**.

## Ablauf
- Flutter/Dart. `flutter analyze` und `flutter test` müssen sauber sein (aktuell 27 Tests).
- **Release**: pubspec-Version erhöhen und auf `main` pushen. Die CI baut alle Plattformen und legt das Release selbst an,
  wenn die Version neu ist. Release-Assets haben einen SHA-256-`digest`, den das Selbst-Update prüft.
- Zu jeder Version gehören: `CHANGELOG.md` (ausführlich), `packaging/linux/…metainfo.xml` (`<release>`),
  README und Anleitung (`docs/anleitung/de/README.md`), Screenshots.
- **Screenshots**: `flutter build linux --release`, dann `tool/screenshots.sh` (xvfb, Vorführmodus `N8_DEMO=1`) und
  `tool/guide-images.sh` (Anleitungsbilder mit Ziffern).
  Steuer-Variablen: `N8_TAB`, `N8_SETTINGS` (Seite oder Abschnitt), `N8_MODE` (client/crosslink/gateway),
  `N8_GW` (serial/cm108/vox), `N8_GW_STATE` (cos/ptt), `N8_VOX=1`, `N8_DEMO_TX=1`, `N8_EDIT=1`, `SHOT_WAIT`.
- **Optik-Prüfung**: Debug-Build in allen Größen starten (Desktop 1440×900, Tablet 1024×768, Handy 412×892,
  quer, PoC 240×320/320×480/480×320). Danach stderr auf „overflowed“ und „EXCEPTION CAUGHT“ durchsuchen.

## Aufbau
| Bereich | Dateien |
|---|---|
| FRN-Protokoll | `lib/frn/frn_client.dart`. Befehle laufen über `_cmd`/`_c()`, dabei werden Steuerzeichen entfernt. Wiederverbinden mit Backoff; die Wartezeit springt nur nach einer Sitzung über 30 s auf 3 s zurück. |
| Zentrale Steuerung | `lib/core/app_controller.dart`: PTT (`pttDown`/`pttUp`, Quellen: screen, key, ble, poc, gateway, vox), RX, Client-VOX (`_voxTick`), Mikrofon-Abhören (`_gatewayMonitor`), Zurücksetzen (`resetSettings`) |
| Einstellungen | `lib/core/settings.dart` (`AppSettings`, `toJson`/`_fromJson`, `resetKeys`). Zuordnung Abschnitt bzw. Seite → Schlüssel für „⟲ Standard“ in `lib/core/settings_reset.dart`; neue Einstellungen dort eintragen. |
| Gateway | `lib/gateway/` mit COM-Port (FFI ioctl bzw. EscapeCommFunction), CM108 (hidraw, Windows HID, Android USB-Host in Kotlin) und VOX. Bei Interface-Verlust wird alle 5 s neu geöffnet. |
| Cache | `lib/core/cache_db.dart` (SQLite3 Multiple Ciphers, `maintain()`/`prune()`, `rekey()`, Schema-Version `user_version`), `lib/core/cache_key.dart` (Schlüssel im Schlüsselbund bzw. Linux-Datei 0600). Wartung aus `AppController._maintainCache` (Timer, `cacheMaintainEvery`). |
| Updates | `lib/core/updater.dart` (nur `github.com/<repo>/releases/download/`), `lib/core/self_update.dart` (SHA-256, Pfadprüfung) |
| Rechte | `lib/core/permissions.dart` prüft und korrigiert, Pfade nur als Argument an `sh -c`. Dateien werden mit `go-rwx` angelegt. |
| Oberfläche | `lib/ui/pages/settings_page.dart` (Baum, Abschnitte `SettingsSection`, `ResetButton`), `gateway_settings.dart`, `admin_page.dart`, `home_shell.dart` (Statusleiste) |

## Erledigt (Auszug)
- **1.20.0**: Betriebsart (Client/Crosslink/Gateway), Gateway-Modus, Menü passt sich der Betriebsart an, FreeRadioID-Avatare über feste Adresse.
- **1.20.1**: Prüfbericht zu Sicherheit, Stabilität und Optik (siehe CHANGELOG).
- **1.20.2**: Gateway-VOX ein-/abschaltbar (Standard aus).
- **1.20.3**: „⟲ Standard“ in jedem Abschnitt und „Seite auf Standard“ auf jeder Seite.
- **1.20.4**: VOX im Client-Betrieb unter PTT & Tasten (Standard aus).
- **1.21.0**: Cache-Wartung automatisch (Start + alle 6 h: Aufräumen, auto_vacuum, Indizes, optimize, WAL kürzen, VACUUM bei Bedarf), Verschlüsselung optional (sqlite3mc, Assistent mit Salz, Standard aus).
- **1.22.0**: Rollen (Owner/Raum-Owner/Admin) und N8-Abzeichen in Stationsliste und Stations-Fenster. Kennung ohne FRN-Änderung per `POST https://<server>/api/n8/hello` (`lib/frn/n8hello.dart`, Portal adn-frn-server ab 2.46; prüft Rufzeichen + Login-ID + Raum + Adresse). Einstellung `n8Hello` (Standard an). Vorführmodus `N8_STATION=<Rufzeichen>` (nur Desktop-Layout zuverlässig, Handy per Klick in `tool/screenshots.sh`).
- **AUR**: `n8-client-bin` wird nach jedem Release automatisch ins AUR geladen, sobald das Secret `AUR_SSH_PRIVATE_KEY` gesetzt ist (siehe [aur.md](aur.md)).

## Offen / Ideen
- Zurücksetzen der Audiogeräte (Ein-/Ausgabe) ist bewusst nicht in „⟲ Standard“ enthalten. Auf Wunsch ergänzen.
- Client-VOX ist mit echtem Mikrofon und Server noch nicht praktisch erprobt.
