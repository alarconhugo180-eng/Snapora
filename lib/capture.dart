import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

const desktop = MethodChannel('snapora/windows');

class Frame {
  final ui.Image image;
  final List<ui.Rect> screens;
  Frame(this.image, [this.screens = const []]);
  bool get live => screens.isNotEmpty;
  ui.Rect get bounds =>
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  static Future<Frame> open(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return Frame((await codec.getNextFrame()).image);
    } finally {
      codec.dispose();
    }
  }

  static Future<Frame> capture() async {
    await desktop.invokeMethod<void>('prepare');
    try {
      await Future<void>.delayed(const Duration(milliseconds: 140));
      final data = (await desktop.invokeListMethod<dynamic>('capture'))!;
      final buffer = await ui.ImmutableBuffer.fromUint8List(data[5]);
      final raw = ui.ImageDescriptor.raw(
        buffer,
        width: data[0],
        height: data[1],
        pixelFormat: ui.PixelFormat.bgra8888,
      );
      try {
        final codec = await raw.instantiateCodec();
        try {
          final offset = ui.Offset(
            (data[2] as int).toDouble(),
            (data[3] as int).toDouble(),
          );
          final screens = [
            for (final r in data[4])
              ui.Rect.fromLTRB(
                r[0].toDouble(),
                r[1].toDouble(),
                r[2].toDouble(),
                r[3].toDouble(),
              ).shift(-offset),
          ];
          return Frame((await codec.getNextFrame()).image, screens);
        } finally {
          codec.dispose();
        }
      } finally {
        raw.dispose();
        buffer.dispose();
      }
    } catch (_) {
      await desktop.invokeMethod<void>('finish');
      rethrow;
    }
  }
}

Uint8List encodeImage((Uint8List, String) input) {
  final pixels = img.decodePng(input.$1)!;
  return input.$2 == 'webp'
      ? img.encodeWebP(pixels)
      : img.encodeJpg(pixels, quality: 94);
}

Future<void> saveImage(String path, Uint8List png) async {
  final ext = path.split('.').last.toLowerCase();
  if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
    throw const FormatException();
  }
  final bytes = ext == 'png' ? png : await compute(encodeImage, (png, ext));
  await File(path).writeAsBytes(bytes, flush: true);
}

class History {
  History([Directory? folder])
    : dir =
          folder ??
          Directory(
            '${Platform.environment["LOCALAPPDATA"]}\\Snapora\\History',
          );
  final Directory dir;
  Future<List<File>> files() async {
    if (!await dir.exists()) return [];
    final files = await dir
        .list(followLinks: false)
        .where(
          (e) =>
              e is File &&
              RegExp(r'^snapora-\d+\.png$').hasMatch(e.uri.pathSegments.last),
        )
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<void> add(Uint8List png) async {
    await dir.create(recursive: true);
    final recent = await files();
    if (recent.isNotEmpty && await listEqualsAsync(recent.first, png)) return;
    final file = File(
      '${dir.path}/snapora-${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(png, flush: true);
    for (final oldest in recent.skip(29)) {
      await oldest.delete();
    }
  }

  Future<bool> listEqualsAsync(File file, Uint8List png) async =>
      await file.length() == png.length &&
      listEquals(await file.readAsBytes(), png);
}
