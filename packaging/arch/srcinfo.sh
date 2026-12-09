#!/usr/bin/env bash
# N8 Client – .SRCINFO zu einem fertigen PKGBUILD schreiben (wie `makepkg --printsrcinfo`, ohne makepkg/Arch).
#   packaging/arch/srcinfo.sh <PKGBUILD> > .SRCINFO
# Nur für das eigene PKGBUILD aus packaging/arch/PKGBUILD.in gedacht (Einzelpaket, Quellen je Architektur).
set -euo pipefail
PB="${1:?PKGBUILD fehlt}"
# shellcheck disable=SC1090
source "$PB"
out() { local k=$1; shift; for v in "$@"; do [ -n "$v" ] && printf '\t%s = %s\n' "$k" "$v"; done; return 0; }
echo "pkgbase = $pkgname"
out pkgdesc "$pkgdesc"
out pkgver "$pkgver"
out pkgrel "$pkgrel"
out url "$url"
out arch "${arch[@]}"
out license "${license[@]}"
out depends "${depends[@]}"
out optdepends "${optdepends[@]}"
out provides "${provides[@]}"
out conflicts "${conflicts[@]}"
out options "${options[@]}"
for a in "${arch[@]}"; do
  s="source_$a[@]"; c="sha256sums_$a[@]"
  out "source_$a" "${!s}"
  out "sha256sums_$a" "${!c}"
done
echo
echo "pkgname = $pkgname"
