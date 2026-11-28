// Funk-Ansicht in eigener Anordnung: Blöcke in einem Raster (12 × 24), das genau die Fläche füllt.
// Bearbeiten-Modus: Blöcke ziehen (auf einen anderen Block ziehen = Plätze tauschen), an der Ecke unten rechts die
// Größe ändern, entfernen, hinzufügen, Vorlagen wählen, Inhalt des Funkgeräts festlegen – alles mit Live-Vorschau.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/layout.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import '../pages/live_panels.dart';
import 'n8_widgets.dart';
import 'perf_panel.dart';
import 'radio_panel.dart';
import 'viz.dart';

class FunkLayoutView extends StatefulWidget {
  final AppController app;
  final String cls; // desktop · tablet · portrait · landscape
  const FunkLayoutView(this.app, {super.key, required this.cls});
  @override
  State<FunkLayoutView> createState() => _FunkLayoutViewState();
}

enum _Op { move, resize }

class _FunkLayoutViewState extends State<FunkLayoutView> {
  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    if (app.layoutEditing) demoBlockMenu(this, app, widget.cls);
  }

  // laufende Geste
  String? _drag;
  _Op _op = _Op.move;
  Rect _startPx = Rect.zero;
  Offset _delta = Offset.zero;
  LayoutBlock? _target; // eingerastete Zielposition
  String? _swapWith; // Ziel liegt auf einem anderen Block: Plätze tauschen
  bool _valid = true;
  String _msg = '';
  Timer? _msgTimer;

  @override
  void dispose() {
    _msgTimer?.cancel();
    super.dispose();
  }

  void _say(String m) {
    setState(() => _msg = m);
    _msgTimer?.cancel();
    _msgTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _msg = '');
    });
  }

  double get _gap {
    final g = app.settings.layoutGap;
    return widget.cls == 'portrait' || widget.cls == 'landscape' ? g * .72 : g;
  }

  Rect _px(LayoutBlock b, Size area) {
    final g = _gap;
    final cw = (area.width + g) / kLayoutCols, ch = (area.height + g) / kLayoutRows;
    return Rect.fromLTWH(b.x * cw, b.y * ch, b.w * cw - g, b.h * ch - g);
  }

  // ------------------------------------------------------------ Gesten
  void _start(LayoutBlock b, _Op op, Size area) {
    setState(() {
      _drag = b.id;
      _op = op;
      _startPx = _px(b, area);
      _delta = Offset.zero;
      _target = b.copy();
      _swapWith = null;
      _valid = true;
    });
    HapticFeedback.selectionClick();
  }

  void _update(FunkLayout layout, Offset d, Size area) {
    final b = layout[_drag!];
    if (b == null) return;
    final g = _gap;
    final cw = (area.width + g) / kLayoutCols, ch = (area.height + g) / kLayoutRows;
    _delta += d;
    final k = blockKind(b.id);
    final t = b.copy();
    String? swap;
    if (_op == _Op.move) {
      t.x = ((_startPx.left + _delta.dx) / cw).round().clamp(0, kLayoutCols - t.w);
      t.y = ((_startPx.top + _delta.dy) / ch).round().clamp(0, kLayoutRows - t.h);
      // Finger bzw. Mauszeiger über einem anderen Block: Plätze tauschen
      final p = _startPx.center + _delta;
      for (final o in layout.blocks) {
        if (o.id == b.id) continue;
        if (_px(o, area).contains(p)) swap = o.id;
      }
    } else {
      t.w = ((_startPx.width + _delta.dx + g) / cw).round().clamp(k.minW, kLayoutCols - t.x);
      t.h = ((_startPx.height + _delta.dy + g) / ch).round().clamp(k.minH, kLayoutRows - t.y);
    }
    final free = t.inBounds && !layout.blocks.any((o) => o.id != b.id && o.overlaps(t));
    final last = _target;
    final changed = last == null || last.x != t.x || last.y != t.y || last.w != t.w || last.h != t.h || swap != _swapWith;
    setState(() {
      _target = t;
      _swapWith = free ? null : swap;
      _valid = free || swap != null;
    });
    if (changed && (free || swap != null)) HapticFeedback.selectionClick();
  }

  Future<void> _end(FunkLayout layout) async {
    final id = _drag, t = _target, swap = _swapWith;
    setState(() {
      _drag = null;
      _target = null;
      _swapWith = null;
    });
    if (id == null || t == null) return;
    final next = layout.copy();
    final a = next[id]!;
    if (swap != null) {
      final b = next[swap]!;
      final (ax, ay, aw, ah) = (a.x, a.y, a.w, a.h);
      a
        ..x = b.x
        ..y = b.y
        ..w = math.max(b.w, blockKind(a.id).minW)
        ..h = math.max(b.h, blockKind(a.id).minH);
      b
        ..x = ax
        ..y = ay
        ..w = math.max(aw, blockKind(b.id).minW)
        ..h = math.max(ah, blockKind(b.id).minH);
      if (!a.inBounds || !b.inBounds || next.blocks.any((o) => o != a && o.overlaps(a)) || next.blocks.any((o) => o != b && o.overlaps(b))) {
        _say('Tauschen geht nicht – die Mindestgröße passt dort nicht hinein.');
        return;
      }
      await app.setLayout(widget.cls, next);
      HapticFeedback.mediumImpact();
      return;
    }
    if (!_valid) {
      _say('Dort ist kein Platz – erst einen Block verkleinern, entfernen oder auf einen Block ziehen zum Tauschen.');
      return;
    }
    a
      ..x = t.x
      ..y = t.y
      ..w = t.w
      ..h = t.h;
    await app.setLayout(widget.cls, next);
  }

  // ------------------------------------------------------------ Aufbau
  @override
  Widget build(BuildContext context) {
    final layout = app.layoutFor(widget.cls);
    final editing = app.layoutEditing;
    final grid = LayoutBuilder(
      builder: (_, c) {
        final area = Size(c.maxWidth, c.maxHeight);
        final kids = <Widget>[
          if (editing)
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _GridPainter(_gap, N8Scope.of(context).accent))),
            ),
        ];
        for (final b in layout.blocks) {
          final dragging = _drag == b.id;
          var r = _px(b, area);
          if (dragging) {
            r = _op == _Op.move
                ? r.shift(_delta)
                : Rect.fromLTWH(r.left, r.top, math.max(40, _startPx.width + _delta.dx), math.max(40, _startPx.height + _delta.dy));
          }
          final child = _BlockFrame(
            kind: blockKind(b.id),
            block: b,
            editing: editing,
            lifted: dragging,
            onMove: (d) => _update(layout, d, area),
            onStart: (op) => _start(b, op, area),
            onEnd: () => _end(layout),
            onMenu: () => showBlockMenu(context, app, widget.cls, b.id),
            onRemove: () async {
              if (layout.blocks.length <= 1) return _say('Ein Block muss bleiben.');
              await app.setLayout(
                widget.cls,
                FunkLayout([
                  for (final o in layout.blocks)
                    if (o.id != b.id) o.copy(),
                ]),
              );
            },
            child: buildBlock(app, widget.cls, b.id, r.size, layout),
          );
          // immer derselbe Widget-Typ mit Schlüssel – sonst ginge die laufende Geste beim Anheben verloren
          kids.add(
            AnimatedPositioned.fromRect(
              key: ValueKey(b.id),
              rect: r,
              duration: dragging ? Duration.zero : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: child,
            ),
          );
        }
        // Ziel beim Ziehen: grün = frei, blau = Plätze tauschen, rot = belegt
        if (_drag != null && _target != null) {
          final swap = _swapWith != null ? layout[_swapWith!] : null;
          final r = _px(swap ?? _target!, area);
          final col = !_valid ? N8Colors.red : (swap != null ? N8Colors.blue : N8Colors.green);
          kids.insert(
            editing ? 1 : 0,
            Positioned.fromRect(
              rect: r,
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: col.withValues(alpha: .14),
                    border: Border.all(color: col.withValues(alpha: .9), width: 2),
                  ),
                  child: Center(
                    child: Text(
                      swap != null ? 'Tauschen mit ${blockKind(swap.id).name}' : (_valid ? '${_target!.w} × ${_target!.h}' : 'belegt'),
                      style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w800, color: col),
                    ),
                  ),
                ),
              ),
            ),
          );
          // gezogener Block über allem
          final i = kids.indexWhere((w) => w.key == ValueKey(_drag));
          if (i >= 0) kids.add(kids.removeAt(i));
        }
        return Stack(clipBehavior: Clip.none, children: kids);
      },
    );
    if (!editing) return grid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EditBar(app: app, cls: widget.cls, layout: layout, onSay: _say),
        if (_msg.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            _msg,
            textAlign: TextAlign.center,
            style: const TextStyle(color: N8Colors.amber, fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(child: grid),
      ],
    );
  }
}

