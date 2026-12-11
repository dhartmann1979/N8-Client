#!/usr/bin/env bash
# Windows-Code-Signing für die CI einrichten – alles von Linux aus (signiert wird in GitHub Actions, siehe docs/signieren.md).
# Braucht: gh (angemeldet mit Schreibrechten auf das Repository); für „test“/„pfx“ zusätzlich openssl,
# für „pruefen“ osslsigncode (Debian/Ubuntu: sudo apt install osslsigncode) und unzip.
#
#   tool/windows-signing.sh status            welche Signier-Secrets gesetzt sind und welcher Weg greift
#   tool/windows-signing.sh signpath          SignPath-Foundation-Secrets setzen (nach Freigabe durch SignPath)
#   tool/windows-signing.sh certum            Certum-Open-Source-Secrets setzen (E-Mail + TOTP-Schlüssel von SimplySign)
#   tool/windows-signing.sh azure             Azure-Artifact-Signing-Secrets setzen (nur Firmen bzw. USA/Kanada)
#   tool/windows-signing.sh pfx DATEI.pfx     vorhandene PFX-Datei (mit privatem Schlüssel) hinterlegen
#   tool/windows-signing.sh test              Testzertifikat erzeugen und hinterlegen (probt die Signierstrecke,
#                                             Windows vertraut ihm NICHT)
#   tool/windows-signing.sh test-entfernen    Testzertifikat-Secrets wieder löschen
#   tool/windows-signing.sh pruefen DATEI     Signatur einer .exe oder eines Release-ZIPs prüfen
#
# Werte werden von gh abgefragt bzw. per Pipe übergeben – sie landen weder im Repository noch in der Shell-Historie.
set -euo pipefail
REPO="${REPO:-dhartmann1979/N8-Client}"
OUT="${OUT:-$HOME/n8-client-windows}"

need() { command -v "$1" >/dev/null || { echo "Fehlt: $1 ${2:-}"; exit 1; }; }
setsec() { echo "→ $1${2:+ ($2)}"; gh secret set "$1" -R "$REPO"; }

