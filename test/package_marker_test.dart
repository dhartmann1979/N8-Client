// Linux-Pakete (DEB/RPM/Arch): Kennzeichen-Datei .n8-paket und Update-Hinweis
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/self_update.dart';

void main() {
  test('Kennzeichen-Datei wird erkannt', () {
    expect(SelfUpdater.parsePackageMarker('deb\n'), 'deb');
    expect(SelfUpdater.parsePackageMarker(' RPM '), 'rpm');
    expect(SelfUpdater.parsePackageMarker('arch'), 'arch');
    expect(SelfUpdater.parsePackageMarker('flatpak irgendwas'), 'paket');
    expect(SelfUpdater.parsePackageMarker(''), isNull);
    expect(SelfUpdater.parsePackageMarker('  \n'), isNull);
  });

  test('Update-Hinweis je Paketverwaltung', () {
    expect(SelfUpdater.packageUpdateHint('deb').name, 'apt');
    expect(SelfUpdater.packageUpdateHint('deb').command, contains('apt upgrade'));
    expect(SelfUpdater.packageUpdateHint('rpm').command, contains('dnf upgrade'));
    expect(SelfUpdater.packageUpdateHint('arch').command, 'sudo pacman -Syu');
    expect(SelfUpdater.packageUpdateHint('paket').name, 'Paketverwaltung');
  });

  test('ohne Kennzeichen bleibt das Selbst-Update an (Testumgebung)', () {
    expect(SelfUpdater.packageManager, isNull);
  });
}
