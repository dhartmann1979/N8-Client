#!/usr/bin/env bash
# Einmalig: festen Android-Signierschlüssel erzeugen und als GitHub-Secrets hinterlegen.
# Nur damit installieren sich Android-Updates (auch das Selbst-Update in der App) über die vorhandene Version.
# Braucht: keytool (Java), gh (angemeldet mit Schreibrechten auf das Repository), openssl
#   tool/android-signing.sh
# Den erzeugten Schlüssel (n8-release.jks) und das Passwort sicher aufbewahren – ohne sie gibt es keine Updates mehr.
set -euo pipefail
REPO="${REPO:-dhartmann1979/N8-Client}"
OUT="${1:-$HOME/n8-client-android}"
mkdir -p "$OUT"; chmod 700 "$OUT"
KS="$OUT/n8-release.jks"
[ -e "$KS" ] && { echo "$KS gibt es schon – nichts überschrieben."; exit 1; }
PW="$(openssl rand -hex 20)"
keytool -genkeypair -keystore "$KS" -storetype PKCS12 -alias n8client -keyalg RSA -keysize 4096 -validity 36500 \
  -storepass "$PW" -keypass "$PW" -dname "CN=N8 Client, O=Die N8schicht, C=DE"
printf '%s\n' "$PW" > "$OUT/passwort.txt"; chmod 600 "$OUT/passwort.txt" "$KS"
base64 < "$KS" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 -R "$REPO"
printf '%s' "$PW" | gh secret set ANDROID_KEYSTORE_PASSWORD -R "$REPO"
printf '%s' "n8client" | gh secret set ANDROID_KEY_ALIAS -R "$REPO"
printf '%s' "$PW" | gh secret set ANDROID_KEY_PASSWORD -R "$REPO"
echo "Fertig. Schlüssel und Passwort liegen in $OUT – bitte sichern."
echo "Ab dem nächsten Build sind alle Android-Pakete mit diesem Schlüssel signiert."
