// N8 Client – FRN-Client im Die-N8schicht-Design für Windows, macOS, Linux, Android und iOS.

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'core/app_controller.dart';
import 'core/log.dart';
import 'theme/n8_theme.dart';
import 'ui/pages/home_shell.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      AppLog.instance.crash(d.exception, d.stack);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      AppLog.instance.crash(e, s);
      return true;
    };
    final app = AppController();
    await app.init();
    // Vorführmodus ohne Server (für Screenshots und Schulungen): N8_DEMO=1
    final env = Platform.environment;
    if (env['N8_DEMO'] == '1') app.loadDemo(transmitting: env['N8_DEMO_TX'] == '1', preset: env['N8_PRESET']);
    runApp(N8ClientApp(app, initialTab: env['N8_TAB'] ?? 'funk', initialSettings: env['N8_SETTINGS'] ?? 'account'));
  }, (e, s) => AppLog.instance.crash(e, s));
}

class N8ClientApp extends StatelessWidget {
  final AppController app;
  final String initialTab;
  final String initialSettings;
  const N8ClientApp(this.app, {super.key, this.initialTab = 'funk', this.initialSettings = 'account'});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final look = app.look;
        return N8Scope(
          look: look,
          child: MaterialApp(
            title: 'N8 Client',
            debugShowCheckedModeBanner: false,
            theme: look.materialTheme(),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(look.scale)),
                child: N8Scope(look: look, child: child!),
              );
            },
            home: HomeShell(app, initialTab: initialTab, initialSettings: initialSettings),
          ),
        );
      },
    );
  }
}
