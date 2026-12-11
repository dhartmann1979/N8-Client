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

Damit Windows (SmartScreen, **Intelligente App-Steuerung**) und Virenscanner dem Programm vertrauen, braucht es ein Zertifikat
einer **öffentlich vertrauenswürdigen Zertifizierungsstelle**. Das stellt die CA nur nach einer **Identitätsprüfung** aus – es
lässt sich weder im Repository noch mit openssl erzeugen. Seit Juni 2023 liegt der private Schlüssel neuer Zertifikate außerdem
immer in einem Hardware-Modul bzw. in der Cloud der CA (keine exportierbare PFX-Datei mehr), deshalb signiert die CI über die
Cloud-Dienste der Anbieter.

Signiert werden `n8_client.exe` und **alle DLLs** des Pakets, für **x64 und ARM64**, mit SHA-256 und RFC-3161-Zeitstempel
(die Signatur bleibt nach Ablauf des Zertifikats gültig). Die mitgelieferte C++-Laufzeit (`msvcp140.dll` …) ist schon von
Microsoft signiert und kommt erst **nach** dem Signieren ins Paket. Danach prüft die CI das Ergebnis mit
`Get-AuthenticodeSignature` und schreibt es in die Job-Zusammenfassung und in den Release-Text. **Ein Fehler beim Signieren
bricht das Release nicht ab:** das Paket geht dann unsigniert raus, mit Fehlermeldung im Job und „Signieren fehlgeschlagen“
im Release-Text. Ohne Secrets wird der Schritt übersprungen – der Build und
das Release laufen wie bisher, nur mit einer Warnung „Windows unsigniert“. Pull Requests werden nie signiert.

### Welcher Weg? (Stand Dezember 2026)

| | **SignPath Foundation** | **Certum Open Source (Cloud)** | **Azure Artifact Signing** | **Eigene PFX-Datei** |
|---|---|---|---|---|
| Kosten | kostenlos (Open Source) | Jahreszertifikat, kostenpflichtig (Certum-Shop) | ca. 10 $/Monat (Basic) | je nach Zertifikat |
| Herausgeber in Windows | „SignPath Foundation“ | „Open Source Developer, *Name*“ | Name der Firma/Person | aus dem Zertifikat |
| Für Daniel möglich? | ✓ (GPL-3.0, öffentliches Repo) | ✓ (Ausweis + SimplySign-App) | ✗ Einzelpersonen nur USA/Kanada; in der EU nur Organisationen | nur mit altem exportierbarem oder Test-Zertifikat |
| ARM64 signiert | ✓ | ✓ | ✗ (Action läuft nicht auf ARM-Runnern) | ✓ |
| Aufwand | Antrag, Wartezeit, Signier-Richtlinie [CODE_SIGNING.md](../CODE_SIGNING.md) | Bestellung, Identitätsprüfung | Azure-Konto, Identitätsprüfung, App-Registrierung | gering |
| Secrets | `SIGNPATH_API_TOKEN`, `SIGNPATH_ORGANIZATION_ID` | `CERTUM_EMAIL`, `CERTUM_OTP` | `AZURE_TENANT_ID`, `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_SIGNING_ENDPOINT`, `AZURE_SIGNING_ACCOUNT`, `AZURE_CERT_PROFILE` | `WINDOWS_PFX_BASE64`, `WINDOWS_PFX_PASSWORD` |

**Empfehlung:** zuerst **SignPath** beantragen (kostenlos). Wird der Antrag abgelehnt oder dauert er zu lange, **Certum Open
Source** – damit steht der eigene Name als Herausgeber im Windows-Dialog. Ein klassisches OV/EV-Zertifikat großer CAs
(DigiCert, Sectigo …) kommt heute ebenfalls nur noch auf Hardware-Token bzw. in deren Cloud und kostet deutlich mehr; ein
EV-Zertifikat bringt seit 2024 keinen SmartScreen-Vorteil mehr gegenüber OV.

