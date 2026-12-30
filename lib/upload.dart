import 'strings.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum Host {
  tmpfiles('TmpFiles', 'https://tmpfiles.org/api/v1/upload', 100),
  catbox('Catbox', 'https://catbox.moe/user/api.php', 200),
  imgbb('ImgBB', 'https://api.imgbb.com/1/upload', 32);

  const Host(this.label, this.endpoint, this.maxMb);
  final String label, endpoint;
  final int maxMb;
}

const periods = [60, 300, 900, 1800, 3600, 10800, 21600, 43200, 86400, 172800];
const longPeriods = [0, ...periods, 604800, 2592000, 7776000, 15552000];

class Settings {
  const Settings({
    this.host = Host.tmpfiles,
    this.tmp = 3600,
    this.img = 0,
    this.key = '',
    this.lang = 'en',
    this.customColors = const [],
  });
  final List<int> customColors;
  final Host host;
  final int tmp, img;
  final String key, lang;
  String t(Msg msg) => msg.inLanguage(lang);
  String description(Host h) => t(switch (h) {
    Host.tmpfiles => Msg.tmpfiles,
    Host.catbox => Msg.catbox,
    Host.imgbb => Msg.imgbb,
  });
  String duration(int n) {
    if (n == 0) return t(Msg.unlimited);
    final unit = n < 3600
        ? Msg.minute
        : n <= 172800
        ? Msg.hour
        : Msg.day;
    final count = n < 3600
        ? n ~/ 60
        : n <= 172800
        ? n ~/ 3600
        : n ~/ 86400;
    return '$count ${t(unit)}';
  }

  String get retention => switch (host) {
    Host.tmpfiles => duration(tmp),
    Host.imgbb => duration(img),
    Host.catbox => t(Msg.catbox),
  };
  Settings update({
    Host? host,
    int? seconds,
    String? key,
    String? lang,
    List<int>? customColors,
  }) => Settings(
    customColors: customColors ?? this.customColors,
    lang: lang ?? this.lang,
    host: host ?? this.host,
    tmp: this.host == Host.tmpfiles ? seconds ?? tmp : tmp,
    img: this.host == Host.imgbb ? seconds ?? img : img,
    key: key ?? this.key,
  );
  String encode() => jsonEncode({
    'customColors': customColors,
    'lang': lang,
    'host': host.name,
    'tmp': tmp,
    'img': img,
    'key': key,
  });
  factory Settings.decode(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    return Settings(
      customColors: data['customColors'] is List
          ? (data['customColors'] as List)
                .whereType<int>()
                .where((v) => v >= 0xff000000 && v <= 0xffffffff)
                .toSet()
                .take(8)
                .toList()
          : const [],
      lang: languages.containsKey(data['lang']) ? data['lang'] : 'en',
      host: Host.values.byName(data['host']),
      tmp: periods.contains(data['tmp']) ? data['tmp'] : 3600,
      img: longPeriods.contains(data['img']) ? data['img'] : 0,
      key: data['key'] ?? '',
    );
  }
}

class SettingsStore {
  static const _storage = FlutterSecureStorage();
  static const _name = 'snapora.upload.v1';
  Future<Settings> load() async {
    final value = await _storage.read(key: _name);
    return value == null ? const Settings() : Settings.decode(value);
  }

  Future<void> save(Settings value) =>
      _storage.write(key: _name, value: value.encode());
}

final storeProvider = Provider((ref) => SettingsStore());
final uploaderProvider = Provider((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(minutes: 2),
      receiveTimeout: const Duration(seconds: 45),
      followRedirects: false,
      responseType: ResponseType.plain,
    ),
  );
  ref.onDispose(() => dio.close(force: true));
  return Uploader(dio);
});

class UploadError implements Exception {
  const UploadError(this.message);
  final String message;
}

class Uploader {
  Uploader(this.client);
  final Dio client;
  Future<String> send(
    Settings settings,
    Uint8List bytes,
    String extension,
  ) async {
    final host = settings.host;
    if (bytes.isEmpty || bytes.length > host.maxMb * 1024 * 1024) {
      throw UploadError('${settings.t(Msg.tooLarge)} · ${host.maxMb} MB');
    }
    if (host == Host.imgbb && settings.key.trim().isEmpty) {
      throw UploadError(settings.t(Msg.missing));
    }
    final file = MultipartFile.fromBytes(
      bytes,
      filename: 'snapora.$extension',
      contentType: DioMediaType(
        'image',
        extension == 'jpg' ? 'jpeg' : extension,
      ),
    );
    final fields = switch (host) {
      Host.tmpfiles => {'file': file, 'expire': settings.tmp.toString()},
      Host.catbox => {'fileToUpload': file, 'reqtype': 'fileupload'},
      Host.imgbb => {
        'image': file,
        'key': settings.key.trim(),
        if (settings.img > 0) 'expiration': settings.img.toString(),
      },
    };
    try {
      final result = await client.post<String>(
        host.endpoint,
        data: FormData.fromMap(fields),
      );
      final body = result.data!.trim();
      final String url = host == Host.catbox
          ? body
          : jsonDecode(body)['data']['url'];
      final uri = Uri.parse(url);
      final validHost = switch (host) {
        Host.tmpfiles => uri.host == 'tmpfiles.org',
        Host.catbox => uri.host == 'files.catbox.moe',
        Host.imgbb => uri.host == 'i.ibb.co' || uri.host == 'ibb.co',
      };
      if (!validHost ||
          !['https', 'http'].contains(uri.scheme) ||
          uri.userInfo.isNotEmpty ||
          uri.path.length < 2 ||
          uri.hasPort) {
        throw const FormatException();
      }
      return uri.replace(scheme: 'https').toString();
    } catch (_) {
      throw UploadError(settings.t(Msg.failed));
    }
  }
}
