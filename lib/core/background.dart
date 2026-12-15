// Hintergrundbetrieb: Der N8 Client bleibt verbunden, hört mit und lässt sich per PTT-Taste (Bluetooth) bedienen,
// auch wenn er nicht im Vordergrund ist.
//
// • Android: Vordergrunddienst mit Dauer-Benachrichtigung („N8 Client verbunden – Raum …“). Er hält den Prozess,
//   die Netzwerkverbindung (WLAN-Sperre) und die CPU (Wake-Lock) wach; Diensttypen mediaPlayback, microphone und
//   connectedDevice (Android 14+ verlangt sie). Die eigentliche Arbeit (FRN, Audio) läuft weiter im Haupt-Isolate.
// • iOS: Hintergrundmodus „audio“ (Info.plist) – solange die Audioausgabe läuft, bleibt die App aktiv.
// • Windows, macOS, Linux: läuft ohnehin weiter, wenn das Fenster minimiert oder verdeckt ist.

import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';

@pragma('vm:entry-point')
void n8ForegroundStart() {
  FlutterForegroundTask.setTaskHandler(_N8TaskHandler());
}

class _N8TaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}
  @override
  void onRepeatEvent(DateTime timestamp) {}
  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
  // 1.66.0: Knopf „Beenden“ in der Benachrichtigung – die Oberfläche (Haupt-Isolate) beendet den Client
  @override
  void onNotificationButtonPressed(String id) {
    if (id == BackgroundService.quitButton) FlutterForegroundTask.sendDataToMain(BackgroundService.quitButton);
  }
}

class BackgroundService {
  bool _inited = false;
  bool running = false;
  String error = '';

  static bool get supported => Platform.isAndroid;

  /// Kennung des Benachrichtigungs-Knopfs „Beenden“ (1.66.0).
  static const quitButton = 'n8_quit';
  static const _buttons = [NotificationButton(id: quitButton, text: 'Beenden')];
  void Function()? _onQuit;
  void _onData(Object data) {
    if (data == quitButton) _onQuit?.call();
  }

  /// „Beenden“ aus der Benachrichtigung an [onQuit] weiterleiten (einmal beim Start aufrufen).
  void listenQuit(void Function() onQuit) {
    if (!supported) return;
    _onQuit = onQuit;
    try {
      FlutterForegroundTask.initCommunicationPort();
      FlutterForegroundTask.addTaskDataCallback(_onData);
    } catch (_) {}
  }

  void _init() {
    if (_inited) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'n8_client_verbindung',
        channelName: 'FRN-Verbindung',
        channelDescription: 'Hält die Verbindung zum FRN-Server, während der N8 Client im Hintergrund läuft.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
        allowAutoRestart: false,
        // 1.37.0: KEIN stopWithTask mehr. flutter_foreground_task 11 hängt bei stopWithTask=true einen Beobachter an,
        // der den Dienst beendet, sobald keine Activity mehr „resumed“ ist – also bei JEDEM Display-aus und App-Wechsel.
        // Damit fielen Wake-Lock und WLAN-Sperre weg, Android fror die App ein, die FRN-Verbindung lief in die
        // Zeitüberschreitung („Absturz immer, wenn das Display ausgeht“). Ohne den Wert gilt android:stopWithTask aus
        // dem Manifest: Wegwischen der App beendet den Dienst weiterhin, Display aus nicht.
      ),
    );
    _inited = true;
  }

  bool _withLocation = false;

  /// Startet bzw. aktualisiert den Vordergrunddienst (nur Android).
  /// [location]: APRS-Positionsmeldung an – Dienst auch als Standort-Dienst anmelden (GPS bei Display aus).
  Future<void> start(String title, String text, {bool location = false}) async {
    if (!supported) return;
    try {
      _init();
      if (await FlutterForegroundTask.checkNotificationPermission() != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
      final loc = location && (await Permission.locationWhenInUse.isGranted);
      if (await FlutterForegroundTask.isRunningService && loc && !_withLocation) {
        // APRS wurde eingeschaltet: Dienst mit Standort-Art neu starten (lässt sich nicht nachträglich ergänzen)
        await FlutterForegroundTask.stopService();
      }
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.updateService(notificationTitle: title, notificationText: text, notificationButtons: _buttons);
        running = true;
        _shown = '$title\n$text';
        return;
      }
      final mic = await Permission.microphone.isGranted;
      final bt = await Permission.bluetoothConnect.isGranted;
      final types = <ForegroundServiceTypes>[
        ForegroundServiceTypes.mediaPlayback,
        if (mic) ForegroundServiceTypes.microphone,
        if (bt) ForegroundServiceTypes.connectedDevice,
        if (loc) ForegroundServiceTypes.location,
      ];
      _withLocation = loc;
      final r = await FlutterForegroundTask.startService(
        serviceId: 4711,
        serviceTypes: types,
        notificationTitle: title,
        notificationText: text,
        notificationButtons: _buttons,
        callback: n8ForegroundStart,
      );
      running = r is ServiceRequestSuccess;
      _shown = running ? '$title\n$text' : '';
      error = r is ServiceRequestFailure ? '${r.error}' : '';
    } catch (e) {
      running = false;
      error = '$e';
    }
  }

  /// Läuft der Dienst wirklich? (Android kann ihn beenden, ohne dass die App davon erfährt.)
  Future<bool> get isRunning async {
    if (!supported) return false;
    try {
      return await FlutterForegroundTask.isRunningService;
    } catch (_) {
      return false;
    }
  }

  String _shown = '';

  /// 1.78.0: nur bei geänderter Anzeige – bis 1.77 wurde die Benachrichtigung bei jeder Stationsliste neu gesetzt
  /// (Android baut sie dann jedes Mal neu auf, auf langsamen PoCs spürbar).
  Future<void> update(String title, String text) async {
    if (!supported || !running) return;
    final key = '$title\n$text';
    if (key == _shown) return;
    try {
      await FlutterForegroundTask.updateService(notificationTitle: title, notificationText: text, notificationButtons: _buttons);
      _shown = key;
    } catch (_) {}
  }

  Future<void> stop() async {
    if (!supported) return;
    try {
      if (await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
    } catch (_) {}
    running = false;
  }

  /// Akku-Optimierung für den N8 Client abschalten (sonst kann Android die Verbindung trotzdem kappen).
  Future<bool> requestBatteryExemption() async {
    if (!supported) return true;
    try {
      if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return true;
      return await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    } catch (_) {
      return false;
    }
  }

  Future<bool> get batteryExempt async {
    if (!supported) return true;
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return false;
    }
  }
}
