// Gepufferter Leser über einem TCP-Strom: exakt n Byte oder eine Zeile lesen.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

class ByteReader {
  final List<int> _buf = [];
  int _pos = 0;
  int received = 0;
  Completer<void>? _waiter;
  bool _closed = false;
  Object? _error;
  late final StreamSubscription<Uint8List> _sub;

  ByteReader(Stream<Uint8List> stream) {
    _sub = stream.listen(
      (d) {
        received += d.length;
        _buf.addAll(d);
        _wake();
      },
      onError: (Object e) {
        _error = e;
        _closed = true;
        _wake();
      },
      onDone: () {
        _closed = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  void _wake() {
    final w = _waiter;
    _waiter = null;
    w?.complete();
  }

  int get available => _buf.length - _pos;

  void _compact() {
    if (_pos > 65536) {
      _buf.removeRange(0, _pos);
      _pos = 0;
    }
  }

  Future<void> _wait(Duration timeout) {
    if (_closed) {
      throw _error ?? const SocketClosed();
    }
    _waiter ??= Completer<void>();
    return _waiter!.future.timeout(timeout);
  }

  Future<Uint8List> readExactly(int n, {Duration timeout = const Duration(seconds: 30)}) async {
    while (available < n) {
      await _wait(timeout);
    }
    final out = Uint8List.fromList(_buf.sublist(_pos, _pos + n));
    _pos += n;
    _compact();
    return out;
  }

  Future<int> readByte({Duration timeout = const Duration(seconds: 30)}) async {
    while (available < 1) {
      await _wait(timeout);
    }
    final b = _buf[_pos++];
    _compact();
    return b;
  }

  /// Liest bis einschließlich \n und gibt die Zeile ohne \r\n zurück (Latin-1 bzw. UTF-8, wenn gültig).
  Future<String> readLine({Duration timeout = const Duration(seconds: 20)}) async {
    while (true) {
      final i = _buf.indexOf(10, _pos);
      if (i >= 0) {
        var end = i;
        if (end > _pos && _buf[end - 1] == 13) end--;
        // manche Server enden Zeilen mit „\n\r“: das \r gehört noch zur vorigen Zeile
        var start = _pos;
        if (start < end && _buf[start] == 13) start++;
        final bytes = _buf.sublist(start, end);
        _pos = i + 1;
        _compact();
        return decodeFrnText(bytes);
      }
      if (available > 1 << 20) throw const FormatException('Zeile zu lang');
      await _wait(timeout);
    }
  }

  /// Alles verwerfen, was bis jetzt (und in den nächsten [settle]) ankommt – zum Wiederaufsetzen nach einem
  /// unverständlichen Paket. Gibt die verworfenen Bytes zurück (für das Protokoll).
  Future<List<int>> drain({Duration settle = const Duration(milliseconds: 300)}) async {
    final out = <int>[];
    while (true) {
      out.addAll(_buf.sublist(_pos));
      _pos = _buf.length;
      _compact();
      try {
        await _wait(settle);
      } on TimeoutException {
        return out;
      }
    }
  }

  Future<void> cancel() => _sub.cancel();
}

/// FRN-Server senden Text meist als Latin-1 (Windows-1252), neuere teils UTF-8.
String decodeFrnText(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } catch (_) {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

class SocketClosed implements Exception {
  const SocketClosed();
  @override
  String toString() => 'Verbindung geschlossen';
}
