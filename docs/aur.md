# AUR-Paket `n8-client-bin`

Die CI legt bei jedem Release ein fertiges PKGBUILD (`N8-Client-<Version>-PKGBUILD`, x86_64 + aarch64) an. Der Job
**„AUR-Paket n8-client-bin aktualisieren“** in `.github/workflows/build.yml` lädt es danach samt `.SRCINFO` ins AUR –
aber nur, wenn das Secret `AUR_SSH_PRIVATE_KEY` gesetzt ist. Ohne Secret wird der Schritt still übersprungen.

Der Job holt das PKGBUILD aus dem Release der aktuellen pubspec-Version. Er läuft auch bei den stündlichen Läufen und
holt so eine fehlende AUR-Version nach. Hat das AUR die Version schon, passiert nichts.

## Einmalig einrichten

1. Konto auf <https://aur.archlinux.org> anlegen (oder vorhandenes nehmen).
2. Eigenen SSH-Schlüssel nur fürs AUR erzeugen – ohne Passphrase, weil die CI ihn benutzt:
   ```bash
   ssh-keygen -t ed25519 -N '' -C 'N8-Client CI → AUR' -f ~/.ssh/aur_n8
   ```
3. Den **öffentlichen** Teil (`~/.ssh/aur_n8.pub`) im AUR unter *My Account → SSH Public Key* eintragen.
4. Den **privaten** Teil als GitHub-Secret hinterlegen (Repo → Settings → Secrets and variables → Actions):
   Name `AUR_SSH_PRIVATE_KEY`, Inhalt = komplette Datei `~/.ssh/aur_n8` (inkl. `-----BEGIN …` / `-----END …`).
   Oder mit der GitHub-CLI: `gh secret set AUR_SSH_PRIVATE_KEY -R dhartmann1979/N8-Client < ~/.ssh/aur_n8`
5. Fertig. Beim nächsten Lauf auf `main` (spätestens zur vollen Stunde) legt der Job das Paket an – der erste Push auf
   `ssh://aur@aur.archlinux.org/n8-client-bin.git` erstellt es im AUR, danach gehört es dem Konto mit diesem Schlüssel.

## Sicherheit

- Der Job prüft den Hostschlüssel von `aur.archlinux.org` (Ed25519-Fingerabdruck
  `SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4`, siehe Arch-Wiki „AUR submission guidelines“). Passt er nicht,
  bricht der Job mit dem gefundenen Fingerabdruck ab – dann bitte mit dem Wiki abgleichen und `build.yml` anpassen.
- Der Schlüssel taugt nur fürs AUR; im Repo liegt nichts davon.

## Installieren (für Nutzer)

```bash
yay -S n8-client-bin      # oder: paru -S n8-client-bin
```

Updates kommen dann mit `yay -Syu` / `paru -Syu`. Das Paket schreibt `aur` als Kennzeichen (`/opt/n8-client/.n8-paket`),
deshalb ist das Selbst-Update im Client gesperrt und *Update & Version* nennt den passenden Befehl.

## Lokal prüfen

```bash
packaging/arch/pkgbuild.sh <Version> <linux-x64.tar.gz> <arm64-linux.tgz> PKGBUILD
packaging/arch/srcinfo.sh PKGBUILD > .SRCINFO     # auf Arch gleichwertig: makepkg --printsrcinfo
```
