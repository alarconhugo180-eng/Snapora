import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'capture.dart';
import 'color_picker.dart';
import 'strings.dart';
import 'upload.dart';

const _mint = Color(0xff69edc4);
const _dark = Color(0xff191e24);
const tools = {
  Msg.move: Icons.open_with,
  Msg.pen: Icons.edit_outlined,
  Msg.arrow: Icons.north_east,
  Msg.line: Icons.show_chart,
  Msg.rect: Icons.crop_16_9,
  Msg.square: Icons.crop_square,
  Msg.circle: Icons.circle_outlined,
  Msg.text: Icons.title,
  Msg.number: Icons.format_list_numbered,
  Msg.blur: Icons.blur_on,
};

class Mark {
  final Msg tool;
  final Color color;
  final double width;
  final List<Offset> points;
  final String label;
  Mark(this.tool, this.color, this.width, Offset start, [this.label = ''])
    : points = [start];
  TextPainter layoutLabel() {
    final badge = tool == Msg.number;
    final dark = color.computeLuminance() > .5;
    return TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: 'Segoe UI',
          fontWeight: FontWeight.w700,
          fontSize: (badge ? 14 : 17) + width * 2,
          color: badge ? (dark ? Colors.black : Colors.white) : color,
          shadows: badge
              ? null
              : const [Shadow(color: Colors.black54, blurRadius: 3)],
        ),
      ),
      textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(label)
          ? TextDirection.rtl
          : TextDirection.ltr,
    )..layout();
  }

  Size? _cachedSize;
  Size get labelSize => _cachedSize ??= measureLabel();
  Size measureLabel() {
    final painter = layoutLabel();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  Mark placed(Offset position, Rect area) {
    final size = labelSize;
    final anchor = Offset(
      position.dx.clamp(
        area.left,
        math.max(area.left, area.right - size.width),
      ),
      position.dy.clamp(
        area.top,
        math.max(area.top, area.bottom - size.height),
      ),
    );
    return Mark(tool, color, width, anchor, label).._cachedSize = size;
  }

  void paint(Canvas c, ui.Image image) {
    final a = points.first, b = points.last;
    final box = Rect.fromPoints(a, b);
    final p = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    switch (tool) {
      case Msg.pen:
        if (points.length == 1 || (points.length == 2 && a == b)) {
          c.drawCircle(a, width / 2, p..style = PaintingStyle.fill);
        } else {
          c.drawPath(Path()..addPolygon(points, false), p);
        }
      case Msg.line:
        c.drawLine(a, b, p);
      case Msg.arrow:
        final v = b - a;
        if (v.distance < 1) return;
        final tip = v / v.distance * math.min(width * 4 + 9, v.distance * .6);
        final wing = Offset(-tip.dy, tip.dx) * .45;
        c.drawLine(a, b - tip * .72, p);
        c.drawPath(
          Path()..addPolygon([b, b - tip + wing, b - tip - wing], true),
          p..style = PaintingStyle.fill,
        );
      case Msg.rect:
      case Msg.square:
        c.drawRect(box, p);
      case Msg.circle:
        c.drawOval(box, p);
      case Msg.blur:
        if (box.isEmpty) return;
        c.save();
        c.clipRect(box);
        c.drawImage(
          image,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: width * 3 + 8,
              sigmaY: width * 3 + 8,
              tileMode: TileMode.clamp,
            ),
        );
        c.restore();
      case Msg.text:
      case Msg.number:
        final badge = tool == Msg.number;
        final painter = layoutLabel();
        final size = painter.size;
        if (badge) {
          c.drawCircle(
            a,
            math.max(size.height, size.width) / 2 + 5,
            p..style = PaintingStyle.fill,
          );
        }
        painter.paint(
          c,
          badge ? a - Offset(size.width / 2, size.height / 2) : a,
        );
        painter.dispose();
      default:
        break;
    }
  }
}

List<Offset> handles(Rect r) => [
  r.topLeft,
  r.topCenter,
  r.topRight,
  r.centerRight,
  r.bottomRight,
  r.bottomCenter,
  r.bottomLeft,
  r.centerLeft,
];

