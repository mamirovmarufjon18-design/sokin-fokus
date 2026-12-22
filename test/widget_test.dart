import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/main.dart';
import 'package:focus_app/models/blocked_app.dart';
import 'package:focus_app/models/focus_stats.dart';
import 'package:focus_app/models/pro_license.dart';
import 'package:focus_app/models/schedule_block_rule.dart';
import 'package:focus_app/models/study_resource.dart';
import 'package:focus_app/models/task.dart';
import 'package:focus_app/screens/ai_assistant_screen.dart';
import 'package:focus_app/screens/focus_timer_screen.dart';
import 'package:focus_app/screens/wordrecall_screen.dart';
import 'package:focus_app/services/admin_auth.dart';
import 'package:focus_app/services/app_blocker_service.dart';
import 'package:focus_app/services/audio_picker_service.dart';
import 'package:focus_app/services/cloud_sync_service.dart';
import 'package:focus_app/services/gemini_ai_service.dart';
import 'package:focus_app/services/http_transport.dart';
import 'package:focus_app/services/image_picker_service.dart';
import 'package:focus_app/services/storage_service.dart';
import 'package:focus_app/widgets/accessibility_disclosure_dialog.dart';
import 'package:focus_app/widgets/strict_unlock_dialog.dart';
import 'package:material_ui/material_ui.dart';

class _SpyAppBlockerService extends AppBlockerService {
  int startCalls = 0;
  int stopCalls = 0;
  int scheduleSyncCalls = 0;
  int accessibilityRequestCalls = 0;
  int lastDurationSeconds = 0;
  bool? lastScheduleEnabled;
  int? lastScheduleStart;
  int? lastScheduleEnd;
  List<String> lastPackages = const [];

  @override
  bool get isAndroidNative => false;

  @override
  Future<void> startBlocking({
    required List<String> packages,
    required int durationSeconds,
    required String taskTitle,
  }) async {
    startCalls++;
    lastDurationSeconds = durationSeconds;
    lastPackages = List<String>.from(packages);
  }

  @override
  Future<void> requestAccessibilityPermission() async {
    accessibilityRequestCalls++;
  }

  @override
  Future<void> stopBlocking() async {
    stopCalls++;
  }

  @override
  Future<void> setScheduleRule({
    required bool enabled,
    required int startMinutes,
    required int endMinutes,
    required List<String> packages,
  }) async {
    scheduleSyncCalls++;
    lastScheduleEnabled = enabled;
    lastScheduleStart = startMinutes;
    lastScheduleEnd = endMinutes;
  }
}

class _FakeHttpTransport implements HttpTransport {
  final List<({String method, String url, String? body})> requests = [];

  @override
  Future<SimpleHttpResponse> request(
    String method,
    String url, {
    Map<String, String>? headers,
    String? body,
  }) async {
    requests.add((method: method, url: url, body: body));

    if (url.contains('/rest/v1/site_settings') && method == 'GET') {
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode([
          {
            'id': 1,
            'announcement': 'Bugun 09:00 dan fokus boshlanadi!',
            'wordrecall_url': 'https://wordrecalluz.netlify.app/',
            'schedule_rule': {
              'enabled': true,
              'startTime': '09:00',
              'endTime': '11:00',
            },
            'blocked_app_ids': ['instagram', 'tiktok'],
          },
        ]),
      );
    }