/// Inhalt eines Blocks in der gegebenen Größe.
Widget buildBlock(AppController app, String cls, String id, Size size, FunkLayout layout) {
  final hideKey = app.hidePttButton;
  switch (id) {
    case 'radio':
      final st = app.settings;
      final level = st.rcLevel == 'on' || (st.rcLevel == 'auto' && !layout.has('viz') && !layout.has('stage'));
      // BT-Zeile entfällt, wenn der Zustand der Bluetooth-Taste anderswo steht – nichts doppelt
      final btLine = !(hideKey && (layout.has('stage') || layout.has('ptt') || layout.has('btkey')));
      if (cls == 'landscape' && size.height > size.width * .55) {
        return RadioPanel(app, size: RadioSize.landscape, level: level, btLine: btLine);
      }
      return _RadioBlock(app, level: level, btLine: btLine);
    case 'stage':
      if (hideKey) {
        // BT-Taste statt Bildschirm-Taste: wie gewohnt mit Grafen darunter, sofern es keinen eigenen Grafen-Block gibt
        if (!layout.has('perf') && size.height >= 360) return PerfPanel(app, stage: true);
        return LevelStage(app, hub: false, trailing: QStatusButton(app, height: 30, onLcd: true), footer: BtKeyFooter(app));
      }
      final s = (math.min(size.width - 40, size.height - 104) * .56).clamp(64.0, 210.0);
      return PttCard(app, stage: true, size: s);
    case 'viz':
      return LevelStage(app, hub: false);
    case 'ptt':
      if (hideKey) {
        if (!layout.has('perf') && size.height >= 260) return PerfPanel(app);
        return Glass(padding: const EdgeInsets.all(10), child: Center(child: BtKeyBar(app)));
      }
      if (size.height < 230 && size.width > 300) {
        return PttCard(app, compact: true, size: (size.height - 26).clamp(56.0, 130.0));
      }
      return PttCard(app, size: math.min(size.width * .5, size.height - 90).clamp(56.0, 200.0));
    case 'chat':
      return Glass(child: ChatPanel(app));
    case 'stations':
      return Glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RoomsPanel(app),
            const SizedBox(height: 10),
            Expanded(child: StationsPanel(app)),
          ],
        ),
      );
    case 'perf':
      return PerfPanel(app, graphsOnly: true);
    case 'heard':
      return Glass(child: HeardPanel(app, expand: true));
    case 'btkey':
      return Glass(
        padding: const EdgeInsets.all(10),
        child: Center(child: BtKeyBar(app)),
      );
  }
  return const SizedBox();
}

