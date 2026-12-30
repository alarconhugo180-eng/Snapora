import 'dart:async';
import 'dart:io';

import 'capture.dart';
import 'editor.dart';
import 'history.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'strings.dart';
import 'upload.dart';

void main() => runApp(const ProviderScope(child: SnaporaApp()));
const mint = Color(0xff69edc4);
const muted = Color(0xffadb9c8);
const panel = Color(0xff19212b);
const gap = SizedBox(height: 16);

class SnaporaApp extends ConsumerStatefulWidget {
  const SnaporaApp({super.key});
  @override
  ConsumerState<SnaporaApp> createState() => _State();
}

class _State extends ConsumerState<SnaporaApp> {
  final nav = GlobalKey<NavigatorState>();
  final history = History();
  Frame? frame;
  bool autorun = false, hot = true, backup = false;
  String get shortcut => hot
      ? 'Print Screen'
      : backup
      ? 'Ctrl+Shift+4'
      : 'Print Screen · ${t(Msg.unavailable)}';
  Future<void> connect() async {
    desktop.setMethodCallHandler((call) async {
      if (call.method == 'snap' &&
          frame == null &&
          !busy &&
          !loading &&
          !failed) {
        nav.currentState?.popUntil((r) => r.isFirst);
        await openEditor();
      } else if (call.method == 'settings' && frame == null) {
        nav.currentState?.popUntil((r) => r.isFirst);
      } else if (call.method == 'cancel' && frame != null) {
        closeEditor();
      }
    });
    try {
      final flags = await desktop.invokeListMethod<bool>('ready');
      if (flags != null && mounted) {
        setState(() {
          hot = flags[0];
          backup = flags[1];
          autorun = flags[2];
        });
      }
    } on MissingPluginException {
      return;
    }
  }

  Future<void> toggleStartup(bool enabled) async {
    try {
      if (await desktop.invokeMethod<bool>('startup', enabled) != true) {
        throw StateError('startup');
      }
      if (mounted) setState(() => autorun = enabled);
    } catch (_) {
      if (mounted) notice(t(Msg.error));
    }
  }

