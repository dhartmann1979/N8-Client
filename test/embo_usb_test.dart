// 1.85.0: Embo Zero (T-Embed) am USB – Codeplug über das Flipper-RPC, gegen eine nachgebildete SD-Karte.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/embo/channel.dart';
import 'package:n8_client/core/embo/embo_usb.dart';
import 'package:n8_client/core/embo/proto/flipper.pb.dart';
import 'package:n8_client/core/embo/proto/storage.pb.dart' as st;
import 'package:n8_client/core/embo/proto/system.pb.dart' as sys;
import 'package:n8_client/core/embo/rpc.dart';

/// Nachgebildeter T-Embed: beantwortet Storage- und Geräteinfo-Anfragen aus [files].
class FakeEmbo implements ByteChannel {
  final files = <String, Uint8List>{};
  final dirs = <String>{'/ext'};
  final _ctrl = StreamController<Uint8List>.broadcast();
  final _dec = FrameDecoder();
  final _writes = <int, BytesBuilder>{};

  @override
  String get name => 'fake';
  @override
  Stream<Uint8List> get input => _ctrl.stream;
  @override
  bool get isOpen => true;
  @override
  void setSignals({bool? dtr, bool? rts}) {}
  @override
  Future<void> close() async => _ctrl.close();

  void _send(Main m) => scheduleMicrotask(() => _ctrl.add(frame(m)));

  @override
  void write(List<int> data) {
    for (final m in _dec.feed(data)) {
      _handle(m);
    }
  }

  void _handle(Main m) {
    final id = m.commandId;
    Main ok() => Main(commandId: id);
    Main err(CommandStatus s) => Main(commandId: id, commandStatus: s);
    if (m.hasSystemDeviceInfoRequest()) {
      _send(
        Main(
          commandId: id,
          hasNext: true,
          systemDeviceInfoResponse: sys.DeviceInfoResponse(key: 'firmware_version', value: '2.8.3'),
        ),
      );
      _send(
        Main(
          commandId: id,
          systemDeviceInfoResponse: sys.DeviceInfoResponse(key: 'hardware_name', value: 'Embo'),
        ),
      );
    } else if (m.hasStorageStatRequest()) {
      final p = m.storageStatRequest.path;
      if (files.containsKey(p)) {
        _send(
          Main(
            commandId: id,
            storageStatResponse: st.StatResponse(
              file: st.File(name: p, size: files[p]!.length),
            ),
          ),
        );
      } else if (dirs.contains(p)) {
        _send(
          Main(
            commandId: id,
            storageStatResponse: st.StatResponse(
              file: st.File(name: p, type: st.File_FileType.DIR),
            ),
          ),
        );
      } else {
        _send(err(CommandStatus.ERROR_STORAGE_NOT_EXIST));
      }
    } else if (m.hasStorageReadRequest()) {
      final f = files[m.storageReadRequest.path];
      _send(
        f == null
            ? err(CommandStatus.ERROR_STORAGE_NOT_EXIST)
            : Main(
                commandId: id,
                storageReadResponse: st.ReadResponse(file: st.File(data: f)),
              ),
      );
    } else if (m.hasStorageWriteRequest()) {
      final w = m.storageWriteRequest;
      (_writes[id] ??= BytesBuilder()).add(w.file.data);
      if (!m.hasNext) {
        files[w.path] = _writes.remove(id)!.takeBytes();
        _send(ok());
      }
    } else if (m.hasStorageMkdirRequest()) {
      final p = m.storageMkdirRequest.path;
      _send(dirs.add(p) ? ok() : err(CommandStatus.ERROR_STORAGE_EXIST));
    } else if (m.hasStorageListRequest()) {
      final d = m.storageListRequest.path;
      final names = files.keys.where((k) => k.startsWith('$d/') && !k.substring(d.length + 1).contains('/'));
      _send(
        Main(
          commandId: id,
          storageListResponse: st.ListResponse(file: [for (final n in names) st.File(name: n.substring(d.length + 1))]),
        ),
      );
    } else if (m.hasStorageDeleteRequest()) {
      _send(files.remove(m.storageDeleteRequest.path) != null ? ok() : err(CommandStatus.ERROR_STORAGE_NOT_EXIST));
    } else if (m.hasStopSession()) {
      _send(ok());
    } else {
      _send(err(CommandStatus.ERROR_NOT_IMPLEMENTED));
    }
  }
}

