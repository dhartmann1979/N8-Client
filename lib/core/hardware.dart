// Hardware-Angaben für „Update & Version“: Betriebssystem, Gerät, Prozessor, Arbeitsspeicher, Bildschirm.
// Android und iOS fragen das System über den eigenen Kanal ab, Windows über CIM (PowerShell), macOS über sysctl,
// Linux über /proc, /etc/os-release und DMI. Alles ohne zusätzliche Berechtigungen.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import '../audio/bt_audio.dart';

class HwLine {
  final String label, value;
  const HwLine(this.label, this.value);
}

String _gb(num bytes) {
  if (bytes <= 0) return '';
  final g = bytes / (1024 * 1024 * 1024);
  return g >= 10 ? '${g.round()} GB' : '${g.toStringAsFixed(1).replaceAll('.', ',')} GB';
}

Future<String> _run(String cmd, List<String> args) async {
  try {
    final r = await Process.run(cmd, args).timeout(const Duration(seconds: 6));
    return r.exitCode == 0 ? '${r.stdout}'.trim() : '';
  } catch (_) {
    return '';
  }
}

String _read(String path) {
  try {
    return File(path).readAsStringSync().trim();
  } catch (_) {
    return '';
  }
}

String _arch() {
  final v = Platform.version; // z. B. "3.10.0 (stable) … on "linux_x64""
  final m = RegExp(r'on "([a-z]+)_([a-z0-9]+)"').firstMatch(v);
  return m?.group(2) ?? '';
}

