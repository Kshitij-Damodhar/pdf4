import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ink.dart';

const List<int> inkPalette = [
  0xFF2B2B2B, 0xFF6E6E6E, 0xFFB5B5B5, 0xFFFFFFFF, 0xFF1E88E5, 0xFF43A047,
  0xFFFDD835, 0xFFE53935, 0xFFAD1457, 0xFF5E35B1, 0xFF4FC3F7, 0xFFF8BBD0,
  0xFFEF8F00, 0xFFEC407A, 0xFF1565C0, 0xFF00897B, 0xFFFFB300, 0xFF00ACC1,
];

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
        if (again && (t == InkTool.pen || t == InkTool.highlighter || t == InkTool.eraser)) {
          showPenPanel(context, model, onSettingsChanged);
        }
      },
    );
  }

  Widget _dot(BuildContext context, int c) {
    final selected = model.color == c;
    return GestureDetector(
      onTap: () {
        model.color = c;
        onSettingsChanged?.call();
      },
      child: Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: Color(c),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.grey.withAlpha(120),
            width: selected ? 3 : 1,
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
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  _tool(context, InkTool.scroll, Icons.pan_tool_alt_outlined,
                      'Scroll / zoom'),
                  _tool(context, InkTool.pen, Icons.edit_outlined,
                      'Pen (tap again for pen settings)'),
                  _tool(context, InkTool.highlighter, Icons.highlight,
                      'Highlighter'),
                  _tool(context, InkTool.eraser, Icons.auto_fix_normal,
                      'Eraser'),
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
                  if (showColors) ...[
                    for (final c in inkPalette) _dot(context, c),
                    for (final c in model.customColors) _dot(context, c),
                    IconButton(
                      tooltip: 'Make your own colour',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () async {
                        await pickCustomColor(context, model);
                        onSettingsChanged?.call();
                      },
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: cs.outlineVariant,
                    ),
                  ],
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
          ),
        );
      },
    );
  }
}

/// Any colour: sliders, and it can be saved next to the ready colours.
Future<void> pickCustomColor(BuildContext context, InkModel model) {
  int cur = model.color;
  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final int r = (cur >> 16) & 0xFF, g = (cur >> 8) & 0xFF, b = cur & 0xFF;
        void setRgb(int nr, int ng, int nb) {
          cur = 0xFF000000 | (nr << 16) | (ng << 8) | nb;
          model.color = cur;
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
              child: const Text('Just use it'),
            ),
            FilledButton(
              onPressed: () {
                if (!model.customColors.contains(cur) &&
                    !inkPalette.contains(cur)) {
                  model.customColors.add(cur);
                }
                model.color = cur;
                Navigator.pop(ctx);
              },
              child: const Text('Save colour'),
            ),
          ],
        );
      },
    ),
  );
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
