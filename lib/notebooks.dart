import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart' as pdfw;
import 'package:pdf/widgets.dart' as pw;

import 'shelf.dart';
import 'store.dart';

enum NotebookTemplate { blank, dotted, lined, grid }

class NotebookSpec {
  NotebookSpec({
    required this.title,
    required this.template,
    required this.paper,
    required this.landscape,
    required this.size,
    required this.cover,
  });
  final String title;
  final NotebookTemplate template;
  final int paper; // 0xAARRGGBB
  final bool landscape;
  final String size; // A4, A5, Letter
  final int cover;
}

const List<int> paperColors = [
  0xFFFFFFFF, 0xFFF2F2F2, 0xFFE3E3E3, 0xFFFFF6DC, 0xFFFFE9E6,
  0xFFE6F0FA, 0xFFE8F4E5,
];

const Map<String, (double, double)> _sizes = {
  'A4': (595, 842),
  'A5': (420, 595),
  'Letter': (612, 792),
};

String templateLabel(NotebookTemplate t) {
  switch (t) {
    case NotebookTemplate.blank:
      return 'Blank';
    case NotebookTemplate.dotted:
      return 'Dotted';
    case NotebookTemplate.lined:
      return 'Lined';
    case NotebookTemplate.grid:
      return 'Grid';
  }
}

/// A PDF with [pages] empty sheets drawn in the chosen style.
Future<Uint8List> buildNotebookPdf(
  NotebookSpec spec, {
  int pages = 1,
  double? width,
  double? height,
}) async {
  final base = _sizes[spec.size] ?? _sizes['A4']!;
  final w = width ?? (spec.landscape ? base.$2 : base.$1);
  final h = height ?? (spec.landscape ? base.$1 : base.$2);
  final paper = pdfw.PdfColor.fromInt(spec.paper);
  final lineColor = pdfw.PdfColor.fromInt(0xFFA9B8CC);
  final doc = pw.Document();
  for (int p = 0; p < pages; p++) {
    doc.addPage(
      pw.Page(
        pageFormat: pdfw.PdfPageFormat(w, h),
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.SizedBox.expand(
          child: pw.CustomPaint(
            painter: (canvas, size) {
              canvas
                ..setFillColor(paper)
                ..drawRect(0, 0, size.x, size.y)
                ..fillPath();
              canvas
                ..setStrokeColor(lineColor)
                ..setLineWidth(0.6);
              switch (spec.template) {
                case NotebookTemplate.lined:
                  for (double y = size.y - 90; y > 40; y -= 28) {
                    canvas.drawLine(40, y, size.x - 40, y);
                  }
                  canvas.strokePath();
                  break;
                case NotebookTemplate.grid:
                  for (double x = 0; x <= size.x; x += 20) {
                    canvas.drawLine(x, 0, x, size.y);
                  }
                  for (double y = 0; y <= size.y; y += 20) {
                    canvas.drawLine(0, y, size.x, y);
                  }
                  canvas.strokePath();
                  break;
                case NotebookTemplate.dotted:
                  canvas.setFillColor(lineColor);
                  for (double x = 20; x < size.x; x += 20) {
                    for (double y = 20; y < size.y; y += 20) {
                      canvas.drawEllipse(x, y, 1.1, 1.1);
                    }
                  }
                  canvas.fillPath();
                  break;
                case NotebookTemplate.blank:
                  break;
              }
            },
          ),
        ),
      ),
    );
  }
  return doc.save();
}

/// Writes a new notebook into the notebooks folder and returns its path.
Future<String> createNotebookFile(NotebookSpec spec) async {
  var name = spec.title.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  if (name.isEmpty) name = 'Notebook';
  final dir = await Store.notebooks();
  final path = await Store.uniquePathIn(dir, '$name.pdf');
  final bytes = await buildNotebookPdf(spec);
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}

String notebookTitle(String path) {
  final n = Store.baseName(path);
  return n.toLowerCase().endsWith('.pdf') ? n.substring(0, n.length - 4) : n;
}

// ---------------------------------------------------------------------------
// Pretty widgets
// ---------------------------------------------------------------------------

/// A little closed notebook: coloured cover, darker spine.
class NotebookCover extends StatelessWidget {
  const NotebookCover({super.key, required this.color, this.width = 110, this.height = 150});
  final int color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Color(color),
        borderRadius: BorderRadius.circular(width * 0.09),
        boxShadow: const [
          BoxShadow(blurRadius: 8, offset: Offset(0, 3), color: Colors.black26),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: width * 0.14,
            top: 0,
            bottom: 0,
            child: Container(width: width * 0.05, color: Colors.black.withAlpha(35)),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: width * 0.06,
            child: Container(color: Colors.white.withAlpha(30)),
          ),
        ],
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.template, this.paper);
  final NotebookTemplate template;
  final int paper;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Color(paper));
    final p = Paint()
      ..color = const Color(0xFFA9B8CC)
      ..strokeWidth = 0.8;
    switch (template) {
      case NotebookTemplate.blank:
        break;
      case NotebookTemplate.lined:
        for (double y = 10; y < size.height; y += 8) {
          canvas.drawLine(Offset(4, y), Offset(size.width - 4, y), p);
        }
        break;
      case NotebookTemplate.grid:
        for (double x = 0; x < size.width; x += 8) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
        for (double y = 0; y < size.height; y += 8) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        break;
      case NotebookTemplate.dotted:
        for (double x = 6; x < size.width; x += 8) {
          for (double y = 6; y < size.height; y += 8) {
            canvas.drawCircle(Offset(x, y), 0.9, p);
          }
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) =>
      old.template != template || old.paper != paper;
}

