import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'storage_backend.dart';

class IoStorageBackend implements StorageBackend {
  static const MethodChannel _channel = MethodChannel('uz.sokinfokus/app_blocker');
  File? _file;

  Future<File> _resolveFile() async {
    if (_file != null) return _file!;

    Directory? baseDir;
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final path = await _channel.invokeMethod<String>('getStorageDir');
        if (path != null && path.isNotEmpty) {
          baseDir = Directory(path);
        }
      } on MissingPluginException {
        baseDir = null;
      } on PlatformException {
        baseDir = null;
      }
    } else if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        baseDir = Directory('$localAppData${Platform.pathSeparator}SokinFokus');
      }
    }

    baseDir ??= Directory('${Directory.systemTemp.path}${Platform.pathSeparator}sokin_fokus');
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    _file = File('${baseDir.path}${Platform.pathSeparator}sokin_fokus_store.json');
    return _file!;
  }

  Future<Map<String, dynamic>> _readAll() async {
    try {
      final file = await _resolveFile();
      if (!await file.exists()) return <String, dynamic>{};
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Corrupt or inaccessible storage falls back cleanly to empty state.
    }
    return <String, dynamic>{};
  }

  Future<void> _writeAll(Map<String, dynamic> map) async {
    final file = await _resolveFile();
    await file.writeAsString(jsonEncode(map));
  }

  @override
  Future<String?> read(String key) async {
    final all = await _readAll();
    final value = all[key];
    return value is String ? value : null;
  }

  @override
  Future<void> write(String key, String value) async {
    final all = await _readAll();
    all[key] = value;
    await _writeAll(all);
  }

  @override
  Future<void> remove(String key) async {
    final all = await _readAll();
    all.remove(key);
    await _writeAll(all);
  }
}

StorageBackend createStorageBackend() => IoStorageBackend();
