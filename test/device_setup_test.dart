// 1.46.0: Gerät einrichten (PoC ohne Zello) – Auswertung der ADB-Ausgaben und Umstell-Befehle.
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/cps_client.dart';
import 'package:n8_client/core/device_setup.dart';

void main() {
  test('getprop, Pakete, wm', () {
    final p = parseGetprop('[ro.product.model]: [YM-258]\n[ro.build.version.sdk]: [27]\n[persist.sys.ptt.app]: [com.loudtalks]\n');
    expect(p['ro.product.model'], 'YM-258');
    expect(p['ro.build.version.sdk'], '27');
    expect(parsePackages('package:com.a\npackage:/data/app/x.apk=com.b\nfoo\n'), ['com.a', 'com.b']);
    expect(parseWm('Physical size: 160x128\nOverride size: 213x171\nPhysical density: 120\nOverride density: 90\n'), ('160x128', '213x171', '90'));
  });

  test('Startbildschirm aus resolve-activity', () {
    expect(parseHome('priority=0 preferredOrder=0\nde.dien8schicht.n8_client/.HomeAlias\n'), n8Home);
    expect(parseHome('android/com.android.internal.app.ResolverActivity\n'), 'chooser');
    expect(parseHome('No activity found\n'), '');
  });

  test('Zello-Verweise ersetzen', () {
    expect(replaceZello('com.loudtalks'), n8Package);
    expect(replaceZello('com.loudtalks/com.zello.ui.Svc'), n8Main);
    expect(replaceZello('a;com.zello.work;b'), 'a;$n8Package;b');
    expect(replaceZello('com.elink.sos'), isNull);
    expect(const SettingRef('system', 'ptt_key_app', 'com.loudtalks').zello, isTrue);
    expect(shq("it's"), "'it'\\''s'");
  });

  test('Bedienungshilfe ergänzen, vorhandene bleiben', () {
    final cur = parseAccessibility('com.x/.A:com.y/.B');
    expect(addAccessibility(cur), 'com.x/.A:com.y/.B:$n8PttService');
    expect(addAccessibility(parseAccessibility('null')), n8PttService);
    expect(addAccessibility([n8PttService]), n8PttService);
  });

  test('PTT-Empfänger aus dumpsys package r', () {
    const dump = '  Non-Data Actions:\n      com.zello.ptt.down:\n        8a1c2f0 $n8Package/.PttReceiver filter 4b1\n'
        '        77de120 com.elink.keyservice/.PttForwarder filter 9c2\n      android.intent.action.BOOT_COMPLETED:\n'
        '        11aa22 com.x/.Boot filter 1\n';
    final r = parsePttReceivers(dump);
    expect(r.length, 2);
    expect(r.first, ('com.zello.ptt.down', '$n8Package/.PttReceiver'));
  });

  test('Bericht und Schritte', () {
    final sec = splitSections('##props\n[ro.build.version.sdk]: [29]\n[ro.product.model]: [YM-258]\n##home\nandroid/com.android.internal.app.ResolverActivity\n'
        '##pkgs\npackage:$n8Package\npackage:com.loudtalks\n##sys\nptt_key_app=com.loudtalks\n##sec\naccessibility_enabled=0\n'
        '##ops\nSYSTEM_ALERT_WINDOW: default; time=+1d\n##n8\n    versionName=1.46.0\n      android.permission.RECORD_AUDIO: granted=true\n');
    final r = buildReport(sec, '');
    expect(r.model, 'YM-258');
    expect(r.sdk, 29);
    expect(r.home, 'chooser');
    expect(r.zelloInstalled, ['com.loudtalks']);
    expect(r.n8Version, '1.46.0');
    expect(r.micGranted, isTrue);
    expect(r.overlayOk, isFalse);
    expect(r.todo, contains('Startbildschirm auf N8 Client'));
    final steps = setupSteps(r);
    final home = steps.firstWhere((s) => s.id == 'home');
    expect(home.commands.last, 'cmd role add-role-holder android.app.role.HOME $n8Package');
    final z = steps.firstWhere((s) => s.id == 'zello');
    expect(z.commands.single, "settings put system ptt_key_app '$n8Package'");
    final ptt = steps.firstWhere((s) => s.id == 'ptt');
    expect(ptt.commands.first, contains(n8PttService));
    // Android 8.1: kein Rollen-Befehl, Overlay ohnehin erlaubt
    final r8 = buildReport(splitSections('##props\n[ro.build.version.sdk]: [27]\n'), '');
    expect(setupSteps(r8).firstWhere((s) => s.id == 'home').commands.length, 2);
    expect(r8.overlayOk, isTrue);
  });

  test('Berechtigungs-Check (1.52.0)', () {
    expect(parseAppops('SYSTEM_ALERT_WINDOW: allow; time=+1d\nRUN_ANY_IN_BACKGROUND: ignore\n'),
        {'SYSTEM_ALERT_WINDOW': 'allow', 'RUN_ANY_IN_BACKGROUND': 'ignore'});
    final r = buildReport(
        splitSections('##props\n[ro.build.version.sdk]: [33]\n##ops\nSYSTEM_ALERT_WINDOW: default\nRUN_ANY_IN_BACKGROUND: ignore\n'
            '##pid\n4711\n##n8\n      android.permission.RECORD_AUDIO: granted=true\n'),
        '');
    final c = {for (final p in permissionChecks(r)) p.id: p};
    expect(c['mic']!.ok, isTrue);
    expect(c['notify']!.ok, isFalse);
    expect(c['notify']!.fix.single, 'pm grant $n8Package android.permission.POST_NOTIFICATIONS');
    expect(c['bt']!.fixable, isTrue);
    expect(c['overlay']!.ok, isFalse);
    expect(c['background']!.ok, isFalse);
    expect(c['background']!.fix, contains('appops set $n8Package RUN_ANY_IN_BACKGROUND allow'));
    expect(c['running']!.ok, isTrue);
    expect(c['ptt']!.fix.first, contains(n8PttService));
    // Android 8.1: keine Benachrichtigungs-/Bluetooth-Rechte nötig, Overlay ohnehin erlaubt
    final r8 = buildReport(splitSections('##props\n[ro.build.version.sdk]: [27]\n'), '');
    final ids = permissionChecks(r8).map((p) => p.id).toList();
    expect(ids, isNot(contains('notify')));
    expect(ids, isNot(contains('bt')));
    expect(permissionChecks(r8).firstWhere((p) => p.id == 'overlay').ok, isTrue);
  });

  test('Updates ohne Rückfrage: veraltete System-Kopie (1.55.0)', () {
    const dump = '##props\n[ro.build.version.sdk]: [27]\n##n8\nPackages:\n  Package [$n8Package] (1):\n'
        '    codePath=/data/app/$n8Package-1\nHidden system packages:\n  Package [$n8Package] (2):\n'
        '    codePath=/system/priv-app/N8Client\n';
    expect(parseRoot('A:2000\nB:0\nC:\n'), 'su0');
    expect(parseRoot('A:0\nB:\nC:\n'), 'adbd');
    expect(parseRoot('A:2000\nB:\nC:\n'), '');
    final r = buildReport(splitSections('$dump##root\nA:0\nB:\nC:\n'), '');
    expect(r.n8SystemPath, '/system/priv-app/N8Client');
    final c = permissionChecks(r).firstWhere((p) => p.id == 'silent');
    expect(c.ok, isFalse);
    expect(c.fixable, isTrue);
    expect(c.fix.single, contains("D='/system/priv-app/N8Client'"));
    expect(c.fix.single, contains('reboot'));
    // ohne Root: nur Hinweis
    final nr = buildReport(splitSections('$dump##root\nA:2000\n'), '');
    expect(permissionChecks(nr).firstWhere((p) => p.id == 'silent').fixable, isFalse);
    // mit su: in su verpackt
    final su = buildReport(splitSections('$dump##root\nA:2000\nB:\nC:0\n'), '');
    expect(permissionChecks(su).firstWhere((p) => p.id == 'silent').fix.single, startsWith("su -c '"));
    // Recht erteilt → ok
    final ok = buildReport(splitSections('$dump      android.permission.INSTALL_PACKAGES: granted=true\n'), '');
    expect(permissionChecks(ok).firstWhere((p) => p.id == 'silent').ok, isTrue);
  });

  test('1.69.0: Status-LED freigeben (Rechte, Trigger, SELinux, Root)', () {
    final (leds, se, rc) = parseSysLeds('L:red:644:644:battery-charging\nL:green:666:666:none\nL:lcd-backlight:644:644:none\nSE:Permissive\n');
    expect(leds.map((l) => l.name), ['red', 'green', 'lcd-backlight']);
    expect(se, 'Permissive');
    expect(rc, isFalse);
    final r = buildReport({
      'leds': 'L:red:644:644:battery-charging\nL:green:666:666:none\nL:lcd-backlight:644:644:none\nSE:Permissive\n',
      'root': 'A:0\n',
      'props': '[ro.build.version.sdk]: [27]\n',
    }, '');
    expect(r.statusLeds.map((l) => l.name), ['red', 'green']);
    expect(r.ledsFree, isFalse);
    final c = permissionChecks(r).firstWhere((c) => c.id == 'led');
    expect(c.fixable, isTrue);
    expect(c.fix.single, contains('echo none > /sys/class/leds/red/trigger'));
    expect(c.fix.single, contains('chmod 0666 /sys/class/leds/red/brightness'));
    expect(c.fix.single, contains('/system/etc/init/n8-led.rc'));
    expect(c.fix.single, isNot(contains('lcd-backlight')));
    // frei, mit Startdatei
    final ok = buildReport({'leds': 'L:red:666:666:none\nL:green:666:666:none\nSE:Permissive\nRC:1\n', 'root': 'A:0\n'}, '');
    expect(ok.ledsFree, isTrue);
    expect(permissionChecks(ok).firstWhere((c) => c.id == 'led').ok, isTrue);
    // SELinux erzwingt → kein Korrigieren
    final se2 = buildReport({'leds': 'L:red:666:666:none\nSE:Enforcing\n', 'root': 'A:0\n'}, '');
    expect(permissionChecks(se2).firstWhere((c) => c.id == 'led').fixable, isFalse);
    // ohne Status-LED keine Prüfung
    expect(permissionChecks(buildReport({'leds': 'L:lcd-backlight:644:644:none\n'}, '')).any((c) => c.id == 'led'), isFalse);
  });

  test('1.69.0: auf ELINK-Geräten keine LED-Freigabe (Firmware schaltet selbst)', () {
    final r = buildReport({
      'props': '[ro.product.manufacturer]: [ELINK]\n[ro.product.model]: [YM-258]\n',
      'leds': 'L:red:644:644:none\nL:green:644:644:battery-full\nSE:Permissive\n',
      'root': 'A:0\n',
    }, '');
    expect(permissionChecks(r).any((c) => c.id == 'led'), isFalse);
  });

  test('1.71.0: Tastenlicht & Hinweis-LED freigeben, Benachrichtigungszugriff, Helligkeit', () {
    final r = buildReport({
      'props': '[ro.product.manufacturer]: [ELINK]\n[ro.product.model]: [YM-258]\n',
      'leds': 'L:red:644:644:none\nL:green:644:644:battery-full\nL:button-backlight:644:644:none\nL:lcd-backlight:644:644:none\nSE:Permissive\n',
      'root': 'A:0\n',
      'sec': 'enabled_notification_listeners=\n',
    }, '');
    expect(r.buttonLed?.name, 'button-backlight');
    expect(r.keyLightLeds.map((l) => l.name), ['button-backlight', 'red', 'green']);
    final checks = permissionChecks(r);
    final k = checks.firstWhere((c) => c.id == 'keylight');
    expect(k.ok, isFalse);
    expect(k.fix.single, contains('chmod 0666 /sys/class/leds/button-backlight/brightness /sys/class/leds/red/brightness'));
    expect(k.fix.single, contains('/system/etc/init/n8-keylight.rc'));
    expect(k.fix.single, isNot(contains('trigger'))); // Firmware-Anzeige bleibt
    expect(checks.firstWhere((c) => c.id == 'notifyled').fix.single, contains('allow_listener $n8NotifyListener'));
    expect(checks.any((c) => c.id == 'brightness'), isTrue);
    final ok = buildReport({
      'leds': 'L:red:666:644:none\nL:green:666:644:none\nL:button-backlight:666:644:none\nSE:Permissive\nKRC:1\n',
      'sec': 'enabled_notification_listeners=$n8NotifyListener\n',
    }, '');
    expect(ok.keyRc, isTrue);
    expect(permissionChecks(ok).firstWhere((c) => c.id == 'keylight').ok, isTrue);
    expect(permissionChecks(ok).firstWhere((c) => c.id == 'notifyled').ok, isTrue);
    // ohne Tastenbeleuchtung keine Prüfung
    expect(permissionChecks(buildReport({'leds': 'L:red:666:666:none\n'}, '')).any((c) => c.id == 'keylight'), isFalse);
  });

  test('1.75.0: mit N8-Firmware-Dienst n8-chargeled nichts freigeben, low_ram ohne Benachrichtigungszugriff', () {
    final r = buildReport({
      'props': '[ro.product.manufacturer]: [ELINK]\n[ro.product.model]: [YM-258]\n[ro.config.low_ram]: [true]\n',
      'leds': 'L:red:644:644:none\nL:green:644:644:none\nL:button-backlight:644:644:none\nSE:Permissive\nCRC:1\n',
      'root': 'A:0\n',
    }, '');
    expect(r.chargeLed, isTrue);
    final ids = permissionChecks(r).map((c) => c.id).toList();
    expect(ids, isNot(contains('keylight')));
    expect(ids, isNot(contains('led')));
    expect(ids, isNot(contains('notifyled')));
  });
}
