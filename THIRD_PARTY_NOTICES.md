# Fremde Bestandteile und Lizenzen

Der N8 Client selbst steht unter der GNU GPL v3 (siehe `LICENSE`). Er enthält bzw. nutzt:

## GSM 06.10 (libgsm) – `lib/frn/gsm610.dart`

Der Sprachcodec ist eine Portierung von libgsm 1.0 nach Dart (bit-genau, mit dem WAV49-Format von FRN). Der Hinweis der Autoren:

```
Copyright 1992, 1993, 1994 by Jutta Degener and Carsten Bormann,
Technische Universitaet Berlin

Any use of this software is permitted provided that this notice is not
removed and that neither the authors nor the Technische Universitaet Berlin
are deemed to have made any representations as to the suitability of this
software for any purpose nor are held responsible for any defects of
this software.  THERE IS ABSOLUTELY NO WARRANTY FOR THIS SOFTWARE.

As a matter of courtesy, the authors request to be informed about uses
this software has found, about bugs in this software, and about any
improvements that may be of general interest.

Berlin, 28.11.1994
Jutta Degener
Carsten Bormann

                                 oOo

Since the original terms of 15 years ago maybe do not make our
intentions completely clear given today's refined usage of the legal
terms, we append this additional permission:

      Permission to use, copy, modify, and distribute this software
      for any purpose with or without fee is hereby granted,
      provided that this notice is not removed and that neither
      the authors nor the Technische Universitaet Berlin are
      deemed to have made any representations as to the suitability
      of this software for any purpose nor are held responsible
      for any defects of this software.  THERE IS ABSOLUTELY NO
      WARRANTY FOR THIS SOFTWARE.

Berkeley/Bremen, 05.04.2009
Jutta Degener
Carsten Bormann
```

## Schriften – `assets/fonts/`

IBM Plex Sans, Inter, Barlow, Exo 2, Rajdhani, JetBrains Mono und DSEG7 (7-Segment-Schrift von keshikan, https://github.com/keshikan/DSEG), jeweils unter der **SIL Open Font License 1.1**
(Lizenztexte daneben als `*-LICENSE.txt`). Aus den Fontsource-Paketen der N8-Portale (Latin + Latin-Extended) zu TTF zusammengeführt.

## Flutter-Pakete

| Paket | Zweck | Lizenz |
|---|---|---|
| Flutter, material_ui | Oberfläche | BSD-3-Clause |
| flutter_soloud (SoLoud, miniaudio) | Audioausgabe | MIT / zlib / Public Domain |
| flutter_recorder (miniaudio) | Mikrofon | MIT |
| universal_ble | Bluetooth-PTT-Tasten | BSD-3-Clause |
| shared_preferences, path_provider, url_launcher, package_info_plus, http | Einstellungen, Dateien, Links, Version, Updates | BSD-3-Clause |
| flutter_secure_storage | FRN-Passwort im Schlüsselbund | BSD-3-Clause |
| permission_handler | Berechtigungen | MIT |
| wakelock_plus | Bildschirm anlassen | BSD-3-Clause |
| flutter_svg | Logo | MIT |
| geolocator | GPS für die APRS-Positionsmeldung | MIT |
| flutter_libserialport (mit libserialport, eingebettet in `third_party/`) | Embo Zero (T-Embed) am USB, nur Desktop | MIT / LGPL-3.0 |
| protobuf, fixnum | Flipper-RPC zum T-Embed (`lib/core/embo/proto/`, erzeugt aus den Flipper-Protobuf-Dateien) | BSD-3-Clause |

Die vollständigen Lizenztexte aller Pakete (inklusive libgsm und der Schriften) zeigt die App unter
**Einstellungen → System → Über → Lizenzen**.
