#!/usr/bin/env bash
# Bilder der Anleitung (gelbe, nummerierte Rahmen) aus den Screenshots erzeugen – nach tool/screenshots.sh ausführen.
set -euo pipefail
cd "$(dirname "$0")/../docs"
B=anleitung/de/bilder; S=screenshots; mkdir -p "$B"
ann() { local in=$1 out=$2; shift 2; local args=()
  for r in "$@"; do IFS=, read -r x1 y1 x2 y2 lab <<< "$r"
    args+=(-stroke '#ffd60a' -strokewidth 4 -fill none -draw "roundrectangle $x1,$y1 $x2,$y2 12,12"
           -stroke none -fill '#ffd60a' -draw "circle $((x1-2)),$((y1-2)) $((x1+20)),$((y1-2))"
           -fill '#0c1230' -font DejaVu-Sans-Bold -pointsize 24 -annotate +$((x1-10))+$((y1+7)) "$lab"); done
  convert "$in" "${args[@]}" -quality 82 "$out"; }
ann $S/desktop-konto.png $B/01-konto.webp "48,165,262,210,1" "295,265,1410,560,2" "295,560,640,600,3"
ann $S/desktop-passwort.png $B/02-passwort.webp "24,130,262,330,1" "290,250,1415,640,2"
ann $S/desktop-funk.png $B/03-verbinden.webp "1290,25,1415,70,1" "40,85,800,105,2"
ann $S/desktop-server.png $B/04-server.webp "24,130,262,420,1" "290,190,1415,800,2"
ann $S/desktop-funk.png $B/05-funk.webp "24,160,300,860,1" "330,405,1015,880,2" "1045,826,1420,872,3"
convert $S/desktop-raum.png -crop 760x520+0+70 +repage -quality 82 $B/05b-raum.webp
convert $S/desktop-status.png -crop 760x440+560+380 +repage -quality 82 $B/05c-status.webp
ann $S/desktop-audio.png $B/06-audio.webp "24,130,262,500,1" "290,190,1415,860,2"
ann $S/desktop-tasten.png $B/07-tasten.webp "24,130,262,560,1" "290,190,1415,500,2"
ann $S/desktop-bluetooth.png $B/08-bluetooth.webp "24,130,262,560,1" "290,190,1415,620,2"
ann $S/desktop-verwalten.png $B/09-verwalten.webp "395,25,525,70,1" "20,180,1415,520,2"
ann $S/desktop-system.png $B/10-system.webp "24,130,262,730,1" "290,190,1415,560,2"
convert $S/desktop-funk.png -crop 700x285+320+110 +repage /tmp/n8-radio.png
ann /tmp/n8-radio.png $B/11-funkgeraet.webp "462,18,688,46,1" "24,52,440,180,2" "460,52,688,232,3" "24,183,440,207,4" "24,209,440,232,5" "24,240,640,268,6"
ann $S/desktop-statistik.png $B/14-statistik.webp "30,128,1415,192,1" "30,230,1415,465,2" "30,490,1415,724,3" "30,750,1415,895,4"
ann $S/desktop-design.png $B/15-design.webp "24,130,262,400,1" "290,175,1240,480,2" "290,495,1415,765,3" "290,780,1415,880,4"
cp $S/anzeigen.png $B/15-anzeigen.png
ann $S/desktop-cache.png $B/16-cache.webp "24,130,262,540,1" "295,255,1260,325,2" "295,355,1410,680,3" "295,690,1215,760,4"
cp $S/designs.png $B/15-designs.png
ann $S/desktop-bearbeiten.png $B/17-bearbeiten.webp "1262,28,1300,66,1" "18,122,1424,174,2" "372,186,1068,468,3" "1030,430,1068,468,4"
ann $S/desktop-anordnung.png $B/17-anordnung.webp "24,130,262,560,1" "302,280,990,320,2" "302,355,1300,540,3"
montage $S/handy-bearbeiten.png $S/handy-cockpit.png $S/handy-chatfunk.png -tile 3x1 -geometry 300x+8+0 -background none $B/17-handy.webp
convert $S/handy-bt-audio.png -crop 412x470+0+596 +repage -quality 82 $B/12-bt-audio.webp
convert $S/desktop-update.png -crop 860x100+290+112 +repage -quality 85 $B/10-update.webp
montage $S/poc-240x320.png $S/poc-320x480.png $S/poc-senden-320x480.png $S/poc-quer-480x320.png -tile 4x1 -geometry +8+0 -background none $B/12-poc.webp
convert $S/tablet.png -resize 70% -quality 82 $B/13-tablet.webp
for f in handy-funk handy-chat handy-stationen handy-statistik handy-quer handy-bt handy-quer-bt handy-vu handy-oszi-senden handy-bt-spektrum handy-menue handy-einstellung-seite handy-update-bereit; do convert $S/$f.png -quality 82 $B/$f.webp; done
echo "Anleitungsbilder erzeugt."
