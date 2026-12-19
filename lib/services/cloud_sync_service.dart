import 'dart:convert';

import '../config/supabase_config.dart';
import '../models/schedule_block_rule.dart';
import '../models/study_resource.dart';
import '../models/task.dart';
import 'http_transport.dart';
import 'http_transport_stub.dart'
    if (dart.library.js_interop) 'http_transport_web.dart'
    if (dart.library.io) 'http_transport_io.dart';

class CloudSiteState {
  final String announcement;
  final String wordRecallUrl;
  final ScheduleBlockRule scheduleRule;
  final List<String> blockedAppIds;
  final List<Task> tasks;
  final List<StudyResource> studyResources;

  const CloudSiteState({
    required this.announcement,
    required this.wordRecallUrl,
    required this.scheduleRule,
    required this.blockedAppIds,
    required this.tasks,
    this.studyResources = const [],
  });
}

class CloudAdminSession {
  final String accessToken;
  final String email;

  const CloudAdminSession({
    required this.accessToken,
    required this.email,
  });
}

class CloudSyncException implements Exception {
  final String message;

  const CloudSyncException(this.message);

  @override
  String toString() => message;
}

class CloudSyncService {
  final String supabaseUrl;
  final String supabaseAnonKey;
  final HttpTransport _transport;

  CloudSyncService({
    String? supabaseUrl,
    String? supabaseAnonKey,
    HttpTransport? transport,
  })  : supabaseUrl = (supabaseUrl ?? SupabaseConfig.url).trim().replaceAll(
              RegExp(r'/*$'),
              '',
            ),
        supabaseAnonKey = (supabaseAnonKey ?? SupabaseConfig.anonKey).trim(),
        _transport = transport ?? createHttpTransport();

  bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  Map<String, String> _headers({String? bearerToken}) {
    final token = bearerToken ?? supabaseAnonKey;
    return {
      'apikey': supabaseAnonKey,
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Future<CloudSiteState?> fetchPublicState() async {
    if (!isConfigured) return null;

    try {
      final settingsRes = await _transport.request(
        'GET',
        '$supabaseUrl/rest/v1/site_settings?id=eq.1&select=*',
        headers: _headers(),
      );
      final tasksRes = await _transport.request(
        'GET',
        '$supabaseUrl/rest/v1/tasks?select=*&order=sort_order.asc',
        headers: _headers(),
      );

      if (!settingsRes.isOk || !tasksRes.isOk) {
        return null;
      }

      final settingsList = jsonDecode(settingsRes.body);
      final tasksList = jsonDecode(tasksRes.body);

      String announcement = '';
      String wordRecallUrl = 'https://wordrecalluz.netlify.app/';
      ScheduleBlockRule scheduleRule = const ScheduleBlockRule();
      List<String> blockedAppIds = ['instagram', 'tiktok'];
      List<StudyResource> studyResources = const [];

      if (settingsList is List && settingsList.isNotEmpty) {
        final row = Map<String, dynamic>.from(settingsList.first as Map);
        announcement = row['announcement'] as String? ?? '';
        final rawUrl = row['wordrecall_url'] as String? ?? '';
        if (rawUrl.trim().isNotEmpty) {
          wordRecallUrl = rawUrl.trim();
        }
        final rawRule = row['schedule_rule'];
        if (rawRule is Map) {
          scheduleRule =
              ScheduleBlockRule.fromJson(Map<String, dynamic>.from(rawRule));
        }
        final rawBlocked = row['blocked_app_ids'];
        if (rawBlocked is List) {
          blockedAppIds = rawBlocked.whereType<String>().toList();
        }
        final rawResources = row['study_resources'];
        if (rawResources is List) {
          studyResources = rawResources
              .whereType<Map>()
              .map((m) => StudyResource.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        }
      }

      final tasks = <Task>[];
      if (tasksList is List) {
        for (final item in tasksList.whereType<Map>()) {
          final map = Map<String, dynamic>.from(item);
          tasks.add(
            Task(
              id: map['id']?.toString() ?? '',
              title: map['title'] as String? ?? '',
              time: map['start_time'] as String? ?? '09:00',
              endTime: map['end_time'] as String? ?? '',
              blockDistractions: map['block_distractions'] as bool? ?? true,
            ),
          );
        }
      }

      return CloudSiteState(
        announcement: announcement,
        wordRecallUrl: wordRecallUrl,
        scheduleRule: scheduleRule,
        blockedAppIds: blockedAppIds,
        tasks: tasks,
        studyResources: studyResources,
      );
    } catch (_) {
      return null;
    }
  }

  Future<CloudAdminSession> signInAdmin({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      throw const CloudSyncException(
        'Supabase URL va Anon Key sozlanmagan.',
      );
    }

    try {
      final res = await _transport.request(
        'POST',
        '$supabaseUrl/auth/v1/token?grant_type=password',
        headers: _headers(),
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      );

      final decoded = jsonDecode(res.body);
      if (!res.isOk || decoded is! Map) {
        final errMsg = decoded is Map
            ? (decoded['error_description'] ??
                decoded['msg'] ??
                'Login yoki parol noto\'g\'ri')
            : 'Kirishda xatolik yuz berdi';
        throw CloudSyncException(errMsg.toString());
      }

      final accessToken = decoded['access_token'] as String? ?? '';
      final user = decoded['user'];
      final userEmail =
          user is Map ? (user['email'] as String? ?? email.trim()) : email.trim();

      if (accessToken.isEmpty) {
        throw const CloudSyncException('Sessiya tokeni olinmadi.');
      }

      return CloudAdminSession(
        accessToken: accessToken,
        email: userEmail,
      );
    } on CloudSyncException {
      rethrow;
    } catch (_) {
      throw const CloudSyncException(
        'Serverga ulanib bo\'lmadi. Internetni tekshiring.',
      );
    }
  }

  Future<void> publishAll({
    required String accessToken,
    required String announcement,
    required String wordRecallUrl,
    required ScheduleBlockRule scheduleRule,
    required List<String> blockedAppIds,
    required List<Task> tasks,
    List<StudyResource>? studyResources,
  }) async {
    if (!isConfigured) return;

    final authHeaders = _headers(bearerToken: accessToken);
    final payload = <String, dynamic>{
      'announcement': announcement,
      'wordrecall_url': wordRecallUrl,
      'schedule_rule': scheduleRule.toJson(),
      'blocked_app_ids': blockedAppIds,
    };
    if (studyResources != null) {
      payload['study_resources'] =
          studyResources.map((r) => r.toJson()).toList();
    }
    final settingsRes = await _transport.request(
      'PATCH',
      '$supabaseUrl/rest/v1/site_settings?id=eq.1',
      headers: {
        ...authHeaders,
        'Prefer': 'return=minimal',
      },
      body: jsonEncode(payload),
    );

    if (!settingsRes.isOk) {
      throw CloudSyncException(
        'Sozlamalarni saqlashda xato (${settingsRes.statusCode})',
      );
    }

    if (tasks.isNotEmpty) {
      final rows = List.generate(tasks.length, (index) {
        final t = tasks[index];
        return {
          'id': t.id,
          'title': t.title,
          'start_time': t.time,
          'end_time': t.endTime,
          'block_distractions': t.blockDistractions,
          'sort_order': index,
        };
      });

      final upsertRes = await _transport.request(
        'POST',
        '$supabaseUrl/rest/v1/tasks',
        headers: {
          ...authHeaders,
          'Prefer': 'resolution=merge-duplicates,return=minimal',
        },
        body: jsonEncode(rows),
      );

      if (!upsertRes.isOk) {
        throw CloudSyncException(
          'Vazifalarni saqlashda xato (${upsertRes.statusCode})',
        );
      }

      final idList = tasks.map((t) => '"${t.id.replaceAll('"', '')}"').join(',');
      await _transport.request(
        'DELETE',
        '$supabaseUrl/rest/v1/tasks?id=not.in.($idList)',
        headers: authHeaders,
      );
    } else {
      await _transport.request(
        'DELETE',
        '$supabaseUrl/rest/v1/tasks?id=neq.__none__',
        headers: authHeaders,
      );
    }
  }
}