void main() {
  test('USB-Kennungen des T-Embed', () {
    expect(emboRoleOf(0x303A, 0x1001), EmboPortRole.console);
    expect(emboRoleOf(0x0483, 0x5740), EmboPortRole.bridge);
    expect(emboRoleOf(0x18D1, 0x4EE7), isNull); // Android (ADB)
    expect(emboRoleOf(null, null), isNull);
  });

  test('WLAN-Dateiname wie in der Firmware', () {
    expect(emboWifiFile('Heim/Netz'), 'Heim_Netz.txt');
    expect(emboWifiFile('a' * 40), '${'a' * 33}.txt');
  });

  test('Zusammenführen behält Gerätewerte', () {
    final dev = {
      'n8codeplug': 1,
      'device': {'model': 'x'},
      'password': 'alt',
      'settings': {'emboChannel': 3, 'gwFreq': '446.00625', 'rxVolume': 0.5},
    };
    final m = mergeEmboCodeplug(dev, {
      'n8codeplug': 1,
      'device': {'model': 'y'},
      'password': 'neu',
      'settings': {'rxVolume': 0.8, 'callsign': 'DL0ABC'},
    });
    expect(m['device'], isNull);
    expect(m['password'], 'neu');
    final s = m['settings'] as Map;
    expect(s['emboChannel'], 3);
    expect(s['gwFreq'], '446.00625');
    expect(s['rxVolume'], 0.8);
    expect(s['callsign'], 'DL0ABC');
  });

  test('Codeplug lesen, schreiben, rückgängig und WLAN über das RPC', () async {
    final fake = FakeEmbo();
    fake.dirs.addAll({'/ext/apps_data', '/ext/apps_data/frn'});
    fake.files[emboCodeplug] = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'n8codeplug': 1,
          'password': 'geheim',
          'settings': {
            'emboChannel': 2,
            'account': {'callsign': 'DL1TST'},
          },
        }),
      ),
    );
    final link = EmboUsbLink.withRpc(RpcClient(fake));

    final info = await link.readInfo();
    expect(info['model'], 'T-Embed CC1101');
    expect(info['version'], '2.8.3');
    expect(info['usb'], true);
    expect(await link.open('pc'), isTrue); // keine PIN am Kabel
    expect(link.sendsPassword, isTrue);

    final cp = await link.read();
    expect(cp.password, 'geheim');
    expect(cp.device['model'], 'T-Embed CC1101');

    cp.password = 'neu';
    final r = await link.write(cp);
    expect(r['ok'], true);
    expect(r['password'], true);
    final saved = jsonDecode(utf8.decode(fake.files[emboCodeplug]!)) as Map;
    expect(saved['password'], 'neu');
    expect((saved['settings'] as Map)['emboChannel'], 2, reason: 'Gerätewert bleibt');
    expect(saved['device'], isNull);
    expect(fake.files.containsKey(emboBackup), isTrue);

    await link.undo();
    expect((jsonDecode(utf8.decode(fake.files[emboCodeplug]!)) as Map)['password'], 'geheim');

    final w = await link.wifiConnect('Heimnetz', 'pw123');
    expect(w.ok, isTrue);
    expect(utf8.decode(fake.files['/ext/wifi/Heimnetz.txt']!), 'pw123');
    expect(utf8.decode(fake.files['/ext/wifi/.connect']!), 'Heimnetz');
    final (state, _) = await link.wifi();
    expect(state.saved, ['Heimnetz']);
    final after = await link.wifiForget('Heimnetz');
    expect(after.saved, isEmpty);

    await expectLater(link.learn(true), throwsA(isA<Exception>()));
    await link.close();
  });

  test('Ohne Codeplug auf der SD: Standardwerte', () async {
    final link = EmboUsbLink.withRpc(RpcClient(FakeEmbo()));
    await link.readInfo();
    final cp = await link.read();
    expect(cp.password ?? '', '');
    final r = await link.write(cp);
    expect(r['ok'], true);
    expect(Codeplug.decode(jsonEncode(await link.send('GET', '/cps/codeplug'))).device['model'], 'T-Embed CC1101');
    await link.close();
  });
}
