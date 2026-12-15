#!/usr/bin/env bash
# N8 Client – Installation bzw. Update unter Linux (GNOME, KDE Plasma, XFCE, Cinnamon, MATE …).
#   ./install.sh               für den aktuellen Benutzer nach ~/.local (ohne sudo)
#   sudo ./install.sh          systemweit nach /opt/n8-client
#   ./install.sh --integrate   nur Startmenü-Eintrag, Icons und AppStream erneuern (ruft das Selbst-Update auf)
#   ./install.sh --refresh     nur Menü- und Icon-Caches der Arbeitsumgebung auffrischen
#   ./install.sh --uninstall   entfernen (Einstellungen bleiben erhalten)
# Prüft und korrigiert dabei immer die Berechtigungen (wie alle N8-Installer).
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
ME="${SUDO_USER:-${USER:-$(id -un)}}"
ID=de.dien8schicht.n8_client
MODE="${1:-install}"

if [ "$(id -u)" -eq 0 ]; then
  DEST=/opt/n8-client; BIN=/usr/local/bin; SHARE=/usr/share
else
  DEST="$HOME/.local/share/n8-client"; BIN="$HOME/.local/bin"; SHARE="${XDG_DATA_HOME:-$HOME/.local/share}"
fi
# Reparatur durch den Starter: in denselben Ordner installieren, aus dem er startet
DEST="${N8_DEST:-$DEST}"; BIN="${N8_BIN:-$BIN}"
APPS="$SHARE/applications"; ICONS="$SHARE/icons/hicolor"; META="$SHARE/metainfo"

refresh() {
  # Caches der Arbeitsumgebungen auffrischen, damit Menü, Dock und Taskleiste das Icon sofort zeigen
  command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t -f "$ICONS" 2>/dev/null || true
  command -v update-desktop-database >/dev/null && update-desktop-database -q "$APPS" 2>/dev/null || true
  command -v xdg-desktop-menu >/dev/null && xdg-desktop-menu forceupdate 2>/dev/null || true
  if [ "$(id -u)" -ne 0 ]; then           # KDE Plasma 5/6: Menü-Datenbank neu aufbauen
    for k in kbuildsycoca6 kbuildsycoca5; do
      if command -v $k >/dev/null; then $k --noincremental >/dev/null 2>&1 || true; break; fi
    done
  fi
  return 0
}

# Starter $BIN/n8-client: prüft vor jedem Start Programmdatei und Prozessor-Architektur und repariert eine beschädigte
# Installation selbst (vorherige Version zurückholen oder passendes Paket neu laden). Atomar ersetzt (neue Datei,
# dann umbenennen) – ein laufender Starter liest so nie eine halb geschriebene Datei. Ersetzt auch den früheren
# symbolischen Link auf das Programm.
starter() {
  local dir="$1" tpl="$1/n8-client-start.sh"
  mkdir -p "$BIN"
  if [ -f "$tpl" ]; then
    sed "s#@DEST@#$dir#" "$tpl" > "$BIN/.n8-client.neu" && chmod 755 "$BIN/.n8-client.neu" && mv -f "$BIN/.n8-client.neu" "$BIN/n8-client"
  else                                     # Paket ohne Starter (vor 1.31.0): wie früher verlinken
    ln -sfn "$dir/n8_client" "$BIN/n8-client"
  fi
}

remove_integration() {
  rm -f "$APPS/$ID.desktop" "$APPS/n8-client.desktop" "$META/$ID.metainfo.xml"
  find "$ICONS" \( -name "$ID.png" -o -name "$ID.svg" -o -name "$ID-symbolic.svg" -o -name "n8-client.png" \) -delete 2>/dev/null || true
}

# Startmenü startet über den Starter (selbstheilend), solange es ihn gibt
launcher() { if [ -x "$BIN/n8-client" ] && [ ! -L "$BIN/n8-client" ]; then echo "$BIN/n8-client"; else echo "$1/n8_client"; fi; }

integrate() {
  local exe="$1"
  echo "Startmenü, Icons (GNOME/KDE) und AppStream …"
  mkdir -p "$APPS" "$ICONS" "$META"
  remove_integration                       # auch den alten Eintrag n8-client.desktop (bis 1.3) entfernen
  if [ -d "$SRC/icons/hicolor" ]; then
    cp -r "$SRC/icons/hicolor/." "$ICONS/"
  else                                     # Fallback für ältere Pakete
    mkdir -p "$ICONS/256x256/apps"; cp "$SRC/n8-client.png" "$ICONS/256x256/apps/$ID.png"
  fi
  [ -f "$ICONS/index.theme" ] || [ "$(id -u)" -eq 0 ] || \
    { [ -f /usr/share/icons/hicolor/index.theme ] && cp /usr/share/icons/hicolor/index.theme "$ICONS/" || true; }
  sed -e "s#^Exec=.*#Exec=\"$exe\"#" -e "s#^TryExec=.*#TryExec=$exe#" "$SRC/$ID.desktop" > "$APPS/$ID.desktop"
  [ -f "$SRC/$ID.metainfo.xml" ] && cp "$SRC/$ID.metainfo.xml" "$META/"

  echo "Berechtigungen der Menü- und Icon-Dateien prüfen …"
  find "$ICONS" \( -name "$ID*" \) -type f -exec chmod 644 {} +
  find "$ICONS" -type d -exec chmod 755 {} + 2>/dev/null || true
  chmod 644 "$APPS/$ID.desktop"; [ -f "$META/$ID.metainfo.xml" ] && chmod 644 "$META/$ID.metainfo.xml"
  if [ "$(id -u)" -eq 0 ]; then
    chown root:root "$APPS/$ID.desktop"; find "$ICONS" -name "$ID*" -exec chown root:root {} +
  fi
  if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate "$APPS/$ID.desktop" || echo "  Hinweis: desktop-file-validate meldet Auffälligkeiten (s. o.)"
  fi
  refresh
  echo "  Icons: $(find "$ICONS" -name "$ID*" -type f | wc -l) Dateien (PNG 16–512 px, HiDPI, SVG, symbolisch)"
}