case "${1:-}" in
  status)
    need gh
    have=$(gh secret list -R "$REPO" --json name -q '.[].name' 2>/dev/null || gh secret list -R "$REPO" | cut -f1)
    on() { grep -qx "$1" <<<"$have"; }
    for s in CERTUM_EMAIL CERTUM_OTP SIGNPATH_API_TOKEN SIGNPATH_ORGANIZATION_ID AZURE_TENANT_ID AZURE_CLIENT_ID \
             AZURE_CLIENT_SECRET AZURE_SIGNING_ENDPOINT AZURE_SIGNING_ACCOUNT AZURE_CERT_PROFILE WINDOWS_PFX_BASE64 WINDOWS_PFX_PASSWORD; do
      if on "$s"; then echo "  ✓ $s"; else echo "  · $s"; fi
    done
    way="keiner (Pakete bleiben unsigniert)"
    if on CERTUM_EMAIL && on CERTUM_OTP; then way="Certum"
    elif on SIGNPATH_API_TOKEN; then way="SignPath"
    elif on AZURE_SIGNING_ACCOUNT && on AZURE_CLIENT_SECRET; then way="Azure Artifact Signing (nur x64)"
    elif on WINDOWS_PFX_BASE64; then way="PFX-Datei"; fi
    echo "Signierweg beim nächsten Build: $way"
    ;;
  signpath)
    need gh
    setsec SIGNPATH_API_TOKEN "API-Token des CI-Benutzers in SignPath"
    setsec SIGNPATH_ORGANIZATION_ID "Organisations-ID aus SignPath"
    ;;
  certum)
    need gh
    setsec CERTUM_EMAIL "E-Mail des SimplySign-Kontos"
    setsec CERTUM_OTP "Base32-TOTP-Schlüssel oder otpauth://-URI aus der SimplySign-Einrichtung"
    ;;
  azure)
    need gh
    setsec AZURE_TENANT_ID "Verzeichnis-ID (Tenant)"
    setsec AZURE_CLIENT_ID "Anwendungs-ID der App-Registrierung"
    setsec AZURE_CLIENT_SECRET "geheimer Clientschlüssel der App-Registrierung"
    setsec AZURE_SIGNING_ENDPOINT "z. B. https://weu.codesigning.azure.net/"
    setsec AZURE_SIGNING_ACCOUNT "Name des Artifact-Signing-Kontos"
    setsec AZURE_CERT_PROFILE "Name des Zertifikatprofils"
    ;;
  pfx)
    need gh; need openssl
    f="${2:?Pfad zur .pfx-Datei angeben}"
    read -rsp "Passwort der PFX-Datei: " pw; echo
    openssl pkcs12 -in "$f" -passin "pass:$pw" -nokeys -clcerts 2>/dev/null | openssl x509 -noout -subject -issuer -enddate \
      || { echo "PFX-Datei oder Passwort passt nicht (alte RC2/RC4-Verschlüsselung? Dann mit 'openssl pkcs12 -legacy' neu exportieren)"; exit 1; }
    openssl pkcs12 -in "$f" -passin "pass:$pw" -nocerts -nodes 2>/dev/null | grep -q 'PRIVATE KEY' \
      || { echo "In der PFX-Datei steckt kein privater Schlüssel."; exit 1; }
    base64 < "$f" | tr -d '\n' | gh secret set WINDOWS_PFX_BASE64 -R "$REPO"
    printf '%s' "$pw" | gh secret set WINDOWS_PFX_PASSWORD -R "$REPO"
    echo "Hinterlegt. Der nächste Build signiert damit (sofern kein Certum/SignPath/Azure gesetzt ist)."
    ;;
  test)
    need gh; need openssl
    mkdir -p "$OUT"; chmod 700 "$OUT"
    [ -e "$OUT/test.pfx" ] && { echo "$OUT/test.pfx gibt es schon – nichts überschrieben."; exit 1; }
    pw="$(openssl rand -hex 20)"
    openssl req -x509 -newkey rsa:3072 -sha256 -days 365 -nodes -keyout "$OUT/test.key" -out "$OUT/test.crt" \
      -subj "/CN=N8 Client TEST - nicht vertrauenswuerdig/O=Die N8schicht/C=DE" \
      -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=codeSigning" -addext "basicConstraints=critical,CA:FALSE"
    openssl pkcs12 -export -inkey "$OUT/test.key" -in "$OUT/test.crt" -out "$OUT/test.pfx" -passout "pass:$pw" \
      -keypbe AES-256-CBC -certpbe AES-256-CBC -macalg SHA256 -name "N8 Client TEST"
    printf '%s\n' "$pw" > "$OUT/test-passwort.txt"; chmod 600 "$OUT"/*
    base64 < "$OUT/test.pfx" | tr -d '\n' | gh secret set WINDOWS_PFX_BASE64 -R "$REPO"
    printf '%s' "$pw" | gh secret set WINDOWS_PFX_PASSWORD -R "$REPO"
    echo "Testzertifikat hinterlegt ($OUT). Der nächste Build signiert damit; Release-Text zeigt „Testsignatur“."
    echo "Windows vertraut diesem Zertifikat nicht – danach wieder entfernen: tool/windows-signing.sh test-entfernen"
    ;;
  test-entfernen)
    need gh
    gh secret delete WINDOWS_PFX_BASE64 -R "$REPO" || true
    gh secret delete WINDOWS_PFX_PASSWORD -R "$REPO" || true
    echo "Testzertifikat-Secrets gelöscht."
    ;;
  pruefen)
    need osslsigncode "(sudo apt install osslsigncode)"
    f="${2:?.exe oder Release-ZIP angeben}"
    if [[ "$f" == *.zip ]]; then
      need unzip; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
      unzip -q -j "$f" n8_client.exe -d "$t"; f="$t/n8_client.exe"
    fi
    osslsigncode verify -in "$f" || true
    echo "(„unable to get local issuer certificate“ heißt hier nur: Linux kennt die Windows-Stammzertifikate nicht; „self-signed“ = Testzertifikat.)"
    ;;
  *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
