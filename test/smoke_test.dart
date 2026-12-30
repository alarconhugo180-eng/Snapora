import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapora/main.dart';
import 'package:snapora/strings.dart';
import 'package:snapora/upload.dart';

class Memory extends SettingsStore {
  Memory(this.data);
  Settings data;
  @override
  Future<Settings> load() async => Settings.decode(data.encode());
  @override
  Future<void> save(Settings value) async {
    data = value;
  }
}

Future<void> start(WidgetTester tester, Memory store) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storeProvider.overrideWithValue(store)],
      child: const SnaporaApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('English defaults, edit provider and persist settings', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(524, 504));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = Memory(const Settings());
    await start(tester, store);
    expect(find.text('Snapora'), findsOneWidget);
    expect(find.byKey(const ValueKey('period-3600')), findsOneWidget);
    expect(find.text('Screenshot'), findsNothing);
    expect(find.text('Choose image'), findsNothing);
    expect(find.textContaining('Ctrl+U'), findsNothing);
    final language = tester.getRect(find.byKey(const ValueKey('language-en')));
    final history = tester.getRect(find.byKey(const ValueKey('history')));
    final capture = tester.getRect(find.byKey(const ValueKey('capture')));
    expect(language.width, lessThan(150));
    expect(
      language.top,
      greaterThan(
        tester.getBottomLeft(find.byKey(const ValueKey('upload-form'))).dy,
      ),
    );
    expect(language.right, lessThan(history.left));
    expect(history.right, lessThan(capture.left));
    expect(language.center.dy, closeTo(capture.center.dy, 1));
    expect(history.center.dy, closeTo(capture.center.dy, 1));
    expect(capture.bottom, lessThan(504));
    expect(find.byTooltip('Close'), findsNothing);
    expect(
      tester.getBottomLeft(find.text('Quit')).dy,
      inInclusiveRange(438, 504),
    );
    await tester.tap(find.byKey(const ValueKey('language-en')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Русский').last);
    await tester.pumpAndSettle();
    expect(find.text('Настройки'), findsOneWidget);
    await tester.tap(find.text('Catbox'));
    await tester.pumpAndSettle();
    expect(find.text('Срок хранения'), findsNothing);
    await tester.tap(find.text('ImgBB'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(EditableText));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'test-value');
    await tester.ensureVisible(find.byKey(const ValueKey('period-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('period-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 мин').last);
    await tester.pumpAndSettle();
    expect(find.text('Сохранить настройки'), findsNothing);
    final result = await store.load();
    expect(result.lang, 'ru');
    expect(result.host, Host.imgbb);
    expect(result.img, 300);
    expect(result.tmp, 3600);
    expect(result.key, 'test-value');
    await tester.pumpWidget(const SizedBox.shrink());
    await start(tester, store);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.byKey(const ValueKey('period-300')), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'test-value',
    );
    await tester.enterText(find.byType(EditableText), 'updated');
    await tester.pump(const Duration(milliseconds: 400));
    expect((await store.load()).key, 'updated');
    await tester.enterText(find.byType(EditableText), '');
    await tester.pump(const Duration(milliseconds: 400));
    expect((await store.load()).key, isEmpty);
  });
  for (final lang in languages.keys) {
    testWidgets('Layout and strings $lang', (tester) async {
      await tester.binding.setSurfaceSize(const Size(524, 504));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final settings = Settings(host: Host.imgbb, lang: lang);
      await start(tester, Memory(settings));
      expect(find.text(settings.t(Msg.settings)), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('Snapora'))),
        lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      for (final msg in Msg.values) {
        expect(settings.t(msg), isNotEmpty);
      }
      expect(tester.takeException(), isNull);
    });
  }
  test(
    'Multipart fields, no secret leakage, URL parsing and missing key',
    () async {
      final dio = Dio();
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            final body = options.uri.host == 'catbox.moe'
                ? 'https://files.catbox.moe/test.png'
                : options.uri.host == 'tmpfiles.org'
                ? '{"data":{"url":"http://tmpfiles.org/1/a.png"}}'
                : '{"data":{"url":"https://i.ibb.co/test/a.png"}}';
            handler.resolve(
              Response<String>(
                requestOptions: options,
                data: body,
                statusCode: 200,
              ),
            );
          },
        ),
      );
      final uploader = Uploader(dio);
      Future<String> send(Settings s) =>
          uploader.send(s, Uint8List.fromList([1]), 'png');
      const settings = Settings(key: 'test-key');
      expect(await send(settings), 'https://tmpfiles.org/1/a.png');
      await send(settings.update(host: Host.catbox));
      await send(settings.update(host: Host.imgbb));
      await send(settings.update(host: Host.imgbb).update(seconds: 15552000));
      await expectLater(
        send(const Settings(host: Host.imgbb)),
        throwsA(isA<UploadError>()),
      );
      expect(requests.length, 4);
      final forms = requests.map((r) => r.data as FormData).toList();
      expect(forms.map((f) => f.files.single.key), [
        'file',
        'fileToUpload',
        'image',
        'image',
      ]);
      expect(forms.map((f) => Map.fromEntries(f.fields)), [
        {'expire': '3600'},
        {'reqtype': 'fileupload'},
        {'key': 'test-key'},
        {'key': 'test-key', 'expiration': '15552000'},
      ]);
    },
  );
}