    if (url.contains('/rest/v1/tasks') && method == 'GET') {
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode([
          {
            'id': '101',
            'title': 'Admin vazifasi',
            'start_time': '09:00',
            'end_time': '11:00',
            'block_distractions': true,
            'sort_order': 0,
          },
        ]),
      );
    }

    if (url.contains('/auth/v1/token') && method == 'POST') {
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode({
          'access_token': 'jwt_admin_token_123',
          'user': {'email': 'admin@sokinfokus.uz'},
        }),
      );
    }

    if (url.contains('api.dictionaryapi.dev') && method == 'GET') {
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode([
          {
            'word': 'clarity',
            'phonetic': '/ˈklær.ə.ti/',
            'meanings': [
              {
                'partOfSpeech': 'noun',
                'definitions': [
                  {
                    'definition': 'The quality of being clear and easy to understand.',
                    'example': 'She spoke with remarkable clarity.',
                  },
                ],
              },
            ],
          },
        ]),
      );
    }

    if (url.contains('translate.googleapis.com') && method == 'GET') {
      if (url.contains('dt=bd')) {
        return SimpleHttpResponse(
          statusCode: 200,
          body: jsonEncode([
            [
              ['aniqlik', 'clarity'],
            ],
            [
              [
                'noun',
                ['ravshanlik', 'tiniqlik'],
              ],
            ],
          ]),
        );
      }
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode([
          [
            [
              'Aniq va tushunish oson bo\'lish xususiyati.\n',
              'The quality of being clear and easy to understand.\n',
            ],
            [
              'U ajoyib aniqlik bilan gapirdi.',
              'She spoke with remarkable clarity.',
            ],
          ],
        ]),
      );
    }

    if (url.contains('generativelanguage.googleapis.com') &&
        method == 'POST') {
      if (url.contains('gemini-flash-latest') && url.contains('key=key_503_then_lite')) {
        return SimpleHttpResponse(
          statusCode: 503,
          body: jsonEncode({
            'error': {'message': 'Model overloaded'},
          }),
        );
      }
      if (url.contains('key=key_quota_full')) {
        return SimpleHttpResponse(
          statusCode: 429,
          body: jsonEncode({
            'error': {'message': 'Quota exceeded for this key'},
          }),
        );
      }
      if (body != null && body.contains('JSON array')) {
        return SimpleHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode([
                        {
                          'question': 'Focus so\'zining o\'zbekcha ma\'nosi nima?',
                          'options': ['Diqqat', 'Uyqu', 'Shovqin', 'O\'yin'],
                          'correctIndex': 0,
                          'explanation': 'Focus — diqqatni bir joyga jamlash.',
                        },
                      ]),
                    },
                  ],
                },
              },
            ],
          }),
        );
      }
      return SimpleHttpResponse(
        statusCode: 200,
        body: jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text':
                        'Bu matnda diqqatni bitta muhim ishga qaratish haqida aytilgan.',
                  },
                ],
              },
            },
          ],
        }),
      );
    }

    return const SimpleHttpResponse(statusCode: 204, body: '');
  }
}

