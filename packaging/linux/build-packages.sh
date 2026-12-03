#!/usr/bin/env bash
# N8 Client – Linux-Pakete bauen: DEB (Debian, Ubuntu, Mint), RPM (Fedora, openSUSE), Arch (pacman) und PKGBUILD.
#   packaging/linux/build-packages.sh <bundle-ordner> <version> <ziel-ordner> [amd64|arm64]
# Braucht nfpm (https://nfpm.goreleaser.com). Ohne Architektur gilt die des Rechners (uname -m).
# Das PKGBUILD für beide Architekturen schreibt packaging/arch/pkgbuild.sh (im Release-Job).
set -euo pipefail
cd "$(dirname "$0")/../.."
BUNDLE="$(realpath "${1:?Bundle-Ordner fehlt}")"; V="${2:?Version fehlt}"; OUT="${3:?Ziel-Ordner fehlt}"
ARCH="${4:-$(case "$(uname -m)" in aarch64|arm64) echo arm64;; *) echo amd64;; esac)}"
case "$ARCH" in amd64|arm64) ;; *) echo "Architektur $ARCH nicht unterstützt (amd64, arm64)" >&2; exit 1;; esac
mkdir -p "$OUT"; OUT="$(realpath "$OUT")"
command -v nfpm >/dev/null || { echo "nfpm fehlt – siehe https://nfpm.goreleaser.com/install/" >&2; exit 1; }
test -x "$BUNDLE/n8_client" || { echo "$BUNDLE/n8_client fehlt" >&2; exit 1; }
# Rechte im Bundle festziehen, bevor sie ins Paket wandern
find "$BUNDLE" -type d -exec chmod 755 {} +
find "$BUNDLE" -type f -exec chmod 644 {} +
chmod 755 "$BUNDLE/n8_client"; find "$BUNDLE/lib" -name '*.so*' -exec chmod 755 {} + 2>/dev/null || true
export N8_BUNDLE="$BUNDLE" N8_VERSION="$V" N8_ARCH="$ARCH"
# nfpm setzt Umgebungsvariablen nicht in jedem Feld ein – daher die Vorlage vorher ausfüllen
CFG="$(mktemp --suffix=.yaml)"; trap 'rm -f "$CFG"' EXIT
sed -e "s#\${N8_BUNDLE}#$BUNDLE#g" -e "s#\${N8_VERSION}#$V#g" -e "s#\${N8_ARCH}#$ARCH#g" packaging/nfpm.yaml > "$CFG"
for p in deb rpm archlinux; do
  nfpm package -f "$CFG" -p "$p" -t "$OUT/"
done
ls -l "$OUT"
