// N8 CPS (1.40.0): Tastenfunktionen am Gerät – Tastenbelegung (kurz/lang), Drehknopf, Kanalliste, Tastensperre.
//
// Android meldet eine belegte Taste als Ereignis „navkey“ mit dem Feld „fn“ (Funktions-ID aus codeplug.dart);
// den Unterschied kurz/lang erkennt MainActivity (≥ 0,8 s = lang). Der Drehknopf kommt als fn „enc:+1“/„enc:-1“.
// PTT-Tasten bleiben nativ (wie bisher die PoC-Tasten) und laufen nie durch die Tastensperre.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'codeplug.dart';
import 'settings.dart';

/// Was die Tastenfunktionen vom Rest der App brauchen (AppController; in Tests eine Attrappe).
abstract class KeyHost {
  AppSettings get settings;
  List<String> get rooms;
  String get currentRoom;
  bool get transmitting;
  Future<void> tuneChannel(int server, String room);
  void navKey(String key);
  void notice(String text, {bool warn = false});
  void changeVolume(double delta);
  void toggleMute();
  void cycleStatus();
  void toggleConnect();
  Future<void> toggleTorch();
  Future<bool> launchApp(String pkg);
}

class KeyActions extends ChangeNotifier {
  final KeyHost host;
  KeyActions(this.host);

  /// Tastensperre aktiv (alle Tasten außer PTT und der Sperrtaste selbst).
  bool locked = false;

  /// Vorgewählter Kanal (Index in [channels]) – Anzeige gelb, bis übernommen oder verworfen.
  int? preselect;
  Timer? _commit, _cancel;

  /// Wirksame Kanalliste: eigene Kanäle aus der CPS (ohne „überspringen“) oder die Räume des aktuellen Servers.
  List<Channel> get channels {
    final s = host.settings;
    final own = s.channels.where((c) => !c.skip && c.room.trim().isNotEmpty).toList();
    if (own.isNotEmpty) return own;
    return [for (final r in host.rooms) Channel(r, s.serverIndex, r)];
  }

  /// Index des aktuellen Kanals in [channels], -1 = keiner passt.
  int get current {
    final s = host.settings;
    final l = channels;
    return l.indexWhere((c) => c.server == s.serverIndex && c.room == host.currentRoom);
  }

  /// Kanalnummer für die Anzeige (1-basiert) bzw. 0.
  int get channelNumber => current + 1;

  /// Funktion ausführen. Liefert false, wenn nichts passiert ist (unbekannt oder gesperrt).
  bool run(String fn) {
    if (fn == 'lock') {
      locked = !locked;
      host.notice(locked ? 'Tastensperre an' : 'Tastensperre aus');
      notifyListeners();
      return true;
    }
    if (locked) {
      host.notice('Tasten gesperrt');
      return false;
    }
    switch (fn) {
      case 'none' || 'ptt':
        return false;
      case 'chUp':
        step(1);
      case 'chDown':
        step(-1);
      case 'chHome':
        select(host.settings.homeChannel, instant: true);
      case 'enc:+1' || 'enc:-1':
        if (host.transmitting) return false; // beim Senden gesperrt
        final d = fn.endsWith('+1') ? 1 : -1;
        host.settings.encoder.mode == 'volume' ? host.changeVolume(d * .1) : step(d);
      case 'volUp':
        host.changeVolume(.1);
      case 'volDown':
        host.changeVolume(-.1);
      case 'mute':
        host.toggleMute();
      case 'status':
        host.cycleStatus();
      case 'connect':
        host.toggleConnect();
      case 'lastHeard':
        host.navKey('d2');
      case 'pageNext':
        host.navKey('right');
      case 'pagePrev':
        host.navKey('left');
      case 'menu':
        host.navKey('menu');
      case 'back':
        if (preselect != null) {
          cancelPreselect();
        } else {
          host.navKey('back');
        }
      case 'torch':
        unawaited(host.toggleTorch());
      default:
        if (fn.startsWith('ch:')) {
          final n = int.tryParse(fn.substring(3)) ?? 0;
          if (n < 1) return false;
          select(n - 1, instant: true);
        } else if (fn.startsWith('app:')) {
          unawaited(host.launchApp(fn.substring(4)));
        } else {
          return false;
        }
    }
    return true;
  }

  /// Gesperrt: normale Navigationstasten (ohne Belegung) verwerfen.
  bool blocksNav() {
    if (locked) host.notice('Tasten gesperrt');
    return locked;
  }

  /// Kanal weiterschalten (Drehknopf, Kanal ±) – je nach Einstellung sofort, nach Pause oder mit OK.
  void step(int d, {String? confirm}) {
    final l = channels;
    if (l.isEmpty) return;
    final base = preselect ?? (current < 0 ? (d > 0 ? -1 : 0) : current);
    var n = base + d;
    if (host.settings.encoder.wrap) {
      n %= l.length;
      if (n < 0) n += l.length;
    } else {
      n = n.clamp(0, l.length - 1);
    }
    select(n, confirm: confirm);
  }

  /// Kanal [n] wählen: sofort ([instant]) oder je nach Kanalwechsel-Einstellung bzw. [confirm] vorwählen.
  void select(int n, {bool instant = false, String? confirm}) {
    final l = channels;
    if (l.isEmpty) return;
    n = n.clamp(0, l.length - 1);
    _commit?.cancel();
    _cancel?.cancel();
    final enc = host.settings.encoder;
    final mode = confirm ?? enc.confirm;
    if (instant || mode == 'instant') {
      preselect = null;
      notifyListeners();
      if (n != current) unawaited(host.tuneChannel(l[n].server, l[n].room));
      return;
    }
    preselect = n;
    if (mode == 'delay') {
      _commit = Timer(Duration(milliseconds: enc.delayMs), commitPreselect);
    } else {
      _cancel = Timer(const Duration(seconds: 6), cancelPreselect); // „mit OK“: ohne Bestätigung verwerfen
    }
    notifyListeners();
  }

  /// Vorgewählten Kanal übernehmen (OK in der Mini-Ansicht oder nach der Pause).
  bool commitPreselect() {
    final n = preselect;
    _commit?.cancel();
    _cancel?.cancel();
    if (n == null) return false;
    preselect = null;
    final l = channels;
    if (n < l.length && n != current) unawaited(host.tuneChannel(l[n].server, l[n].room));
    notifyListeners();
    return true;
  }

  void cancelPreselect() {
    _commit?.cancel();
    _cancel?.cancel();
    if (preselect == null) return;
    preselect = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _commit?.cancel();
    _cancel?.cancel();
    super.dispose();
  }
}
