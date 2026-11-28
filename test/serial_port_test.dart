// COM-Port über dart:ffi: Öffnen eines nicht vorhandenen Ports meldet einen verständlichen Fehler, die Port-Liste
// funktioniert, und ioctl lässt sich aufrufen (Pseudo-Terminal, falls vorhanden).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/gateway/serial_port.dart';

void main() {
  test('Nicht vorhandener Port: verständlicher Fehler', () {
    if (!(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) return;
    expect(() => SerialPort.open(Platform.isWindows ? 'COM250' : '/dev/ttyUSB_N8_GIBTSNICHT'), throwsA(isA<SerialException>()));
  });

  test('Port-Liste lässt sich abfragen', () async {
    final l = await listSerialPorts();
    expect(l, isA<List<String>>());
  });

  test('Steuerleitungen setzen und lesen ohne Absturz', () {
    if (!Platform.isLinux) return;
    final tty = File('/dev/ptmx');
    if (!tty.existsSync()) return;
    final p = SerialPort.open('/dev/ptmx');
    p.set(SerialLine.rts, true);
    p.set(SerialLine.rts, false);
    p.inputs(); // Pseudo-Terminal kennt keine Modemleitungen – darf null liefern, aber nicht abstürzen
    p.close();
  });
}