  Future<void> openEditor([Uint8List? bytes]) async {
    if (busy || frame != null) return;
    setState(() => busy = true);
    try {
      final f = bytes == null ? await Frame.capture() : await Frame.open(bytes);
      if (!mounted) {
        f.image.dispose();
        return;
      }
      setState(() => frame = f);
      if (f.live) await desktop.invokeMethod<void>('present');
    } catch (_) {
      if (frame != null) closeEditor();
      if (mounted) notice(t(Msg.error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void closeEditor() {
    final current = frame;
    if (current == null) return;
    nav.currentState?.popUntil((r) => r.isFirst);
    if (current.live) desktop.invokeMethod<void>('finish');
    setState(() => frame = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      current.image.dispose();
    });
  }

  Future<void> exported(Uint8List png) async {
    try {
      await history.add(png);
    } catch (_) {
      if (mounted) notice('${t(Msg.history)} · ${t(Msg.error)}');
    }
  }

  Future<void> browse() async {
    final f = await nav.currentState!.push<File>(
      MaterialPageRoute(
        builder: (_) => HistoryPage(settings: s, history: history),
      ),
    );
    if (f == null || !mounted) return;
    try {
      final bytes = await f.readAsBytes();
      if (mounted) await openEditor(bytes);
    } catch (_) {
      if (mounted) notice(t(Msg.invalid));
    }
  }

  Settings s = const Settings();
  bool loading = true, failed = false, busy = false;
  final secret = TextEditingController();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  String t(Msg msg) => s.t(msg);
  @override
  void initState() {
    super.initState();
    connect();
    load();
  }

  @override
  void dispose() {
    desktop.setMethodCallHandler(null);
    keyTimer?.cancel();
    secret.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final saved = await ref.read(storeProvider).load();
      if (!mounted) return;
      secret.text = saved.key;
      setState(() {
        s = saved;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  void notice(String message) {
    messenger.currentState
      ?..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  Timer? keyTimer;
  Future<void> writes = Future.value();
  bool writeFailed = false;

  void change(Settings value, {bool typing = false}) {
    setState(() => s = value);
    keyTimer?.cancel();
    if (typing) {
      keyTimer = Timer(const Duration(milliseconds: 350), persist);
    } else {
      persist();
    }
  }

  // Serialize writes so an older snapshot cannot replace a more recent one.
  void persist() {
    final snapshot = s;
    final store = ref.read(storeProvider);
    writes = writes.then((_) async {
      try {
        await store.save(snapshot);
        writeFailed = false;
      } catch (_) {
        writeFailed = true;
        if (mounted && identical(s, snapshot)) notice(t(Msg.storage));
      }
    });
  }

  Future<void> quit() async {
    if (busy) return;
    setState(() => busy = true);
    if (keyTimer?.isActive == true || writeFailed) {
      keyTimer?.cancel();
      persist();
    }
    await writes;
    if (!mounted) return;
    if (writeFailed) {
      setState(() => busy = false);
      final leave = await showDialog<bool>(
        context: nav.currentState!.overlay!.context,
        builder: (ctx) => AlertDialog(
          title: Text(t(Msg.storage)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t(Msg.close)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t(Msg.exit)),
            ),
          ],
        ),
      );
      if (leave != true) return;
    }
    await desktop.invokeMethod<void>('quit');
  }

  Future<void> choose() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      const formats = ['png', 'jpg', 'jpeg', 'webp'];
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PNG, JPEG, WebP', extensions: formats),
        ],
      );
      if (file == null || !mounted) return;
      final ext = file.name.split('.').last.toLowerCase();
      if (!formats.contains(ext)) throw const FormatException();
      final data = await file.readAsBytes();
      if (!mounted) return;
      busy = false;
      await openEditor(data);
    } catch (_) {
      if (mounted) notice(t(Msg.invalid));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: nav,
    scaffoldMessengerKey: messenger,
    debugShowCheckedModeBanner: false,
    title: 'Snapora',
    locale: Locale(s.lang),
    supportedLocales: languages.keys.map((e) => Locale(e)),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xff10161e),
      fontFamily: 'Segoe UI',
      colorScheme: ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
        primary: mint,
        onPrimary: const Color(0xff07261e),
        surface: panel,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Color(0xff101720),
      ),
    ),
    home: frame != null
        ? Editor(
            frame: frame!,
            settings: s,
            onColors: (colors) => change(s.update(customColors: colors)),
            close: closeEditor,
            onExport: exported,
            upload: (bytes) => ref.read(uploaderProvider).send(s, bytes, 'png'),
          )
        : Scaffold(
            body: loading
                ? const Center(child: CircularProgressIndicator())
                : failed
                ? Center(
                    child: TextButton(
                      onPressed: load,
                      child: Text('${t(Msg.storage)} · ${t(Msg.retry)}'),
                    ),
                  )
                : CallbackShortcuts(
                    bindings: {
                      const SingleActivator(
                        LogicalKeyboardKey.keyO,
                        control: true,
                      ): choose,
                    },
                    child: Focus(
                      autofocus: true,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 484),
                            child: LayoutBuilder(builder: layout),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
  );
  Widget layout(BuildContext context, BoxConstraints box) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/snapora.png',
              width: 34,
              height: 34,
              cacheWidth: 102,
            ),
            const SizedBox(width: 10),
            const Text(
              'Snapora',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                t(Msg.settings),
                style: const TextStyle(color: muted, fontSize: 17),
              ),
            ),
          ],
        ),
        gap,
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('upload-form'),
            child: settings(),
          ),
        ),
        gap,
        actionRow(),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: autorun,
                onChanged: toggleStartup,
                title: Text(t(Msg.start)),
              ),
            ),
            TextButton.icon(
              onPressed: busy ? null : quit,
              icon: const Icon(Icons.power_settings_new),
              label: Text(t(Msg.exit)),
            ),
          ],
        ),
      ],
    );
  }

  Widget actionRow() => Row(
    textDirection: TextDirection.ltr,
    children: [
      Expanded(
        flex: 145,
        child: Tooltip(
          message: t(Msg.language),
          child: DropdownButtonFormField<String>(
            key: ValueKey('language-${s.lang}'),
            initialValue: s.lang,
            isExpanded: true,
            menuMaxHeight: 340,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.white,
              fontFamily: 'Segoe UI',
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
              prefixIconConstraints: const BoxConstraints(minWidth: 34),
              prefixIcon: const Icon(Icons.language, size: 17),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: [
              for (final l in languages.entries)
                DropdownMenuItem(
                  value: l.key,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(l.value)),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    if (v != null) change(s.update(lang: v));
                  },
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 111,
        child: OutlinedButton(
          key: const ValueKey('history'),
          onPressed: busy ? null : browse,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.history, size: 18),
                const SizedBox(width: 6),
                Text(t(Msg.history)),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 208,
        child: FilledButton(
          key: const ValueKey('capture'),
          onPressed: busy ? null : () => openEditor(),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.crop_free, size: 17),
                const SizedBox(width: 7),
                Text(t(Msg.capture)),
                const Text('   ·   '),
                Text(shortcut, textDirection: TextDirection.ltr),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget select<T>(
    String id,
    T selected,
    Map<T, String> items,
    String label,
    ValueChanged<T> onChange,
    IconData icon,
  ) => DropdownButtonFormField<T>(
    key: ValueKey('$id-$selected'),
    initialValue: selected,
    isExpanded: true,
    menuMaxHeight: 330,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
    ),
    items: items.entries
        .map(
          (e) => DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList(),
    onChanged: busy
        ? null
        : (v) {
            if (v != null) onChange(v);
          },
  );
  Widget settings() => _Panel(
    title: t(Msg.destination),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final host in Host.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: s.host == host
                  ? const Color(0xff183631)
                  : const Color(0xff111923),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: s.host == host ? mint : const Color(0xff303c49),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                selected: s.host == host,
                button: true,
                child: InkWell(
                  onTap: busy ? null : () => change(s.update(host: host)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          s.host == host
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: s.host == host ? mint : muted,
                          size: 21,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    host.label,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    host == Host.imgbb
                                        ? t(Msg.key)
                                        : t(Msg.keyless),
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                s.description(host),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (s.host != Host.catbox) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: select<int>(
                  'period',
                  s.host == Host.tmpfiles ? s.tmp : s.img,
                  {
                    for (final n
                        in s.host == Host.tmpfiles ? periods : longPeriods)
                      n: s.duration(n),
                  },
                  t(Msg.retention),
                  (v) => change(s.update(seconds: v)),
                  Icons.timer_outlined,
                ),
              ),
              if (s.host == Host.imgbb) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: secret,
                    enabled: !busy,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    textDirection: TextDirection.ltr,
                    onChanged: (v) =>
                        change(s.update(key: v.trim()), typing: true),
                    decoration: InputDecoration(
                      labelText: t(Msg.key),
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: t(Msg.remove),
                        onPressed: busy
                            ? null
                            : () {
                                secret.clear();
                                change(s.update(key: ''));
                              },
                        icon: const Icon(Icons.clear),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}
