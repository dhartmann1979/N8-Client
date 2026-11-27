# Pakete signieren

Die CI (`.github/workflows/build.yml`) signiert die Pakete **automatisch**, sobald die passenden GitHub-Secrets hinterlegt
sind. Im Release-Text steht bei jedem Release unter **Signaturen**, womit Android- und Windows-Paket signiert sind.
Fehlt ein Schlüssel, baut die CI trotzdem und zeigt eine Warnung.

## Android – fester Signierschlüssel

Ohne festen Schlüssel signiert Flutter mit einem zufälligen **Debug-Schlüssel**. Android installiert ein Update nur, wenn es
mit **demselben** Schlüssel signiert ist wie die installierte App – darum braucht das Selbst-Update einen festen Schlüssel.
Ein „öffentliches“ Zertifikat gibt es bei Android nicht: Android-Apps sind immer selbst signiert, Vertrauen entsteht über den
gleichbleibenden Schlüssel.

Einmal auf dem eigenen Rechner ausführen (erzeugt einen 4096-Bit-RSA-Schlüssel und legt vier Secrets an):

| System | Befehl | Braucht |
|---|---|---|
| Linux / macOS | `tool/android-signing.sh` | `keytool` (Java), `gh` (angemeldet), `openssl` |
| Windows | `powershell -ExecutionPolicy Bypass -File tool\android-signing.ps1` | `keytool` (z. B. `winget install EclipseAdoptium.Temurin.21.JDK`), `gh` (`winget install GitHub.cli`, dann `gh auth login`) |

Danach:

1. **Schlüssel und Passwort sichern** (`~/n8-client-android/`) – ohne sie lassen sich keine Updates mehr signieren.
2. Die nächste Version wird mit dem festen Schlüssel gebaut; die CI zeigt Zertifikat und SHA-256-Fingerabdruck im
   Job-Protokoll und im Release-Text.
3. **Einmal neu installieren:** Die bisher installierte App (Debug-Schlüssel) deinstallieren und die neue APK installieren.
   Ab dann laufen alle Updates – auch das Selbst-Update in der App – ohne Deinstallation.

Secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

## Windows – allgemein gültiges Code-Signing-Zertifikat

Damit Windows (SmartScreen) und Virenscanner dem Programm vertrauen, braucht es ein Zertifikat einer **öffentlich
vertrauenswürdigen Zertifizierungsstelle**. Das stellt die CA nur nach einer **Identitätsprüfung** aus – es lässt sich nicht
im Repository erzeugen. Seit 2023 liegt der private Schlüssel außerdem immer in einem Hardware-Modul bzw. in der Cloud der CA
(keine exportierbare PFX-Datei mehr), deshalb signiert die CI über die Cloud-Dienste der Anbieter.

Die CI unterstützt zwei Wege; es reicht einer:

| | **SignPath Foundation** | **Certum Open Source Code Signing (Cloud)** |
|---|---|---|
| Kosten | kostenlos für Open-Source-Projekte | kostenpflichtig, Jahreszertifikat (Preis siehe Certum-Shop) |
| Herausgeber in Windows | „SignPath Foundation“ | „Open Source Developer, *Vorname Nachname*“ |
| Voraussetzung | Antrag und Freigabe durch SignPath; OSI-Lizenz (GPL-3.0 ✓), öffentliches Repo, Signier-Richtlinie im Repo ([CODE_SIGNING.md](../CODE_SIGNING.md)), MFA bei GitHub und SignPath | Bestellung bei Certum, Identitätsnachweis (Ausweis), SimplySign-App für den TOTP-Code |
| Secrets | `SIGNPATH_API_TOKEN`, `SIGNPATH_ORGANIZATION_ID` | `CERTUM_EMAIL`, `CERTUM_OTP` (Base32-TOTP-Seed bzw. `otpauth://`-URI aus der SimplySign-Einrichtung) |

**Microsoft Azure Artifact Signing** (früher Trusted Signing) wäre am günstigsten, nimmt in der EU aber nur Organisationen
mit Firmensitz und Historie an – Einzelpersonen derzeit nur aus den USA und Kanada.

### Weg A: SignPath Foundation (kostenlos)

1. Antrag stellen: <https://signpath.org> → *Apply* (Projekt `dhartmann1979/N8-Client`).
2. Nach der Freigabe in SignPath anlegen:
   - Projekt mit Slug `n8-client`,
   - Signier-Richtlinie `release-signing`,
   - Artefakt-Konfiguration `windows`: ZIP-Ordner mit `**/*.exe` und `**/*.dll` (Authenticode, SHA-256, Zeitstempel),
   - „Trusted Build System“ GitHub mit dem Repository verbinden.
3. Secrets setzen: `SIGNPATH_API_TOKEN` (API-Token eines CI-Benutzers) und `SIGNPATH_ORGANIZATION_ID`.

### Weg B: Certum Open Source Code Signing

1. Bei Certum *Open Source Code Signing in the Cloud* bestellen und die Identität bestätigen.
2. SimplySign aktivieren; beim Einrichten des Zwei-Faktor-Codes den QR-Code bzw. den Base32-Schlüssel sichern.
3. Secrets setzen: `CERTUM_EMAIL` und `CERTUM_OTP`. Am besten in einer geschützten GitHub-Umgebung „signing“ mit
   Freigabe durch den Inhaber.

Die CI signiert dann `n8_client.exe` und alle DLLs mit SHA-256 und Zeitstempel (Signatur bleibt nach Ablauf des
Zertifikats gültig), prüft das Ergebnis mit `Get-AuthenticodeSignature` und bricht ab, wenn die Signatur nicht gültig ist.
Neue Zertifikate brauchen anfangs etwas **Reputation** bei SmartScreen – die Warnung verschwindet nach einigen Downloads.

## macOS und iOS

Für eine Signatur ohne Gatekeeper-Warnung braucht es ein Apple-Developer-Konto (99 $/Jahr) mit „Developer ID“-Zertifikat und
Notarisierung. Bis dahin: macOS-App beim ersten Start per Rechtsklick → *Öffnen* starten; die iOS-IPA selbst signieren
(AltStore, Sideloadly, Xcode).