case "$MODE" in
  --uninstall)
    echo "N8 Client entfernen aus $DEST"
    remove_integration; rm -rf "$DEST" "$DEST.vorher" "$DEST.neu" "$DEST.defekt"; rm -f "$BIN/n8-client"; refresh
    echo "Fertig. Einstellungen liegen weiter unter ~/.local/share/$ID (bei Bedarf selbst löschen)."
    exit 0 ;;
  --integrate)
    # vom Selbst-Update aus dem Installationsordner heraus aufgerufen
    starter "$SRC"
    integrate "$(launcher "$SRC")"; echo "Fertig."; exit 0 ;;
  --refresh)
    refresh; exit 0 ;;
esac

echo "N8 Client → $DEST"
mkdir -p "$DEST" "$BIN"
# alte Version ersetzen, Einstellungen liegen getrennt in ~/.local/share/de.dien8schicht.n8_client
rm -rf "$DEST/lib" "$DEST/data" "$DEST/icons"
cp -r "$SRC/lib" "$SRC/data" "$SRC/n8_client" "$DEST/"
[ -d "$SRC/icons" ] && cp -r "$SRC/icons" "$DEST/"
cp "$SRC/install.sh" "$SRC/$ID.desktop" "$DEST/"
[ -f "$SRC/n8-client-start.sh" ] && cp "$SRC/n8-client-start.sh" "$DEST/"
[ -f "$SRC/$ID.metainfo.xml" ] && cp "$SRC/$ID.metainfo.xml" "$DEST/"
starter "$DEST"

echo "Berechtigungen prüfen und korrigieren …"
find "$DEST" -type d -exec chmod 755 {} +
find "$DEST" -type f -exec chmod 644 {} +
chmod 755 "$DEST/n8_client" "$DEST/install.sh"
[ -f "$DEST/n8-client-start.sh" ] && chmod 755 "$DEST/n8-client-start.sh"
find "$DEST/lib" -name '*.so*' -exec chmod 755 {} +
if [ "$(id -u)" -eq 0 ]; then chown -R root:root "$DEST"; fi
fix=0
for f in "$DEST/n8_client" $(find "$DEST/lib" -name '*.so*'); do [ -x "$f" ] || { echo "  nicht ausführbar: $f"; fix=1; }; done
[ "$fix" -eq 0 ] && echo "  Berechtigungen in Ordnung."

SRC="$DEST"
integrate "$(launcher "$DEST")"

# Audiogruppe: ohne Zugriff auf ALSA/PipeWire gibt es kein Mikrofon
if ! id -nG "$ME" | grep -qw audio && [ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pipewire-0" ] && [ ! -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pulse/native" ]; then
  echo "Hinweis: kein PipeWire/PulseAudio gefunden und Benutzer nicht in der Gruppe „audio“."
  echo "         Bei Mikrofonproblemen: sudo usermod -aG audio $ME  (danach neu anmelden)"
fi
# Gateway: COM-Port (Gruppe dialout/uucp) und USB-Soundkarten mit CM108/CM119 (hidraw) – prüfen und, als root, einrichten
SERGRP=dialout; getent group dialout >/dev/null 2>&1 || SERGRP=uucp
if ! id -nG "$ME" | grep -qw "$SERGRP"; then
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    usermod -aG "$SERGRP" "$SUDO_USER" && echo "  Gateway: $SUDO_USER zur Gruppe „$SERGRP“ hinzugefügt (COM-Port) – bitte neu anmelden."
  else
    echo "Hinweis Gateway: für den COM-Port (PTT/Squelch) sudo usermod -aG $SERGRP $ME  (danach neu anmelden)"
  fi
fi
RULE=/etc/udev/rules.d/99-n8-cm108.rules
if [ ! -f "$RULE" ]; then
  if [ "$(id -u)" -eq 0 ]; then
    printf '%s\n%s\n' 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0d8c", MODE="0666"' \
      'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="7388", MODE="0666"' > "$RULE"
    udevadm control --reload-rules 2>/dev/null; udevadm trigger --subsystem-match=hidraw 2>/dev/null
    echo "  Gateway: udev-Regel für USB-Soundkarten (CM108/CM119, AIOC) eingerichtet."
  else
    echo "Hinweis Gateway: USB-Soundkarten-PTT braucht eine udev-Regel – im Client unter System → Berechtigungen einrichten."
  fi
fi
# Kuando Busylight (Licht und Töne über hidraw)
BLRULE=/etc/udev/rules.d/99-n8-busylight.rules
if [ ! -f "$BLRULE" ] && [ ! -f /usr/lib/udev/rules.d/99-n8-busylight.rules ]; then
  if [ "$(id -u)" -eq 0 ]; then
    printf '%s\n%s\n' 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="27bb", MODE="0666"' \
      'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="04d8", ATTRS{idProduct}=="f848", MODE="0666"' > "$BLRULE"
    udevadm control --reload-rules 2>/dev/null; udevadm trigger --subsystem-match=hidraw 2>/dev/null
    echo "  Busylight: udev-Regel für Kuando Busylight eingerichtet."
  fi
fi
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Hinweis: $BIN ist nicht im PATH – Start über das Menü oder mit $DEST/n8_client";; esac
echo "Fertig. Start über das Menü (GNOME: Aktivitäten, KDE: Anwendungsstarter) oder mit: n8-client"
