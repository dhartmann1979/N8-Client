// Update- und Download-Anzeige mit fester Größe: gleiche Höhe und Breite in jeder Phase (Laden, Entpacken, bereit,
// Installieren, Fehler), Zahlen mit fester Ziffernbreite – nichts springt, nichts wird abgeschnitten.

import 'package:material_ui/material_ui.dart';

import '../../core/self_update.dart';
import '../../theme/n8_theme.dart';
import 'n8_widgets.dart';

class UpdateCard extends StatelessWidget {
  final UpdateProgress p;
  final String? action;
  final VoidCallback? onAction;
  final bool compact;
  final bool center; // in der Kopfzeile mittig, in den Einstellungen linksbündig
  const UpdateCard(this.p, {super.key, this.action, this.onAction, this.compact = false, this.center = true});

  static const height = 68.0;

  String _mb(int b) => (b / 1048576).toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final err = p.phase == 'fehler', ready = p.phase == 'bereit', loading = p.phase == 'laden';
    final col = err ? N8Colors.orange : (ready ? N8Colors.green : l.accent);
    final title = switch (p.phase) {
      'laden' => 'Update wird geladen',
      'entpacken' => 'Update wird entpackt',
      'bereit' => 'Update bereit',
      'installieren' => 'Update wird installiert',
      _ => 'Update fehlgeschlagen',
    };
    final ver = p.version.isEmpty ? '' : 'Version ${p.version}';
    final pct = loading && p.total > 0 ? '${(p.fraction * 100).clamp(0, 100).toStringAsFixed(0)} %' : '';
    String detail;
    if (loading) {
      final rate = p.rate;
      final left = rate > 0 && p.total > 0 ? ((p.total - p.got) / rate).round() : -1;
      detail = [
        '${_mb(p.got)}${p.total > 0 ? ' / ${_mb(p.total)}' : ''} MB',
        if (rate > 0) '${(rate / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB/s',
        if (left >= 0) left >= 60 ? 'noch ${left ~/ 60} min ${left % 60} s' : 'noch $left s',
      ].join('  ·  ');
    } else if (ready) {
      detail = 'Installation in einer ruhigen Minute – oder jetzt';
    } else if (err) {
      detail = p.text;
    } else {
      detail = p.phase == 'entpacken' ? 'Dateien werden vorbereitet …' : 'Der Client startet danach neu und verbindet sich wieder';
    }
    final mono = TextStyle(fontFamily: n8Mono, fontFeatures: const [FontFeature.tabularFigures()], fontSize: 11.5, color: l.textDim);
    final ring = SizedBox(
      width: 40,
      height: 40,
      child: Stack(alignment: Alignment.center, children: [
        if (!ready && !err)
          SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              value: loading && p.total > 0 ? p.fraction : null,
              strokeWidth: 3,
              color: col,
              backgroundColor: col.withValues(alpha: .15),
            ),
          ),
        Icon(err ? Icons.error_outline_rounded : (ready ? Icons.check_circle_rounded : Icons.system_update_alt_rounded), size: ready || err ? 30 : 18, color: col),
      ]),
    );
    final card = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(colors: [col.withValues(alpha: .20), col.withValues(alpha: .06)]),
        border: Border.all(color: col.withValues(alpha: .45)),
      ),
      child: Row(children: [
        ring,
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: l.text)),
                    if (ver.isNotEmpty) TextSpan(text: '  $ver', style: TextStyle(fontSize: 12.5, color: l.textDim, fontWeight: FontWeight.w600)),
                  ])),
                ),
              ),
              // feste Breite für die Prozentzahl – der Text daneben springt nicht
              SizedBox(width: 46, child: Text(pct, textAlign: TextAlign.right, style: mono.copyWith(color: l.text, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: loading ? (p.total > 0 ? p.fraction : null) : (ready || err ? 1 : null),
                minHeight: 5,
                color: col,
                backgroundColor: col.withValues(alpha: .15),
              ),
            ),
            const SizedBox(height: 5),
            Tooltip(
              message: p.text,
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(detail, maxLines: 1, style: mono)),
            ),
          ]),
        ),
        if (action != null) ...[
          const SizedBox(width: 12),
          // feste Breite für den Knopf
          SizedBox(
            width: compact ? 44 : 150,
            child: compact
                ? Tooltip(message: action!, child: N8Button('', icon: ready ? Icons.download_done_rounded : Icons.chevron_right_rounded, small: true, onPressed: onAction))
                : N8Button(action!, small: true, expand: true, kind: ready ? N8BtnKind.primary : N8BtnKind.normal, onPressed: onAction),
          ),
        ],
      ]),
    );
    return Align(alignment: center ? Alignment.center : Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: card));
  }
}
