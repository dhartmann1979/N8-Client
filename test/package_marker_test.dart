// Paket-Installationen: Kennzeichen-Datei .n8-paket, Installationspfad, Android-Installationsquelle und Update-Hinweis
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/install_source.dart';
import 'package:n8_client/core/self_update.dart';

void main() {
  test('Kennzeichen-Datei wird erkannt', () {
    expect(SelfUpdater.parsePackageMarker('deb\n'), 'deb');
    expect(SelfUpdater.parsePackageMarker(' RPM '), 'rpm');
    expect(SelfUpdater.parsePackageMarker('arch'), 'arch');
    expect(SelfUpdater.parsePackageMarker('aur'), 'aur');
    expect(SelfUpdater.parsePackageMarker('flatpak irgendwas'), 'flatpak');
    expect(SelfUpdater.parsePackageMarker('winget'), 'winget');
    expect(SelfUpdater.parsePackageMarker('unbekannt'), 'paket');
    expect(SelfUpdater.parsePackageMarker(''), isNull);
    expect(SelfUpdater.parsePackageMarker('  \n'), isNull);
  });

  test('Update-Hinweis je Paketverwaltung', () {
    expect(SelfUpdater.packageUpdateHint('deb').name, 'apt');
    expect(SelfUpdater.packageUpdateHint('deb').command, contains('apt upgrade'));
    expect(SelfUpdater.packageUpdateHint('rpm').command, contains('dnf upgrade'));
    expect(SelfUpdater.packageUpdateHint('arch').command, 'sudo pacman -Syu');
    expect(SelfUpdater.packageUpdateHint('aur').command, contains('yay -Syu'));
    expect(SelfUpdater.packageUpdateHint('flatpak').command, 'flatpak update');
    expect(SelfUpdater.packageUpdateHint('playstore').name, 'Google Play');
    expect(SelfUpdater.packageUpdateHint('paket').name, 'Paketverwaltung');
  });

  test('Installationspfad', () {
    expect(InstallSource.fromPath(r'C:\Program Files\WindowsApps\N8Client_1.28.0_x64\n8_client.exe', 'windows')?.kind, 'msstore');
    expect(InstallSource.fromPath(r'C:\Users\a\AppData\Local\Microsoft\WinGet\Packages\N8.Client\n8_client.exe', 'windows')?.kind, 'winget');
    expect(InstallSource.fromPath(r'C:\ProgramData\chocolatey\lib\n8-client\tools\n8_client.exe', 'windows')?.kind, 'chocolatey');
    expect(InstallSource.fromPath(r'C:\Users\a\scoop\apps\n8-client\current\n8_client.exe', 'windows')?.kind, 'scoop');
    expect(InstallSource.fromPath(r'C:\Program Files\N8 Client\n8_client.exe', 'windows'), isNull);
    expect(InstallSource.fromPath('/opt/homebrew/Caskroom/n8-client/1.28.0/N8 Client.app/Contents/MacOS/N8 Client', 'macos')?.kind, 'homebrew');
    expect(InstallSource.fromPath('/Applications/N8 Client.app/Contents/MacOS/N8 Client', 'macos'), isNull);
    expect(InstallSource.fromPath('/nix/store/abc-n8-client-1.28.0/opt/n8-client/n8_client', 'linux')?.kind, 'nix');
    expect(InstallSource.fromPath('/snap/n8-client/12/n8_client', 'linux')?.kind, 'snap');
    expect(InstallSource.fromPath('/home/linuxbrew/.linuxbrew/Cellar/n8-client/n8_client', 'linux')?.kind, 'homebrew');
    expect(InstallSource.fromPath('/home/daniel/n8-client/n8_client', 'linux'), isNull);
    expect(InstallSource.fromPath('/opt/n8-client/n8_client', 'linux'), isNull); // entscheidet Kennzeichen/Paketdatenbank
  });

  test('Laufzeitumgebung Flatpak/Snap', () {
    expect(InstallSource.fromEnvironment({'FLATPAK_ID': 'de.dien8schicht.n8_client'})?.kind, 'flatpak');
    expect(InstallSource.fromEnvironment({}, flatpakInfo: true)?.kind, 'flatpak');
    expect(InstallSource.fromEnvironment({'SNAP_NAME': 'n8-client'})?.kind, 'snap');
    expect(InstallSource.fromEnvironment({'HOME': '/home/a'}), isNull);
  });

  test('Android: installierende App', () {
    expect(InstallSource.fromAndroidInstaller('com.android.vending')?.kind, 'playstore');
    expect(InstallSource.fromAndroidInstaller('org.fdroid.fdroid')?.kind, 'fdroid');
    expect(InstallSource.fromAndroidInstaller('com.looker.droidify')?.kind, 'fdroid');
    expect(InstallSource.fromAndroidInstaller('dev.imranr.obtainium')?.kind, 'obtainium');
    // APK von Hand, eigenes Selbst-Update, adb: kein Store
    expect(InstallSource.fromAndroidInstaller('com.google.android.packageinstaller'), isNull);
    expect(InstallSource.fromAndroidInstaller('de.dien8schicht.n8_client'), isNull);
    expect(InstallSource.fromAndroidInstaller(null), isNull);
  });

  test('Anzeige der Quelle', () {
    const s = InstallSource('deb', 'Paketdatenbank', 'n8-client');
    expect(s.label, 'DEB-Paket (Paketdatenbank: n8-client)');
    expect(s.n8Repo, isTrue);
    expect(const InstallSource('aur', 'Kennzeichen').n8Repo, isFalse);
  });

  test('ohne Erkennung bleibt das Selbst-Update an (Testumgebung)', () {
    expect(SelfUpdater.packageManager, isNull);
    expect(SelfUpdater.source, isNull);
  });
}
