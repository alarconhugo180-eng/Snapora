import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:snapora/capture.dart';
import 'package:snapora/editor.dart';
import 'package:snapora/strings.dart';
import 'package:snapora/upload.dart';
import 'package:image/image.dart' as img;

Future<Frame> example() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawColor(Colors.white, BlendMode.src);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 400, 600),
    Paint()..color = Colors.black,
  );
  final pic = rec.endRecording();
  final image = await pic.toImage(800, 600);
  pic.dispose();
  return Frame(image, const [Rect.fromLTWH(0, 0, 800, 600)]);
}

void main() {
  testWidgets(
    'Custom palette accepts mouse and HEX and persists the selected color',
    (tester) async {
      final frame = (await tester.runAsync(example))!;
      addTearDown(frame.image.dispose);
      var settings = const Settings();
      await tester.pumpWidget(
        MaterialApp(
          home: Editor(
            frame: frame,
            settings: settings,
            close: () {},
            onExport: (_) async {},
            upload: (_) async => '',
            onColors: (colors) =>
                settings = settings.update(customColors: colors),
          ),
        ),
      );
      await tester.dragFrom(const Offset(100, 80), const Offset(540, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Color and width'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom color'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('hue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('saturation')));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller!.text, '#408080');
      await tester.enterText(field, '#abcd');
      await tester.pumpAndSettle();
      expect(find.text('#RRGGBB'), findsOneWidget);
      await tester.enterText(field, '#123abc');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      expect(find.byTooltip('#123ABC'), findsOneWidget);
      expect(
        Settings.decode(settings.update(lang: 'ru').encode()).customColors,
        [0xff123abc],
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Line'));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 200), const Offset(100, 50));
      await tester.pumpAndSettle();
      final art = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<Art>()
          .single;
      expect(art.marks.single.color.toARGB32(), 0xff123abc);
    },
  );
  testWidgets('Negative monitor origins map to virtual screen pixels', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktop, (call) async {
      if (call.method != 'capture') return null;
      return [
        4,
        2,
        -2,
        -1,
        [
          [-2, -1, 0, 1],
          [0, 0, 2, 1],
        ],
        Uint8List.fromList(
          List.filled(8, [0, 0, 255, 255]).expand((v) => v).toList(),
        ),
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktop, null));
    final frame = await tester.runAsync(Frame.capture);
    expect(frame!.screens, [
      const Rect.fromLTWH(0, 0, 2, 2),
      const Rect.fromLTWH(2, 1, 2, 1),
    ]);
    final data = await tester.runAsync(() => frame.image.toByteData());
    expect(data!.getUint32(0), 0xff0000ff);
    frame.image.dispose();
  });
  testWidgets('Crop, resize, move, line, undo and redo', (tester) async {
    final f = await tester.runAsync(example);
    addTearDown(f!.image.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Editor(
          frame: f,
          settings: const Settings(),
          close: () {},
          onExport: (_) async {},
          upload: (_) async => '',
        ),
      ),
    );
    Art current() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<Art>()
        .single;
    await tester.dragFrom(const Offset(100, 80), const Offset(540, 400));
    await tester.pumpAndSettle();
    expect(current().area, const Rect.fromLTRB(100, 80, 640, 480));
    await tester.dragFrom(const Offset(100, 80), const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(current().area, const Rect.fromLTRB(120, 100, 640, 480));
    await tester.dragFrom(const Offset(250, 160), const Offset(20, 30));
    await tester.pumpAndSettle();
    expect(current().area, const Rect.fromLTRB(140, 130, 660, 510));
    await tester.tap(find.byTooltip('Line'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(150, 150), const Offset(100, 70));
    await tester.pumpAndSettle();
    expect(current().marks.single.tool, Msg.line);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(current().marks, isEmpty);
    await tester.tap(find.byTooltip('Square'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(240, 240), const Offset(100, 50));
    await tester.pumpAndSettle();
    expect(current().marks.single.points.last, const Offset(290, 290));
    await tester.tap(find.byTooltip('Number'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(250, 260));
    await tester.tapAt(const Offset(300, 260));
    await tester.pumpAndSettle();
    expect(current().marks.skip(1).map((m) => m.label), ['1', '2']);
    await tester.tap(find.byTooltip('Text'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(350, 300));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Snapora');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(current().marks.last.label, 'Snapora');
    final original = current().marks.last.points.first;
    final count = current().marks.length;
    final selection = current().area;
    const delta = Offset(-40, 60);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    final grab = original + const Offset(14, 10);
    await mouse.addPointer(location: const Offset(200, 200));
    await mouse.moveTo(grab);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pan_tool_outlined), findsOneWidget);
    expect(
      tester
          .widgetList<MouseRegion>(
            find.ancestor(
              of: find.byWidgetPredicate(
                (w) => w is CustomPaint && w.painter is Art,
              ),
              matching: find.byType(MouseRegion),
            ),
          )
          .any((region) => region.cursor == SystemMouseCursors.click),
      isTrue,
    );
    await mouse.down(grab);
    await mouse.moveTo(grab + delta);
    await tester.pump();
    expect(current().marks.last.points.first, original + delta);
    await mouse.up();
    await mouse.moveTo(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pan_tool_outlined), findsNothing);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(current().area, selection);
    expect(current().marks.length, count);
    expect(current().marks.last.points.first, original + delta);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(current().marks.last.points.first, original);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(current().marks.last.points.first, original + delta);
    await tester.tap(find.byTooltip('Move'));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      original + delta + const Offset(10, 10),
      const Offset(500, 300),
    );
    await tester.pumpAndSettle();
    final moved = current().marks.last;
    expect(current().area, selection);
    expect(
      (moved.points.first & moved.labelSize).bottomRight,
      selection!.bottomRight,
    );
    for (final tool in ['Pen', 'Arrow', 'Rectangle', 'Ellipse', 'Blur']) {
      await tester.tap(find.byTooltip(tool));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 220), const Offset(75, 45));
      await tester.pumpAndSettle();
      expect(current().marks.last.tool.inLanguage('en'), tool);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('Redo after undo', (tester) async {
    final f = await tester.runAsync(example);
    addTearDown(f!.image.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Editor(
          frame: f,
          settings: const Settings(),
          close: () {},
          onExport: (_) async {},
          upload: (_) async => '',
        ),
      ),
    );
    Art current() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<Art>()
        .single;
    await tester.dragFrom(const Offset(100, 80), const Offset(540, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Line'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(220, 220), const Offset(100, 70));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(current().marks.length, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(current().marks, isEmpty);
  });
  test('Cropped output has blur and no toolbar or frame', () async {
    final f = await example();
    final blur = Mark(Msg.blur, Colors.red, 4, const Offset(375, 100))
      ..points.add(const Offset(425, 200));
    final out = await Art(
      f,
      const Rect.fromLTWH(350, 100, 100, 100),
      [blur],
      1,
      Offset.zero,
    ).render();
    expect(out.width, 100);
    expect(out.height, 100);
    final data = (await out.toByteData())!.buffer.asUint8List();
    expect(data[0], 0);
    expect(data[(50 * 100 + 49) * 4], inInclusiveRange(20, 230));
    final png = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
    for (final ext in ['jpg', 'webp']) {
      final bytes = encodeImage((png, ext));
      final decoded = img.decodeImage(bytes)!;
      expect(decoded.width, 100);
      expect(decoded.height, 100);
    }
    out.dispose();
    f.image.dispose();
  });
  test(
    'History deduplicates, caps at 30, and ignores unrelated files',
    () async {
      final dir = await Directory.systemTemp.createTemp('snapora-test-');
      addTearDown(() => dir.delete(recursive: true));
      final h = History(dir);
      final other = await File('${dir.path}/other.png').create();
      for (var i = 0; i < 32; i++) {
        await h.add(Uint8List.fromList([i]));
      }
      await h.add(Uint8List.fromList([31]));
      final files = await h.files();
      expect(files.length, 30);
      expect((await files.last.readAsBytes()).single, 2);
      expect(await other.exists(), isTrue);
    },
  );
}
