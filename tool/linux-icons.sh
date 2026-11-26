#!/usr/bin/env bash
# Linux-Icon-Set (freedesktop „hicolor“) für GNOME, KDE Plasma, XFCE & Co. aus dem SVG-Logo erzeugen.
#   – PNG in allen gängigen Größen, skalierbares SVG (Text in Pfade umgewandelt, unabhängig von installierten Schriften)
#   – symbolisches Icon (einfarbig) für GNOME-Oberleiste, Benachrichtigungen und KDE-Systemabschnitt
# Ergebnis: packaging/linux/icons/hicolor/… – wird mit ins Linux-Paket gelegt und von install.sh installiert.
set -euo pipefail
cd "$(dirname "$0")/.."
ID=de.dien8schicht.n8_client
SRC=assets/brand/n8-client-icon.svg
OUT=packaging/linux/icons/hicolor
rm -rf "$OUT"
for s in 16 22 24 32 48 64 96 128 192 256 512; do
  mkdir -p "$OUT/${s}x${s}/apps"
  rsvg-convert -w $s -h $s "$SRC" -o "$OUT/${s}x${s}/apps/$ID.png"
done
for s in 16 22 24 32 48 64 128 256; do         # HiDPI-Varianten (@2)
  mkdir -p "$OUT/${s}x${s}@2/apps"
  cp "$OUT/$((s*2))x$((s*2))/apps/$ID.png" "$OUT/${s}x${s}@2/apps/$ID.png" 2>/dev/null \
    || rsvg-convert -w $((s*2)) -h $((s*2)) "$SRC" -o "$OUT/${s}x${s}@2/apps/$ID.png"
done
mkdir -p "$OUT/scalable/apps" "$OUT/symbolic/apps"
rsvg-convert -f svg "$SRC" -o "$OUT/scalable/apps/$ID.svg"
cp packaging/linux/symbolic.svg "$OUT/symbolic/apps/$ID-symbolic.svg"
command -v optipng >/dev/null && optipng -quiet -o2 $(find "$OUT" -name '*.png') || true
echo "Linux-Icons erzeugt: $(find "$OUT" -type f | wc -l) Dateien"
