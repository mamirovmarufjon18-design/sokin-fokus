import 'package:web/web.dart' as web;

import 'storage_backend.dart';

class WebStorageBackend implements StorageBackend {
  @override
  Future<String?> read(String key) async {
    return web.window.localStorage.getItem(key);
  }

  @override
  Future<void> write(String key, String value) async {
    web.window.localStorage.setItem(key, value);
  }

  @override
  Future<void> remove(String key) async {
    web.window.localStorage.removeItem(key);
  }
}

StorageBackend createStorageBackend() => WebStorageBackend();