Future<List<HwLine>> hardwareInfo({bool demo = false}) async {
  final out = <HwLine>[];
  void add(String l, Object? v) {
    final s = '${v ?? ''}'.trim();
    if (s.isNotEmpty && s != 'null') out.add(HwLine(l, s));
  }

  if (demo) {
    // Vorführung/Screenshots: feste Beispielwerte
    add('Gerät', 'Google Pixel 8 (shiba)');
    add('System', 'Android 15 (API 35) · Sicherheitspatch 2026-11-05');
    add('Prozessor', 'Google Tensor G3 · 9 Kerne');
    add('Architektur', 'arm64-v8a, armeabi-v7a, armeabi');
    add('Arbeitsspeicher', '8,0 GB (3,1 GB frei)');
    add('Bildschirm', '412 × 915 Punkte · 1080 × 2400 Pixel · Faktor 2,63');
    add('Sprache', 'de_DE');
    add('Dart', Platform.version.split(' ').first);
    return out;
  } else if (Platform.isAndroid) {
    try {
      final m = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('hwInfo') ?? {});
      final man = '${m['manufacturer'] ?? ''}';
      final model = '${m['model'] ?? ''}';
      add('Gerät', '${model.toLowerCase().startsWith(man.toLowerCase()) ? '' : '$man '}$model (${m['device']})');
      add('System', 'Android ${m['release']} (API ${m['sdk']})${'${m['security'] ?? ''}'.isEmpty ? '' : ' · Sicherheitspatch ${m['security']}'}');
      final soc = '${m['soc'] ?? ''}'.trim();
      add('Prozessor', '${soc.isEmpty ? m['hardware'] : soc} · ${Platform.numberOfProcessors} Kerne');
      add('Architektur', m['abis']);
      add('Arbeitsspeicher', '${_gb(m['ramTotal'] as num? ?? 0)} (${_gb(m['ramFree'] as num? ?? 0)} frei)${m['lowRam'] == true ? ' · Sparmodus-Gerät' : ''}');
    } catch (_) {}
  } else if (Platform.isIOS) {
    try {
      final m = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('hwInfo') ?? {});
      add('Gerät', '${m['name']} (${m['model']})');
      add('System', m['system']);
      add('Prozessor', '${m['cores']} Kerne · arm64');
      add('Arbeitsspeicher', _gb(m['ramTotal'] as num? ?? 0));
      if (m['lowPower'] == true) add('Energie', 'Stromsparmodus aktiv');
    } catch (_) {}
  } else if (Platform.isMacOS) {
    final model = await _run('sysctl', ['-n', 'hw.model']);
    final cpu = await _run('sysctl', ['-n', 'machdep.cpu.brand_string']);
    final mem = int.tryParse(await _run('sysctl', ['-n', 'hw.memsize'])) ?? 0;
    final ver = await _run('sw_vers', ['-productVersion']);
    final arch = await _run('uname', ['-m']);
    add('Gerät', model);
    add('System', 'macOS $ver');
    add('Prozessor', '${cpu.isEmpty ? 'Apple' : cpu} · ${Platform.numberOfProcessors} Kerne · $arch');
    add('Arbeitsspeicher', _gb(mem));
  } else if (Platform.isWindows) {
    final js = await _run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'$c=Get-CimInstance Win32_ComputerSystem;$p=Get-CimInstance Win32_Processor|Select-Object -First 1;$o=Get-CimInstance Win32_OperatingSystem;'
          r'[pscustomobject]@{man=$c.Manufacturer;model=$c.Model;cpu=$p.Name;cores=$p.NumberOfCores;threads=$p.NumberOfLogicalProcessors;'
          r'ram=$c.TotalPhysicalMemory;free=[int64]$o.FreePhysicalMemory*1024;os=$o.Caption;ver=$o.Version;build=$o.BuildNumber;arch=$o.OSArchitecture}|ConvertTo-Json -Compress',
    ]);
    try {
      final m = jsonDecode(js) as Map<String, dynamic>;
      add('Gerät', '${m['man'] ?? ''} ${m['model'] ?? ''}');
      add('System', '${m['os']} (${m['ver']}) · ${m['arch']}');
      add('Prozessor', '${'${m['cpu']}'.trim()} · ${m['cores']} Kerne / ${m['threads']} Threads');
      add('Arbeitsspeicher', '${_gb(m['ram'] as num? ?? 0)} (${_gb(m['free'] as num? ?? 0)} frei)');
    } catch (_) {
      add('System', 'Windows ${Platform.operatingSystemVersion}');
      add('Prozessor', '${Platform.numberOfProcessors} Threads · ${_arch()}');
    }
  } else if (Platform.isLinux) {
    final os = RegExp(r'^PRETTY_NAME="?([^"\n]*)"?', multiLine: true).firstMatch(_read('/etc/os-release'))?.group(1) ?? '';
    final kernel = await _run('uname', ['-r']);
    final arch = await _run('uname', ['-m']);
    final cpuinfo = _read('/proc/cpuinfo');
    var cpu = RegExp(r'^(model name|Hardware|Model)\s*:\s*(.+)$', multiLine: true).firstMatch(cpuinfo)?.group(2) ?? '';
    if (cpu.isEmpty) cpu = _read('/sys/firmware/devicetree/base/model').replaceAll('\u0000', '');
    final mem = _read('/proc/meminfo');
    int kb(String k) => int.tryParse(RegExp('^$k:\\s*(\\d+)', multiLine: true).firstMatch(mem)?.group(1) ?? '') ?? 0;
    final vendor = _read('/sys/devices/virtual/dmi/id/sys_vendor');
    final product = _read('/sys/devices/virtual/dmi/id/product_name');
    final dt = _read('/sys/firmware/devicetree/base/model').replaceAll('\u0000', '');
    add('Gerät', vendor.isNotEmpty || product.isNotEmpty ? '$vendor $product' : dt);
    add('System', '${os.isEmpty ? 'Linux' : os} · Kernel $kernel');
    add('Prozessor', '${cpu.trim()} · ${Platform.numberOfProcessors} Threads · $arch');
    add('Arbeitsspeicher', '${_gb(kb('MemTotal') * 1024)} (${_gb(kb('MemAvailable') * 1024)} frei)');
    final session = Platform.environment['XDG_SESSION_TYPE'] ?? '';
    final desk = Platform.environment['XDG_CURRENT_DESKTOP'] ?? '';
    if (session.isNotEmpty || desk.isNotEmpty) add('Desktop', [desk, session].where((e) => e.isNotEmpty).join(' · '));
  }

  // für alle Plattformen
  final v = ui.PlatformDispatcher.instance.views.firstOrNull;
  if (v != null) {
    final w = v.physicalSize.width, h = v.physicalSize.height, r = v.devicePixelRatio;
    add(
      'Bildschirm',
      '${(w / r).round()} × ${(h / r).round()} Punkte · ${w.round()} × ${h.round()} Pixel · Faktor ${r.toStringAsFixed(2).replaceAll('.', ',')}',
    );
  }
  if (!out.any((e) => e.label == 'System')) add('System', '${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
  if (!{'C', 'POSIX', 'C.UTF-8'}.contains(Platform.localeName)) add('Sprache', Platform.localeName);
  add('Dart', Platform.version.split(' ').first);
  return out;
}