Sind mehrere Wege eingerichtet, gilt: **Certum → SignPath → Azure → PFX**. Neue Zertifikate brauchen anfangs etwas
**Reputation** bei SmartScreen – die Warnung verschwindet nach einigen Downloads. Die Intelligente App-Steuerung lässt
korrekt signierte Programme dagegen sofort zu.

### Alles von Linux aus einrichten

Signiert wird in GitHub Actions; am eigenen Rechner braucht es nur `gh` (angemeldet: `gh auth login`). Das Skript
`tool/windows-signing.sh` fragt die Werte ab (nichts landet in der Shell-Historie oder im Repository):

```bash
tool/windows-signing.sh status          # welche Secrets gesetzt sind und welcher Weg beim nächsten Build greift
tool/windows-signing.sh signpath        # nach der Freigabe durch SignPath
tool/windows-signing.sh certum          # nach Bestellung + SimplySign-Einrichtung
tool/windows-signing.sh azure           # nur mit Azure-Konto (Firma)
tool/windows-signing.sh pfx datei.pfx   # vorhandene PFX-Datei mit privatem Schlüssel
tool/windows-signing.sh test            # Testzertifikat zum Probieren (siehe unten)
tool/windows-signing.sh test-entfernen
tool/windows-signing.sh pruefen N8-Client-1.74.0-windows-x64.zip   # Signatur prüfen (braucht osslsigncode)
```

Ohne Skript geht es genauso direkt: `gh secret set SIGNPATH_API_TOKEN -R dhartmann1979/N8-Client` (fragt den Wert ab).

### Weg A: SignPath Foundation (kostenlos)

1. Antrag stellen: <https://signpath.org> → *Apply* (Projekt `dhartmann1979/N8-Client`).
2. Nach der Freigabe in SignPath anlegen:
   - Projekt mit Slug `die_n8schicht`,
   - Signier-Richtlinie `n8-client`,
   - Artefakt-Konfiguration (Standard des Projekts): ZIP-Ordner mit `**/*.exe` und `**/*.dll` (Authenticode, SHA-256, Zeitstempel),
   - „Trusted Build System“ GitHub mit dem Repository verbinden.
3. `tool/windows-signing.sh signpath` – setzt `SIGNPATH_API_TOKEN` (API-Token eines CI-Benutzers) und
   `SIGNPATH_ORGANIZATION_ID`.

**Checkliste in SignPath** (fehlt etwas, geht das Paket unsigniert raus – das Job-Protokoll nennt den Grund):

- **Projekt** mit Slug genau `die_n8schicht` (Anzeigename „Die N8schicht“), Repository-URL `https://github.com/dhartmann1979/N8-Client`.
- **Trusted Build System**: unter *Trusted Build Systems* „GitHub.com“ hinzufügen und mit dem Projekt verknüpfen.
- **Artefakt-Konfiguration** als *Standard* des Projekts (GitHub liefert das Artefakt als ZIP):

  ```xml
  <?xml version="1.0" encoding="utf-8"?>
  <artifact-configuration xmlns="http://signpath.io/artifact-configuration/v1">
    <zip-file>
      <pe-file path="n8_client.exe"><authenticode-sign/></pe-file>
      <pe-file path="*.dll" max-matches="unbounded"><authenticode-sign/></pe-file>
    </zip-file>
  </artifact-configuration>
  ```
- **Signier-Richtlinie** mit Slug `n8-client`, Zertifikat der Foundation zugeordnet (nicht das Testzertifikat aus der
  Einführung), *Origin Verification* an.
- **Ohne Trusted Build System** (unter *CI Integration* wird nur das PowerShell-Modul angeboten): die CI fällt dann
  automatisch auf das PowerShell-Modul zurück und reicht ein ZIP mit `n8_client.exe` und den DLLs ein (Artefakt-Konfiguration
  wie oben als `<zip-file>`). Fest einstellen: Repository-Variable `SIGNPATH_VIA=powershell`. Der API-Token muss einem
  *Submitter* der Richtlinie gehören.
