import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ink.dart';

const List<double> _penSizes = [1.5, 2.5, 3.5, 5, 7, 10];
const List<double> _hlSizes = [10, 14, 18, 24, 32, 40];
const List<double> _eraserSizes = [8, 12, 16, 22, 30, 40];

/// The strip of tools and colours under the top bar.
class InkToolRow extends StatelessWidget {
  const InkToolRow({
    super.key,
    required this.model,
    this.onSettingsChanged,
    this.currentPage,
  });

  final InkModel model;
  final VoidCallback? onSettingsChanged;
  final int Function()? currentPage;

  Widget _tool(BuildContext context, InkTool t, IconData icon, String tip) {
    final selected = model.tool == t;
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tip,
      isSelected: selected,
      icon: Icon(icon),
      style: selected
          ? IconButton.styleFrom(
              backgroundColor: cs.primary.withAlpha(45),
              foregroundColor: cs.primary,
            )
          : null,
      onPressed: () {
        final again = selected;
        model.setTool(t);
        if (again &&
            (t == InkTool.pen ||
                t == InkTool.highlighter ||
                t == InkTool.eraser)) {
          showPenPanel(context, model, onSettingsChanged);
        }
      },
    );
  }

  Widget _dot(BuildContext context, int i) {
    final c = model.palette[i];
    final selected = model.color == c;
    final primary = Theme.of(context).colorScheme.primary;
    return ReorderableDelayedDragStartListener(
      key: ValueKey('swatch$i'),
      index: i,
      child: GestureDetector(
        onTap: () {
          if (selected) {
            showColorPanel(context, model, i, onSettingsChanged);
          } else {
            model.color = c;
            onSettingsChanged?.call();
          }
        },
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? primary : Colors.grey.withAlpha(120),
                width: selected ? 3 : 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final t = model.tool;
        final showColors = t == InkTool.pen || t == InkTool.highlighter;
        return Material(
          color: cs.surfaceContainerHigh,
          child: SizedBox(
            height: 54,
            child: Row(
              children: [
                const SizedBox(width: 8),
                _tool(context, InkTool.scroll, Icons.pan_tool_alt_outlined,
                    'Scroll / zoom'),
                _tool(context, InkTool.pen, Icons.edit_outlined,
                    'Pen (tap again for pen settings)'),
                _tool(context, InkTool.highlighter, Icons.highlight,
                    'Highlighter'),
                _tool(context, InkTool.eraser, Icons.auto_fix_normal, 'Eraser'),
                _tool(context, InkTool.lasso, Icons.highlight_alt,
                    'Select (draw a loop around your ink)'),
                if (t == InkTool.lasso && model.clipboard.isNotEmpty)
                  IconButton(
                    tooltip: 'Paste on this page',
                    icon: const Icon(Icons.content_paste),
                    onPressed: currentPage == null
                        ? null
                        : () => model.paste(currentPage!()),
                  ),
                Container(
                  width: 1,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: cs.outlineVariant,
                ),
                if (showColors)
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: ReorderableListView.builder(
                            scrollDirection: Axis.horizontal,
                            buildDefaultDragHandles: false,
                            itemExtent: 36,
                            itemCount: model.palette.length,
                            onReorder: (o, n) {
                              if (n > o) n -= 1;
                              model.reorderPalette(o, n);
                              onSettingsChanged?.call();
                            },
                            itemBuilder: (context, i) => _dot(context, i),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Make your own colour',
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () async {
                            await pickCustomColor(context, model);
                            onSettingsChanged?.call();
                          },
                        ),
                      ],
                    ),
                  )
                else
                  const Spacer(),
                Container(
                  width: 1,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: cs.outlineVariant,
                ),
                IconButton(
                  tooltip: 'Scribble over ink with the pen to erase it',
                  isSelected: model.scribbleErase,
                  icon: const Icon(Icons.gesture),
                  style: model.scribbleErase
                      ? IconButton.styleFrom(
                          backgroundColor: cs.tertiary.withAlpha(50))
                      : null,
                  onPressed: () {
                    model.setScribbleErase(!model.scribbleErase);
                    onSettingsChanged?.call();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    avatar: const Icon(Icons.touch_app, size: 18),
                    label: const Text('Pen only'),
                    tooltip:
                        'On: only the pen draws and fingers scroll/zoom. Off: fingers draw too.',
                    selected: model.stylusOnly,
                    onSelected: (v) {
                      model.setStylusOnly(v);
                      onSettingsChanged?.call();
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Adds a brand new colour to the strip (sliders).
Future<void> pickCustomColor(BuildContext context, InkModel model) {
  int cur = model.color;
  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final int r = (cur >> 16) & 0xFF, g = (cur >> 8) & 0xFF, b = cur & 0xFF;
        void setRgb(int nr, int ng, int nb) {
          cur = 0xFF000000 | (nr << 16) | (ng << 8) | nb;
          setLocal(() {});
        }

        Widget slider(String label, int v, ValueChanged<double> f) => Row(
              children: [
                SizedBox(width: 20, child: Text(label)),
                Expanded(
                  child: Slider(
                      value: v.toDouble(), min: 0, max: 255, onChanged: f),
                ),
              ],
            );

        return AlertDialog(
          title: const Text('Make your own colour'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: Color(cur),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                slider('R', r, (v) => setRgb(v.toInt(), g, b)),
                slider('G', g, (v) => setRgb(r, v.toInt(), b)),
                slider('B', b, (v) => setRgb(r, g, v.toInt())),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                model.addPaletteColor(cur);
                Navigator.pop(ctx);
              },
              child: const Text('Add colour'),
            ),
          ],
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------------
// Colour panel: wheel, brightness and a before / after circle
// ---------------------------------------------------------------------------

Future<void> showColorPanel(
    BuildContext context, InkModel model, int index, VoidCallback? onChanged) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black26,
    builder: (ctx) => _ColorPanel(model: model, index: index, onChanged: onChanged),
  );
}

class _ColorPanel extends StatefulWidget {
  const _ColorPanel({required this.model, required this.index, this.onChanged});
  final InkModel model;
  final int index;
  final VoidCallback? onChanged;

  @override
  State<_ColorPanel> createState() => _ColorPanelState();
}

class _ColorPanelState extends State<_ColorPanel> {
  late final int _before = widget.model.palette[widget.index];
  late HSVColor _hsv = HSVColor.fromColor(Color(_before));
  static const double _wheel = 220;

  void _apply(HSVColor c) {
    setState(() => _hsv = c);
    widget.model.setPaletteColor(widget.index, c.toColor().toARGB32());
    widget.onChanged?.call();
  }

  void _pick(Offset p) {
    final d = p - const Offset(_wheel / 2, _wheel / 2);
    final sat = (d.distance / (_wheel / 2)).clamp(0.0, 1.0).toDouble();
    final hue = (math.atan2(d.dy, d.dx) * 180 / math.pi + 360) % 360;
    _apply(HSVColor.fromAHSV(1, hue, sat, _hsv.value));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final after = _hsv.toColor();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Colour',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                // before | after
                SizedBox(
                  width: 56,
                  height: 56,
                  child: ClipOval(
                    child: Row(
                      children: [
                        Expanded(child: Container(color: Color(_before))),
                        Expanded(child: Container(color: after)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text('before | after',
                  style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onPanStart: (d) => _pick(d.localPosition),
              onPanUpdate: (d) => _pick(d.localPosition),
              onTapDown: (d) => _pick(d.localPosition),
              child: SizedBox(
                width: _wheel,
                height: _wheel,
                child: CustomPaint(painter: _WheelPainter(_hsv)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.brightness_6, size: 20),
                Expanded(
                  child: Slider(
                    value: _hsv.value.clamp(0.05, 1.0).toDouble(),
                    min: 0.05,
                    max: 1,
                    onChanged: (v) => _apply(_hsv.withValue(v)),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                TextButton(
                  onPressed: widget.model.palette.length > 1
                      ? () {
                          widget.model.removePaletteAt(widget.index);
                          widget.onChanged?.call();
                          Navigator.pop(context);
                        }
                      : null,
                  child: const Text('Remove'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    _apply(HSVColor.fromColor(Color(_before)));
                  },
                  child: const Text('Reset'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.hsv);
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(colors: [
          for (int h = 0; h <= 360; h += 30)
            HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
        ]).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.white, Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Colors.black.withAlpha(((1 - hsv.value) * 255).round()),
    );
    final a = hsv.hue * math.pi / 180;
    final m = c + Offset(math.cos(a), math.sin(a)) * (hsv.saturation * r);
    canvas.drawCircle(m, 9, Paint()..color = Colors.white);
    canvas.drawCircle(
      m,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.black87,
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) => old.hsv != hsv;
}

// ---------------------------------------------------------------------------
// Pen settings panel (felt / fountain / brush / pencil, size, pressure)
// ---------------------------------------------------------------------------

Future<void> showPenPanel(
    BuildContext context, InkModel model, VoidCallback? onChanged) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black12,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, a1, a2) => Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 112, left: 12),
        child: Material(
          elevation: 10,
          borderRadius: BorderRadius.circular(18),
          color: Theme.of(ctx).colorScheme.surface,
          child: SizedBox(
            width: 330,
            child: ListenableBuilder(
              listenable: model,
              builder: (c, _) => _PenPanel(model: model, onChanged: onChanged),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PenPanel extends StatelessWidget {
  const _PenPanel({required this.model, this.onChanged});
  final InkModel model;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = model.tool;
    final sizes = t == InkTool.highlighter
        ? _hlSizes
        : (t == InkTool.eraser ? _eraserSizes : _penSizes);
    int nearest = 0;
    for (int i = 0; i < sizes.length; i++) {
      if ((sizes[i] - model.width).abs() < (sizes[nearest] - model.width).abs()) {
        nearest = i;
      }
    }
    final title = t == InkTool.highlighter
        ? 'Highlighter'
        : (t == InkTool.eraser ? 'Eraser' : 'Pen');
    final variable = t == InkTool.pen &&
        (model.penStyle == InkStyle.fountain ||
            model.penStyle == InkStyle.brush);

    Widget styleButton(InkStyle s, IconData icon, String label) {
      final sel = model.penStyle == s;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            model.setPenStyle(s);
            onChanged?.call();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: sel ? cs.primary.withAlpha(40) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(icon, color: sel ? cs.primary : null),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(title,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 8),
          if (t == InkTool.pen)
            Row(
              children: [
                styleButton(InkStyle.ballpoint, Icons.edit, 'Felt'),
                styleButton(InkStyle.fountain, Icons.create, 'Fountain'),
                styleButton(InkStyle.brush, Icons.brush, 'Brush'),
                styleButton(InkStyle.pencil, Icons.mode_edit_outline, 'Pencil'),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (int i = 0; i < sizes.length; i++)
                GestureDetector(
                  onTap: () {
                    model.width = sizes[i];
                    onChanged?.call();
                  },
                  child: Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == nearest
                          ? cs.primary.withAlpha(40)
                          : Colors.transparent,
                    ),
                    child: Container(
                      width: 4 + i * 2.6,
                      height: 4 + i * 2.6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == nearest ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (variable) ...[
            const SizedBox(height: 10),
            Text(
              'PRESSURE SENSITIVITY   ${(model.pressureSens * 100).round()}%',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
            Slider(
              value: model.pressureSens,
              onChanged: (v) {
                model.setPressureSens(v);
                onChanged?.call();
              },
            ),
          ],
          if (t != InkTool.eraser) ...[
            const SizedBox(height: 6),
            Container(
              height: 96,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
                color: Colors.white,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _PreviewPainter(model),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.model);
  final InkModel model;

  @override
  void paint(Canvas canvas, Size size) {
    final hl = model.tool == InkTool.highlighter;
    final style = hl ? InkStyle.ballpoint : model.penStyle;
    final px = hl ? model.highlighterWidth : model.penWidth;
    final n = 60;
    final pts = <Offset>[];
    final f = <double>[];
    for (int i = 0; i < n; i++) {
      final t = i / (n - 1);
      pts.add(Offset(0.08 + 0.84 * t, 0.5 + 0.26 * math.sin(t * math.pi * 2.4)));
      final s = math.sin(math.pi * t);
      f.add(style == InkStyle.brush
          ? 0.3 + 1.6 * s
          : 0.6 + 0.9 * s * model.pressureSens * 2);
    }
    final stroke = InkStroke(
      hl ? model.highlighterColor : model.penColor,
      px / size.width,
      hl,
      pts: pts,
      style: style.index,
      factors: (style == InkStyle.fountain || style == InkStyle.brush) ? f : null,
    );
    InkPainter([stroke], false).paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter oldDelegate) => true;
}
