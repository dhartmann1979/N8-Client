#!/usr/bin/env bash
# Screenshots für die Doku: startet die Linux-Version im Vorführmodus (N8_DEMO=1) in einem virtuellen Bildschirm.
# Aufruf aus dem Projektordner nach `flutter build linux --release`:   tool/screenshots.sh
# Braucht: xvfb, xdotool, imagemagick
set -euo pipefail
cd "$(dirname "$0")/.."
BIN="$PWD/build/linux/x64/release/bundle/n8_client"
OUT="$PWD/docs/screenshots"
mkdir -p "$OUT"
HOME_DIR="$(mktemp -d)"

shot() { # name breite höhe [VAR=WERT ...]
  local name=$1 w=$2 h=$3; shift 3
  rm -rf "$HOME_DIR"/* "$HOME_DIR"/.[!.]* 2>/dev/null || true
  env HOME="$HOME_DIR" N8_DEMO=1 "$@" xvfb-run -a -s "-screen 0 $((w+40))x$((h+40))x24" bash -c "
    '$BIN' >/dev/null 2>&1 & P=\$!
    for i in \$(seq 1 40); do WID=\$(xdotool search --name 'N8 Client' 2>/dev/null | head -1 || true); [ -n \"\$WID\" ] && break; sleep 0.25; done
    xdotool windowsize \$WID $w $h; xdotool windowmove \$WID 0 0
    sleep ${SHOT_WAIT:-10}  # unter 10 s fehlte manchmal das Logo (SVG noch nicht gezeichnet)
    import -window \$WID '$OUT/$name.png'
    kill \$P"
  echo "  $name.png"
}

# wie shot, klickt vorher an eine Stelle (z. B. Dropdown öffnen)
shotclick() { # name breite höhe x y [VAR=WERT ...]
  local name=$1 w=$2 h=$3 cx=$4 cy=$5; shift 5
  rm -rf "$HOME_DIR"/* "$HOME_DIR"/.[!.]* 2>/dev/null || true
  env HOME="$HOME_DIR" N8_DEMO=1 "$@" xvfb-run -a -s "-screen 0 $((w+40))x$((h+40))x24" bash -c "
    '$BIN' >/dev/null 2>&1 & P=\$!
    for i in \$(seq 1 40); do WID=\$(xdotool search --name 'N8 Client' 2>/dev/null | head -1 || true); [ -n \"\$WID\" ] && break; sleep 0.25; done
    xdotool windowsize \$WID $w $h; xdotool windowmove \$WID 0 0
    sleep ${SHOT_WAIT:-10}
    xdotool windowfocus \$WID 2>/dev/null || true; xdotool mousemove --window \$WID $cx $cy; sleep 0.4; xdotool click 1; sleep 3
    import -window \$WID '$OUT/$name.png'
    kill \$P"
  echo "  $name.png"
}

shot desktop-funk        1440 900
shot desktop-station     1440 900 N8_STATION=DG9ABC
shotclick handy-station  412 892 200 435 N8_TAB=stations
shot desktop-senden      1440 900 N8_DEMO_TX=1
shotclick desktop-raum   1440 900 160 188
shotclick desktop-status 1440 900 955 437
shot desktop-qrl         1440 900 N8_STATUS=1
shot handy-qrt            412 892 N8_STATUS=2
shot desktop-verwalten   1440 900 N8_TAB=admin N8_ACCESS=OWNER
shot desktop-admin-wartet 1440 900 N8_TAB=admin N8_ACCESS=ADMIN N8_ADMIN_WAIT=DL2XYZ
shot handy-admin-wartet   412 892 N8_TAB=admin N8_ACCESS=ADMIN N8_ADMIN_WAIT=DL2XYZ
shot desktop-zugangsliste 1440 900 N8_TAB=admin N8_ACCESS=OWNER N8_ADMIN_TAB=access
shot desktop-konto       1440 900 N8_TAB=settings N8_SETTINGS=account
shot desktop-passwort    1440 900 N8_TAB=settings N8_SETTINGS=password
shot desktop-server      1440 900 N8_TAB=settings N8_SETTINGS=server
shot desktop-audio       1440 900 N8_TAB=settings N8_SETTINGS=audio
shotclick desktop-zuruecksetzen 1440 900 1318 462 N8_TAB=settings N8_SETTINGS=audio
shot desktop-mikrofon    1440 900 N8_TAB=settings N8_SETTINGS=input
shot desktop-bluetooth   1440 900 N8_TAB=settings N8_SETTINGS=ble
shot desktop-tasten      1440 900 N8_TAB=settings N8_SETTINGS=keys
shot desktop-vox         1440 900 N8_TAB=settings N8_SETTINGS=vox N8_VOX=1
shot desktop-busylight   1440 900 N8_TAB=settings N8_SETTINGS=busylight N8_DEMO_IDLE=1
SHOT_WAIT=12 shotclick desktop-busylight-farbe 1440 900 420 409 N8_TAB=settings N8_SETTINGS=busylight N8_DEMO_IDLE=1
SHOT_WAIT=12 shotclick desktop-busylight-ton   1440 900 420 575 N8_TAB=settings N8_SETTINGS=busylight N8_DEMO_IDLE=1
# 1.83.0: Android Auto (Vorschau, Stile, Einstellungen)
shot desktop-auto            1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1
shot desktop-auto-senden     1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1 N8_DEMO_TX=1
shot desktop-auto-gross      1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1 N8_CAR_CFG='{"style":"gross"}'
shot desktop-auto-karte      1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1 N8_CAR_CFG='{"style":"karte","accent":"cyan"}'
shot desktop-auto-hell       1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1 N8_CAR_CFG='{"background":"light","accent":"n8"}' N8_CAR_STATE=idle
shot desktop-auto-menue      1440 900 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1 N8_CAR_VIEW=list
shot desktop-auto-funkbild   1440 900 N8_TAB=settings N8_SETTINGS=autolook N8_CAR=1
shot desktop-auto-knoepfe    1440 900 N8_TAB=settings N8_SETTINGS=autokeys N8_CAR=1
shot handy-auto               412 892 N8_TAB=settings N8_SETTINGS=auto N8_CAR=1
shot desktop-darstellung 1440 900 N8_TAB=settings N8_SETTINGS=look
shot desktop-farben      1440 900 N8_TAB=settings N8_SETTINGS=theme
shot desktop-impressum   1440 900 N8_TAB=settings N8_SETTINGS=about N8_LEGAL=impressum
shot desktop-datenschutz 1440 900 N8_TAB=settings N8_SETTINGS=about N8_LEGAL=datenschutz
SHOT_WAIT=12 shot desktop-design      1440 900 N8_TAB=settings N8_SETTINGS=layout N8_SKIN=amber N8_BLOCKMENU=radio
SHOT_WAIT=12 shot desktop-block-menue 1440 900 N8_EDIT=1 N8_BLOCKMENU=stations
shot handy-design         412 892 N8_SKIN=field
shot handy-design-tx      412 892 N8_SKIN=nixie N8_DEMO_TX=1
shot desktop-system      1440 900 N8_TAB=settings N8_SETTINGS=perm
shot desktop-betriebsart 1440 900 N8_TAB=settings N8_SETTINGS=mode N8_MODE=gateway
shot desktop-gateway     1440 900 N8_TAB=settings N8_SETTINGS=gateway N8_MODE=gateway N8_GW_STATE=cos
shot desktop-gateway-funk 1440 900 N8_MODE=gateway N8_GW_STATE=ptt
shot handy-gateway        412 892 N8_TAB=settings N8_SETTINGS=gateway N8_MODE=gateway N8_GW=cm108
shot gateway-vox          720 1500 N8_TAB=settings N8_SETTINGS=gateway N8_MODE=gateway N8_GW=vox
shot desktop-version     1440 900 N8_TAB=settings N8_SETTINGS=update
shot desktop-update-wlan 1440 900 N8_TAB=settings N8_SETTINGS=update N8_NET=mobil
shot handy-update-wlan    412 892 N8_TAB=settings N8_SETTINGS=update N8_NET=mobil
shot desktop-update-paket 1440 900 N8_TAB=settings N8_SETTINGS=update N8_PAKET=deb:Paketdatenbank:n8-client
shot handy-update-paket   412 892 N8_TAB=settings N8_SETTINGS=update N8_PAKET=flatpak:Laufzeitumgebung:de.dien8schicht.n8_client
shot desktop-cache       1440 900 N8_TAB=settings N8_SETTINGS=cache
shot desktop-cache-crypt 1440 900 N8_TAB=settings N8_SETTINGS=cache N8_CRYPT=2
shot handy-cache          412 892 N8_TAB=settings N8_SETTINGS=cache
shot desktop-bearbeiten  1440 900 N8_EDIT=1 N8_LAYOUT=desktop:cockpit
shot desktop-leitstelle  1440 900 N8_LAYOUT=desktop:leitstelle N8_VIZ=spectrum
shot desktop-anordnung   1440 900 N8_TAB=settings N8_SETTINGS=layout
shot handy-cockpit        412 892 N8_LAYOUT=portrait:cockpit N8_VIZ=vu
shot handy-bearbeiten     412 892 N8_EDIT=1
shot handy-chatfunk       412 892 N8_LAYOUT=portrait:chat N8_SKIN=oled
shot handy-quer-chat      892 412 N8_LAYOUT=landscape:chat
shot tablet-cockpit      1024 768 N8_LAYOUT=tablet:cockpit N8_SKIN=amber
shot desktop-spektrum    1440 900 N8_VIZ=spectrum
shot handy-wasserfall     412 892 N8_VIZ=waterfall N8_SKIN=oled
shot desktop-daylight    1440 900 N8_PRESET=daylight
shot handy-funk           412 892
shot handy-senden         412 892 N8_DEMO_TX=1
shot handy-chat           412 892 N8_TAB=chat
shot handy-stationen      412 892 N8_TAB=stations
shot handy-einstellungen  412 892 N8_TAB=settings N8_SETTINGS=account
shot poc-240x320          240 320
shot poc-320x480          320 480
shot poc-quer-480x320     480 320
shot poc-senden-320x480   320 480 N8_DEMO_TX=1
# 1.38.0: erkanntes PoC-Funkgerät (Hytera PNC380) – PTT-Schaltfläche ausgeblendet, Infos nach Displaygröße
shot poc-hytera-240x320       240 320 N8_POC=1
shot poc-hytera-320x480       320 480 N8_POC=1
shot poc-hytera-senden-320x480 320 480 N8_POC=1 N8_DEMO_TX=1
shot poc-hytera-quer-480x320  480 320 N8_POC=1
shot poc-hytera-360x640       360 640 N8_POC=1
shot desktop-poc-tasten      1440 900 N8_POC=1 N8_TAB=settings N8_SETTINGS=keys
# 1.39.0: Mini-Ansicht 160×128 (ELINK YM-258), Tastenbedienung, Startbildschirm
shot mini-ym258-funk      160 128 N8_POC=YM-258 N8_BT=1 N8_GPS=2
shot mini-ym258-kanal     160 128 N8_POC=YM-258 N8_DEMO_IDLE=1 N8_MINI_CH=2
shot mini-ym258-info      160 128 N8_POC=YM-258 N8_MINI_PAGE=4
shot mini-ym258-pin      160 128 N8_POC=YM-258 N8_CPS_PIN=482915
shot mini-ym258-qrl       160 128 N8_POC=YM-258 N8_DEMO_IDLE=1 N8_STATUS=1 N8_AKKU=12
shot mini-ym258-senden    160 128 N8_POC=YM-258 N8_DEMO_TX=1 N8_GPS=1
shot mini-ym258-bereit    160 128 N8_POC=YM-258 N8_DEMO_IDLE=1
shot mini-ym258-gehoert   160 128 N8_POC=YM-258 N8_MINI_PAGE=1
shot mini-ym258-raeume    160 128 N8_POC=YM-258 N8_MINI_PAGE=2 N8_MINI_SEL=2
shot mini-ym258-stationen 160 128 N8_POC=YM-258 N8_MINI_PAGE=3
shot mini-ym258-menue     160 128 N8_POC=YM-258 N8_MINI_MENU=main
shot mini-ym258-konto     160 128 N8_POC=YM-258 N8_MINI_MENU=konto
shot mini-ym258-apps      160 128 N8_POC=YM-258 N8_MINI_MENU=apps
shot mini-ym258-aprs      160 128 N8_POC=YM-258 N8_MINI_MENU=aprs N8_APRS=aus
shot mini-ym258-aprs-menue 160 128 N8_POC=YM-258 N8_MINI_MENU=main N8_MINI_SEL=9 N8_APRS=1
# 1.82.0: Bluetooth-PTT im Mini-Menü (Hytera P50)
shot mini-ym258-btptt-menue 160 128 N8_POC=YM-258 N8_MINI_MENU=main N8_MINI_SEL=11
shot mini-ym258-btptt      160 128 N8_POC=YM-258 N8_MINI_MENU=btptt N8_MINI_SEL=0
shot mini-ym258-btptt-knopf 160 128 N8_POC=YM-258 N8_MINI_MENU=btptt N8_MINI_SEL=6
shot mini-ym258-beenden  160 128 N8_POC=YM-258 N8_MINI_MENU=main N8_MINI_SEL=14
# 1.71.0: Display-Menü (Helligkeit, Schoner-Helligkeit, Tastenlicht, Hinweis-LED)
shot mini-ym258-display-eintrag 160 128 N8_POC=YM-258 N8_MINI_MENU=main N8_MINI_SEL=11
# 1.76.0: Zeile „Display aus“ (zweite Zeile) – Vorführwert 30 s, Schoner 2 min → Hinweis „kein Schoner“
shot mini-ym258-display   160 128 N8_POC=YM-258 N8_MINI_MENU=display N8_CHARGE=1 N8_MINI_SEL=1
shot mini-ym258-display-aus 160 128 N8_POC=YM-258 N8_MINI_MENU=display N8_CHARGE=1 N8_MINI_SEL=1 N8_SCREEN_OFF=30
shot mini-ym258-display-2 160 128 N8_POC=YM-258 N8_MINI_MENU=display N8_CHARGE=1 N8_MINI_SEL=13
shot mini-ym258-module    160 128 N8_POC=YM-258 N8_MINI_WIDGETS=channel,speaker,meter,today N8_MINI_SCALE=s
shot mini-128x160         128 160
shot mini-ym258-gross     480 384 N8_POC=YM-258 N8_DEMO_IDLE=1
shot desktop-poc-ym258    1440 900 N8_POC=YM-258 N8_MINI=off N8_TAB=settings N8_SETTINGS=keys
shot handy-quer           892 412
shot handy-bt             412 892 N8_DEMO_BTPTT=1
shot handy-vu             412 892 N8_VIZ=vu
shot handy-oszi-senden    412 892 N8_VIZ=scope N8_SKIN=nixie N8_DEMO_TX=1
shot handy-bt-spektrum    412 892 N8_VIZ=spectrum N8_SKIN=amber N8_DEMO_BTPTT=1
shot handy-menue          412 892 N8_TAB=settings N8_TREE=open
shotclick handy-einstellung-seite 412 892 200 380 N8_TAB=settings N8_TREE=open
shot desktop-update      1440 900 N8_DEMO_UPDATE=laden
shot handy-update-bereit  412 892 N8_DEMO_UPDATE=bereit
shot handy-bt-audio      412 1250 N8_TAB=settings N8_SETTINGS=btaudio
shot handy-audio         412 892 N8_TAB=settings N8_SETTINGS=audio
shot handy-darstellung   412 892 N8_TAB=settings N8_SETTINGS=look
shot handy-ptt           412 892 N8_TAB=settings N8_SETTINGS=ptt
shot handy-vox           412 892 N8_TAB=settings N8_SETTINGS=vox N8_VOX=1
shot handy-quer-bt        892 412 N8_DEMO_BTPTT=1
shot tablet               1024 768
shot desktop-gross        1920 1080
shot desktop-statistik    1440 900 N8_TAB=stats
shot handy-statistik       412 892 N8_TAB=stats
shot handy-verwalten      412 892 N8_TAB=admin N8_ACCESS=OWNER
shot handy-zugangsliste  412 892 N8_TAB=admin N8_ACCESS=OWNER N8_ADMIN_TAB=access
shot desktop-admins      1440 900 N8_TAB=admin N8_ACCESS=ADMIN N8_ADMIN_TAB=admins
shot handy-admin-rollen   412 892 N8_TAB=admin N8_ACCESS=ADMIN
# 1.41.0: Gerät programmieren (N8 CPS)
shot desktop-cps-geraet      1440 900 N8_TAB=cps N8_CPS_PAGE=device
shot desktop-cps-konto       1440 900 N8_TAB=cps N8_CPS_PAGE=account
shot desktop-cps-server      1440 900 N8_TAB=cps N8_CPS_PAGE=servers
shot desktop-cps-kanaele     1440 900 N8_TAB=cps N8_CPS_PAGE=channels
shot desktop-cps-tasten      1440 900 N8_TAB=cps N8_CPS_PAGE=keys N8_CPS_KEY=1
shot desktop-cps-drehknopf   1440 900 N8_TAB=cps N8_CPS_PAGE=encoder
shot desktop-cps-anzeige     1440 900 N8_TAB=cps N8_CPS_PAGE=display
shot desktop-cps-system      1440 900 N8_TAB=cps N8_CPS_PAGE=system
shot desktop-cps-verbinden   1440 900 N8_TAB=cps N8_CPS_PAGE=device N8_CPS_DIALOG=connect
# 1.68.0: Geräte im Netz finden, Programmieren am Handy (N8_CPS_PHONE=1 = ohne USB wie unter Android/iOS)
shot handy-cps-uebersicht    412 892 N8_TAB=cps N8_CPS_PHONE=1 N8_CPS_LIST=1
shot handy-cps-verbinden     412 892 N8_TAB=cps N8_CPS_PHONE=1 N8_CPS_DIALOG=connect
shot handy-cps-kanaele       412 892 N8_TAB=cps N8_CPS_PHONE=1 N8_CPS_PAGE=channels
shot handy-cps-mini          412 892 N8_TAB=cps N8_CPS_PHONE=1 N8_CPS_PAGE=mini
shot desktop-cps-lernen      1440 900 N8_TAB=cps N8_CPS_PAGE=keys N8_CPS_DIALOG=learn
shot desktop-cps-schreiben   1440 900 N8_TAB=cps N8_CPS_PAGE=channels N8_CPS_DIALOG=write
shot desktop-cps-profile     1440 900 N8_TAB=cps N8_CPS_PAGE=device N8_CPS_DIALOG=profiles
shot desktop-cps-uebernehmen 1440 900 N8_TAB=cps N8_CPS_PAGE=account N8_CPS_DIALOG=takeover
# 1.44.0: Status-LED des Geräts
shot desktop-status-led     1440 900 N8_TAB=settings N8_SETTINGS=devled N8_POC=YM-258 N8_MINI=off
shot handy-status-led        412 892 N8_TAB=settings N8_SETTINGS=devled N8_POC=1 N8_LED=rx
shot desktop-status-led-hinweise 1440 1900 N8_TAB=settings N8_SETTINGS=devled N8_POC=YM-258 N8_MINI=off N8_LED_HINTS=1
shot desktop-cps-led        1440 900 N8_TAB=cps N8_CPS_PAGE=led N8_CPS_LEDSCAN=1
# 1.46.0: Gerät einrichten (Zello ersetzen) und Fernwartung
shot desktop-cps-einrichten   1440 900 N8_TAB=cps N8_CPS_PAGE=setup
shot desktop-cps-eingerichtet 1440 900 N8_TAB=cps N8_CPS_PAGE=setup N8_SETUP_DONE=1
shot desktop-cps-fernwartung  1440 900 N8_TAB=cps N8_CPS_PAGE=remote N8_REMOTE_LIVE=1 N8_REMOTE_IMG="$PWD/docs/screenshots/mini-ym258-funk.png"
# 1.49.0: Berechtigungs-Check in der Fernwartung (vor/nach dem Korrigieren)
shot desktop-cps-rechte        1440 900 N8_TAB=cps N8_CPS_PAGE=remote N8_PERMS=1 N8_REMOTE_IMG="$PWD/docs/screenshots/mini-ym258-funk.png"
shot desktop-cps-rechte-ok     1440 900 N8_TAB=cps N8_CPS_PAGE=remote N8_PERMS=fixed N8_REMOTE_LIVE=1 N8_REMOTE_IMG="$PWD/docs/screenshots/mini-ym258-funk.png"
shot handy-poc-ptt-lang 412 2400 N8_POC=1 N8_TAB=settings N8_SETTINGS=keys
convert "$OUT/handy-poc-ptt-lang.png" -crop 412x760+0+1090 +repage "$OUT/handy-poc-ptt-hintergrund.png"
# 1.45.0: echte Displayauflösung (240×320 px mit Dichte 1,5 = 160×213 Punkte)
shot poc-dichte-ohne-160x213  160 213
shot poc-dichte-mit-160x213   160 213 N8_DISPLAY=240x320@240
shot desktop-display-erkannt 1440 900 N8_DISPLAY=240x320@240 N8_POC=1 N8_TAB=settings N8_SETTINGS=display
rm -rf "$HOME_DIR"
# 1.47.0: Alle Einstellungen und Mini-Ansicht in der CPS
shot desktop-cps-alle-darstellung 1440 900 N8_TAB=cps N8_CPS_PAGE=s_look
shot desktop-cps-alle-audio       1440 900 N8_TAB=cps N8_CPS_PAGE=s_audio
shot desktop-cps-mini             1440 900 N8_TAB=cps N8_CPS_PAGE=mini
shot desktop-cps-mini-tx          1440 900 N8_TAB=cps N8_CPS_PAGE=mini N8_CPS_MINI=tx
