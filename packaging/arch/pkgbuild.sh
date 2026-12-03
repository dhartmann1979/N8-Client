#!/usr/bin/env bash
# N8 Client – PKGBUILD (n8-client-bin) für x86_64 und aarch64 aus den beiden Linux-tar.gz schreiben.
#   packaging/arch/pkgbuild.sh <version> <linux-x64.tar.gz> <linux-arm64.tar.gz> <ziel-datei>
set -euo pipefail
cd "$(dirname "$0")/../.."
V="${1:?Version fehlt}"; X64="${2:?x64-tar.gz fehlt}"; ARM="${3:?arm64-tar.gz fehlt}"; OUT="${4:?Ziel fehlt}"
sha() { sha256sum "$1" | cut -d' ' -f1; }
sed -e "s/@VERSION@/$V/" -e "s/@SHA256_X64@/$(sha "$X64")/" -e "s/@SHA256_ARM64@/$(sha "$ARM")/" packaging/arch/PKGBUILD.in > "$OUT"
grep -q '@' "$OUT" && { echo "Platzhalter übrig in $OUT" >&2; exit 1; } || true