/// Funkgerät im Block: Ist der Block höher als das Funkgerät, füllt es ihn (Display bzw. Pegel-Display wachsen mit);
/// ist er niedriger, wird es passend verkleinert. Die natürliche Höhe wird unsichtbar gemessen.
class _RadioBlock extends StatefulWidget {
  final AppController app;
  final bool level, btLine;
  const _RadioBlock(this.app, {required this.level, required this.btLine});
  @override
  State<_RadioBlock> createState() => _RadioBlockState();
}

class _RadioBlockState extends State<_RadioBlock> {
  double? _natural;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final app = widget.app;
      final measure = Offstage(
        child: TickerMode(
          enabled: false,
          child: OverflowBox(
            minWidth: w,
            maxWidth: w,
            minHeight: 0,
            maxHeight: double.infinity,
            alignment: Alignment.topCenter,
            child: _Measure(
              onSize: (s) {
                if (_natural == null || (_natural! - s.height).abs() > .5) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _natural = s.height);
                  });
                }
              },
              child: RadioPanel(app, statsInline: false, level: widget.level, btLine: widget.btLine),
            ),
          ),
        ),
      );
      final fits = _natural != null && _natural! <= h;
      return Stack(
        children: [
          measure,
          if (fits)
            Positioned.fill(
              child: RadioPanel(app, statsInline: false, level: widget.level, btLine: widget.btLine, fill: true),
            )
          else
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: w,
                  child: RadioPanel(app, statsInline: false, level: widget.level, btLine: widget.btLine),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Meldet die Größe des Kinds nach dem Layout.
class _Measure extends SingleChildRenderObjectWidget {
  final void Function(Size) onSize;
  const _Measure({required this.onSize, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasure(onSize);
  @override
  void updateRenderObject(BuildContext context, _RenderMeasure r) => r.onSize = onSize;
}

class _RenderMeasure extends RenderProxyBox {
  void Function(Size) onSize;
  _RenderMeasure(this.onSize);
  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}

/// Rahmen eines Blocks: im Bearbeiten-Modus mit Namen, Größe, Entfernen und Griff zum Größe-Ändern.
class _BlockFrame extends StatelessWidget {
  final BlockKind kind;
  final LayoutBlock block;
  final bool editing, lifted;
  final Widget child;
  final void Function(_Op) onStart;
  final void Function(Offset) onMove;
  final VoidCallback onEnd, onRemove, onMenu;
  const _BlockFrame({
    required this.onMenu,
    required this.kind,
    required this.block,
    required this.editing,
    required this.lifted,
    required this.child,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (!editing) return child;
    final c = kind.color;
    return AnimatedScale(
      scale: lifted ? 1.02 : 1,
      duration: const Duration(milliseconds: 140),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Live-Vorschau des Inhalts, im Bearbeiten-Modus nicht bedienbar
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(opacity: lifted ? .75 : .9, child: child),
            ),
          ),
          // Ziehfläche mit farbigem Rahmen
          Positioned.fill(
            child: MouseRegion(
              cursor: lifted ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMenu,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  onMenu();
                },
                onPanStart: (_) => onStart(_Op.move),
                onPanUpdate: (d) => onMove(d.delta),
                onPanEnd: (_) => onEnd(),
                onPanCancel: onEnd,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: c.withValues(alpha: lifted ? .16 : .07),
                    border: Border.all(
                      color: c.withValues(alpha: lifted ? 1 : .75),
                      width: lifted ? 2.5 : 1.6,
                    ),
                    boxShadow: [if (lifted) BoxShadow(color: c.withValues(alpha: .35), blurRadius: 30)],
                  ),
                ),
              ),
            ),
          ),
          // Name und Größe
          Positioned(
            left: 8,
            top: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: const Color(0xFF0B1020).withValues(alpha: .88),
                  border: Border.all(color: c.withValues(alpha: .8)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(kind.icon, size: 14, color: c),
                    const SizedBox(width: 5),
                    Text(
                      kind.name,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${block.w}×${block.h}',
                      style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: c),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Entfernen und Block-Menü (Tauschen, Design, Anzeige)
          Positioned(
            right: 6,
            top: 6,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _RoundHandle(icon: Icons.swap_horiz_rounded, color: c, tip: 'Tauschen, Design, Anzeige', onTap: onMenu),
              const SizedBox(width: 6),
              _RoundHandle(icon: Icons.close_rounded, color: N8Colors.red, tip: 'Block entfernen', onTap: onRemove),
            ]),
          ),
          // Griff: Größe ändern
          Positioned(
            right: -4,
            bottom: -4,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeDownRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => onStart(_Op.resize),
                onPanUpdate: (d) => onMove(d.delta),
                onPanEnd: (_) => onEnd(),
                onPanCancel: onEnd,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: _RoundHandle(icon: Icons.open_in_full_rounded, color: c, tip: 'Größe ändern'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundHandle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tip;
  final VoidCallback? onTap;
  const _RoundHandle({required this.icon, required this.color, required this.tip, this.onTap});
  @override
  Widget build(BuildContext context) {
    final w = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0B1020).withValues(alpha: .92),
        border: Border.all(color: color, width: 1.6),
        boxShadow: [BoxShadow(color: color.withValues(alpha: .35), blurRadius: 10)],
      ),
      child: Icon(icon, size: 16, color: color),
    );
    return Tooltip(
      message: tip,
      child: onTap == null ? w : GestureDetector(onTap: onTap, child: w),
    );
  }
}

