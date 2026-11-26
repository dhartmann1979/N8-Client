#!/usr/bin/env bash
# N8 Client – Installation bzw. Update unter Linux.
#   ./install.sh            für den aktuellen Benutzer nach ~/.local (ohne sudo)
#   sudo ./install.sh       systemweit nach /opt/n8-client
# Prüft und korrigiert dabei immer die Berechtigungen (wie alle N8-Installer).
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
ME="${SUDO_USER:-${USER:-$(id -un)}}"

if [ "$(id -u)" -eq 0 ]; then
  DEST=/opt/n8-client; BIN=/usr/local/bin; APPS=/usr/share/applications; ICONS=/usr/share/icons/hicolor/256x256/apps
else
  DEST="$HOME/.local/share/n8-client"; BIN="$HOME/.local/bin"; APPS="$HOME/.local/share/applications"; ICONS="$HOME/.local/share/icons/hicolor/256x256/apps"
fi

echo "N8 Client → $DEST"
mkdir -p "$DEST" "$BIN" "$APPS" "$ICONS"
# alte Version ersetzen, Einstellungen liegen getrennt in ~/.local/share/de.dien8schicht.n8_client
rm -rf "$DEST/lib" "$DEST/data"
cp -r "$SRC/lib" "$SRC/data" "$SRC/n8_client" "$DEST/"
cp "$SRC/n8-client.png" "$ICONS/n8-client.png"
sed "s#^Exec=.*#Exec=$DEST/n8_client#" "$SRC/n8-client.desktop" > "$APPS/n8-client.desktop"
ln -sf "$DEST/n8_client" "$BIN/n8-client"

echo "Berechtigungen prüfen und korrigieren …"
find "$DEST" -type d -exec chmod 755 {} +
find "$DEST" -type f -exec chmod 644 {} +
chmod 755 "$DEST/n8_client"
find "$DEST/lib" -name '*.so*' -exec chmod 755 {} +
chmod 644 "$APPS/n8-client.desktop" "$ICONS/n8-client.png"
if [ "$(id -u)" -eq 0 ]; then chown -R root:root "$DEST"; fi
fix=0
for f in "$DEST/n8_client" $(find "$DEST/lib" -name '*.so*'); do [ -x "$f" ] || { echo "  nicht ausführbar: $f"; fix=1; }; done
[ "$fix" -eq 0 ] && echo "  Berechtigungen in Ordnung."

# Audiogruppe: ohne Zugriff auf ALSA/PipeWire gibt es kein Mikrofon
if ! id -nG "$ME" | grep -qw audio && [ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pipewire-0" ] && [ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pulse/native" ]; then
  echo "Hinweis: kein PipeWire/PulseAudio gefunden und Benutzer nicht in der Gruppe „audio“."
  echo "         Bei Mikrofonproblemen: sudo usermod -aG audio $ME  (danach neu anmelden)"
fi
command -v update-desktop-database >/dev/null && update-desktop-database "$APPS" >/dev/null 2>&1 || true
echo "Fertig. Start über das Menü oder mit: n8-client"
