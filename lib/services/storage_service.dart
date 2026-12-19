import 'dart:convert';

import '../models/focus_stats.dart';
import '../models/schedule_block_rule.dart';
import '../models/study_resource.dart';
import '../models/task.dart';
import 'storage_backend.dart';
import 'storage_backend_stub.dart'
    if (dart.library.js_interop) 'storage_backend_web.dart'
    if (dart.library.io) 'storage_backend_io.dart';

class _MemoryStorageBackend implements StorageBackend {
  final Map<String, String> _store = {};

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _store.remove(key);
  }
}

class StorageService {
  static const String _tasksKey = 'sokin_fokus_tasks_v2';
  static const String _blockedAppsKey = 'sokin_fokus_blocked_apps_v1';
  static const String _darkModeKey = 'sokin_fokus_dark_mode_v1';
  static const String _scheduleRuleKey = 'sokin_fokus_schedule_rule_v1';
  static const String _quickBlockEndKey = 'sokin_fokus_quick_block_end_v1';
  static const String _announcementKey = 'sokin_fokus_announcement_v1';
  static const String _wordRecallUrlKey = 'sokin_fokus_wordrecall_url_v1';
  static const String _adminTokenKey = 'sokin_fokus_admin_token_v1';
  static const String _adminEmailKey = 'sokin_fokus_admin_email_v1';
  static const String _localAdminDemoKey = 'sokin_fokus_local_admin_demo_v1';
  static const String _strictModeKey = 'sokin_fokus_strict_mode_v1';
  static const String _statsKey = 'sokin_fokus_stats_v1';
  static const String _studyResourcesKey = 'sokin_fokus_study_resources_v1';
  static const String _geminiApiKeysKey = 'sokin_fokus_gemini_keys_v1';
  static const String _proLicenseKey = 'sokin_fokus_pro_license_v1';

  final StorageBackend _backend;

  StorageService({StorageBackend? backend})
      : _backend = backend ?? createStorageBackend();

  StorageService.memory() : _backend = _MemoryStorageBackend();

  Future<List<Task>?> loadTasks() async {
    final raw = await _backend.read(_tasksKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((item) => Task.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTasks(List<Task> tasks) async {
    final encoded = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await _backend.write(_tasksKey, encoded);
  }

  Future<List<String>?> loadBlockedAppIds() async {
    final raw = await _backend.read(_blockedAppsKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded.whereType<String>().toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBlockedAppIds(List<String> ids) async {
    await _backend.write(_blockedAppsKey, jsonEncode(ids));
  }

  Future<bool?> loadDarkMode() async {
    final raw = await _backend.read(_darkModeKey);
    if (raw == null) return null;
    return raw == 'true';
  }

  Future<void> saveDarkMode(bool isDark) async {
    await _backend.write(_darkModeKey, isDark ? 'true' : 'false');
  }

  Future<ScheduleBlockRule?> loadScheduleRule() async {
    final raw = await _backend.read(_scheduleRuleKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return ScheduleBlockRule.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> saveScheduleRule(ScheduleBlockRule rule) async {
    await _backend.write(_scheduleRuleKey, jsonEncode(rule.toJson()));
  }

  Future<int?> loadQuickBlockEndMillis() async {
    final raw = await _backend.read(_quickBlockEndKey);
    if (raw == null) return null;
    return int.tryParse(raw);
  }

  Future<void> saveQuickBlockEndMillis(int? millis) async {
    if (millis == null) {
      await _backend.remove(_quickBlockEndKey);
    } else {
      await _backend.write(_quickBlockEndKey, millis.toString());
    }
  }

  Future<String?> loadAnnouncement() => _backend.read(_announcementKey);

  Future<void> saveAnnouncement(String text) =>
      _backend.write(_announcementKey, text);

  Future<String?> loadWordRecallUrl() => _backend.read(_wordRecallUrlKey);

  Future<void> saveWordRecallUrl(String url) =>
      _backend.write(_wordRecallUrlKey, url);

  Future<({String token, String email})?> loadAdminSession() async {
    final token = await _backend.read(_adminTokenKey);
    final email = await _backend.read(_adminEmailKey);
    if (token == null || token.isEmpty) return null;
    return (token: token, email: email ?? 'Admin');
  }

  Future<void> saveAdminSession({
    required String token,
    required String email,
  }) async {
    await _backend.write(_adminTokenKey, token);
    await _backend.write(_adminEmailKey, email);
  }

  Future<void> clearAdminSession() async {
    await _backend.remove(_adminTokenKey);
    await _backend.remove(_adminEmailKey);
  }

  Future<bool> loadLocalAdminDemo() async {
    final raw = await _backend.read(_localAdminDemoKey);
    return raw == 'true';
  }

  Future<void> saveLocalAdminDemo(bool enabled) async {
    if (enabled) {
      await _backend.write(_localAdminDemoKey, 'true');
    } else {
      await _backend.remove(_localAdminDemoKey);
    }
  }

  Future<bool> loadStrictMode() async {
    final raw = await _backend.read(_strictModeKey);
    return raw == 'true';
  }

  Future<void> saveStrictMode(bool enabled) async {
    await _backend.write(_strictModeKey, enabled ? 'true' : 'false');
  }

  Future<FocusStats?> loadStats() async {
    final raw = await _backend.read(_statsKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return FocusStats.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> saveStats(FocusStats stats) async {
    await _backend.write(_statsKey, jsonEncode(stats.toJson()));
  }

  Future<List<StudyResource>?> loadStudyResources() async {
    final raw = await _backend.read(_studyResourcesKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => StudyResource.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStudyResources(List<StudyResource> resources) async {
    await _backend.write(
      _studyResourcesKey,
      jsonEncode(resources.map((r) => r.toJson()).toList()),
    );
  }

  Future<List<String>> loadGeminiApiKeys() async {
    final raw = await _backend.read(_geminiApiKeysKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveGeminiApiKeys(List<String> keys) async {
    final cleaned = keys
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();
    await _backend.write(_geminiApiKeysKey, jsonEncode(cleaned));
  }

  Future<String?> loadProLicenseCode() => _backend.read(_proLicenseKey);

  Future<void> saveProLicenseCode(String? code) async {
    final trimmed = code?.trim() ?? '';
    if (trimmed.isEmpty) {
      await _backend.remove(_proLicenseKey);
    } else {
      await _backend.write(_proLicenseKey, trimmed.toUpperCase());
    }
  }
}
