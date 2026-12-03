// Seit 1.30.0: Selbst-Update wählt das Paket passend zur Prozessor-Architektur (x64 / ARM64).
// Seit 1.31.0: ARM64-Pakete heißen so, dass Clients bis 1.29 sie nicht mehr für sich halten; das Paket wird vor dem
// Ersetzen auf seine Architektur geprüft.
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/binary_arch.dart';
import 'package:n8_client/core/updater.dart';

// Reihenfolge wie bei GitHub (alphabetisch)
const _assets = {
  'n8-client_1.31.0-1_arm64.deb': 'u-deb-arm64',
  'N8-Client-1.31.0-android.apk': 'u-apk',
  'N8-Client-1.31.0-arm64-linux.tgz': 'u-linux-arm64',
  'N8-Client-1.31.0-arm64-win.zip': 'u-win-arm64',
  'N8-Client-1.31.0-linux-x64.tar.gz': 'u-linux-x64',
  'N8-Client-1.31.0-windows-x64.zip': 'u-win-x64',
};

// Paketnamen von 1.30.0 (ARM64 vor x64 einsortiert)
const _assets130 = {
  'N8-Client-1.30.0-linux-arm64.tar.gz': 'a-linux-arm64',
  'N8-Client-1.30.0-linux-x64.tar.gz': 'a-linux-x64',
  'N8-Client-1.30.0-windows-arm64.zip': 'a-win-arm64',
  'N8-Client-1.30.0-windows-x64.zip': 'a-win-x64',
};

/// Suchmuster der Clients bis 1.29: erstes Paket mit „linux“ bzw. „windows“ und passender Endung.
String? _old(Map<String, String> a, String os) {
  for (final e in a.entries) {
    final n = e.key.toLowerCase();
    if (os == 'linux' && n.contains('linux') && (n.endsWith('.appimage') || n.endsWith('.tar.gz'))) return e.value;
    if (os == 'windows' && n.contains('windows') && (n.endsWith('.exe') || n.endsWith('.zip'))) return e.value;
  }
  return null;
}

List<int> _elf(int machine) => [0x7f, 0x45, 0x4c, 0x46, 2, 1, 1, 0, ...List.filled(10, 0), machine & 0xff, machine >> 8, 0, 0];
List<int> _pe(int machine) {
  final b = List.filled(0x90, 0);
  b[0] = 0x4d;
  b[1] = 0x5a;
  b[0x3c] = 0x80;
  b.setAll(0x80, [0x50, 0x45, 0, 0, machine & 0xff, machine >> 8]);
  return b;
}

void main() {
  tearDown(() => ReleaseInfo.debugOs = null);

  test('Linux: jede Architektur bekommt ihr eigenes Paket', () {
    ReleaseInfo.debugOs = 'linux';
    const r = ReleaseInfo('1.31.0', '', '', '', _assets);
    expect(r.assetForPlatform(arch: 'x64'), 'u-linux-x64');
    expect(r.assetForPlatform(arch: 'arm64'), 'u-linux-arm64');
    const r130 = ReleaseInfo('1.30.0', '', '', '', _assets130);
    expect(r130.assetForPlatform(arch: 'x64'), 'a-linux-x64');
    expect(r130.assetForPlatform(arch: 'arm64'), 'a-linux-arm64');
  });

  test('Alte Clients (bis 1.29) finden ab 1.31.0 wieder das x64-Paket', () {
    // genau der Fehler von 1.30.0: das alte Suchmuster nahm das ARM64-Paket
    expect(_old(_assets130, 'linux'), 'a-linux-arm64');
    expect(_old(_assets130, 'windows'), 'a-win-arm64');
    expect(_old(_assets, 'linux'), 'u-linux-x64');
    expect(_old(_assets, 'windows'), 'u-win-x64');
  });

  test('Linux ARM64 nimmt nie das x64-Paket eines älteren Release', () {
    ReleaseInfo.debugOs = 'linux';
    const old = ReleaseInfo('1.27.0', '', '', '', {'N8-Client-1.27.0-linux-x64.tar.gz': 'x'});
    expect(old.assetForPlatform(arch: 'arm64'), isNull);
    expect(old.assetForPlatform(arch: 'x64'), 'x');
  });

  test('Windows: ARM64-Paket, sonst x64 in der Emulation', () {
    ReleaseInfo.debugOs = 'windows';
    const r = ReleaseInfo('1.31.0', '', '', '', _assets);
    expect(r.assetForPlatform(arch: 'arm64'), 'u-win-arm64');
    expect(r.assetForPlatform(arch: 'x64'), 'u-win-x64');
    const r130 = ReleaseInfo('1.30.0', '', '', '', _assets130);
    expect(r130.assetForPlatform(arch: 'arm64'), 'a-win-arm64');
    expect(r130.assetForPlatform(arch: 'x64'), 'a-win-x64');
    const old = ReleaseInfo('1.27.0', '', '', '', {'N8-Client-1.27.0-windows-x64.zip': 'w'});
    expect(old.assetForPlatform(arch: 'arm64'), 'w');
  });

  test('Architektur des Testrechners ist bekannt', () {
    expect(['x64', 'arm64'], contains(ReleaseInfo.hostArch()));
  });

  test('Architektur einer Programmdatei aus dem Dateikopf (ELF, PE)', () {
    expect(binaryArchFromHeader(_elf(0x3e)), 'x64');
    expect(binaryArchFromHeader(_elf(0xb7)), 'arm64');
    expect(binaryArchFromHeader(_pe(0x8664)), 'x64');
    expect(binaryArchFromHeader(_pe(0xaa64)), 'arm64');
    expect(binaryArchFromHeader('#!/bin/sh\n'.codeUnits), isNull);
    expect(binaryArchFromHeader(const []), isNull);
  });

  test('Passt das Programm zum Rechner?', () {
    expect(archRunsOn('x64', 'x64'), isTrue);
    expect(archRunsOn('arm64', 'x64'), isFalse);
    expect(archRunsOn('x64', 'arm64'), isFalse);
    expect(archRunsOn('x64', 'arm64', windows: true), isTrue);
    expect(archRunsOn('arm64', 'x64', windows: true), isFalse);
    expect(archRunsOn(null, 'x64'), isFalse);
  });
}