/// Punktraster hinter den Blöcken im Bearbeiten-Modus.
class _GridPainter extends CustomPainter {
  final double gap;
  final Color col;
  _GridPainter(this.gap, this.col);
  @override
  void paint(Canvas c, Size s) {
    final cw = (s.width + gap) / kLayoutCols, ch = (s.height + gap) / kLayoutRows;
    final p = Paint()..color = col.withValues(alpha: .28);
    for (var x = 0; x <= kLayoutCols; x++) {
      for (var y = 0; y <= kLayoutRows; y++) {
        c.drawCircle(Offset(x * cw - gap / 2, y * ch - gap / 2), x % 3 == 0 && y % 4 == 0 ? 2.2 : 1.2, p);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.gap != gap || o.col != col;
}

// ------------------------------------------------------------ Werkzeugleiste
class _EditBar extends StatelessWidget {
  final AppController app;
  final String cls;
  final FunkLayout layout;
  final void Function(String) onSay;
  const _EditBar({required this.app, required this.cls, required this.layout, required this.onSay});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    Widget b(String label, IconData icon, VoidCallback onTap, {N8BtnKind kind = N8BtnKind.normal}) => Tooltip(
      message: label,
      child: N8Button(narrow ? '' : label, icon: icon, small: true, kind: kind, onPressed: onTap),
    );
    return Glass(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.dashboard_customize_outlined, color: l.accent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  narrow ? 'Anordnung' : 'Anordnung bearbeiten',
                  softWrap: true,
                  style: TextStyle(fontWeight: FontWeight.w800, color: l.text),
                ),
                Text(
                  narrow ? layoutClassName(cls) : '${layoutClassName(cls)} · ziehen, auf Block ziehen = tauschen, Ecke = Größe, antippen = Menü',
                  softWrap: true,
                  style: TextStyle(fontSize: 11.5, color: l.textDim),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              b('Vorlagen', Icons.auto_awesome_mosaic_outlined, () => showLayoutPresets(context, app, cls)),
              b('Block hinzufügen', Icons.add_box_outlined, () => _addBlock(context)),
              b('Funkgerät', Icons.tune_rounded, () => showRadioContent(context, app)),
              b('Zurücksetzen', Icons.restart_alt_rounded, () async {
                await app.setLayout(cls, null);
                onSay('Standard für ${layoutClassName(cls)} wiederhergestellt.');
              }),
              b('Fertig', Icons.check_rounded, () => app.setLayoutEditing(false), kind: N8BtnKind.primary),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addBlock(BuildContext context) async {
    final missing = blockKinds.where((k) => !layout.has(k.id)).toList();
    if (missing.isEmpty) return onSay('Alle Blöcke sind schon da.');
    final id = await showN8Dialog<String>(
      context,
      title: 'Block hinzufügen',
      subtitle: 'Der Block kommt in den größten freien Bereich – danach ziehen und Größe anpassen.',
      width: 520,
      body: (ctx) {
        final l = N8Scope.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in missing)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pop(ctx, k.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: k.color.withValues(alpha: .16),
                          border: Border.all(color: k.color.withValues(alpha: .7)),
                        ),
                        child: Icon(k.icon, color: k.color, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              k.name,
                              style: TextStyle(fontWeight: FontWeight.w800, color: l.text),
                            ),
                            Text(k.note, style: TextStyle(fontSize: 12, color: l.textDim)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (id == null) return;
    final b = layout.place(id);
    if (b == null) {
      return onSay('Kein freier Platz für „${blockKind(id).name}“ (mind. ${blockKind(id).minW}×${blockKind(id).minH}) – erst einen Block verkleinern.');
    }
    await app.setLayout(cls, FunkLayout([...layout.copy().blocks, b]));
  }
}

// ------------------------------------------------------------ Vorlagen
/// Vorschaubild eines Layouts: farbige Blöcke mit Symbol.
class LayoutThumb extends StatelessWidget {
  final FunkLayout layout;
  final double aspect;
  final bool selected;
  final String? highlight;
  const LayoutThumb(this.layout, {super.key, this.aspect = 16 / 10, this.selected = false, this.highlight});
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspect,
    child: CustomPaint(painter: _ThumbPainter(layout, selected, N8Scope.of(context), highlight)),
  );
}

/// Farbe eines Blocks im aktuellen Farbschema: Grundfarbe des Blocks, zum Akzent des Farbprofils hin gezogen.
Color blockTint(BlockKind k, N8Look l) => Color.lerp(k.color, l.accent, .38)!;

/// Rechteck eines Blocks im Vorschaubild.
Rect thumbRect(LayoutBlock b, Size s) {
  const pad = 6.0, g = 3.0;
  final cw = (s.width - 2 * pad + g) / kLayoutCols, ch = (s.height - 2 * pad + g) / kLayoutRows;
  return Rect.fromLTWH(pad + b.x * cw, pad + b.y * ch, b.w * cw - g, b.h * ch - g);
}

class _ThumbPainter extends CustomPainter {
  final FunkLayout layout;
  final bool selected;
  final N8Look look;
  final String? highlight;
  _ThumbPainter(this.layout, this.selected, this.look, this.highlight);
  Color get accent => look.accent;
  @override
  void paint(Canvas c, Size s) {
    final bg = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12));
    final p = look.preset;
    c.drawRRect(
      bg,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: look.light
              ? [Color.lerp(p.background, p.glow1, .22)!, Color.lerp(p.background, Colors.black, .06)!]
              : [Color.lerp(p.background, p.glow1, .30)!, Color.lerp(p.background, Colors.black, .25)!],
        ).createShader(Offset.zero & s),
    );
    for (final b in layout.blocks) {
      final k0 = blockKind(b.id);
      final col = blockTint(k0, look);
      final hl = highlight == b.id;
      final r = thumbRect(b, s);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(5));
      c.drawRRect(
        rr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(p.background, col, hl ? .85 : .55)!, Color.lerp(p.background, col, hl ? .55 : .28)!],
          ).createShader(r),
      );
      c.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = hl ? 2.4 : 1.2
          ..color = hl ? Colors.white : col.withValues(alpha: .9),
      );
      final sz = (math.min(r.width, r.height) * .42).clamp(7.0, 22.0);
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(k0.icon.codePoint),
          style: TextStyle(fontFamily: k0.icon.fontFamily, package: k0.icon.fontPackage, fontSize: sz, color: look.light ? Colors.black.withValues(alpha: .75) : Colors.white.withValues(alpha: .92)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // Name unter dem Symbol, wenn der Block groß genug ist
      final name = TextPainter(
        text: TextSpan(
          text: k0.name,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: look.light ? Colors.black.withValues(alpha: .7) : Colors.white.withValues(alpha: .85)),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: r.width - 8);
      final withName = r.height > tp.height + name.height + 14 && r.width > 64 && s.width > 240;
      final top = r.center.dy - (withName ? (tp.height + name.height + 2) / 2 : tp.height / 2);
      tp.paint(c, Offset(r.center.dx - tp.width / 2, top));
      if (withName) name.paint(c, Offset(r.center.dx - name.width / 2, top + tp.height + 2));
    }
    c.drawRRect(
      bg,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2.5 : 1
        ..color = selected ? accent : Colors.white.withValues(alpha: .12),
    );
  }

  @override
  bool shouldRepaint(_ThumbPainter o) =>
      o.layout.encode() != layout.encode() || o.selected != selected || o.look.preset != look.preset || o.highlight != highlight;
}

