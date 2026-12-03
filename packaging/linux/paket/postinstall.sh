#!/bin/sh
# N8 Client – nach Installation/Update aus dem Paket: Menü- und Icon-Caches auffrischen, udev-Regel laden.
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications 2>/dev/null || true
if command -v udevadm >/dev/null 2>&1; then
  udevadm control --reload-rules 2>/dev/null || true
  udevadm trigger --subsystem-match=hidraw 2>/dev/null || true
fi
# Rechte prüfen (wie alle N8-Installer): Programm und Bibliotheken lesbar/ausführbar
chmod 755 /opt/n8-client/n8_client 2>/dev/null || true
find /opt/n8-client/lib -name '*.so*' -exec chmod 755 {} + 2>/dev/null || true
echo "N8 Client installiert – Start über das Menü oder mit: n8-client"
echo "Gateway-Betrieb (COM-Port): sudo usermod -aG dialout \$USER  (Arch: uucp), danach neu anmelden."
exit 0