- Andere Slugs? Repository-Variablen `SIGNPATH_PROJECT_SLUG`, `SIGNPATH_POLICY_SLUG`, `SIGNPATH_ARTIFACT_CONFIG` setzen
  (`gh variable set SIGNPATH_POLICY_SLUG -R dhartmann1979/N8-Client`).
- **Rollen der Richtlinie** („no signing policy roles yet“ heißt: hier fehlt noch etwas):
  - *Submitters*: der **CI-Benutzer**, zu dem der API-Token `SIGNPATH_API_TOKEN` gehört,
  - *Approvers*: du selbst – bei der SignPath Foundation muss jede Release-Signatur von Hand freigegeben werden.
- **Freigeben**: Während der Windows-Job läuft, kommt eine Mail bzw. ein offener Antrag in SignPath → *Approve*. Die CI
  wartet 15 Minuten; ohne Freigabe geht das Paket unsigniert raus (Release-Text: „Signieren fehlgeschlagen“).

Den API-Token nie in Screenshots zeigen; ist das passiert, in SignPath neu erzeugen und mit
`tool/windows-signing.sh signpath` neu setzen.

### Weg B: Certum Open Source Code Signing

1. Bei Certum *Open Source Code Signing in the Cloud* bestellen und die Identität bestätigen.
2. SimplySign aktivieren; beim Einrichten des Zwei-Faktor-Codes den QR-Code bzw. den Base32-Schlüssel sichern.
3. `tool/windows-signing.sh certum` – setzt `CERTUM_EMAIL` und `CERTUM_OTP`.

### Weg C: Azure Artifact Signing (früher Trusted Signing)

Nur, falls später eine Organisation (Verein, Firma mit Sitz in der EU) dahintersteht.

1. Im Azure-Portal ein *Artifact Signing*-Konto anlegen, Identität prüfen lassen, Zertifikatprofil (*Public Trust*) erstellen.
2. App-Registrierung in Entra ID mit geheimem Clientschlüssel anlegen und ihr die Rolle
   *Artifact Signing Certificate Profile Signer* auf dem Konto geben.
3. `tool/windows-signing.sh azure` – Endpunkt je nach Region, z. B. `https://weu.codesigning.azure.net/`.

Einschränkung: Microsofts Action unterstützt keine Windows-ARM-Runner, das ARM64-Paket bleibt auf diesem Weg unsigniert
(die CI warnt, bricht aber nicht ab).

### Weg D: eigene PFX-Datei / Testlauf

Für ein vorhandenes, noch exportierbares Zertifikat (vor Juni 2023 ausgestellt) oder eine eigene Firmen-CA:
`tool/windows-signing.sh pfx datei.pfx`. Die CI signiert dann mit `signtool` aus dem Windows SDK; der Zeitstempel-Server
lässt sich mit der Repository-Variable `WINDOWS_TIMESTAMP_URL` ändern (Standard `http://timestamp.digicert.com`).

**Signierstrecke probieren, bevor das echte Zertifikat da ist:** `tool/windows-signing.sh test` erzeugt mit openssl ein
selbst ausgestelltes Testzertifikat (`~/n8-client-windows/`) und hinterlegt es. Der nächste Build signiert damit, die CI
akzeptiert die Signatur als „Testsignatur“ und der Release-Text sagt das auch so. **Windows vertraut diesem Zertifikat
nicht** – SmartScreen und Intelligente App-Steuerung verhalten sich wie bei einem unsignierten Paket. Danach daher
`tool/windows-signing.sh test-entfernen`.

## macOS und iOS

Für eine Signatur ohne Gatekeeper-Warnung braucht es ein Apple-Developer-Konto (99 $/Jahr) mit „Developer ID“-Zertifikat und
Notarisierung. Bis dahin: macOS-App beim ersten Start per Rechtsklick → *Öffnen* starten; die iOS-IPA selbst signieren
(AltStore, Sideloadly, Xcode).