double layoutAspect(String cls) => switch (cls) {
  'portrait' => 9 / 15,
  'landscape' => 19 / 8,
  'tablet' => 4 / 3,
  _ => 16 / 9,
};

/// Vorlagen und eigene Layouts einer Geräteklasse – antippen übernimmt.
Future<void> showLayoutPresets(BuildContext context, AppController app, String cls) => showN8Dialog<void>(
  context,
  title: 'Vorlagen · ${layoutClassName(cls)}',
  subtitle:
      'Antippen übernimmt die Anordnung – danach nach Belieben anpassen. Eigene Layouts lassen sich speichern, '
      'kopieren und auf einem anderen Gerät einfügen.',
  width: 860,
  body: (ctx) => LayoutPresetPicker(app: app, cls: cls, onPicked: () => Navigator.pop(ctx)),
);

class LayoutPresetPicker extends StatefulWidget {
  final AppController app;
  final String cls;
  final VoidCallback? onPicked;
  const LayoutPresetPicker({super.key, required this.app, required this.cls, this.onPicked});
  @override
  State<LayoutPresetPicker> createState() => _LayoutPresetPickerState();
}

class _LayoutPresetPickerState extends State<LayoutPresetPicker> {
  String _name = '';
  String _msg = '';

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app, cls = widget.cls;
    final current = app.layoutFor(cls).encode();
    final aspect = layoutAspect(cls);
    final cardW = cls == 'portrait' ? 130.0 : (cls == 'landscape' ? 230.0 : 190.0);
    Widget card(String name, String note, FunkLayout f, {VoidCallback? onDelete}) {
      final sel = f.encode() == current;
      return SizedBox(
        width: cardW,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            await app.setLayout(cls, f.copy());
            widget.onPicked?.call();
          },
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutThumb(f, aspect: aspect, selected: sel),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w800, color: sel ? l.accent : l.text),
                      ),
                    ),
                    if (onDelete != null)
                      GestureDetector(
                        onTap: onDelete,
                        child: Icon(Icons.delete_outline, size: 18, color: l.textDim),
                      ),
                  ],
                ),
                if (note.isNotEmpty)
                  Text(
                    note,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: l.textDim, height: 1.3),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final saved = app.savedLayouts.where((e) => e.$2 == cls).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(spacing: 10, runSpacing: 14, children: [for (final p in layoutPresets(cls)) card(p.name, p.note, p.layout)]),
        const SizedBox(height: 16),
        Text(
          'EIGENE LAYOUTS',
          style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: l.textDim),
        ),
        const SizedBox(height: 8),
        if (saved.isEmpty) Text('Noch keine gespeichert.', style: TextStyle(fontSize: 12.5, color: l.textDim)),
        Wrap(
          spacing: 10,
          runSpacing: 14,
          children: [
            for (final (n, c, f) in saved)
              card(
                n,
                '',
                f,
                onDelete: () async {
                  await app.deleteSavedLayout(n, c);
                  setState(() {});
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: N8Field(label: 'Aktuelle Anordnung speichern als …', value: _name, hint: 'z. B. Abends im Shack', onChanged: (v) => _name = v),
            ),
            const SizedBox(width: 8),
            N8Button(
              'Speichern',
              icon: Icons.save_outlined,
              onPressed: () async {
                final n = _name.trim().isEmpty ? 'Eigenes Layout ${saved.length + 1}' : _name.trim();
                await app.saveLayoutAs(n, cls);
                setState(() => _msg = '„$n“ gespeichert.');
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button(
              'Kopieren (Text)',
              small: true,
              icon: Icons.copy_rounded,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: 'N8-Layout:$cls:${app.layoutFor(cls).encode()}'));
                setState(() => _msg = 'Anordnung in die Zwischenablage kopiert – auf einem anderen Gerät mit „Einfügen“ übernehmen.');
              },
            ),
            N8Button(
              'Einfügen',
              small: true,
              icon: Icons.content_paste_rounded,
              onPressed: () async {
                final t = (await Clipboard.getData('text/plain'))?.text ?? '';
                final m = RegExp(r'N8-Layout:(\w+):(\{.*\})', dotAll: true).firstMatch(t);
                final f = m == null ? FunkLayout.decode(t) : FunkLayout.decode(m.group(2)!);
                if (f == null) return setState(() => _msg = 'In der Zwischenablage steht keine N8-Anordnung.');
                await app.setLayout(cls, f);
                setState(() => _msg = 'Anordnung übernommen${m != null && m.group(1) != cls ? ' (stammt von ${layoutClassName(m.group(1)!)})' : ''}.');
              },
            ),
          ],
        ),
        if (_msg.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _msg,
            style: TextStyle(color: l.accent, fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ Inhalt des Funkgeräts
Future<void> showRadioContent(BuildContext context, AppController app) => showN8Dialog<void>(
  context,
  title: 'Funkgerät gestalten',
  subtitle: 'Was im Funkgerät stehen soll – die Funk-Ansicht ändert sich sofort.',
  width: 520,
  body: (ctx) => RadioContentEditor(app),
);

class RadioContentEditor extends StatelessWidget {
  final AppController app;
  const RadioContentEditor(this.app, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.settings;
      final l = N8Scope.of(context);
      void set(void Function() f) {
        f();
        app.notify();
        unawaited(app.saveSettings());
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          N8Switch(label: 'LED-Leiste (RX · TX · NET · MIC · BT)', value: s.rcLeds, onChanged: (v) => set(() => s.rcLeds = v)),
          N8Switch(label: 'Zeile ZULETZT (letzte Sprecher)', value: s.rcLast, onChanged: (v) => set(() => s.rcLast = v)),
          N8Switch(
            label: 'Zeile Bluetooth (Taste und Headsets)',
            help: 'Entfällt ohnehin, wenn der Zustand der Bluetooth-Taste in einem eigenen Block steht.',
            value: s.rcBt,
            onChanged: (v) => set(() => s.rcBt = v),
          ),
          N8Switch(label: 'Statistik-Leiste unten', value: s.rcStats, onChanged: (v) => set(() => s.rcStats = v)),
          const SizedBox(height: 8),
          Text(
            'Pegel-Display im Funkgerät',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text),
          ),
          const SizedBox(height: 6),
          N8Seg<String>(items: const [('auto', 'Automatisch'), ('on', 'Immer'), ('off', 'Nie')], value: s.rcLevel, onChanged: (v) => set(() => s.rcLevel = v)),
          const SizedBox(height: 4),
          Text(
            'Automatisch: nur, wenn kein eigener Block „Anzeige“ bzw. „Anzeige mit PTT“ in der Anordnung steht.',
            style: TextStyle(fontSize: 11.5, color: l.textDim),
          ),
          const SizedBox(height: 10),
          N8Slider(
            label: 'Abstand zwischen den Blöcken',
            valueText: '${s.layoutGap.round()} px',
            value: s.layoutGap,
            min: 4,
            max: 28,
            divisions: 12,
            onChanged: (v) {
              s.layoutGap = v;
              app.notify();
            },
            onChangeEnd: (_) => unawaited(app.saveSettings()),
          ),
        ],
      );
    },
  );
}


