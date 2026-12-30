import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'capture.dart';
import 'strings.dart';
import 'upload.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.settings, required this.history});
  final Settings settings;
  final History history;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<File>> files = widget.history.files();
  String t(Msg m) => widget.settings.t(m);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t(Msg.history))),
    body: Column(
      children: [
        Padding(padding: const EdgeInsets.all(14), child: Text(t(Msg.local))),
        Expanded(
          child: FutureBuilder<List<File>>(
            future: files,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Center(child: Text(t(Msg.error)));
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snapshot.data!;
              if (list.isEmpty) {
                return const Center(
                  child: Icon(Icons.history, size: 64, color: Colors.white38),
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 360,
                  mainAxisExtent: 228,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                ),
                itemCount: list.length,
                itemBuilder: (ctx, i) {
                  final file = list[i];
                  final stamp = int.parse(
                    file.uri.pathSegments.last.substring(8).split('.').first,
                  );
                  final date = DateTime.fromMicrosecondsSinceEpoch(stamp)
                      .toString()
                      .split('.')
                      .first;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, file),
                      child: Column(
                        children: [
                          Expanded(
                            child: Image.file(
                              file,
                              cacheWidth: 500,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image),
                            ),
                          ),
                          Row(
                            children: [
                              const SizedBox(width: 12),
                              Expanded(child: Text(date)),
                              IconButton(
                                tooltip: t(Msg.remove),
                                onPressed: () async {
                                  final yes = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('${t(Msg.remove)}?'),
                                      content: Text(date),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx),
                                          child: Text(t(Msg.close)),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: Text(t(Msg.remove)),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (yes != true || !mounted) return;
                                  try {
                                    await file.delete();
                                  } on FileSystemException {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(content: Text(t(Msg.error))),
                                      );
                                    }
                                  }
                                  if (mounted) {
                                    setState(
                                      () => files = widget.history.files(),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