class Art extends CustomPainter {
  final Frame frame;
  final Rect? area;
  final List<Mark> marks;
  final double scale;
  final Offset origin;
  Art(this.frame, this.area, this.marks, this.scale, this.origin);
  void content(Canvas c) {
    c.drawImage(frame.image, Offset.zero, Paint());
    for (final m in marks) {
      m.paint(c, frame.image);
    }
  }

  Future<ui.Image> render() async {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final r = area!;
    c.translate(-r.left, -r.top);
    c.clipRect(r);
    content(c);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(r.width.round(), r.height.round());
    } finally {
      picture.dispose();
    }
  }

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.translate(origin.dx, origin.dy);
    c.scale(scale);
    c.clipRect(frame.bounds);
    c.drawImage(frame.image, Offset.zero, Paint());
    final r = area;
    if (r != null) {
      c.save();
      c.clipRect(r);
      for (final m in marks) {
        m.paint(c, frame.image);
      }
      c.restore();
    }
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(frame.bounds);
    if (r != null) path.addRect(r);
    c.drawPath(path, Paint()..color = Colors.black.withValues(alpha: .55));
    c.restore();
    if (r == null) return;
    final border = Rect.fromPoints(
      r.topLeft * scale + origin,
      r.bottomRight * scale + origin,
    );
    final edge = Paint()
      ..color = _mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    c.drawRect(border, edge);
    for (final h in handles(border)) {
      final box = Rect.fromCenter(center: h, width: 9, height: 9);
      c.drawRect(box, Paint()..color = Colors.white);
      c.drawRect(
        box,
        edge
          ..color = _dark
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(Art old) => true;
}

class Editor extends StatefulWidget {
  const Editor({
    super.key,
    required this.frame,
    required this.settings,
    this.onColors,
    required this.close,
    required this.upload,
    required this.onExport,
  });
  final Frame frame;
  final Settings settings;
  final ValueChanged<List<int>>? onColors;
  final void Function() close;
  final Future<String> Function(Uint8List) upload;
  final Future<void> Function(Uint8List) onExport;
  @override
  State<Editor> createState() => _EditorState();
}

typedef _Edit = ({int index, Mark? before, Mark after});

class _EditorState extends State<Editor> {
  Rect? area, initial;
  Msg tool = Msg.move;
  final marks = <Mark>[];
  final undo = <_Edit>[], redo = <_Edit>[];
  ({int index, Mark original})? moving;
  Mark? hovered;

  int textAt(Offset local) {
    final p = (local - origin) / scale;
    if (area?.contains(p) != true) return -1;
    return marks.lastIndexWhere(
      (m) =>
          m.tool == Msg.text &&
          (m.points.first & m.labelSize).inflate(4 / scale).contains(p),
    );
  }

  void hover(Offset local) {
    if (active != null) return;
    final index = textAt(local);
    final hit = index < 0 ? null : marks[index];
    if (hit != hovered) setState(() => hovered = hit);
  }

  Mark? draft;
  Color color = const Color(0xffff524c);
  late List<int> customColors = widget.settings.customColors;
  double width = 4, scale = 1;
  Offset origin = Offset.zero, start = Offset.zero, last = Offset.zero;
  int? active;
  int grip = -1;
  bool busy = false;
  String t(Msg m) => widget.settings.t(m);
  Rect get bounds => widget.frame.bounds;
  Art get art => Art(widget.frame, area, [...marks, ?draft], scale, origin);
  @override
  void initState() {
    super.initState();
    if (!widget.frame.live) area = bounds;
  }

  Offset point(Offset p, Rect r) {
    final v = (p - origin) / scale;
    return Offset(
      v.dx.roundToDouble().clamp(r.left, r.right),
      v.dy.roundToDouble().clamp(r.top, r.bottom),
    );
  }

  void undoMark() {
    if (busy || undo.isEmpty || active != null) return;
    setState(() {
      final edit = undo.removeLast();
      if (edit.before == null) {
        marks.removeLast();
      } else {
        marks[edit.index] = edit.before!;
      }
      redo.add(edit);
      hovered = null;
    });
  }

  void redoMark() {
    if (busy || redo.isEmpty || active != null) return;
    setState(() {
      final edit = redo.removeLast();
      if (edit.before == null) {
        marks.add(edit.after);
      } else {
        marks[edit.index] = edit.after;
      }
      undo.add(edit);
      hovered = null;
    });
  }

  void commit(Mark m) {
    undo.add((index: marks.length, before: null, after: m));
    marks.add(m);
    redo.clear();
  }

  void down(PointerDownEvent e) {
    if (busy || active != null || e.buttons != 1) return;
    final p = point(e.localPosition, bounds);
    final r = area;
    initial = r;
    start = last = p;
    final index = textAt(e.localPosition);
    hovered = null;
    if (index >= 0) {
      setState(() {
        moving = (index: index, original: marks[index]);
        active = e.pointer;
        grip = -1;
      });
      return;
    }
    grip = r == null
        ? -1
        : handles(r).indexWhere((h) => (h - p).distance * scale < 10);
    if (grip < 0 && r != null && r.contains(p)) {
      if (tool == Msg.move) {
        grip = 8;
      } else if (tool == Msg.text) {
        addText(p);
        return;
      } else if (tool == Msg.number) {
        setState(
          () => commit(
            Mark(
              tool,
              color,
              width,
              p,
              '${marks.where((m) => m.tool == Msg.number).length + 1}',
            ),
          ),
        );
        return;
      } else {
        draft = Mark(tool, color, width, p);
      }
    }
    active = e.pointer;
    if (grip < 0 && draft == null) area = null;
    setState(() {});
  }

  void drag(PointerEvent e) {
    if (active != e.pointer) return;
    var p = point(e.localPosition, draft == null ? bounds : area!);
    last = p;
    final move = moving;
    if (move != null) {
      marks[move.index] = move.original.placed(
        move.original.points.first + (p - start),
        area!,
      );
    } else if (draft != null) {
      if (tool == Msg.square) {
        final d = p - start;
        final n = math.min(d.dx.abs(), d.dy.abs());
        p = start + Offset(n * d.dx.sign, n * d.dy.sign);
      }
      if (tool != Msg.pen) draft!.points.length = 1;
      draft!.points.add(p);
    } else if (grip == 8) {
      final r = initial!, d = p - start;
      final shift = Offset(
        d.dx.clamp(-r.left, bounds.right - r.right),
        d.dy.clamp(-r.top, bounds.bottom - r.bottom),
      );
      area = r.shift(shift);
    } else if (grip >= 0) {
      final r = initial!;
      area = Rect.fromPoints(handles(r)[(grip + 4) % 8], p);
      if (grip == 1 || grip == 5) {
        area = Rect.fromLTRB(r.left, area!.top, r.right, area!.bottom);
      }
      if (grip == 3 || grip == 7) {
        area = Rect.fromLTRB(area!.left, r.top, area!.right, r.bottom);
      }
    } else {
      area = Rect.fromPoints(start, p);
    }
    setState(() {});
  }

  void end(PointerEvent e) {
    if (active != e.pointer) return;
    if (e is PointerUpEvent) {
      drag(e);
      if (draft != null) {
        commit(draft!);
      }
      if (area == null || area!.shortestSide < 2) area = initial;
    } else {
      area = initial;
    }
    final move = moving;
    if (move != null) {
      final after = marks[move.index];
      if (e is PointerUpEvent &&
          after.points.first != move.original.points.first) {
        undo.add((index: move.index, before: move.original, after: after));
        redo.clear();
      } else {
        marks[move.index] = move.original;
      }
      moving = null;
      final index = textAt(e.localPosition);
      hovered = index < 0 ? null : marks[index];
    }
    active = null;
    draft = null;
    setState(() {});
  }

  Future<void> addText(Offset p) async {
    var label = '';
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(Msg.text)),
        content: TextField(
          autofocus: true,
          maxLines: 4,
          onChanged: (v) => label = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t(Msg.close)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, label.trim()),
            child: Text(t(Msg.done)),
          ),
        ],
      ),
    );
    if (text != null && text.isNotEmpty && mounted) {
      setState(
        () => commit(Mark(Msg.text, color, width, p, text).placed(p, area!)),
      );
    }
  }

  Future<void> palette() async {
    Widget swatches(List<int> values, StateSetter refresh) => Wrap(
      children: [
        for (final v in values)
          SizedBox.square(
            dimension: 36,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: colorHex(Color(v)),
              onPressed: () {
                setState(() => color = Color(v));
                refresh(() {});
              },
              icon: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(v),
                  border: Border.all(color: Colors.white38),
                ),
                child: v == color.toARGB32()
                    ? Icon(
                        Icons.check,
                        size: 18,
                        color: color.computeLuminance() > .4
                            ? Colors.black
                            : Colors.white,
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(t(Msg.style)),
          scrollable: true,
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                swatches(const [
                  0xffff524c,
                  0xffffb345,
                  0xffffe442,
                  0xff69edc4,
                  0xff28bb63,
                  0xff43baff,
                  0xff805fff,
                  0xffed59bf,
                  0xffffffff,
                  0xff000000,
                ], refresh),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.palette_outlined),
                  label: Text(t(Msg.customColor)),
                  onPressed: () async {
                    final picked = await showDialog<Color>(
                      context: ctx,
                      builder: (_) => ColorPicker(initial: color, t: t),
                    );
                    if (picked == null || !mounted || !ctx.mounted) return;
                    setState(() {
                      color = picked;
                      customColors = {
                        picked.toARGB32(),
                        ...customColors,
                      }.take(8).toList();
                    });
                    refresh(() {});
                    widget.onColors?.call(customColors);
                  },
                ),
                if (customColors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(t(Msg.customColors)),
                  swatches(customColors, refresh),
                ],
                Slider(
                  value: width,
                  min: 1,
                  max: 20,
                  divisions: 19,
                  onChanged: (n) {
                    setState(() => width = n);
                    refresh(() {});
                  },
                ),
                Container(height: width, width: 130, color: color),
                Text('${colorHex(color)}   ·   ${width.round()} px'),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t(Msg.done)),
            ),
          ],
        ),
      ),
    );
  }

  void notice(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> export(Msg action) async {
    if (busy || area == null || active != null) return;
    setState(() => busy = true);
    try {
      String? path;
      if (action == Msg.saveImage) {
        final format = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(t(action)),
            children: [
              for (final ext in ['png', 'jpg', 'webp'])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, ext),
                  child: Text(ext.toUpperCase()),
                ),
            ],
          ),
        );
        if (format == null) return;
        final location = await getSaveLocation(
          suggestedName:
              'Snapora-${DateTime.now().millisecondsSinceEpoch}.$format',
          acceptedTypeGroups: [
            XTypeGroup(label: format.toUpperCase(), extensions: [format]),
          ],
        );
        if (location == null) return;
        path = location.path;
        if (!path.toLowerCase().endsWith('.$format')) {
          path = '$path.$format';
          // The system dialog only confirmed the exact path it returned.
          await File(path).create(exclusive: true);
        }
      }
      final out = await art.render();
      late Uint8List bytes;
      String? url;
      try {
        bytes = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List();
        if (action == Msg.copyImage) {
          final rgba = (await out.toByteData())!.buffer.asUint8List();
          if (await desktop.invokeMethod<bool>('clipboard', [
                out.width,
                out.height,
                rgba,
              ]) !=
              true) {
            throw StateError('clipboard');
          }
        }
      } finally {
        out.dispose();
      }
      if (path != null) await saveImage(path, bytes);
      if (action == Msg.upload) url = await widget.upload(bytes);
      await widget.onExport(bytes);
      if (!mounted) return;
      if (url != null) {
        try {
          await Clipboard.setData(ClipboardData(text: url));
        } catch (_) {}
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(widget.settings.host.label),
            content: SelectableText(url!, textDirection: TextDirection.ltr),
            actions: [
              TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: url!)),
                child: Text(t(Msg.copy)),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t(Msg.done)),
              ),
            ],
          ),
        );
      }
      if (mounted) widget.close();
    } on UploadError catch (e) {
      if (mounted) notice(e.message);
    } catch (_) {
      if (mounted) notice(t(Msg.error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget bar(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: _dark,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: Colors.white24),
      boxShadow: const [BoxShadow(blurRadius: 14, color: Colors.black38)],
    ),
    child: Padding(padding: const EdgeInsets.all(5), child: child),
  );
  Widget button(
    Msg msg,
    IconData icon,
    VoidCallback? tap, {
    bool selected = false,
  }) => SizedBox.square(
    dimension: 39,
    child: IconButton(
      tooltip: t(msg),
      padding: EdgeInsets.zero,
      onPressed: tap,
      style: IconButton.styleFrom(
        backgroundColor: selected ? _mint : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: msg == Msg.line
          ? Transform.rotate(
              angle: -math.pi / 4,
              child: const Icon(Icons.horizontal_rule),
            )
          : Icon(
              icon,
              size: 22,
              color: msg == Msg.style
                  ? color
                  : selected
                  ? _dark
                  : null,
            ),
    ),
  );
  Widget toolbar() => bar(
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in tools.entries)
          button(
            item.key,
            item.value,
            () => setState(() => tool = item.key),
            selected: tool == item.key,
          ),
        const SizedBox(width: 32, child: Divider(height: 10)),
        button(Msg.style, Icons.circle, palette),
      ],
    ),
  );
  Widget actions(bool compact) => bar(
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(Msg.undo, Icons.undo, undo.isEmpty ? null : undoMark),
        button(Msg.redo, Icons.redo, redo.isEmpty ? null : redoMark),
        const SizedBox(width: 10),
        for (final m in [Msg.copyImage, Msg.saveImage, Msg.upload])
          if (compact)
            button(
              m,
              m == Msg.upload
                  ? Icons.cloud_upload_outlined
                  : m == Msg.saveImage
                  ? Icons.save_outlined
                  : Icons.copy,
              () => export(m),
              selected: m == Msg.upload,
            )
          else
            TextButton.icon(
              onPressed: () => export(m),
              style: TextButton.styleFrom(
                foregroundColor: m == Msg.upload ? _dark : Colors.white,
                backgroundColor: m == Msg.upload ? _mint : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              icon: Icon(
                m == Msg.upload
                    ? Icons.cloud_upload_outlined
                    : m == Msg.saveImage
                    ? Icons.save_outlined
                    : Icons.copy,
                size: 20,
              ),
              label: Text(
                m == Msg.upload
                    ? '${t(m)} · ${widget.settings.host.label}'
                    : t(m),
              ),
            ),
        button(Msg.close, Icons.close, widget.close),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff0b1016),
    body: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!busy) widget.close();
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): undoMark,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): redoMark,
        const SingleActivator(LogicalKeyboardKey.keyC, control: true): () =>
            export(Msg.copyImage),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            export(Msg.saveImage),
        const SingleActivator(LogicalKeyboardKey.keyU, control: true): () =>
            export(Msg.upload),
      },
      child: Focus(autofocus: true, child: LayoutBuilder(builder: layout)),
    ),
  );
  Widget layout(BuildContext context, BoxConstraints box) {
    final size = box.biggest;
    if (size.shortestSide < 96) return const SizedBox.shrink();
    final live = widget.frame.live;
    final padding = live ? 0.0 : math.min(85.0, size.shortestSide * .16);
    scale = math.min(
      (size.width - padding * 2) / bounds.width,
      (size.height - padding * 2) / bounds.height,
    );
    origin = size.center(Offset.zero) - bounds.center * scale;
    Rect project(Rect r) => Rect.fromPoints(
      origin + r.topLeft * scale,
      origin + r.bottomRight * scale,
    );
    final screens = live
        ? widget.frame.screens.map(project).toList()
        : [Offset.zero & size];
    final r = area;
    final selection = r == null ? null : project(r);
    final label = moving == null ? hovered : marks[moving!.index];
    final highlight = label == null
        ? null
        : project(label.points.first & label.labelSize).inflate(4);
    final target = origin + last * scale;
    final monitor = screens.firstWhere(
      (m) => m.contains(target),
      orElse: () => screens.first,
    );
    final view = monitor.deflate(8);
    final compact = view.width < 720;
    final w = math.min(view.width, compact ? 260.0 : 665.0);
    final h = math.min(view.height, 452.0);
    double x(double n, double width) =>
        n.clamp(view.left, math.max(view.left, view.right - width));
    double y(double n, double height) =>
        n.clamp(view.top, math.max(view.top, view.bottom - height));
    final right = selection?.right ?? 0, bottom = selection?.bottom ?? 0;
    final tx = x(
      right + 63 <= view.right
          ? right + 12
          : ((selection?.left ?? 0) > view.left + 63
                ? selection!.left - 63
                : view.right - 51),
      51,
    );
    final ay = y(
      bottom + 72 <= view.bottom
          ? bottom + 12
          : ((selection?.top ?? 0) > view.top + 72
                ? selection!.top - 70
                : view.bottom - 60),
      60,
    );
    final ax = x(right - w, w);
    var ty = y(selection?.top ?? 0, h);
    var available = h;
    if (Rect.fromLTWH(tx, ty, 51, h).overlaps(Rect.fromLTWH(ax, ay, w, 58))) {
      final above = ay - view.top - 6;
      final below = view.bottom - ay - 64;
      available = math.min(h, math.max(above, below)).clamp(1.0, h);
      ty = above >= below
          ? math.min(ty, ay - available - 6)
          : math.max(ty, ay + 64);
    }
    return Stack(
      children: [
        Positioned.fill(
          child: MouseRegion(
            onEnter: (e) => hover(e.localPosition),
            onHover: (e) => hover(e.localPosition),
            onExit: (_) {
              if (hovered != null && active == null) {
                setState(() => hovered = null);
              }
            },
            cursor: highlight != null
                ? SystemMouseCursors.click
                : tool == Msg.move && area != null
                ? SystemMouseCursors.move
                : SystemMouseCursors.precise,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: down,
              onPointerMove: drag,
              onPointerUp: end,
              onPointerCancel: end,
              child: CustomPaint(painter: art),
            ),
          ),
        ),
        if (highlight != null) ...[
          Positioned.fromRect(
            rect: highlight,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: const Color(0xff69eac7),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Positioned(
            left: x(highlight.left, 24),
            top: y(
              highlight.top >= view.top + 24
                  ? highlight.top - 24
                  : highlight.bottom,
              24,
            ),
            child: const IgnorePointer(
              child: CircleAvatar(
                radius: 12,
                backgroundColor: Color(0xff69eac7),
                child: Icon(
                  Icons.pan_tool_outlined,
                  size: 16,
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ],
        if (r == null && active == null)
          for (final screen in screens) ...[
            Positioned.fromRect(
              rect: screen,
              child: IgnorePointer(
                child: Align(
                  alignment: const Alignment(0, -0.8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 65),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: bar(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 8),
                            const Icon(Icons.crop_free, color: _mint),
                            const SizedBox(width: 10),
                            Text('Snapora   ·   ${t(Msg.select)}   ·   Esc  '),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: screen.top + 10,
              right: size.width - screen.right + 10,
              child: bar(button(Msg.close, Icons.close, widget.close)),
            ),
          ],
        if (selection != null && r != null) ...[
          Positioned(
            left: x(selection.left, 140),
            top: y(selection.top - 39, 32),
            child: IgnorePointer(
              child: bar(
                Text(
                  ' ${r.width.round()} × ${r.height.round()} ',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          if (active == null) ...[
            if (selection.top - view.top > 48 && selection.width > 290)
              Positioned(
                left: x(right - 120, 120),
                top: selection.top - 43,
                child: IgnorePointer(
                  child: bar(
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.crop_free, size: 20, color: _mint),
                        Text(
                          '  Snapora  ',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              left: tx,
              top: ty,
              width: 51,
              height: available,
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(child: toolbar()),
              ),
            ),
            Positioned(
              left: ax,
              top: ay,
              width: w,
              height: 58,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: actions(compact),
                ),
              ),
            ),
          ],
        ],
        if (busy) ...[
          const ModalBarrier(dismissible: false, color: Colors.black45),
          Positioned.fromRect(
            rect: monitor,
            child: const Center(child: CircularProgressIndicator()),
          ),
        ],
      ],
    );
  }
}
