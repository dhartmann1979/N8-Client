import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/cps_discovery.dart';
import 'package:n8_client/core/cps_service.dart';

void main() {
  test('UDP-Antwort eines Geräts wird gelesen', () {
    final d = parseCpsAnswer(
        utf8.encode(jsonEncode({'n8cps': 1, 'port': 47800, 'app': 'N8 Client', 'version': '1.68.0', 'vendor': 'ELINK', 'model': 'YM-258', 'alias': 'Funk Auto', 'poc': true, 'wlan': true})),
        '192.168.178.57')!;
    expect(d.ip, '192.168.178.57');
    expect(d.name, 'Funk Auto');
    expect(d.title, 'Funk Auto · ELINK YM-258');
    expect(d.detail, '192.168.178.57 · v1.68.0');
    expect(d.poc, isTrue);
    expect(d.base, 'http://192.168.178.57:47800');
  });

  test('Fremde oder kaputte Antworten und Geräte mit WLAN aus werden verworfen', () {
    expect(parseCpsAnswer(utf8.encode('hallo'), '10.0.0.2'), isNull);
    expect(parseCpsAnswer(utf8.encode(jsonEncode({'app': 'N8 Client'})), '10.0.0.2'), isNull); // kein n8cps
    expect(parseCpsAnswer(utf8.encode(jsonEncode({'n8cps': 1, 'app': 'N8 Client', 'wlan': false})), '10.0.0.2'), isNull);
    expect(FoundDevice.fromInfo({'app': 'Etwas anderes'}, '10.0.0.2'), isNull);
    // /cps/info (Absuchen) ohne n8cps, aber vom N8 Client
    final d = FoundDevice.fromInfo({'app': 'N8 Client', 'model': 'PNC380', 'label': 'Hytera PNC380', 'wlan': true}, '10.0.0.9', via: 'scan')!;
    expect(d.name, 'Hytera PNC380');
    expect(d.via, 'scan');
  });

  test('Rundruf erkennen', () {
    expect(CpsService.probeMatches(ascii.encode(cpsProbe)), isTrue);
    expect(CpsService.probeMatches(ascii.encode('N8CPS?2')), isTrue); // spätere Version
    expect(CpsService.probeMatches(ascii.encode('GET / HTTP/1.1')), isFalse);
    expect(CpsService.probeMatches(List.filled(100, 65)), isFalse);
  });

  test('Nur private Netze werden abgesucht, /24 ohne eigene Adresse', () {
    expect(isPrivateV4(InternetAddress('192.168.1.5')), isTrue);
    expect(isPrivateV4(InternetAddress('10.1.2.3')), isTrue);
    expect(isPrivateV4(InternetAddress('172.20.0.1')), isTrue);
    expect(isPrivateV4(InternetAddress('172.40.0.1')), isFalse);
    expect(isPrivateV4(InternetAddress('8.8.8.8')), isFalse);
    final s = sweep24('192.168.1.5');
    expect(s.length, 253);
    expect(s, isNot(contains('192.168.1.5')));
    expect(s.first, '192.168.1.1');
    expect(s.last, '192.168.1.254');
    expect(broadcast24('192.168.1.5'), '192.168.1.255');
  });

  test('Rundruf findet ein antwortendes Gerät', () async {
    RawDatagramSocket? dev;
    try {
      dev = await RawDatagramSocket.bind(InternetAddress.anyIPv4, cpsPort, reuseAddress: true);
    } catch (_) {
      markTestSkipped('UDP-Port $cpsPort belegt');
      return;
    }
    dev.listen((ev) {
      final dg = dev!.receive();
      if (dg == null || !CpsService.probeMatches(dg.data)) return;
      dev.send(utf8.encode(jsonEncode({'n8cps': 1, 'app': 'N8 Client', 'model': 'YM-258', 'wlan': true})), dg.address, dg.port);
    });
    final list = await CpsDiscovery().run(sweep: false, udpWait: const Duration(milliseconds: 600), excludeOwn: false);
    dev.close();
    if (list.isEmpty && (await ownAddresses()).isEmpty) {
      markTestSkipped('kein Netz für Rundruf');
      return;
    }
    expect(list.map((d) => d.model), contains('YM-258'));
  });
}
