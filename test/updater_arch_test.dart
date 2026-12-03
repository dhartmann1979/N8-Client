// Seit 1.28.0: Selbst-Update wählt das Paket passend zur Prozessor-Architektur (x64 / ARM64).
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/updater.dart';

const _assets = {
  'N8-Client-1.28.0-linux-x64.tar.gz': 'u-linux-x64',
  'N8-Client-1.28.0-linux-arm64.tar.gz': 'u-linux-arm64',
  'n8-client_1.28.0-1_arm64.deb': 'u-deb-arm64',
  'N8-Client-1.28.0-windows-x64.zip': 'u-win-x64',
  'N8-Client-1.28.0-windows-arm64.zip': 'u-win-arm64',
};

void main() {
  tearDown(() => ReleaseInfo.debugOs = null);

  test('Linux: jede Architektur bekommt ihr eigenes tar.gz', () {
    ReleaseInfo.debugOs = 'linux';
    const r = ReleaseInfo('1.28.0', '', '', '', _assets);
    expect(r.assetForPlatform(arch: 'x64'), 'u-linux-x64');
    expect(r.assetForPlatform(arch: 'arm64'), 'u-linux-arm64');
  });

  test('Linux ARM64 nimmt nie das x64-Paket eines älteren Release', () {
    ReleaseInfo.debugOs = 'linux';
    const old = ReleaseInfo('1.27.0', '', '', '', {'N8-Client-1.27.0-linux-x64.tar.gz': 'x'});
    expect(old.assetForPlatform(arch: 'arm64'), isNull);
    expect(old.assetForPlatform(arch: 'x64'), 'x');
  });

  test('Windows: ARM64-Paket, sonst x64 in der Emulation', () {
    ReleaseInfo.debugOs = 'windows';
    const r = ReleaseInfo('1.28.0', '', '', '', _assets);
    expect(r.assetForPlatform(arch: 'arm64'), 'u-win-arm64');
    expect(r.assetForPlatform(arch: 'x64'), 'u-win-x64');
    const old = ReleaseInfo('1.27.0', '', '', '', {'N8-Client-1.27.0-windows-x64.zip': 'w'});
    expect(old.assetForPlatform(arch: 'arm64'), 'w');
  });

  test('Architektur des Testrechners ist bekannt', () {
    expect(['x64', 'arm64'], contains(ReleaseInfo.hostArch()));
  });
}