Widget _patternTiles({
  required BuildContext context,
  required NotebookTemplate selected,
  required int paper,
  required ValueChanged<NotebookTemplate> onPick,
}) {
  final cs = Theme.of(context).colorScheme;
  return Wrap(
    spacing: 12,
    runSpacing: 8,
    children: [
      for (final t in NotebookTemplate.values)
        GestureDetector(
          onTap: () => onPick(t),
          child: Column(
            children: [
              Container(
                width: 62,
                height: 78,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected == t ? cs.primary : cs.outlineVariant,
                    width: selected == t ? 3 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _PatternPainter(t, paper),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(templateLabel(t), style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
    ],
  );
}

Widget _colorDots({
  required BuildContext context,
  required List<int> colors,
  required int selected,
  required ValueChanged<int> onPick,
  double size = 30,
}) {
  final cs = Theme.of(context).colorScheme;
  return Wrap(
    spacing: 10,
    runSpacing: 8,
    children: [
      for (final c in colors)
        GestureDetector(
          onTap: () => onPick(c),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected == c ? cs.primary : Colors.grey.withAlpha(140),
                width: selected == c ? 3 : 1,
              ),
            ),
            child: selected == c
                ? Icon(Icons.check, size: size * 0.55, color: Colors.black54)
                : null,
          ),
        ),
    ],
  );
}

Widget _label(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );

// ---------------------------------------------------------------------------
// New notebook sheet (like Nebo's)
// ---------------------------------------------------------------------------

Future<NotebookSpec?> showNewNotebookDialog(BuildContext context) {
  final ctl = TextEditingController(text: 'My notebook');
  NotebookTemplate template = NotebookTemplate.lined;
  int paper = paperColors.first;
  int cover = coverColors.first;
  bool landscape = false;
  String size = 'A4';
  return showDialog<NotebookSpec>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final cs = Theme.of(ctx).colorScheme;
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      const Expanded(
                        child: Center(
                          child: Text('New notebook',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(
                          ctx,
                          NotebookSpec(
                            title: ctl.text,
                            template: template,
                            paper: paper,
                            landscape: landscape,
                            size: size,
                            cover: cover,
                          ),
                        ),
                        child: const Text('Create'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NotebookCover(color: cover, width: 104, height: 140),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          children: [
                            TextField(
                              controller: ctl,
                              autofocus: true,
                              decoration: InputDecoration(
                                filled: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                                hintText: 'Name',
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      const Text('Size'),
                                      const Spacer(),
                                      DropdownButton<String>(
                                        value: size,
                                        underline: const SizedBox.shrink(),
                                        items: [
                                          for (final s in _sizes.keys)
                                            DropdownMenuItem(
                                                value: s, child: Text(s)),
                                        ],
                                        onChanged: (v) =>
                                            setLocal(() => size = v ?? size),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 1),
                                  Row(
                                    children: [
                                      const Text('Orientation'),
                                      const Spacer(),
                                      DropdownButton<bool>(
                                        value: landscape,
                                        underline: const SizedBox.shrink(),
                                        items: const [
                                          DropdownMenuItem(
                                              value: false,
                                              child: Text('Portrait')),
                                          DropdownMenuItem(
                                              value: true,
                                              child: Text('Landscape')),
                                        ],
                                        onChanged: (v) => setLocal(
                                            () => landscape = v ?? landscape),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _label(ctx, 'COVER'),
                  _colorDots(
                    context: ctx,
                    colors: coverColors,
                    selected: cover,
                    onPick: (c) => setLocal(() => cover = c),
                  ),
                  _label(ctx, 'PAGE COLOR'),
                  _colorDots(
                    context: ctx,
                    colors: paperColors,
                    selected: paper,
                    onPick: (c) => setLocal(() => paper = c),
                  ),
                  _label(ctx, 'PAGE PATTERN'),
                  _patternTiles(
                    context: ctx,
                    selected: template,
                    paper: paper,
                    onPick: (t) => setLocal(() => template = t),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Change the paper of a whole notebook: returns (pattern, colour).
Future<(NotebookTemplate, int)?> showBackgroundDialog(BuildContext context) {
  NotebookTemplate template = NotebookTemplate.lined;
  int paper = paperColors.first;
  return showDialog<(NotebookTemplate, int)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Page background'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(ctx, 'PAGE COLOR'),
              _colorDots(
                context: ctx,
                colors: paperColors,
                selected: paper,
                onPick: (c) => setLocal(() => paper = c),
              ),
              _label(ctx, 'PAGE PATTERN'),
              _patternTiles(
                context: ctx,
                selected: template,
                paper: paper,
                onPick: (t) => setLocal(() => template = t),
              ),
              const SizedBox(height: 12),
              const Text(
                'This changes every page of the notebook. Your writing stays.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, (template, paper)),
            child: const Text('Apply'),
          ),
        ],
      ),
    ),
  );
}