// ------------------------------------------------------------------ Block-Menü
/// Menü eines Blocks (antippen oder lange drücken): gegen einen anderen Block tauschen, beim Funkgerät das Design,
/// bei Anzeigen die Darstellung „Pegel live“ – jeweils mit Vorschaubildern im aktuellen Farbschema.
Future<void> showBlockMenu(BuildContext context, AppController app, String cls, String id) {
  final k = blockKind(id);
  return showN8Dialog<void>(
    context,
    title: k.name,
    subtitle: '${layoutClassName(cls)} · ${k.note}',
    width: 720,
    body: (ctx) => ListenableBuilder(listenable: app, builder: (_, _) => BlockMenu(app: app, cls: cls, id: id, onDone: () => Navigator.pop(ctx))),
  );
}

class BlockMenu extends StatelessWidget {
  final AppController app;
  final String cls, id;
  final VoidCallback onDone;
  const BlockMenu({super.key, required this.app, required this.cls, required this.id, required this.onDone});

  Widget _label(N8Look l, String t) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 8),
    child: Text(t, style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: l.textDim)),
  );

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final layout = app.layoutFor(cls);
    final viz = id == 'viz' || id == 'stage';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (id == 'radio') ...[
        _label(l, 'DESIGN DES FUNKGERÄTS'),
        ThumbGrid(
          minW: 150,
          aspect: 700 / 290,
          items: [
            for (final r in radioSkins)
              ThumbItem(r.id, r.name, Image.asset('assets/skins/${r.id}.webp', fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [r.body.first, r.lcd.first]))))),
          ],
          selected: app.settings.radioSkin,
          onPick: (v) => unawaited(app.setRadioSkin(v)),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: N8Button('Inhalt des Funkgeräts …', small: true, icon: Icons.tune_rounded, onPressed: () => showRadioContent(context, app)),
        ),
        const SizedBox(height: 12),
      ],
      if (viz || id == 'radio') ...[
        _label(l, 'ANZEIGE „PEGEL LIVE“'),
        ThumbGrid(
          minW: 104,
          aspect: 4 / 3,
          items: [
            for (final v in vizStyles)
              ThumbItem(v.id, v.name, Image.asset('assets/viz/${v.id}.webp', fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(color: Colors.black26, child: Icon(v.icon, color: l.textDim)))),
          ],
          selected: app.settings.vizStyle,
          onPick: (v) {
            app.settings.vizStyle = v;
            unawaited(app.saveSettings());
          },
        ),
        const SizedBox(height: 12),
      ],
      _label(l, 'BLOCK TAUSCHEN GEGEN'),
      ThumbGrid(
        minW: 104,
        aspect: 4 / 3,
        items: [
          for (final o in blockKinds)
            if (o.id != id)
              ThumbItem(o.id, o.name, _KindPreview(o, inView: layout.has(o.id)),
                  badge: layout.has(o.id) ? 'Plätze tauschen' : null),
        ],
        selected: '',
        onPick: (o) async {
          await app.setLayout(cls, layout.exchange(id, o));
          HapticFeedback.mediumImpact();
          onDone();
        },
      ),
      if (layout.blocks.length > 1) ...[
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: N8Button('Block entfernen', small: true, kind: N8BtnKind.danger, icon: Icons.delete_outline, onPressed: () async {
            await app.setLayout(cls, FunkLayout([for (final o in layout.blocks) if (o.id != id) o.copy()]));
            onDone();
          }),
        ),
      ],
    ]);
  }
}

