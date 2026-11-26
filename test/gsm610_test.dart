// Der Dart-GSM-Codec muss bit-genau dasselbe liefern wie libgsm (WAV49), sonst verstehen sich
// N8 Client, SvxLink, N8 Crosslink und die FRN-Clients nicht. Referenzdaten: tool/make_gsm_fixtures.py

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/frn/gsm610.dart';

Uint8List _read(String n) => File('test/fixtures/$n').readAsBytesSync();

void main() {
  final pcm = Int16List.view(Uint8List.fromList(_read('in.pcm')).buffer);
  final ref = _read('libgsm_wav49.gsm');
  final refDec = Int16List.view(Uint8List.fromList(_read('libgsm_decoded.pcm')).buffer);
  final packets = pcm.length ~/ frnPacketSamples;

  test('Kodierer = libgsm (WAV49), Byte für Byte', () {
    final e = GsmEncoder();
    for (var p = 0; p < packets; p++) {
      final out = e.encodePacket(Int16List.sublistView(pcm, p * 1600, p * 1600 + 1600));
      expect(out, ref.sublist(p * 325, p * 325 + 325), reason: 'Paket $p');
    }
  });

  test('Dekodierer = libgsm (WAV49), Sample für Sample', () {
    final d = GsmDecoder();
    for (var p = 0; p < packets; p++) {
      final out = d.decodePacket(Uint8List.sublistView(ref, p * 325, p * 325 + 325));
      expect(out, refDec.sublist(p * 1600, p * 1600 + 1600), reason: 'Paket $p');
    }
  });

  test('Paketgrößen wie FRN', () {
    expect(frnPacketBytes, 325);
    expect(frnPacketSamples, 1600);
    expect(() => GsmEncoder().encodePacket(Int16List(100)), throwsArgumentError);
  });

  test('schnell genug für Echtzeit (deutlich unter 200 ms je Paket)', () {
    final e = GsmEncoder(), d = GsmDecoder();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 50; i++) {
      d.decodePacket(e.encodePacket(Int16List.sublistView(pcm, 0, 1600)));
    }
    expect(sw.elapsedMilliseconds / 50, lessThan(20));
  });
}
