#!/usr/bin/env bash
# Vorschaubilder der Funkgerät-Designs (assets/skins/<id>.webp) aus dem Vorführmodus erzeugen.
# Nach jeder Änderung an einem Design ausführen (braucht den Linux-Build, xvfb, xdotool, ImageMagick).
set -euo pipefail
cd "$(dirname "$0")/.."
BIN="$PWD/build/linux/x64/release/bundle/n8_client"
OUT=$(mktemp -d); HOME_DIR=$(mktemp -d)
mkdir -p assets/skins
eval "$(sed -n '/^shot()/,/^}/p' tool/screenshots.sh)"
SKINS=$(grep -o "id: '[a-z0-9]*'" lib/theme/radio_skins.dart | sed "s/id: '//; s/'//")
for k in $SKINS; do
  shot "$k" 1440 900 N8_SKIN="$k" >/dev/null
  # Ausschnitt: Funkgerät in der Mitte der Desktop-Ansicht, verkleinert auf 480 px Breite
  convert "$OUT/$k.png" -crop 700x290+320+105 +repage -resize 480x -quality 80 "assets/skins/$k.webp"
  echo "  assets/skins/$k.webp"
done
# Vorschaubilder der Anzeigen „Pegel live“ (assets/viz/<id>.webp): Ausschnitt des Pegel-Displays im Standard-Design
mkdir -p assets/viz
for v in $(grep -o "VizStyle('[a-z]*'" lib/ui/widgets/viz.dart | sed "s/VizStyle('//; s/'//"); do
  shot "viz-$v" 1440 900 N8_VIZ="$v" >/dev/null
  convert "$OUT/viz-$v.png" -crop 240x180+773+157 +repage -resize 240x -quality 82 "assets/viz/$v.webp"
  echo "  assets/viz/$v.webp"
done

# Übersichtstafel der Anzeigen (docs/screenshots/anzeigen.png)
montage assets/viz/wave.webp assets/viz/spectrum.webp assets/viz/waterfall.webp assets/viz/vu.webp assets/viz/scope.webp \
  -tile 5x1 -geometry +6+6 -background '#0a0f24' docs/screenshots/anzeigen.png

# Übersichtstafel aller Designs für README und Anleitung
args=()
for k in $SKINS; do
  name=$(grep -A1 "id: '$k'" lib/theme/radio_skins.dart | sed -n "2s/.*name: '\(.*\)',/\1/p")
  args+=(-label "$name" "assets/skins/$k.webp")
done
montage "${args[@]}" -tile 2x -geometry +10+10 -background '#0b1224' -fill '#e8eef6' -font DejaVu-Sans-Bold -pointsize 16 docs/screenshots/designs.png
echo "  docs/screenshots/designs.png"
chmod -R a+rX assets/skins assets/viz
rm -rf "$OUT" "$HOME_DIR"
