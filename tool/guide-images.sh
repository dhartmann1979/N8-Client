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
ann $S/desktop-konto.png $B/01-konto.webp "28,138,262,176,1" "305,190,1410,670,2" "315,618,472,658,3"
ann $S/desktop-passwort.png $B/02-passwort.webp "28,138,262,176,1" "305,360,1410,780,2"
ann $S/desktop-funk.png $B/03-verbinden.webp "1290,25,1415,70,1" "40,85,800,105,2"
ann $S/desktop-server.png $B/04-server.webp "28,138,262,176,1" "305,160,1410,770,2"
ann $S/desktop-funk.png $B/05-funk.webp "24,160,300,860,1" "330,405,1015,880,2" "1045,826,1420,872,3"
convert $S/desktop-raum.png -crop 760x520+0+70 +repage -quality 82 $B/05b-raum.webp
convert $S/desktop-status.png -crop 760x440+560+380 +repage -quality 82 $B/05c-status.webp
convert $S/desktop-station.png -crop 460x490+490+205 +repage -quality 82 $B/05d-station.webp
convert $S/desktop-server.png -crop 1100x160+305+712 +repage -quality 82 $B/04c-n8-kennung.webp
ann $S/desktop-audio.png $B/06-audio.webp "28,218,262,258,1" "305,195,1410,425,2" "305,440,1410,860,3"
convert $S/desktop-mikrofon.png -quality 82 $B/06b-mikrofon.webp
ann $S/desktop-busylight.png $B/20-busylight.webp "28,259,262,299,1" "315,201,760,236,2" "315,248,1395,342,3" "315,378,1395,502,4" "315,538,1395,662,5"
convert $S/desktop-busylight-farbe.png -crop 440x400+500+250 +repage -quality 82 $B/20b-busylight-farbe.webp
convert $S/desktop-busylight-ton.png -crop 460x450+490+225 +repage -quality 82 $B/20c-busylight-ton.webp
ann $S/desktop-auto.png $B/21-auto.webp "28,338,256,378,1" "318,250,1052,286,2" "509,357,838,686,3" "864,555,1295,622,4"
ann $S/desktop-auto-funkbild.png $B/21b-auto-funkbild.webp "315,238,812,456,1" "315,495,985,532,2" "315,570,567,608,3" "315,645,1292,720,4"
ann $S/desktop-auto-knoepfe.png $B/21c-auto-knoepfe.webp "315,245,842,507,1" "862,245,1390,495,2"
for v in senden gross karte hell menue; do convert $S/desktop-auto-$v.png -crop 905x410+400+298 +repage -quality 82 $B/21-auto-$v.webp; done
ann $S/desktop-tasten.png $B/07-tasten.webp "28,259,262,299,1" "305,378,1410,860,2"
ann $S/desktop-bluetooth.png $B/08-bluetooth.webp "28,259,262,299,1" "305,160,1410,736,2"
ann $S/desktop-verwalten.png $B/09-verwalten.webp "395,25,525,70,1" "20,180,1415,520,2"
ann $S/desktop-zugangsliste.png $B/09b-zugangsliste.webp "405,125,525,158,1" "30,248,785,280,2" "30,312,865,356,3" "220,370,552,446,4"
ann $S/desktop-system.png $B/10-system.webp "24,130,262,730,1" "290,190,1415,560,2"
ann $S/desktop-version.png $B/10-version.webp "305,240,1410,412,1" "305,578,1290,620,2" "305,518,1400,570,3"
ann $S/desktop-update-wlan.png $B/10-update-wlan.webp "500,184,1010,218,1" "1012,184,1208,218,2" "305,518,1400,570,3" "442,628,622,668,4"
convert $S/desktop-funk.png -crop 700x285+320+110 +repage /tmp/n8-radio.png
ann /tmp/n8-radio.png $B/11-funkgeraet.webp "462,18,688,46,1" "24,52,440,180,2" "460,52,688,232,3" "24,183,440,207,4" "24,209,440,232,5" "24,240,640,268,6"
ann $S/desktop-statistik.png $B/14-statistik.webp "30,128,1415,192,1" "30,230,1415,465,2" "30,490,1415,724,3" "30,750,1415,895,4"
ann $S/desktop-darstellung.png $B/15-stil.webp "28,341,262,381,1" "305,200,1410,716,2" "305,724,1410,860,3"
ann $S/desktop-design.png $B/15-design.webp "560,30,880,72,1" "385,112,1060,375,2" "385,382,960,520,3" "385,532,1060,765,4"
cp $S/anzeigen.png $B/15-anzeigen.png
ann $S/desktop-cache.png $B/16-cache.webp "24,130,262,540,1" "295,255,1260,325,2" "295,352,1410,770,3" "295,780,1410,860,4"
cp $S/designs.png $B/15-designs.png
ann $S/desktop-bearbeiten.png $B/17-bearbeiten.webp "1262,28,1300,66,1" "18,122,1424,174,2" "372,186,1068,468,3" "1030,430,1068,468,4"
ann $S/desktop-anordnung.png $B/17-anordnung.webp "28,341,262,381,1" "318,214,690,250,2" "556,262,1168,606,3"
ann $S/desktop-betriebsart.png $B/18-betriebsart.webp "28,177,262,217,1" "305,185,1410,320,2"
ann $S/desktop-gateway.png $B/18-gateway.webp "28,300,262,340,1" "305,185,1410,425,2" "305,438,1410,880,3"
montage $S/handy-bearbeiten.png $S/handy-cockpit.png $S/handy-chatfunk.png -tile 3x1 -geometry 300x+8+0 -background none $B/17-handy.webp
convert $S/handy-bt-audio.png -crop 412x470+0+596 +repage -quality 82 $B/12-bt-audio.webp
convert $S/desktop-update.png -crop 860x100+290+112 +repage -quality 85 $B/10-update.webp
ann $S/desktop-update-paket.png $B/10-update-paket.webp "500,186,1062,216,1" "305,462,700,500,2" "305,566,1402,662,3"
montage $S/poc-240x320.png $S/poc-320x480.png $S/poc-senden-320x480.png $S/poc-quer-480x320.png -tile 4x1 -geometry +8+0 -background none $B/12-poc.webp
montage $S/poc-hytera-240x320.png $S/poc-hytera-320x480.png $S/poc-hytera-senden-320x480.png $S/poc-hytera-360x640.png $S/poc-hytera-quer-480x320.png -tile 5x1 -geometry +8+0 -background none $B/12b-poc-hytera.webp
ann $S/desktop-poc-tasten.png $B/07b-poc-tasten.webp "315,415,1390,475,1" "315,482,1390,612,2" "315,778,850,864,3"
# 1.39.0: Mini-Ansicht 160×128 – doppelt so groß, scharfe Pixel
montage $S/mini-ym258-funk.png $S/mini-ym258-senden.png $S/mini-ym258-bereit.png $S/mini-ym258-gehoert.png -filter point -tile 4x1 -geometry 320x256+8+0 -background none $B/13b-mini-ym258.webp
montage $S/mini-ym258-raeume.png $S/mini-ym258-stationen.png $S/mini-ym258-menue.png $S/mini-ym258-konto.png -filter point -tile 4x1 -geometry 320x256+8+0 -background none $B/13c-mini-ym258-menue.webp
montage $S/mini-ym258-beenden.png -filter point -geometry 480x384+0+0 -background none $B/13i-beenden.webp
montage $S/mini-ym258-kanal.png $S/mini-ym258-info.png $S/mini-ym258-qrl.png $S/mini-ym258-apps.png -filter point -tile 4x1 -geometry 320x256+8+0 -background none $B/13d-mini-ym258-kanal.webp
# Display-Erklärung (1.48.0, N8-GD-88-Stil): Empfang dreifach vergrößert, Nummern ①–⑱ wie in der Anleitung (Kapitel 13.1); ④ = WLAN, Mobilfunk, Akku, Uhr (1.59.0); ②/③ = FRN-/QRV-Kästchen im Funkdisplay (1.63.0)
convert $S/mini-ym258-funk.png -filter point -resize 300% -bordercolor '#1a1f33' -border 50 \
  -font DejaVu-Sans-Bold -pointsize 17 -stroke none -fill '#ffd60a' -draw "circle 82,25 95,25" -fill '#0c1230' -annotate +77+32 "1" -pointsize 14 -fill '#ffd60a' -draw "circle 86,241 96,241" -fill '#0c1230' -annotate +82+246 "2" -fill '#ffd60a' -draw "circle 144,241 154,241" -fill '#0c1230' -annotate +140+246 "3" -pointsize 17 -fill '#ffd60a' -draw "circle 400,25 413,25" -fill '#0c1230' -annotate +395+32 "4" -fill '#ffd60a' -draw "circle 25,113 38,113" -fill '#0c1230' -annotate +20+120 "5" -fill '#ffd60a' -draw "circle 25,148 38,148" -fill '#0c1230' -annotate +20+155 "6" -fill '#ffd60a' -draw "circle 25,190 38,190" -fill '#0c1230' -annotate +20+197 "7" -fill '#ffd60a' -draw "circle 25,218 38,218" -fill '#0c1230' -annotate +20+225 "8" -fill '#ffd60a' -draw "circle 25,260 38,260" -fill '#0c1230' -annotate +20+267 "9" -fill '#ffd60a' -draw "circle 25,287 38,287" -fill '#0c1230' -annotate +15+294 "10" -fill '#ffd60a' -draw "circle 25,345 38,345" -fill '#0c1230' -annotate +15+352 "11" -fill '#ffd60a' -draw "circle 25,375 38,375" -fill '#0c1230' -annotate +15+382 "12" -fill '#ffd60a' -draw "circle 555,113 568,113" -fill '#0c1230' -annotate +545+120 "13" -fill '#ffd60a' -draw "circle 555,260 568,260" -fill '#0c1230' -annotate +545+267 "14" -fill '#ffd60a' -draw "circle 555,345 568,345" -fill '#0c1230' -annotate +545+352 "15" -fill '#ffd60a' -draw "circle 98,459 111,459" -fill '#0c1230' -annotate +88+466 "16" -fill '#ffd60a' -draw "circle 285,459 298,459" -fill '#0c1230' -annotate +275+466 "17" -fill '#ffd60a' -draw "circle 468,459 481,459" -fill '#0c1230' -annotate +458+466 "18" \
  -quality 88 $B/13e-mini-display.webp
