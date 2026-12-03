#!/usr/bin/env bash
# N8 Client – Linux-Pakete bauen: DEB (Debian, Ubuntu, Mint), RPM (Fedora, openSUSE), Arch (pacman) und PKGBUILD.
#   packaging/linux/build-packages.sh <bundle-ordner> <version> <ziel-ordner>
# Braucht nfpm (https://nfpm.goreleaser.com). Liegt im Ziel-Ordner schon N8-Client-<version>-linux-x64.tar.gz,
# wird dazu ein fertiges PKGBUILD (n8-client-bin) mit Prüfsumme geschrieben.
set -euo pipefail
cd "$(dirname "$0")/../.."
BUNDLE="$(realpath "${1:?Bundle-Ordner fehlt}")"; V="${2:?Version fehlt}"; OUT="${3:?Ziel-Ordner fehlt}"
mkdir -p "$OUT"; OUT="$(realpath "$OUT")"
command -v nfpm >/dev/null || { echo "nfpm fehlt – siehe https://nfpm.goreleaser.com/install/" >&2; exit 1; }
test -x "$BUNDLE/n8_client" || { echo "$BUNDLE/n8_client fehlt" >&2; exit 1; }
# Rechte im Bundle festziehen, bevor sie ins Paket wandern
find "$BUNDLE" -type d -exec chmod 755 {} +
find "$BUNDLE" -type f -exec chmod 644 {} +
chmod 755 "$BUNDLE/n8_client"; find "$BUNDLE/lib" -name '*.so*' -exec chmod 755 {} + 2>/dev/null || true
export N8_BUNDLE="$BUNDLE" N8_VERSION="$V"
# nfpm setzt Umgebungsvariablen nicht in jedem Feld ein – daher die Vorlage vorher ausfüllen
CFG="$(mktemp --suffix=.yaml)"; trap 'rm -f "$CFG"' EXIT
sed -e "s#\${N8_BUNDLE}#$BUNDLE#g" -e "s#\${N8_VERSION}#$V#g" packaging/nfpm.yaml > "$CFG"
for p in deb rpm archlinux; do
  nfpm package -f "$CFG" -p "$p" -t "$OUT/"
done
TGZ="$OUT/N8-Client-$V-linux-x64.tar.gz"
if [ -f "$TGZ" ]; then
  SHA=$(sha256sum "$TGZ" | cut -d' ' -f1)
  sed -e "s/@VERSION@/$V/" -e "s/@SHA256@/$SHA/" packaging/arch/PKGBUILD.in > "$OUT/PKGBUILD"
fi
ls -l "$OUT"
