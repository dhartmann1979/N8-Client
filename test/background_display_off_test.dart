// 1.37.0: Display aus darf den Android-Vordergrunddienst nicht beenden, Netzfehler sind kein „Absturz“.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/log.dart';

void main() {
  test('Vordergrunddienst: kein stopWithTask (Plugin beendet den Dienst sonst bei jedem Display-aus)', () {
    final src = File('lib/core/background.dart').readAsStringSync();
    final code = src.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');
    expect(code, isNot(contains('stopWithTask')));
    // Wegwischen der App beendet den Dienst weiterhin über das Manifest
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:stopWithTask="true"'));
  });

  test('SocketException (errno 103) wird als Netzwerk-Hinweis protokolliert, nicht als Absturz', () {
    final log = AppLog.instance;
    log.crash(
        const SocketException('Software caused connection abort',
            osError: OSError('Software caused connection abort', 103)),
        null);
    final e = log.entries.last;
    expect(e.level, 'warn');
    expect(e.text, startsWith('Netzwerk: Software caused connection abort (errno 103)'));
    expect(e.text, isNot(contains('Absturz')));
    log.crash(StateError('kaputt'), null);
    expect(log.entries.last.text, startsWith('Absturz:'));
  });
}