montage $S/mini-ym258-display-eintrag.png $S/mini-ym258-display.png $S/mini-ym258-display-aus.png $S/mini-ym258-display-2.png -filter point -tile 4x1 -geometry 320x256+8+0 -background none $B/13l-mini-display.webp
montage $S/mini-ym258-aprs-menue.png $S/mini-ym258-aprs.png -filter point -tile 2x1 -geometry 320x256+8+0 -background none $B/13k-mini-aprs.webp
# 1.82.0: Bluetooth-PTT im Mini-Menü
montage $S/mini-ym258-btptt-menue.png $S/mini-ym258-btptt.png $S/mini-ym258-btptt-knopf.png -filter point -tile 3x1 -geometry 320x256+8+0 -background none $B/13n-mini-btptt.webp
montage $S/mini-ym258-kanal.png $S/mini-ym258-qrl.png $S/mini-ym258-module.png $S/mini-ym258-info.png -filter point -tile 4x1 -geometry 320x256+8+0 -background none $B/13i-mini-gd88.webp
convert $S/tablet.png -resize 70% -quality 82 $B/13-tablet.webp
for f in handy-funk handy-chat handy-stationen handy-statistik handy-quer handy-bt handy-quer-bt handy-vu handy-oszi-senden handy-bt-spektrum handy-menue handy-einstellung-seite handy-update-bereit handy-update-paket handy-update-wlan handy-audio handy-darstellung handy-ptt handy-gateway; do convert $S/$f.png -quality 82 $B/$f.webp; done
# 1.41.0: Gerät programmieren (N8 CPS)
ann $S/desktop-cps-geraet.png $B/19a-cps.webp "880,28,1045,66,1" "18,122,1072,152,2" "18,162,264,856,3" "280,162,1422,856,4" "12,866,1430,888,5"
ann $S/desktop-cps-verbinden.png $B/19b-cps-verbinden.webp "443,214,997,334,1" "443,338,557,370,2" "443,380,997,622,3" "443,632,997,712,4"
# 1.68.0: Programmieren am Handy – Übersicht, Geräte im Netz, Kanäle
convert $S/handy-cps-uebersicht.png $S/handy-cps-verbinden.png $S/handy-cps-kanaele.png +append -resize 75% -quality 82 $B/19t-cps-handy.webp
ann $S/desktop-cps-konto.png $B/19c-cps-konto.webp "1120,182,1405,215,1" "300,240,1405,640,2"
ann $S/desktop-cps-kanaele.png $B/19d-cps-kanaele.webp "300,284,1400,528,1" "1165,284,1225,528,2" "1245,284,1295,528,3" "300,540,820,572,4"
ann $S/desktop-cps-tasten.png $B/19e-cps-tasten.webp "300,245,580,690,1" "598,280,1400,570,2" "598,600,1400,790,3" "612,794,795,826,4"
ann $S/desktop-cps-drehknopf.png $B/19f-cps-drehknopf.webp "300,240,1405,330,1" "300,360,820,440,2" "300,450,1405,520,3"
ann $S/desktop-cps-schreiben.png $B/19g-cps-schreiben.webp "440,350,1000,530,1" "912,590,1000,624,2"
convert $S/desktop-cps-profile.png -crop 640x520+400+190 +repage -quality 82 $B/19h-cps-profile.webp
convert $S/desktop-cps-uebernehmen.png -crop 640x420+400+240 +repage -quality 82 $B/19i-cps-uebernehmen.webp
convert $S/desktop-cps-lernen.png -crop 640x520+400+190 +repage -quality 82 $B/19j-cps-lernen.webp
# 1.44.0: Status-LED
ann $S/desktop-status-led.png $B/13f-status-led.webp "316,194,852,224,1" "318,238,1388,332,2" "318,388,1388,778,3" "318,790,1388,856,4"
ann $S/desktop-cps-led.png $B/19k-cps-led.webp "53,576,255,612,1" "301,416,817,840,2" "850,288,1385,510,3" "1044,592,1278,620,4" "850,632,1385,742,5"
# 1.46.0: Zello ersetzen – PTT im Hintergrund, Gerät einrichten, Fernwartung
ann $S/handy-poc-ptt-hintergrund.png $B/13h-ptt-hintergrund.webp "40,298,246,368,1" "40,512,218,542,2" "40,546,380,716,3"
ann $S/desktop-cps-einrichten.png $B/19l-cps-einrichten.webp "304,248,1398,320,1" "304,338,842,592,2" "860,338,1398,592,3" "304,608,1398,840,4"
convert $S/desktop-cps-eingerichtet.png -crop 1130x520+290+330 +repage -quality 82 $B/19m-cps-eingerichtet.webp
ann $S/desktop-cps-fernwartung.png $B/19n-cps-fernwartung.webp "318,370,520,404,1" "314,420,1074,828,2" "1104,355,1398,502,3" "1104,518,1398,840,4"
# 1.49.0: Berechtigungs-Check
convert $S/desktop-status-led-hinweise.png -crop 1100x255+300+990 +repage /tmp/n8-led-hinweise.png
ann /tmp/n8-led-hinweise.png $B/13g-led-hinweise.webp "26,150,1092,198,1" "28,201,184,234,2"
convert $S/desktop-cps-rechte.png -crop 312x400+1094+350 +repage -quality 82 $B/19r-cps-rechte.webp
convert $S/desktop-cps-rechte-ok.png -crop 312x400+1094+328 +repage -quality 82 $B/19s-cps-rechte-ok.webp
echo "Anleitungsbilder erzeugt."
# 1.45.0: Displayauflösung aus dem System
convert $S/desktop-display-erkannt.png -crop 1130x460+290+280 +repage /tmp/n8-display-crop.png
ann /tmp/n8-display-crop.png $B/13f-display.webp "16,178,1112,242,1" "16,256,1112,322,2" "16,358,1112,424,3"
montage -label 'nach Dichte: Mini-Ansicht (falsch)' $S/poc-dichte-ohne-160x213.png -label 'nach Pixeln: PoC-Ansicht' $S/poc-dichte-mit-160x213.png \
  -tile 2x1 -geometry +16+8 -background '#0c1230' -fill '#e8ecff' -font DejaVu-Sans -pointsize 11 -quality 82 $B/13g-display-dichte.webp
# 1.47.0: Alle Einstellungen und Mini-Ansicht in der CPS
ann $S/desktop-cps-alle-darstellung.png $B/19o-cps-alle.webp "18,376,264,650,1" "1296,176,1414,214,2" "316,276,836,354,3"
ann $S/desktop-cps-mini.png $B/19p-cps-mini.webp "304,244,600,592,1" "616,244,1048,824,2" "1060,236,1424,600,3"
convert $S/desktop-cps-mini-tx.png -crop 400x420+1040+230 +repage -quality 82 $B/19q-cps-mini-senden.webp
convert $S/mini-ym258-pin.png -filter point -resize 200% -quality 90 $B/19u-mini-pin.webp