/// Kleine Vorschau eines Block-Typs: Symbol auf getönter Fläche im Farbschema.
class _KindPreview extends StatelessWidget {
  final BlockKind kind;
  final bool inView;
  const _KindPreview(this.kind, {this.inView = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final c = blockTint(kind, l);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(l.preset.background, c, .55)!, Color.lerp(l.preset.background, c, .18)!],
        ),
      ),
      child: Center(child: Icon(kind.icon, size: 30, color: l.light ? Colors.black.withValues(alpha: .7) : Colors.white)),
    );
  }
}

class ThumbItem {
  final String id, name;
  final Widget preview;
  final String? badge;
  const ThumbItem(this.id, this.name, this.preview, {this.badge});
}

/// Raster aus Vorschaubildern mit Namen – für Finger groß genug, Auswahl mit Rahmen im Akzent.
class ThumbGrid extends StatelessWidget {
  final List<ThumbItem> items;
  final String selected;
  final ValueChanged<String> onPick;
  final double minW, aspect;
  const ThumbGrid({super.key, required this.items, required this.selected, required this.onPick, this.minW = 120, this.aspect = 4 / 3});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return LayoutBuilder(builder: (_, c) {
      const gap = 8.0;
      final cols = math.max(2, ((c.maxWidth + gap) / (minW + gap)).floor());
      final w = (c.maxWidth - (cols - 1) * gap) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final i in items)
          SizedBox(
            width: w,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onPick(i.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: selected == i.id ? l.accentSoft : (l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .04)),
                    border: Border.all(color: selected == i.id ? l.accent : l.glassBorder, width: selected == i.id ? 2 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: AspectRatio(aspectRatio: aspect, child: i.preview)),
                    const SizedBox(height: 5),
                    Row(children: [
                      Expanded(
                        child: Text(i.name, softWrap: true, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: l.text, height: 1.2)),
                      ),
                      if (selected == i.id) Icon(Icons.check_circle, size: 15, color: l.accent),
                    ]),
                    if (i.badge != null) Text(i.badge!, style: TextStyle(fontSize: 10.5, color: l.textDim)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

/// Vorschau der Anordnung einer Geräteklasse zum Antippen: ein Block antippen oder lange drücken öffnet sein Menü.
class LayoutPreviewEditor extends StatefulWidget {
  final AppController app;
  final String cls;
  final double maxHeight;
  const LayoutPreviewEditor({super.key, required this.app, required this.cls, this.maxHeight = 320});
  @override
  State<LayoutPreviewEditor> createState() => _LayoutPreviewEditorState();
}

class _LayoutPreviewEditorState extends State<LayoutPreviewEditor> {
  String? _hl;
  @override
  void initState() {
    super.initState();
    demoBlockMenu(this, widget.app, widget.cls);
  }

  String? _hit(FunkLayout layout, Offset p, Size s) {
    for (final b in layout.blocks) {
      if (thumbRect(b, s).contains(p)) return b.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.app.layoutFor(widget.cls);
    final aspect = layoutAspect(widget.cls);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight, maxWidth: widget.maxHeight * aspect),
        child: AspectRatio(
          aspectRatio: aspect,
          child: LayoutBuilder(builder: (_, c) {
            final s = Size(c.maxWidth, c.maxHeight);
            void open(Offset p) {
              final id = _hit(layout, p, s);
              if (id == null) return;
              setState(() => _hl = id);
              showBlockMenu(context, widget.app, widget.cls, id).whenComplete(() {
                if (mounted) setState(() => _hl = null);
              });
            }

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => setState(() => _hl = _hit(layout, d.localPosition, s)),
                onTapCancel: () => setState(() => _hl = null),
                onTapUp: (d) => open(d.localPosition),
                onLongPressStart: (d) {
                  HapticFeedback.mediumImpact();
                  open(d.localPosition);
                },
                child: LayoutThumb(layout, aspect: aspect, selected: true, highlight: _hl),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Vorführung/Screenshots: N8_BLOCKMENU=Block-ID öffnet nach dem Start das Block-Menü (nur mit N8_DEMO=1).
bool _demoMenuShown = false;
void demoBlockMenu(State st, AppController app, String cls) {
  final id = Platform.environment['N8_BLOCKMENU'] ?? '';
  if (!app.demo || id.isEmpty || _demoMenuShown) return;
  _demoMenuShown = true;
  Future<void>.delayed(const Duration(milliseconds: 3500), () {
    if (st.mounted && app.layoutFor(cls).has(id)) showBlockMenu(st.context, app, cls, id);
  });
}
