import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/menu_shortcut.dart';

void main() {
  const all = {16, 32, 48, 64, 128, 256, 512};

  test('Exec-Zeile: Programm mit Anführungszeichen, Leerzeichen und Feldcodes', () {
    expect(MenuShortcut.execProgram('"/home/a b/.local/bin/n8-client" %u'), '/home/a b/.local/bin/n8-client');
    expect(MenuShortcut.execProgram('n8-client --minimiert'), 'n8-client');
    expect(MenuShortcut.execProgram(r'"/x/\"q\"/n8"'), '/x/"q"/n8');
    expect(MenuShortcut.execProgram(''), '');
  });

  test('.desktop lesen: nur [Desktop Entry], ohne Übersetzungen', () {
    final e = MenuShortcut.parseDesktop('[Desktop Entry]\nName=N8 Client\nName[en]=X\nExec=n8\n\n[Desktop Action neu]\nExec=anders\n');
    expect(e['Name'], 'N8 Client');
    expect(e['Exec'], 'n8');
    expect(e.containsKey('Name[en]'), isFalse);
  });

  test('Vorlage: Exec/TryExec zeigen auf den Starter, Icon auf die App-ID', () {
    final t = MenuShortcut.desktopEntry(MenuShortcut.desktopTemplate, '/home/a b/.local/bin/n8-client');
    final e = MenuShortcut.parseDesktop(t);
    expect(MenuShortcut.execProgram(e['Exec']!), '/home/a b/.local/bin/n8-client');
    expect(e['TryExec'], '/home/a b/.local/bin/n8-client');
    expect(e['Icon'], MenuShortcut.id);
    // ohne TryExec in der Vorlage wird es ergänzt
    final t2 = MenuShortcut.desktopEntry('[Desktop Entry]\nExec=x\nIcon=alt\n', '/opt/n8/n8_client');
    expect(MenuShortcut.parseDesktop(t2)['TryExec'], '/opt/n8/n8_client');
  });

  test('Linux: alles da → keine Mängel', () {
    final d = MenuShortcut.desktopEntry(MenuShortcut.desktopTemplate, '/opt/n8/n8_client');
    expect(MenuShortcut.linuxProblems(desktop: d, runnable: (_) => true, iconSizes: all), isEmpty);
  });

  test('Linux: fehlender Eintrag, Programm weg, Icon unvollständig', () {
    expect(MenuShortcut.linuxProblems(desktop: null, runnable: (_) => true, iconSizes: all), ['Startmenü-Eintrag fehlt']);
    final d = MenuShortcut.desktopEntry(MenuShortcut.desktopTemplate, '/alt/n8_client');
    final p = MenuShortcut.linuxProblems(desktop: d, runnable: (_) => false, iconSizes: {48, 256});
    expect(p.first, contains('zeigt ins Leere'));
    expect(p.last, contains('Icon-Set unvollständig'));
    expect(p.last, contains('16'));
    expect(MenuShortcut.linuxProblems(desktop: d, runnable: (_) => true, iconSizes: {}), ['Icon fehlt']);
  });

  test('Windows: Verknüpfung fehlt, zeigt ins Leere, Desktop kaputt, alle Benutzer', () {
    expect(MenuShortcut.windowsStatus([]).text, 'Startmenü-Verknüpfung fehlt');
    expect(MenuShortcut.windowsStatus([
      {'where': 'user', 'ok': false, 'icon': true}
    ]).text, 'Startmenü-Verknüpfung zeigt ins Leere');
    final s = MenuShortcut.windowsStatus([
      {'where': 'user', 'ok': true, 'icon': true},
      {'where': 'desk', 'ok': false, 'icon': false},
    ]);
    expect(s.ok, isFalse);
    expect(s.problems, ['Desktop-Verknüpfung zeigt ins Leere']);
    final a = MenuShortcut.windowsStatus([
      {'where': 'all', 'ok': true, 'icon': true}
    ]);
    expect(a.ok, isTrue);
    expect(a.text, contains('alle Benutzer'));
  });
}
