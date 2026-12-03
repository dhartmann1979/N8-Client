#!/bin/sh
# N8 Client – Starter (install.sh legt ihn als ~/.local/bin/n8-client bzw. /usr/local/bin/n8-client an).
# Prüft vor jedem Start, ob das Programm auf diesem Rechner laufen kann, und repariert eine beschädigte Installation
# selbst: zuerst die vorherige Version zurückholen (<Ordner>.vorher vom letzten Update), sonst das passende Paket
# (x64 oder ARM64) aus dem neuesten Release laden, Prüfsumme und Architektur prüfen und neu installieren.
#   n8-client               starten (repariert bei Bedarf)
#   n8-client --reparieren  Installation in jedem Fall neu laden und installieren
#   n8-client --menue       nur Startmenü-Eintrag und Icon-Set neu einrichten
# Fehlt der Startmenü-Eintrag oder das Icon, richtet der Starter beides vor dem Start neu ein (install.sh --integrate).
DEST="${N8_DEST:-@DEST@}"
EXE="$DEST/n8_client"
REPO=dhartmann1979/N8-Client

case "$(uname -m)" in
  x86_64|amd64) WANT=3e; PAT='-linux-x64\.tar\.gz$' ;;
  aarch64|arm64) WANT=b7; PAT='(-arm64-linux\.tgz|-linux-arm64\.tar\.gz)$' ;;
  *) exec "$EXE" "$@" ;;
esac

elf() { [ "$(head -c4 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] && od -An -tx1 -j18 -N1 "$1" | tr -d ' \n'; }
ok() { [ -s "$1/n8_client" ] && [ -x "$1/n8_client" ] && [ -d "$1/lib" ] && [ "$(elf "$1/n8_client")" = "$WANT" ]; }
note() {
  echo "N8 Client: $*" >&2
  command -v notify-send >/dev/null 2>&1 && notify-send -i de.dien8schicht.n8_client "N8 Client" "$*" 2>/dev/null
  return 0
}
get() { if command -v curl >/dev/null 2>&1; then curl -fsSL "$1"; else wget -qO- "$1"; fi; }
fetch() { if command -v curl >/dev/null 2>&1; then curl -fsSL -o "$2" "$1"; else wget -qO "$2" "$1"; fi; }

repair() {
  if [ ! -w "$(dirname "$DEST")" ]; then
    note "Reparatur braucht Schreibrechte auf $(dirname "$DEST") – bitte mit sudo starten: sudo $0 --reparieren"
    return 1
  fi
  cache="${XDG_CACHE_HOME:-$HOME/.cache}"; mkdir -p "$cache" || return 1
  tmp="$(mktemp -d "$cache/n8-reparatur.XXXXXX")" || return 1
  json="$(get "https://api.github.com/repos/$REPO/releases/latest")" || { rm -rf "$tmp"; return 1; }
  url="$(printf '%s\n' "$json" | grep -o '"browser_download_url": *"[^"]*"' | sed 's/.*"\(https:[^"]*\)"$/\1/' \
        | grep "^https://github.com/$REPO/releases/download/" | grep -E -- "$PAT" | head -n1)"
  [ -n "$url" ] || { note "Kein passendes Paket im neuesten Release gefunden."; rm -rf "$tmp"; return 1; }
  name="${url##*/}"
  note "Lade $name …"
  fetch "$url" "$tmp/$name" || { note "Download fehlgeschlagen."; rm -rf "$tmp"; return 1; }
  # SHA-256 aus den Release-Daten (GitHub liefert sie je Datei), sofern vorhanden
  # (nach dem Auftrennen an { } steht „digest“ in derselben Zeile wie die Download-Adresse der Datei)
  sum="$(printf '%s' "$json" | tr '{}' '\n\n' | grep -F "/$name\"" | grep -o 'sha256:[0-9a-f]\{64\}' | head -n1 | cut -d: -f2)"
  if [ -n "$sum" ] && command -v sha256sum >/dev/null 2>&1; then
    [ "$(sha256sum "$tmp/$name" | cut -d' ' -f1)" = "$sum" ] || { note "Prüfsumme stimmt nicht – Reparatur abgebrochen."; rm -rf "$tmp"; return 1; }
  fi
  tar -xzf "$tmp/$name" -C "$tmp" || { rm -rf "$tmp"; return 1; }
  ok "$tmp/n8-client" || { note "Geladenes Paket passt nicht zu diesem Rechner – Reparatur abgebrochen."; rm -rf "$tmp"; return 1; }
  N8_DEST="$DEST" N8_BIN="$(dirname "$0")" "$tmp/n8-client/install.sh" >&2 || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
  return 0
}

ID=de.dien8schicht.n8_client
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
# Startmenü-Eintrag (GNOME, KDE, XFCE …) und Icon vorhanden? Sonst aus dem Programmordner neu einrichten.
menu_ok() {
  for d in "$DATA" /usr/local/share /usr/share; do
    if [ -f "$d/applications/$ID.desktop" ]; then
      for i in "$DATA" /usr/local/share /usr/share; do
        [ -f "$i/icons/hicolor/256x256/apps/$ID.png" ] && [ -f "$i/icons/hicolor/48x48/apps/$ID.png" ] && return 0
      done
      return 1
    fi
  done
  return 1
}
menu() {
  [ -f "$DEST/install.sh" ] || return 0
  # Paketinstallationen (deb, rpm, AUR …) nicht anfassen – dort gehört das Menü dem Paket
  [ -f "$DEST/.n8-paket" ] && return 0
  # im Client abgeschaltet (System → Updates: „Startmenü-Verknüpfung mit Icon reparieren“)
  [ "${1:-}" != "immer" ] && [ -f "$DATA/$ID/menue-aus" ] && return 0
  if command -v bash >/dev/null 2>&1; then set -- bash "$DEST/install.sh"; else set -- "$DEST/install.sh"; fi
  "$@" --integrate >/dev/null 2>&1 && note "Startmenü-Eintrag und Icon neu eingerichtet."
  return 0
}

if [ "${1:-}" = "--menue" ]; then
  shift
  menu immer
  [ $# -eq 0 ] && exit 0
fi
if [ "${1:-}" = "--reparieren" ]; then
  shift
  repair || exit 1
fi

if ! ok "$DEST" && ok "$DEST.vorher"; then
  note "Installation beschädigt oder für eine andere Prozessor-Architektur – vorherige Version wird wiederhergestellt."
  rm -rf "$DEST.defekt"
  if mv "$DEST" "$DEST.defekt" 2>/dev/null || [ ! -e "$DEST" ]; then
    mv "$DEST.vorher" "$DEST" && rm -rf "$DEST.defekt"
  fi
fi
if ! ok "$DEST"; then
  note "Programm kann auf diesem Rechner nicht starten – lade das passende Paket neu …"
  repair || { note "Reparatur fehlgeschlagen. Bitte neu installieren: https://github.com/$REPO/releases/latest"; exit 1; }
fi
menu_ok || menu
exec "$EXE" "$@"