void main() {
  group('Models, StorageService & CloudSyncService', () {
    test('Task calculates time range duration and serializes cleanly', () {
      const workTask = Task(
        id: '2',
        title: 'Asosiy ish',
        time: '09:00',
        endTime: '11:30',
      );
      expect(workTask.timeRangeLabel, '09:00 – 11:30');
      expect(workTask.plannedMinutes, 150);
      expect(workTask.plannedDurationLabel, '2 soat 30 daq');
      expect(Task.fromJson(workTask.toJson()), workTask);

      final defaults = BlockedApp.defaults();
      final instagram = defaults.firstWhere((a) => a.id == 'instagram');
      final tiktok = defaults.firstWhere((a) => a.id == 'tiktok');
      expect(instagram.androidPackages, contains('com.instagram.lite'));
      expect(tiktok.androidPackages, contains('com.zhiliaoapp.musically.go'));
      expect(
        const BlockerPlatformStatus(
          isNativeAndroid: true,
          accessibilityGranted: true,
          usageStatsGranted: false,
          overlayGranted: false,
        ).allPermissionsGranted,
        isTrue,
      );
    });

    test('ScheduleBlockRule checks 09:00-11:00 window accurately', () {
      const rule = ScheduleBlockRule(
        enabled: true,
        startTime: '09:00',
        endTime: '11:00',
      );
      expect(rule.startMinutes, 540);
      expect(rule.endMinutes, 660);
      expect(rule.isActiveAt(DateTime(2026, 12, 10, 8, 59)), isFalse);
      expect(rule.isActiveAt(DateTime(2026, 12, 10, 9, 0)), isTrue);
      expect(rule.isActiveAt(DateTime(2026, 12, 10, 11, 0)), isFalse);
      expect(ScheduleBlockRule.fromJson(rule.toJson()), rule);
    });

    test('StorageService.memory saves and loads state', () async {
      final storage = StorageService.memory();
      const tasks = [
        Task(
          id: '10',
          title: 'Kitob',
          time: '14:00',
          endTime: '15:00',
          focusMinutes: 30,
        ),
      ];
      await storage.saveTasks(tasks);
      await storage.saveAnnouncement('Yangi xabar');
      await storage.saveAdminSession(
        token: 'tok',
        email: 'admin@sokinfokus.uz',
      );

      expect(await storage.loadTasks(), tasks);
      expect(await storage.loadAnnouncement(), 'Yangi xabar');
      final session = await storage.loadAdminSession();
      expect(session?.token, 'tok');
      expect(session?.email, 'admin@sokinfokus.uz');

      await storage.saveStrictMode(true);
      expect(await storage.loadStrictMode(), isTrue);

      final today = DateTime(2026, 12, 15);
      final yesterday = DateTime(2026, 12, 14);
      final stats = const FocusStats()
          .addFocusMinutes(yesterday, 25)
          .addFocusMinutes(today, 45)
          .incrementCompletedTasks(today, 2)
          .copyWith(blockedAttempts: 4);
      await storage.saveStats(stats);
      final loadedStats = await storage.loadStats();
      expect(loadedStats?.currentStreak(today), 2);
      expect(loadedStats?.minutesFor(today), 45);
      expect(loadedStats?.blockedAttempts, 4);
      expect(loadedStats?.last7Days(today).length, 7);

      final customRes = [
        ...StudyResource.defaults(),
        const StudyResource(
          id: 'r3',
          title: 'IELTS Prep',
          subtitle: 'Reading',
          url: 'https://ielts.org',
        ),
      ];
      await storage.saveStudyResources(customRes);
      expect((await storage.loadStudyResources())?.length, 3);
    });

    test('CloudSyncService fetches public state, signs in admin, and publishes',
        () async {
      final transport = _FakeHttpTransport();
      final cloud = CloudSyncService(
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon_key_123',
        transport: transport,
      );

      expect(cloud.isConfigured, isTrue);

      final publicState = await cloud.fetchPublicState();
      expect(publicState, isNotNull);
      expect(publicState!.announcement, 'Bugun 09:00 dan fokus boshlanadi!');
      expect(publicState.tasks.length, 1);
      expect(publicState.tasks.first.title, 'Admin vazifasi');

      final session = await cloud.signInAdmin(
        email: 'admin@sokinfokus.uz',
        password: 'secret',
      );
      expect(session.accessToken, 'jwt_admin_token_123');

      await cloud.publishAll(
        accessToken: session.accessToken,
        announcement: 'Yangilangan xabar',
        wordRecallUrl: 'https://wordrecalluz.netlify.app/',
        scheduleRule: const ScheduleBlockRule(),
        blockedAppIds: ['instagram', 'tiktok'],
        tasks: publicState.tasks,
      );
      expect(
        transport.requests.any(
          (r) => r.method == 'PATCH' && r.url.contains('site_settings'),
        ),
        isTrue,
      );
    });
  });

  group('SokinFokusApp Public Read-Only & Admin tests', () {
    test('AdminAuthConfig produces deterministic 64-hex digests and rejects empties', () {
      final d1 = AdminAuthConfig.digestFor('sample-pass-1');
      final d2 = AdminAuthConfig.digestFor('sample-pass-1');
      final d3 = AdminAuthConfig.digestFor('sample-pass-2');
      expect(d1.length, 64);
      expect(d1, d2);
      expect(d1, isNot(d3));
      expect(AdminAuthConfig.verify(''), isFalse);
      expect(
        AdminAuthConfig.verify('sample-pass-1', overrideVerifier: (p) => p == 'sample-pass-1'),
        isTrue,
      );
      expect(
        AdminAuthConfig.verify('wrong', overrideVerifier: (p) => p == 'sample-pass-1'),
        isFalse,
      );
    });

    testWidgets(
      'regular users can configure blocker & tasks without admin while admin/Pro tools stay hidden and password-locked',
      (tester) async {
        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => DateTime(2026, 12, 10, 14, 0),
            adminPasswordVerifier: (p) => p == 'TestSecret#99',
          ),
        );
        await tester.pumpAndSettle();

        // Public mode: Admin controls hidden, while personal tasks & blocker settings work!
        expect(find.text('Faqat ko\'rish'), findsNothing);
        expect(find.text('Admin'), findsNothing);
        expect(find.byKey(const Key('open_admin_btn')), findsNothing);
        expect(find.text('Yangi vazifa'), findsOneWidget);
        expect(find.byKey(const Key('open_blocker_sheet')), findsOneWidget);
        expect(find.byKey(const Key('task_delete_1')), findsOneWidget);

        // Regular user can open Pro sheet to buy/activate, without seeing Admin Pro code generator.
        await tester.tap(find.byKey(const Key('header_pro_badge')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pro_code_input')), findsOneWidget);
        expect(
          find.byKey(const Key('admin_generate_pro_code_btn')),
          findsNothing,
        );
        Navigator.of(
          tester.element(find.byKey(const Key('pro_code_input'))),
        ).pop();
        await tester.pumpAndSettle();

        // Regular user can open blocker sheet and customize apps without Admin.
        await tester.tap(find.byKey(const Key('open_blocker_sheet')));
        await tester.pumpAndSettle();
        expect(
          find.text('Jadval bo\'yicha avtomatik bloklash'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('YouTube'));
        await tester.tap(find.text('YouTube'));
        await tester.pumpAndSettle();
        final saveBlockerBtn = find.text('Himoya ro\'yxatini saqlash');
        await tester.ensureVisible(saveBlockerBtn);
        await tester.tap(saveBlockerBtn);
        await tester.pumpAndSettle();
        expect(find.text('3 ilova'), findsOneWidget);

        // Open Admin login via secret long-press on app title.
        await tester.longPress(find.byKey(const Key('secret_admin_trigger')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_admin_password_input')),
          findsOneWidget,
        );

        // Wrong password stays locked.
        await tester.enterText(
          find.byKey(const Key('local_admin_password_input')),
          'wrong-pass',
        );
        await tester.tap(find.byKey(const Key('local_admin_login_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Parol noto\'g\'ri!'), findsOneWidget);
        expect(find.byKey(const Key('open_admin_btn')), findsNothing);

        // Correct password unlocks Admin mode.
        await tester.enterText(
          find.byKey(const Key('local_admin_password_input')),
          'TestSecret#99',
        );
        await tester.tap(find.byKey(const Key('local_admin_login_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Admin'), findsOneWidget);
        expect(find.byKey(const Key('open_admin_btn')), findsOneWidget);

        // Admin panel exposes Pro tools shortcut -> Pro code generator.
        await tester.tap(find.byKey(const Key('open_admin_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('admin_open_pro_tools_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('admin_generate_pro_code_btn')),
          findsOneWidget,
        );
        Navigator.of(
          tester.element(find.byKey(const Key('admin_generate_pro_code_btn'))),
        ).pop();
        await tester.pumpAndSettle();

        // Open Admin panel, update public announcement, and save.
        await tester.tap(find.byKey(const Key('open_admin_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          'Ertaga 08:30 da umumiy fokus!',
        );
        await tester.tap(find.byKey(const Key('save_admin_changes_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Ertaga 08:30 da umumiy fokus!'), findsOneWidget);

        // Log out back to public mode: admin controls disappear again, blocker remains usable.
        await tester.tap(find.byKey(const Key('open_admin_btn')));
        await tester.pumpAndSettle();
        final logoutBtn = find.byKey(const Key('logout_admin_btn'));
        await tester.ensureVisible(logoutBtn);
        await tester.pumpAndSettle();
        await tester.tap(logoutBtn);
        await tester.pumpAndSettle();

        expect(find.text('Faqat ko\'rish'), findsNothing);
        expect(find.text('Admin'), findsNothing);
        expect(find.byKey(const Key('open_admin_btn')), findsNothing);
        expect(find.byKey(const Key('open_blocker_sheet')), findsOneWidget);
        expect(find.text('Yangi vazifa'), findsOneWidget);

        // Verify 5-tap secret shortcut on app title also opens Admin login.
        final titleTrigger = find.byKey(const Key('secret_admin_trigger'));
        for (var i = 0; i < 5; i++) {
          await tester.tap(titleTrigger);
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_admin_password_input')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'supports 09:00-11:00 schedule shield, 2-hour quick block, and WordRecallUZ tab',
      (tester) async {
        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();
        final fixedNineThirty = DateTime(2026, 12, 10, 9, 30);

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => fixedNineThirty,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Jadval qalqoni faol (09:00 – 11:00)'),
          findsOneWidget,
        );
        expect(blocker.scheduleSyncCalls, greaterThanOrEqualTo(1));

        // Activate manual 2-hour quick block.
        await tester.tap(find.byKey(const Key('quick_block_2h')));
        await tester.pumpAndSettle();

        expect(blocker.lastDurationSeconds, 7200);
        expect(find.textContaining('2 soatlik qalqon faol'), findsOneWidget);

        // Switch to Dars tab and check WordRecallUZ + Cambridge Lug'at chips.
        await tester.tap(find.text('Dars'));
        await tester.pumpAndSettle();

        expect(find.text('Dars: WordRecallUZ'), findsOneWidget);
        expect(
          find.text('WordRecallUZ — 4000 Essential English Words'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cambridge Lug\'at'));
        await tester.pumpAndSettle();
        expect(find.text('Dars: Cambridge Lug\'at'), findsOneWidget);
        expect(find.text('Inglizcha tezkor lug\'at'), findsOneWidget);
        expect(find.byKey(const Key('dictionary_result_card')), findsOneWidget);
        await tester.tap(find.text('discipline'));
        await tester.pumpAndSettle();
        expect(find.text('/ˈdɪs.ə.plɪn/'), findsOneWidget);
        expect(find.textContaining('O\'zbekcha: intizom'), findsOneWidget);

        // Switch to Statistika tab.
        await tester.tap(find.text('Statistika'));
        await tester.pumpAndSettle();
        expect(find.text('Fokus statistikasi'), findsOneWidget);
        expect(find.text('So\'nggi 7 kun'), findsOneWidget);

        // Return to Kun tartibi tab and verify active block is time-locked.
        await tester.tap(find.text('Kun tartibi'));
        await tester.pumpAndSettle();

        expect(find.text('Qulflangan'), findsOneWidget);
        await tester.tap(find.byKey(const Key('stop_quick_block')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Vaqt qulfi faol! Belgilangan vaqt tugamaguncha blokni o\'chirib bo\'lmaydi.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('2 soatlik qalqon faol'), findsOneWidget);

        // Open blocker settings while locked: cannot disable schedule or Instagram, can add YouTube.
        await tester.tap(find.byKey(const Key('open_blocker_sheet')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('blocker_time_lock_banner')), findsOneWidget);
        await tester.tap(find.byKey(const Key('schedule_block_switch')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('blocker_app_switch_instagram')));
        await tester.tap(find.byKey(const Key('blocker_app_switch_instagram')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('blocker_app_switch_youtube')));
        await tester.tap(find.byKey(const Key('blocker_app_switch_youtube')));
        await tester.pumpAndSettle();
        final saveLockedBtn = find.text('Himoya ro\'yxatini saqlash');
        await tester.ensureVisible(saveLockedBtn);
        await tester.tap(saveLockedBtn);
        await tester.pumpAndSettle();

        expect(find.text('3 ilova'), findsOneWidget);
        expect(find.textContaining('2 soatlik qalqon faol'), findsOneWidget);
      },
    );

    testWidgets(
      'Cambridge dictionary shows English definitions and Uzbek translations underneath',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: WordRecallScreen(
              url: 'https://dictionary.cambridge.org/',
              resources: StudyResource.defaults(),
              dictionaryTransport: _FakeHttpTransport(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cambridge Lug\'at'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('dictionary_search_input')),
          'clarity',
        );
        await tester.tap(find.byKey(const Key('dictionary_search_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('O\'zbekcha: aniqlik'), findsOneWidget);
        expect(
          find.text('Aniq va tushunish oson bo\'lish xususiyati.'),
          findsOneWidget,
        );
        expect(
          find.text('Tarjimasi: "U ajoyib aniqlik bilan gapirdi."'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'admin adds, toggles, deletes tasks, and updates blocker list',
      (tester) async {
        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => DateTime(2026, 12, 10, 14, 0),
            initialAdminMode: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sokin Fokus'), findsOneWidget);
        expect(find.text('0 / 5 vazifa bajarildi'), findsOneWidget);
        expect(find.text('2 ilova'), findsOneWidget);

        // Open blocker settings and enable YouTube too.
        await tester.tap(find.byKey(const Key('open_blocker_sheet')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('YouTube'));
        await tester.tap(find.text('YouTube'));
        await tester.pumpAndSettle();
        final saveBlockerBtn = find.text('Himoya ro\'yxatini saqlash');
        await tester.ensureVisible(saveBlockerBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBlockerBtn);
        await tester.pumpAndSettle();

        expect(find.text('3 ilova'), findsOneWidget);

        // Add a new task.
        await tester.tap(find.text('Yangi vazifa'));
        await tester.pumpAndSettle();

        final addTaskSubmitBtn = find.text('Vazifani qo\'shish');
        await tester.ensureVisible(addTaskSubmitBtn);
        await tester.tap(addTaskSubmitBtn);
        await tester.pumpAndSettle();
        expect(find.text('Iltimos, vazifa nomini kiriting'), findsOneWidget);

        await tester.enterText(
          find.byType(TextFormField),
          'Ingliz tili mashqi',
        );
        await tester.tap(find.text('11:30 – 12:00'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(addTaskSubmitBtn);
        await tester.tap(addTaskSubmitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Ingliz tili mashqi'), findsOneWidget);

        // Toggle task #1 completion.
        final toggleTask1 = find.byKey(const Key('task_toggle_1'));
        await tester.scrollUntilVisible(
          toggleTask1,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(toggleTask1);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('1 / 6 vazifa bajarildi'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 6 vazifa bajarildi'), findsOneWidget);

        // Delete task #2 and undo.
        final deleteTask2 = find.byKey(const Key('task_delete_2'));
        await tester.scrollUntilVisible(
          deleteTask2,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(deleteTask2);
        await tester.pumpAndSettle();
        expect(find.text('Asosiy ish va chuqur diqqat vaqti'), findsNothing);

        await tester.tap(find.text('Bekor qilish'));
        await tester.pumpAndSettle();
        expect(find.text('Asosiy ish va chuqur diqqat vaqti'), findsOneWidget);
      },
    );

    testWidgets(
      'focus timer supports 120m (2h) selection, WordRecall access, pause, exit confirm, and saving minutes',
      (tester) async {
        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => DateTime(2026, 12, 10, 14, 0),
          ),
        );
        await tester.pumpAndSettle();

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('task_focus_2')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('120 daq'));
        await tester.pumpAndSettle();
        expect(find.text('02:00:00'), findsOneWidget);

        await tester.tap(find.text('25 daq'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Boshlash'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('24:58'), findsOneWidget);

        await tester.tap(find.byKey(const Key('open_wordrecall_from_timer')));
        await tester.pumpAndSettle();
        expect(find.text('Dars: WordRecallUZ'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pauza'));
        await tester.pump();
        await tester.tap(find.text('Davom ettirish'));
        await tester.pump();
        for (int i = 0; i < 1498; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pumpAndSettle();

        await tester.tap(find.text('Saqlash va qaytish'));
        await tester.pumpAndSettle();

        expect(find.text('50 daq'), findsNWidgets(2));
      },
    );
  });

  group('Stage 5 Pro features tests', () {
    testWidgets(
      'shows due task reminder banner and allows Strict Mode math unlock',
      (tester) async {
        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => DateTime(2026, 12, 15, 9, 0),
            initialAdminMode: true,
          ),
        );
        await tester.pumpAndSettle();

        // 09:00 matches task #2 start time -> reminder banner is visible.
        expect(find.byKey(const Key('task_reminder_banner')), findsOneWidget);

        // Test StrictUnlockDialog rejects wrong answer and unlocks on correct answer.
        var dialogResult = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      dialogResult = await showStrictUnlockDialog(
                        context,
                        actionTitle: 'Test qulfi',
                        leftOperand: 12,
                        rightOperand: 4,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('12 × 4 = ?'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('strict_unlock_input')),
          '40',
        );
        await tester.tap(find.byKey(const Key('strict_unlock_confirm')));
        await tester.pumpAndSettle();
        expect(
          find.text('Noto\'g\'ri javob. Diqqatni jamlashda davom eting!'),
          findsOneWidget,
        );
        expect(dialogResult, isFalse);

        await tester.enterText(
          find.byKey(const Key('strict_unlock_input')),
          '48',
        );
        await tester.tap(find.byKey(const Key('strict_unlock_confirm')));
        await tester.pumpAndSettle();
        expect(dialogResult, isTrue);
      },
    );

    testWidgets(
      'Pomodoro transitions to break, toggles ambient chips, and shows live timer in WordRecall',
      (tester) async {
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          MaterialApp(
            home: FocusTimerScreen(
              task: const Task(
                id: 'p1',
                title: 'Pomodoro mashqi',
                time: '09:00',
                endTime: '10:00',
              ),
              blockerService: blocker,
              studyResources: StudyResource.defaults(),
              initialSecondsOverride: 5,
              breakDurationSeconds: 5,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('pomodoro_toggle_chip')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ambient_chip_rain')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ambient_volume_slider')), findsOneWidget);

        await tester.tap(find.text('Boshlash'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // Open WordRecall from active timer and check live countdown banner.
        await tester.tap(find.byKey(const Key('open_wordrecall_from_timer')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('wordrecall_live_timer')), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // Advance timer past 5s focus completion -> enters Tanaffus (break) phase!
        for (int i = 0; i < 5; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(find.text('Tanaffus'), findsOneWidget);

        // Advance past 5s break -> returns to ready next Pomodoro round.
        for (int i = 0; i < 6; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(find.text('Tayyor'), findsOneWidget);
      },
    );

    testWidgets(
      'AI assistant compresses images, rotates backup API keys on 429, and renders reply',
      (tester) async {
        final storage = StorageService.memory();
        await storage.saveGeminiApiKeys(['key_quota_full', 'key_backup_ok']);
        expect(
          await storage.loadGeminiApiKeys(),
          ['key_quota_full', 'key_backup_ok'],
        );

        final transport = _FakeHttpTransport();
        final aiService = GeminiAiService(transport: transport);
        final tinyPng = Uint8List.fromList(const [
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]);

        var keys = ['key_quota_full', 'key_backup_ok'];
        await tester.pumpWidget(
          MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) => AiAssistantScreen(
                apiKeys: keys,
                aiService: aiService,
                imagePicker: () async => PickedCompressedImage(
                  bytes: tinyPng,
                  mimeType: 'image/png',
                  fileName: 'homework.png',
                  originalBytes: 1024 * 1024,
                ),
                onSaveApiKeys: (next) => setState(() => keys = next),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('ai_pick_image_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('homework.png'), findsOneWidget);
        expect(find.textContaining('-100% tejaldi'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('ai_prompt_input')),
          'Rasmdagi matnni tushuntir',
        );
        await tester.tap(find.byKey(const Key('ai_send_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('Zaxira API kalitga avtomatik o\'tildi'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Bu matnda diqqatni bitta muhim ishga qaratish haqida aytilgan.',
          ),
          findsOneWidget,
        );

        final fallbackReply = await aiService.ask(
          apiKeys: const ['key_503_then_lite'],
          prompt: 'Salom',
        );
        expect(fallbackReply.text, isNotEmpty);
      },
    );

    testWidgets(
      'Focus timer supports Lo-fi, Fireplace, Forest sounds and custom MP3 audio picker',
      (tester) async {
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          MaterialApp(
            home: FocusTimerScreen(
              task: const Task(
                id: 'a1',
                title: 'Musiqa testi',
                time: '10:00',
                endTime: '11:00',
              ),
              blockerService: blocker,
              audioPicker: () async => const PickedAudioTrack(
                title: 'lofi_chill.mp3',
                uri: 'blob:http://localhost/audio-1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final lofiChip = find.byKey(const Key('ambient_chip_lofi'));
        await tester.ensureVisible(lofiChip);
        await tester.tap(lofiChip);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ambient_volume_slider')), findsOneWidget);

        final customChip = find.byKey(const Key('ambient_chip_custom'));
        await tester.ensureVisible(customChip);
        await tester.tap(customChip);
        await tester.pumpAndSettle();
        expect(find.text('lofi_chill.mp3'), findsOneWidget);
        expect(find.byKey(const Key('pick_custom_audio_btn')), findsOneWidget);
      },
    );

    testWidgets(
      'Stage 6: Pro license activation, Daily Goal & Achievements, Share Card, and AI Mini-Quiz',
      (tester) async {
        final generatedCode = ProLicenseValidator.generateCode(4321);
        expect(ProLicenseValidator.isValidCode(generatedCode), isTrue);
        expect(ProLicenseValidator.isValidCode('INVALID-0000'), isFalse);

        final storage = StorageService.memory();
        final blocker = _SpyAppBlockerService();

        await tester.pumpWidget(
          SokinFokusApp(
            storageService: storage,
            blockerService: blocker,
            nowProvider: () => DateTime(2026, 12, 18, 14, 0),
          ),
        );
        await tester.pumpAndSettle();

        // Activate Pro license via header badge.
        expect(find.text('Pro olish'), findsOneWidget);
        await tester.tap(find.byKey(const Key('header_pro_badge')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('pro_code_input')),
          generatedCode,
        );
        await tester.tap(find.byKey(const Key('pro_activate_btn')));
        await tester.pumpAndSettle();
        expect(find.text('PRO'), findsOneWidget);

        // Open Statistika tab, change daily goal, inspect badges & share card.
        await tester.tap(find.text('Statistika'));
        await tester.pumpAndSettle();
        final goalChip = find.byKey(const Key('daily_goal_chip_60'));
        await tester.scrollUntilVisible(
          goalChip,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(goalChip);
        await tester.pumpAndSettle();
        expect(find.textContaining('0 / 60 daqiqa'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Yutuq nishonlari'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Yutuq nishonlari'), findsOneWidget);

        await tester.tap(find.byKey(const Key('stats_share_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('share_summary_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('copy_share_summary_btn')));
        await tester.pumpAndSettle();

        // Test interactive AI Mini-Quiz.
        final aiService = GeminiAiService(transport: _FakeHttpTransport());
        await tester.pumpWidget(
          MaterialApp(
            home: AiAssistantScreen(
              apiKeys: const ['valid_key'],
              aiService: aiService,
              onSaveApiKeys: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ai_starter_quiz_chip')));
        await tester.pumpAndSettle();
        expect(
          find.text('1. Focus so\'zining o\'zbekcha ma\'nosi nima?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Diqqat'));
        await tester.pumpAndSettle();
        expect(
          find.text('Focus — diqqatni bir joyga jamlash.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('ai_quiz_score_banner')), findsOneWidget);
      },
    );

    testWidgets(
      'Accessibility disclosure dialog explains usage and only requests settings after consent',
      (tester) async {
        final spyBlocker = _SpyAppBlockerService();
        var latestResult = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      latestResult = await requestAccessibilityWithDisclosure(
                        context,
                        spyBlocker,
                      );
                    },
                    child: const Text('AskA11y'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('AskA11y'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('accessibility_disclosure_dialog')), findsOneWidget);

        await tester.tap(find.text('Bekor qilish'));
        await tester.pumpAndSettle();
        expect(latestResult, isFalse);
        expect(spyBlocker.accessibilityRequestCalls, 0);

        await tester.tap(find.text('AskA11y'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('accessibility_disclosure_accept')));
        await tester.pumpAndSettle();
        expect(latestResult, isTrue);
        expect(spyBlocker.accessibilityRequestCalls, 1);
      },
    );
  });
}
