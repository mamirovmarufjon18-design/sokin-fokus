import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/blocked_app.dart';
import '../models/focus_stats.dart';
import '../models/pro_license.dart';
import '../models/schedule_block_rule.dart';
import '../models/study_resource.dart';
import '../models/task.dart';
import '../services/admin_auth.dart';
import '../services/app_blocker_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/storage_service.dart';
import '../widgets/accessibility_disclosure_dialog.dart';
import '../widgets/pro_membership_sheet.dart';
import 'ai_assistant_screen.dart';
import 'focus_timer_screen.dart';
import 'stats_screen.dart';
import 'wordrecall_screen.dart';

enum _TaskFilter { all, active, completed }

class TaskListScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;
  final StorageService? storageService;
  final AppBlockerService? blockerService;
  final CloudSyncService? cloudService;
  final DateTime Function()? nowProvider;
  final bool initialAdminMode;
  final bool Function(String password)? adminPasswordVerifier;

  const TaskListScreen({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = false,
    this.storageService,
    this.blockerService,
    this.cloudService,
    this.nowProvider,
    this.initialAdminMode = false,
    this.adminPasswordVerifier,
  });

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  static const List<String> _uzbekMonths = [
    'yanvar',
    'fevral',
    'mart',
    'aprel',
    'may',
    'iyun',
    'iyul',
    'avgust',
    'sentabr',
    'oktabr',
    'noyabr',
    'dekabr',
  ];

  static final List<Task> _defaultTasks = [
    const Task(
      id: '1',
      title: 'Ertalabki uyg\'onish, nonushta va kun rejasi',
      time: '07:00',
      endTime: '08:00',
      blockDistractions: false,
    ),
    const Task(
      id: '2',
      title: 'Asosiy ish va chuqur diqqat vaqti',
      time: '09:00',
      endTime: '11:30',
      focusMinutes: 25,
      blockDistractions: true,
    ),
    const Task(
      id: '3',
      title: 'Yarim soat dars tayyorlash (WordRecallUZ)',
      time: '11:30',
      endTime: '12:00',
      blockDistractions: true,
    ),
    const Task(
      id: '4',
      title: 'Tushlik va dam olish tanaffusi',
      time: '12:00',
      endTime: '13:00',
      blockDistractions: false,
    ),
    const Task(
      id: '5',
      title: 'Qo\'shimcha ishlar va kunlik yakun',
      time: '13:00',
      endTime: '14:00',
      blockDistractions: true,
    ),
  ];

  late final StorageService _storage;
  late final AppBlockerService _blockerService;
  late final CloudSyncService _cloud;

  List<Task> _tasks = List<Task>.from(_defaultTasks);
  List<BlockedApp> _blockedApps = BlockedApp.defaults();
  ScheduleBlockRule _scheduleRule = const ScheduleBlockRule();
  FocusStats _stats = const FocusStats();
  bool _strictModeEnabled = false;
  List<StudyResource> _studyResources = StudyResource.defaults();
  List<String> _geminiApiKeys = const [];
  String? _proLicenseCode;
  String _announcement = 'Kunlik fokus va dars tartibingizga xush kelibsiz!';
  String _wordRecallUrl = 'https://wordrecalluz.netlify.app/';
  String? _adminAccessToken;
  String? _adminEmail;
  bool _localAdminDemo = false;

  int? _quickBlockEndMillis;
  int _selectedTabIndex = 0;
  bool _hasOpenedWordRecall = false;
  _TaskFilter _activeFilter = _TaskFilter.all;
  int _nextId = 6;
  bool _isSyncingCloud = false;
  Task? _activeReminderTask;
  String? _lastNotifiedTaskMinute;

  Timer? _quickBlockTicker;
  Timer? _scheduleTicker;
  int _secretTapCount = 0;
  DateTime? _lastSecretTapAt;

  bool get _isAdmin =>
      (_adminAccessToken != null && _adminAccessToken!.isNotEmpty) ||
      _localAdminDemo;

  bool get _isProUnlocked =>
      _isAdmin || ProLicenseValidator.isValidCode(_proLicenseCode);

  @override
  void initState() {
    super.initState();
    _storage = widget.storageService ?? StorageService();
    _blockerService = widget.blockerService ?? AppBlockerService();
    _cloud = widget.cloudService ?? CloudSyncService();
    _localAdminDemo = widget.initialAdminMode;
    unawaited(_hydrateSavedState());
    _scheduleTicker = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (!mounted) return;
        _checkDueTaskReminders();
        setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _quickBlockTicker?.cancel();
    _scheduleTicker?.cancel();
    super.dispose();
  }

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  Future<void> _hydrateSavedState() async {
    final savedTasks = await _storage.loadTasks();
    final savedBlockedIds = await _storage.loadBlockedAppIds();
    final savedSchedule = await _storage.loadScheduleRule();
    final savedQuickEnd = await _storage.loadQuickBlockEndMillis();
    final savedAnnouncement = await _storage.loadAnnouncement();
    final savedWordRecallUrl = await _storage.loadWordRecallUrl();
    final savedAdminSession = await _storage.loadAdminSession();
    final savedLocalAdminDemo = await _storage.loadLocalAdminDemo();
    final savedStrictMode = await _storage.loadStrictMode();
    final savedStats = await _storage.loadStats();
    final savedResources = await _storage.loadStudyResources();
    final savedGeminiKeys = await _storage.loadGeminiApiKeys();
    final savedProCode = await _storage.loadProLicenseCode();
    final nativeBlockedCount = await _blockerService.getBlockedAttemptsCount();
    if (!mounted) return;

    final nowMs = _now().millisecondsSinceEpoch;
    final activeQuickEnd =
        savedQuickEnd != null && savedQuickEnd > nowMs ? savedQuickEnd : null;
    if (savedQuickEnd != null && activeQuickEnd == null) {
      unawaited(_storage.saveQuickBlockEndMillis(null));
    }

    var nextStats = savedStats ?? const FocusStats();
    if (nativeBlockedCount > nextStats.blockedAttempts) {
      nextStats = nextStats.copyWith(blockedAttempts: nativeBlockedCount);
    }

    setState(() {
      if (savedTasks != null) {
        _tasks = savedTasks;
        _recomputeNextId(savedTasks);
      }
      if (savedBlockedIds != null) {
        _applySelectedBlockedIds(savedBlockedIds);
      }
      if (savedSchedule != null) {
        _scheduleRule = savedSchedule;
      }
      if (savedAnnouncement != null) {
        _announcement = savedAnnouncement;
      }
      if (savedWordRecallUrl != null && savedWordRecallUrl.trim().isNotEmpty) {
        _wordRecallUrl = savedWordRecallUrl.trim();
      }
      if (savedAdminSession != null) {
        _adminAccessToken = savedAdminSession.token;
        _adminEmail = savedAdminSession.email;
      }
      if (widget.initialAdminMode || savedLocalAdminDemo) {
        _localAdminDemo = true;
      }
      _strictModeEnabled = savedStrictMode;
      if (savedResources != null && savedResources.isNotEmpty) {
        _studyResources = savedResources;
      }
      _geminiApiKeys = savedGeminiKeys;
      _proLicenseCode = savedProCode;
      _stats = nextStats;
      _quickBlockEndMillis = activeQuickEnd;
    });
    _checkDueTaskReminders();

    if (activeQuickEnd != null) {
      _startQuickBlockTicker();
      final remainingSeconds = ((activeQuickEnd - nowMs) / 1000).ceil();
      if (remainingSeconds > 0) {
        unawaited(
          _blockerService.startBlocking(
            packages: _selectedPackages,
            durationSeconds: remainingSeconds,
            taskTitle: 'Tez himoya qalqoni',
          ),
        );
      }
    }
    unawaited(_syncNativeSchedule());

    if (_cloud.isConfigured) {
      await _refreshFromCloud();
    }
  }

  void _recomputeNextId(List<Task> tasks) {
    final maxNumericId = tasks.fold<int>(0, (maxId, task) {
      final parsed = int.tryParse(task.id) ?? 0;
      return parsed > maxId ? parsed : maxId;
    });
    _nextId = maxNumericId + 1;
  }

  void _applySelectedBlockedIds(List<String> ids) {
    final selected = ids.toSet();
    _blockedApps = _blockedApps
        .map((app) => app.copyWith(isSelected: selected.contains(app.id)))
        .toList();
  }

  Future<void> _refreshFromCloud() async {
    if (!_cloud.isConfigured) return;
    setState(() {
      _isSyncingCloud = true;
    });
    final cloudState = await _cloud.fetchPublicState();
    if (!mounted) return;

    setState(() {
      _isSyncingCloud = false;
      if (cloudState != null) {
        _announcement = cloudState.announcement;
        _wordRecallUrl = cloudState.wordRecallUrl;
        _scheduleRule = cloudState.scheduleRule;
        _applySelectedBlockedIds(cloudState.blockedAppIds);
        if (cloudState.studyResources.isNotEmpty) {
          _studyResources = cloudState.studyResources;
        }

        final localById = {for (final t in _tasks) t.id: t};
        if (cloudState.tasks.isNotEmpty) {
          _tasks = cloudState.tasks.map((remoteTask) {
            final local = localById[remoteTask.id];
            if (local == null) return remoteTask;
            return remoteTask.copyWith(
              isCompleted: local.isCompleted,
              focusMinutes: local.focusMinutes,
            );
          }).toList();
          _recomputeNextId(_tasks);
        }
      }
    });

    if (cloudState != null) {
      _persistTasks();
      _persistBlockedApps();
      unawaited(_storage.saveScheduleRule(_scheduleRule));
      unawaited(_storage.saveAnnouncement(_announcement));
      unawaited(_storage.saveWordRecallUrl(_wordRecallUrl));
      unawaited(_storage.saveStudyResources(_studyResources));
      unawaited(_syncNativeSchedule());
    }
  }

  Future<void> _publishCloudIfAuthenticated() async {
    final token = _adminAccessToken;
    if (!_cloud.isConfigured || token == null || token.isEmpty) return;
    try {
      await _cloud.publishAll(
        accessToken: token,
        announcement: _announcement,
        wordRecallUrl: _wordRecallUrl,
        scheduleRule: _scheduleRule,
        blockedAppIds:
            _blockedApps.where((a) => a.isSelected).map((a) => a.id).toList(),
        tasks: _tasks,
        studyResources: _studyResources,
      );
    } on CloudSyncException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  List<String> get _selectedPackages => _blockedApps
      .where((a) => a.isSelected)
      .expand((a) => a.androidPackages)
      .toList();

  Future<void> _syncNativeSchedule() async {
    await _blockerService.setScheduleRule(
      enabled: _scheduleRule.enabled,
      startMinutes: _scheduleRule.startMinutes,
      endMinutes: _scheduleRule.endMinutes,
      packages: _selectedPackages,
    );
  }

  void _startQuickBlockTicker() {
    _quickBlockTicker?.cancel();
    _quickBlockTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final endMs = _quickBlockEndMillis;
      if (endMs == null || _now().millisecondsSinceEpoch >= endMs) {
        timer.cancel();
        setState(() {
          _quickBlockEndMillis = null;
        });
        unawaited(_storage.saveQuickBlockEndMillis(null));
        unawaited(_blockerService.stopBlocking());
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _startQuickBlock(int minutes) async {
    final packages = _selectedPackages;
    if (packages.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content:
                Text('Avval "Ilovalarni bloklash" dan kamida 1 ta ilova tanlang'),
          ),
        );
      return;
    }

    final durationSeconds = minutes * 60;
    final endMs = _now().millisecondsSinceEpoch + durationSeconds * 1000;
    setState(() {
      _quickBlockEndMillis = endMs;
    });
    _startQuickBlockTicker();
    unawaited(_storage.saveQuickBlockEndMillis(endMs));
    await _blockerService.startBlocking(
      packages: packages,
      durationSeconds: durationSeconds,
      taskTitle: '${minutes ~/ 60} soatlik qalqon',
    );

    if (!mounted) return;
    final selectedNames = _blockedApps
        .where((a) => a.isSelected)
        .map((a) => a.name)
        .join(', ');
    final durationLabel =
        minutes >= 60 ? '${minutes ~/ 60} soat ($minutes daqiqa)' : '$minutes daqiqa';

    var needsAndroidPermission = false;
    if (_blockerService.isAndroidNative) {
      final status = await _blockerService.getPermissionStatus();
      needsAndroidPermission = !status.allPermissionsGranted;
    }
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            needsAndroidPermission
                ? '$selectedNames tanlandi, lekin tizim bloklashi uchun "Maxsus imkoniyatlar" ruxsatini yoqing!'
                : '$selectedNames $durationLabel ga bloklandi',
          ),
          action: needsAndroidPermission
              ? SnackBarAction(
                  label: 'Yoqish',
                  onPressed: () {
                    unawaited(
                      requestAccessibilityWithDisclosure(
                        context,
                        _blockerService,
                      ),
                    );
                  },
                )
              : null,
        ),
      );
  }

  void _checkDueTaskReminders() {
    final now = _now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final hhmm = '$hh:$mm';

    for (final task in _tasks) {
      if (!task.isCompleted && task.time == hhmm) {
        final marker = '${now.year}-${now.month}-${now.day}-$hhmm-${task.id}';
        if (_lastNotifiedTaskMinute == marker) return;
        _lastNotifiedTaskMinute = marker;
        if (mounted) {
          setState(() {
            _activeReminderTask = task;
          });
        }
        unawaited(
          _blockerService.showReminderNotification(
            title: 'Vazifa vaqti keldi ($hhmm)',
            body: task.title,
          ),
        );
        return;
      }
    }
  }

  Future<void> _stopQuickBlock() async {
    if (_isQuickBlockActive) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Vaqt qulfi faol! Belgilangan vaqt tugamaguncha blokni o\'chirib bo\'lmaydi.',
            ),
          ),
        );
      return;
    }

    _quickBlockTicker?.cancel();
    setState(() {
      _quickBlockEndMillis = null;
    });
    unawaited(_storage.saveQuickBlockEndMillis(null));
    await _blockerService.stopBlocking();
  }

  bool get _isQuickBlockActive {
    final endMs = _quickBlockEndMillis;
    return endMs != null && endMs > _now().millisecondsSinceEpoch;
  }

  String get _quickBlockRemainingLabel {
    final endMs = _quickBlockEndMillis;
    if (endMs == null) return '';
    final diffSeconds =
        ((endMs - _now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 86400);
    final h = (diffSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((diffSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (diffSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  bool get _isScheduleBlockActiveNow =>
      _selectedBlockerCount > 0 && _scheduleRule.isActiveAt(_now());

  bool get _isAnyShieldActive =>
      _isQuickBlockActive || _isScheduleBlockActiveNow;

  void _persistTasks() {
    unawaited(_storage.saveTasks(_tasks));
  }

  void _persistBlockedApps() {
    final ids =
        _blockedApps.where((a) => a.isSelected).map((a) => a.id).toList();
    unawaited(_storage.saveBlockedAppIds(ids));
  }

  int get _completedCount => _tasks.where((t) => t.isCompleted).length;

  int get _totalFocusMinutes =>
      _tasks.fold(0, (sum, task) => sum + task.focusMinutes);

  int get _selectedBlockerCount =>
      _blockedApps.where((app) => app.isSelected).length;

  double get _completionRatio =>
      _tasks.isEmpty ? 0.0 : _completedCount / _tasks.length;

  List<Task> get _filteredTasks {
    switch (_activeFilter) {
      case _TaskFilter.all:
        return _tasks;
      case _TaskFilter.active:
        return _tasks.where((t) => !t.isCompleted).toList();
      case _TaskFilter.completed:
        return _tasks.where((t) => t.isCompleted).toList();
    }
  }

  String _todayLabel() {
    final now = _now();
    return '${now.day}-${_uzbekMonths[now.month - 1]}';
  }

  void _toggleTask(String id) {
    var delta = 0;
    setState(() {
      final index = _tasks.indexWhere((t) => t.id == id);
      if (index != -1) {
        final current = _tasks[index];
        final nextCompleted = !current.isCompleted;
        delta = nextCompleted ? 1 : -1;
        _tasks[index] = current.copyWith(isCompleted: nextCompleted);
        _stats = _stats.incrementCompletedTasks(_now(), delta);
        if (_activeReminderTask?.id == id && nextCompleted) {
          _activeReminderTask = null;
        }
      }
    });
    _persistTasks();
    if (delta != 0) {
      unawaited(_storage.saveStats(_stats));
    }
  }

  void _deleteTask(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final removed = _tasks[index];
    setState(() {
      _tasks.removeAt(index);
    });
    _persistTasks();
    unawaited(_publishCloudIfAuthenticated());

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text('"${removed.title}" o\'chirildi'),
        action: SnackBarAction(
          label: 'Bekor qilish',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              final insertIndex = index.clamp(0, _tasks.length);
              _tasks.insert(insertIndex, removed);
            });
            _persistTasks();
            unawaited(_publishCloudIfAuthenticated());
          },
        ),
      ),
    );
  }

  Future<void> _openFocusTimer(Task task) async {
    final earnedMinutes = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => FocusTimerScreen(
          task: task,
          blockedApps: _blockedApps,
          blockerService: _blockerService,
          strictModeEnabled: _strictModeEnabled,
          studyResources: _studyResources,
          wordRecallUrl: _wordRecallUrl,
        ),
      ),
    );

    if (!mounted) return;

    if (_isQuickBlockActive) {
      final remainingSeconds =
          ((_quickBlockEndMillis! - _now().millisecondsSinceEpoch) / 1000)
              .ceil();
      if (remainingSeconds > 0) {
        unawaited(
          _blockerService.startBlocking(
            packages: _selectedPackages,
            durationSeconds: remainingSeconds,
            taskTitle: 'Tez himoya qalqoni',
          ),
        );
      }
    }
    unawaited(_syncNativeSchedule());

    final nativeBlocked = await _blockerService.getBlockedAttemptsCount();
    if (!mounted) return;

    if ((earnedMinutes == null || earnedMinutes <= 0) &&
        nativeBlocked <= _stats.blockedAttempts) {
      return;
    }

    setState(() {
      if (earnedMinutes != null && earnedMinutes > 0) {
        final index = _tasks.indexWhere((t) => t.id == task.id);
        if (index != -1) {
          final current = _tasks[index];
          _tasks[index] = current.copyWith(
            focusMinutes: current.focusMinutes + earnedMinutes,
          );
        }
        _stats = _stats.addFocusMinutes(_now(), earnedMinutes);
      }
      if (nativeBlocked > _stats.blockedAttempts) {
        _stats = _stats.copyWith(blockedAttempts: nativeBlocked);
      }
    });
    _persistTasks();
    unawaited(_storage.saveStats(_stats));

    if (earnedMinutes != null && earnedMinutes > 0) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '"${task.title}" vazifasiga +$earnedMinutes daqiqa fokus qo\'shildi',
            ),
          ),
        );
    }
  }

  Future<void> _showAddTaskSheet() async {
    final newTask = await showModalBottomSheet<Task>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _AddTaskSheet(id: (_nextId++).toString()),
    );

    if (!mounted || newTask == null) return;
    setState(() {
      _tasks.insert(0, newTask);
    });
    _persistTasks();
    unawaited(_publishCloudIfAuthenticated());
  }

  Future<void> _showBlockerSettingsSheet() async {
    final lockedWhileEditing = _isAnyShieldActive;
    final previousSelectedIds = _blockedApps
        .where((a) => a.isSelected)
        .map((a) => a.id)
        .toSet();
    final result = await showModalBottomSheet<_BlockerSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _BlockerSettingsSheet(
        initialApps: _blockedApps,
        initialSchedule: _scheduleRule,
        initialStrictMode: _strictModeEnabled,
        isShieldLocked: lockedWhileEditing,
        isQuickBlockActive: _isQuickBlockActive,
        blockerService: _blockerService,
      ),
    );

    if (!mounted || result == null) return;
    final safeApps = lockedWhileEditing
        ? result.apps
            .map(
              (app) => previousSelectedIds.contains(app.id)
                  ? app.copyWith(isSelected: true)
                  : app,
            )
            .toList()
        : result.apps;
    setState(() {
      _blockedApps = safeApps;
      if (!lockedWhileEditing) {
        _scheduleRule = result.scheduleRule;
        _strictModeEnabled = result.strictModeEnabled;
      } else {
        _strictModeEnabled = _strictModeEnabled || result.strictModeEnabled;
      }
    });
    _persistBlockedApps();
    unawaited(_storage.saveScheduleRule(_scheduleRule));
    unawaited(_storage.saveStrictMode(_strictModeEnabled));
    unawaited(_syncNativeSchedule());
    unawaited(_publishCloudIfAuthenticated());

    if (result.quickBlockMinutes != null) {
      final candidateEndMs = _now()
          .add(Duration(minutes: result.quickBlockMinutes!))
          .millisecondsSinceEpoch;
      if (_quickBlockEndMillis == null || candidateEndMs > _quickBlockEndMillis!) {
        await _startQuickBlock(result.quickBlockMinutes!);
      }
    }
  }

  void _handleSecretTitleTap() {
    final now = DateTime.now();
    if (_lastSecretTapAt == null ||
        now.difference(_lastSecretTapAt!) > const Duration(seconds: 2)) {
      _secretTapCount = 0;
    }
    _lastSecretTapAt = now;
    _secretTapCount += 1;
    if (_secretTapCount >= 5) {
      _secretTapCount = 0;
      _lastSecretTapAt = null;
      unawaited(_showAdminSheet());
    }
  }

  Future<void> _showAdminSheet() async {
    final result = await showModalBottomSheet<_AdminSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _AdminControlSheet(
        cloud: _cloud,
        isAdmin: _isAdmin,
        adminEmail: _adminEmail ?? (_localAdminDemo ? 'Mahalliy Admin' : null),
        initialAnnouncement: _announcement,
        initialWordRecallUrl: _wordRecallUrl,
        initialResources: _studyResources,
        adminPasswordVerifier: widget.adminPasswordVerifier,
      ),
    );

    if (!mounted || result == null) return;

    if (result.openProTools) {
      await _showProMembershipSheet();
      return;
    }

    if (result.loggedOut) {
      setState(() {
        _adminAccessToken = null;
        _adminEmail = null;
        _localAdminDemo = false;
      });
      unawaited(_storage.clearAdminSession());
      unawaited(_storage.saveLocalAdminDemo(false));
      return;
    }

    if (result.session != null) {
      setState(() {
        _adminAccessToken = result.session!.accessToken;
        _adminEmail = result.session!.email;
        _localAdminDemo = false;
      });
      unawaited(
        _storage.saveAdminSession(
          token: result.session!.accessToken,
          email: result.session!.email,
        ),
      );
      unawaited(_storage.saveLocalAdminDemo(false));
    } else if (result.enabledLocalDemo) {
      setState(() {
        _localAdminDemo = true;
      });
      unawaited(_storage.saveLocalAdminDemo(true));
    }

    if (result.updatedAnnouncement != null ||
        result.updatedWordRecallUrl != null ||
        result.updatedResources != null) {
      setState(() {
        if (result.updatedAnnouncement != null) {
          _announcement = result.updatedAnnouncement!;
        }
        if (result.updatedWordRecallUrl != null &&
            result.updatedWordRecallUrl!.trim().isNotEmpty) {
          _wordRecallUrl = result.updatedWordRecallUrl!.trim();
        }
        if (result.updatedResources != null &&
            result.updatedResources!.isNotEmpty) {
          _studyResources = result.updatedResources!;
        }
      });
      unawaited(_storage.saveAnnouncement(_announcement));
      unawaited(_storage.saveWordRecallUrl(_wordRecallUrl));
      unawaited(_storage.saveStudyResources(_studyResources));
      await _publishCloudIfAuthenticated();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _cloud.isConfigured && _adminAccessToken != null
                  ? 'O\'zgarishlar bulutga saqlandi — barcha foydalanuvchilar ko\'radi!'
                  : 'Admin o\'zgarishlari mahalliy saqlandi.',
            ),
          ),
        );
    }
  }

  Future<void> _showProMembershipSheet() async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ProMembershipSheet(
        currentLicenseCode: _proLicenseCode,
        isAdmin: _isAdmin,
        onUpdateLicense: (code) {
          setState(() {
            _proLicenseCode = code;
          });
          unawaited(_storage.saveProLicenseCode(code));
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    code == null
                        ? 'Pro litsenziya o\'chirildi.'
                        : 'Sokin Fokus Pro faollashtirildi!',
                  ),
                ),
              );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shieldLabel = _isQuickBlockActive
        ? _quickBlockRemainingLabel
        : _isScheduleBlockActiveNow
            ? _scheduleRule.rangeLabel
            : '';

    return Scaffold(
      floatingActionButton: _selectedTabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: _showAddTaskSheet,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Yangi vazifa'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (index) async {
          if (index == 1) {
            final nativeBlocked = await _blockerService.getBlockedAttemptsCount();
            if (mounted && nativeBlocked > _stats.blockedAttempts) {
              _stats = _stats.copyWith(blockedAttempts: nativeBlocked);
            }
          }
          if (!mounted) return;
          setState(() {
            _selectedTabIndex = index;
            if (index == 2) {
              _hasOpenedWordRecall = true;
            }
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            label: 'Kun tartibi',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_rounded),
            label: 'Statistika',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_rounded),
            label: 'Dars',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_rounded),
            label: 'AI',
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedTabIndex,
        children: [
          _buildTasksBody(context),
          StatsScreen(
            stats: _stats,
            todayCompletedTasks: _completedCount,
            todayTotalTasks: _tasks.length,
            strictModeEnabled: _strictModeEnabled,
            isProUnlocked: _isProUnlocked,
            onChangeDailyGoal: (goalMinutes) {
              setState(() {
                _stats = _stats.copyWith(dailyGoalMinutes: goalMinutes);
              });
              unawaited(_storage.saveStats(_stats));
            },
            onOpenProSheet: _showProMembershipSheet,
            nowOverride: widget.nowProvider?.call(),
          ),
          if (_hasOpenedWordRecall)
            WordRecallScreen(
              url: _wordRecallUrl,
              resources: _studyResources,
              isShieldActive: _isAnyShieldActive,
              shieldLabel: shieldLabel,
            )
          else
            const SizedBox.shrink(),
          AiAssistantScreen(
            apiKeys: _geminiApiKeys,
            onSaveApiKeys: (keys) {
              setState(() {
                _geminiApiKeys = keys;
              });
              unawaited(_storage.saveGeminiApiKeys(keys));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTasksBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filtered = _filteredTasks;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopHeader(theme, scheme),
                      if (_activeReminderTask != null) ...[
                        const SizedBox(height: 12),
                        _buildTaskReminderBanner(theme, scheme, _activeReminderTask!),
                      ],
                      if (_announcement.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _buildAnnouncementBanner(theme, scheme),
                      ],
                      const SizedBox(height: 12),
                      _buildSummaryHeroCard(theme, scheme),
                      const SizedBox(height: 12),
                      _buildQuickShieldCard(theme, scheme),
                      const SizedBox(height: 16),
                      _buildFilterBar(scheme),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(theme, scheme),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final task = filtered[index];
                      return _TaskCard(
                        key: ValueKey(task.id),
                        task: task,
                        isFirst: index == 0,
                        isLast: index == filtered.length - 1,
                        hasBlockedAppsSelected: _selectedBlockerCount > 0,
                        onToggle: () => _toggleTask(task.id),
                        onFocus: () => _openFocusTimer(task),
                        onDelete: () => _deleteTask(task.id),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(ThemeData theme, ColorScheme scheme) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _todayLabel(),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (_isAdmin) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  InkWell(
                    key: const Key('header_pro_badge'),
                    onTap: _showProMembershipSheet,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _isProUnlocked
                            ? Colors.amber.withValues(alpha: 0.24)
                            : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _isProUnlocked ? 'PRO' : 'Pro olish',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: _isProUnlocked
                              ? Colors.amber.shade900
                              : scheme.primary,
                        ),
                      ),
                    ),
                  ),
                  if (_isSyncingCloud) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              GestureDetector(
                key: const Key('secret_admin_trigger'),
                behavior: HitTestBehavior.opaque,
                onLongPress: _showAdminSheet,
                onTap: _handleSecretTitleTap,
                child: Text(
                  'Sokin Fokus',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        FilledButton.tonalIcon(
          key: const Key('open_blocker_sheet'),
          onPressed: _showBlockerSettingsSheet,
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.shield_rounded, size: 17),
          label: Text('$_selectedBlockerCount ilova'),
        ),
        const SizedBox(width: 6),
        if (_isAdmin) ...[
          IconButton.filledTonal(
            key: const Key('open_admin_btn'),
            onPressed: _showAdminSheet,
            tooltip: 'Admin boshqaruvi',
            icon: const Icon(Icons.verified_user_rounded),
          ),
          const SizedBox(width: 6),
        ],
        if (widget.onToggleTheme != null)
          IconButton.filledTonal(
            onPressed: widget.onToggleTheme,
            tooltip: widget.isDarkMode ? 'Yorug\' rejim' : 'Tungi rejim',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
      ],
    );
  }

  Widget _buildTaskReminderBanner(
    ThemeData theme,
    ColorScheme scheme,
    Task task,
  ) {
    return Container(
      key: const Key('task_reminder_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notifications_active_rounded,
            size: 20,
            color: scheme.onPrimaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vazifa vaqti keldi • ${task.time}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () {
              setState(() {
                _activeReminderTask = null;
              });
              _openFocusTimer(task);
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Fokus'),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                _activeReminderTask = null;
              });
            },
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementBanner(ThemeData theme, ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.campaign_rounded,
            size: 18,
            color: scheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _announcement,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryHeroCard(ThemeData theme, ColorScheme scheme) {
    final isDark = theme.brightness == Brightness.dark;
    final gradientColors = isDark
        ? const [Color(0xFF15342D), Color(0xFF1D433A)]
        : const [Color(0xFF146C5E), Color(0xFF1C8473)];
    final selectedNames = _blockedApps
        .where((a) => a.isSelected)
        .map((a) => a.name)
        .toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: gradientColors.first.withValues(alpha: 0.24),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bugungi kun tartibi',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$_completedCount / ${_tasks.length} vazifa bajarildi',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFFFC178),
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$_totalFocusMinutes daq',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: _completionRatio,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF9BF0DC),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                selectedNames.isNotEmpty
                    ? Icons.shield_rounded
                    : Icons.shield_outlined,
                size: 16,
                color: const Color(0xFF9BF0DC),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  selectedNames.isNotEmpty
                      ? 'Fokus qalqoni: ${selectedNames.join(', ')}'
                      : 'Chalg\'ituvchi ilovalar tanlanmagan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickShieldCard(ThemeData theme, ColorScheme scheme) {
    final isQuick = _isQuickBlockActive;
    final isSched = _isScheduleBlockActiveNow;

    final String titleText;
    final String subtitleText;
    if (isQuick) {
      titleText = '2 soatlik qalqon faol ($_quickBlockRemainingLabel)';
      subtitleText = 'Instagram va TikTok vaqtincha yopiq';
    } else if (isSched) {
      titleText = 'Jadval qalqoni faol (${_scheduleRule.rangeLabel})';
      subtitleText = 'Belgilangan vaqtda ilovalar bloklangan';
    } else if (_scheduleRule.enabled) {
      titleText = 'Avto-blok jadvali: ${_scheduleRule.rangeLabel}';
      subtitleText = 'Yoki hoziroq 2 soatga yopib qo\'ying';
    } else {
      titleText = 'Tezkor ilova qalqoni';
      subtitleText = 'Instagram va TikTok\'ni 2 soatga yopish';
    }

    return InkWell(
      onTap: _showBlockerSettingsSheet,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _isAnyShieldActive
              ? scheme.primaryContainer.withValues(alpha: 0.65)
              : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isAnyShieldActive
                ? scheme.primary.withValues(alpha: 0.45)
                : scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _isAnyShieldActive
                    ? scheme.primary
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                _isAnyShieldActive
                    ? Icons.lock_clock_rounded
                    : Icons.shield_moon_rounded,
                size: 20,
                color: _isAnyShieldActive
                    ? scheme.onPrimary
                    : scheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titleText,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isQuick)
              OutlinedButton.icon(
                key: const Key('stop_quick_block'),
                onPressed: _stopQuickBlock,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.lock_rounded, size: 15),
                label: const Text('Qulflangan'),
              )
            else
              FilledButton.tonal(
                key: const Key('quick_block_2h'),
                onPressed: () => _startQuickBlock(120),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                child: const Text('2 soat blok'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(ColorScheme scheme) {
    final allCount = _tasks.length;
    final activeCount = _tasks.where((t) => !t.isCompleted).length;
    final doneCount = _completedCount;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPill(
            label: 'Barchasi ($allCount)',
            selected: _activeFilter == _TaskFilter.all,
            onTap: () => setState(() => _activeFilter = _TaskFilter.all),
          ),
          const SizedBox(width: 8),
          _FilterPill(
            label: 'Faol ($activeCount)',
            selected: _activeFilter == _TaskFilter.active,
            onTap: () => setState(() => _activeFilter = _TaskFilter.active),
          ),
          const SizedBox(width: 8),
          _FilterPill(
            label: 'Bajarilgan ($doneCount)',
            selected: _activeFilter == _TaskFilter.completed,
            onTap: () => setState(() => _activeFilter = _TaskFilter.completed),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme scheme) {
    final isAllEmpty = _tasks.isEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isAllEmpty
                    ? Icons.task_alt_rounded
                    : Icons.filter_list_off_rounded,
                size: 40,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isAllEmpty
                  ? 'Bugun uchun vazifalar yo\'q'
                  : 'Bu bo\'limda vazifa topilmadi',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              isAllEmpty
                  ? 'Yangi vazifa qo\'shing va fokus taymeri bilan unumdor boshlang.'
                  : 'Boshqa filtrni tanlab barcha vazifalarni ko\'rishingiz mumkin.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Task task;
  final bool isFirst;
  final bool isLast;
  final bool hasBlockedAppsSelected;
  final VoidCallback onToggle;
  final VoidCallback onFocus;
  final VoidCallback onDelete;

  const _TaskCard({
    super.key,
    required this.task,
    required this.isFirst,
    required this.isLast,
    required this.hasBlockedAppsSelected,
    required this.onToggle,
    required this.onFocus,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final durationLabel = task.plannedDurationLabel;
    final isGuarded = task.blockDistractions && hasBlockedAppsSelected;

    final cardContent = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: isFirst
                        ? Colors.transparent
                        : scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                Text(
                  task.time,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: task.isCompleted
                        ? scheme.onSurfaceVariant
                        : scheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: task.isCompleted
                        ? scheme.primary
                        : isGuarded
                            ? scheme.tertiary
                            : scheme.outline,
                    border: Border.all(
                      color: scheme.surface,
                      width: 2,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast
                        ? Colors.transparent
                        : scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(
                color: task.isCompleted
                    ? scheme.surfaceContainerLow
                    : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: task.isCompleted
                      ? scheme.outlineVariant.withValues(alpha: 0.45)
                      : isGuarded
                          ? scheme.primary.withValues(alpha: 0.28)
                          : scheme.outlineVariant.withValues(alpha: 0.8),
                ),
                boxShadow: task.isCompleted
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _CompletionToggle(
                      key: Key('task_toggle_${task.id}'),
                      isCompleted: task.isCompleted,
                      onTap: onToggle,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            task.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration: task.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: task.isCompleted
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MetaTag(
                                icon: Icons.schedule_rounded,
                                label: durationLabel.isEmpty
                                    ? task.timeRangeLabel
                                    : '${task.timeRangeLabel} ($durationLabel)',
                                backgroundColor: scheme.surfaceContainerHigh,
                                foregroundColor: scheme.onSurfaceVariant,
                              ),
                              _MetaTag(
                                icon: Icons.local_fire_department_rounded,
                                label: '${task.focusMinutes} daq',
                                backgroundColor: task.focusMinutes > 0
                                    ? scheme.tertiaryContainer
                                    : scheme.surfaceContainerHigh,
                                foregroundColor: task.focusMinutes > 0
                                    ? scheme.onTertiaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                              if (isGuarded)
                                _MetaTag(
                                  icon: Icons.shield_rounded,
                                  label: 'Himoya',
                                  backgroundColor: scheme.primaryContainer,
                                  foregroundColor: scheme.onPrimaryContainer,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      key: Key('task_focus_${task.id}'),
                      onPressed: onFocus,
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Fokus'),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      key: Key('task_delete_${task.id}'),
                      onPressed: onDelete,
                      tooltip: 'O\'chirish',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: scheme.onSurfaceVariant,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('dismiss_${task.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Icon(
          Icons.delete_sweep_rounded,
          color: scheme.onErrorContainer,
          size: 26,
        ),
      ),
      child: cardContent,
    );
  }
}

class _CompletionToggle extends StatelessWidget {
  final bool isCompleted;
  final VoidCallback onTap;

  const _CompletionToggle({
    super.key,
    required this.isCompleted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: isCompleted
          ? 'Bajarilmagan deb belgilash'
          : 'Bajarilgan deb belgilash',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: isCompleted ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isCompleted ? scheme.primary : scheme.outline,
                width: 2,
              ),
            ),
            child: isCompleted
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: scheme.onPrimary,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _AddTaskSheet extends StatefulWidget {
  final String id;

  const _AddTaskSheet({required this.id});

  @override
  State<_AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<_AddTaskSheet> {
  static const List<({String label, String start, String end})> _quickBlocks = [
    (label: '07:00 – 08:00', start: '07:00', end: '08:00'),
    (label: '09:00 – 11:30', start: '09:00', end: '11:30'),
    (label: '11:30 – 12:00', start: '11:30', end: '12:00'),
    (label: '12:00 – 13:00', start: '12:00', end: '13:00'),
    (label: '13:00 – 14:00', start: '13:00', end: '14:00'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);
  bool _blockDistractions = true;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  TimeOfDay _parseTime(String hhmm) {
    final parts = hhmm.split(':');
    return TimeOfDay(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
    );
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked != null && mounted) {
      setState(() {
        _startTime = picked;
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (picked != null && mounted) {
      setState(() {
        _endTime = picked;
      });
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    Navigator.of(context).pop(
      Task(
        id: widget.id,
        title: _titleController.text.trim(),
        time: _formatTime(_startTime),
        endTime: _formatTime(_endTime),
        blockDistractions: _blockDistractions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startLabel = _formatTime(_startTime);
    final endLabel = _formatTime(_endTime);
    final previewTask = Task(
      id: widget.id,
      title: '',
      time: startLabel,
      endTime: endLabel,
    );
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Yangi vazifa',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Vazifa nomi, vaqt oralig\'i va himoya rejimini tanlang.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Vazifa nomi',
                hintText: 'Masalan: Dars tayyorlash',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Iltimos, vazifa nomini kiriting';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickStartTime,
                    icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                    label: Text('Boshlash: $startLabel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickEndTime,
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: Text('Tugash: $endLabel'),
                  ),
                ),
              ],
            ),
            if (previewTask.plannedDurationLabel.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Davomiyligi: ${previewTask.plannedDurationLabel}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickBlocks.map((block) {
                final isSelected =
                    startLabel == block.start && endLabel == block.end;
                return ChoiceChip(
                  label: Text(block.label),
                  selected: isSelected,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    setState(() {
                      _startTime = _parseTime(block.start);
                      _endTime = _parseTime(block.end);
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              value: _blockDistractions,
              onChanged: (value) {
                setState(() {
                  _blockDistractions = value;
                });
              },
              secondary: const Icon(Icons.shield_rounded),
              title: const Text('Fokusda ilovalarni bloklash'),
              subtitle: const Text('Instagram, TikTok va tanlangan ilovalar'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.add_task_rounded),
              label: const Text('Vazifani qo\'shish'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminSheetResult {
  final CloudAdminSession? session;
  final bool enabledLocalDemo;
  final bool loggedOut;
  final bool openProTools;
  final String? updatedAnnouncement;
  final String? updatedWordRecallUrl;
  final List<StudyResource>? updatedResources;

  const _AdminSheetResult({
    this.session,
    this.enabledLocalDemo = false,
    this.loggedOut = false,
    this.openProTools = false,
    this.updatedAnnouncement,
    this.updatedWordRecallUrl,
    this.updatedResources,
  });
}

class _AdminControlSheet extends StatefulWidget {
  final CloudSyncService cloud;
  final bool isAdmin;
  final String? adminEmail;
  final String initialAnnouncement;
  final String initialWordRecallUrl;
  final List<StudyResource> initialResources;
  final bool Function(String password)? adminPasswordVerifier;

  const _AdminControlSheet({
    required this.cloud,
    required this.isAdmin,
    required this.adminEmail,
    required this.initialAnnouncement,
    required this.initialWordRecallUrl,
    required this.initialResources,
    this.adminPasswordVerifier,
  });

  @override
  State<_AdminControlSheet> createState() => _AdminControlSheetState();
}

class _AdminControlSheetState extends State<_AdminControlSheet> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _newResourceTitleController = TextEditingController();
  final _newResourceUrlController = TextEditingController();
  late final TextEditingController _announcementController;
  late final TextEditingController _wordRecallController;
  late List<StudyResource> _resources;
  bool _isLoading = false;
  bool _obscureLocalPassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _announcementController =
        TextEditingController(text: widget.initialAnnouncement);
    _wordRecallController =
        TextEditingController(text: widget.initialWordRecallUrl);
    _resources = List<StudyResource>.from(widget.initialResources);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _newResourceTitleController.dispose();
    _newResourceUrlController.dispose();
    _announcementController.dispose();
    _wordRecallController.dispose();
    super.dispose();
  }

  void _addStudyResource() {
    final title = _newResourceTitleController.text.trim();
    final url = _newResourceUrlController.text.trim();
    if (title.isEmpty || url.isEmpty) return;
    setState(() {
      _resources.add(
        StudyResource(
          id: 'res_${DateTime.now().millisecondsSinceEpoch}',
          title: title,
          subtitle: 'Admin qo\'shgan manba',
          url: url.startsWith('http') ? url : 'https://$url',
        ),
      );
      _newResourceTitleController.clear();
      _newResourceUrlController.clear();
    });
  }

  Future<void> _signIn() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final session = await widget.cloud.signInAdmin(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(_AdminSheetResult(session: session));
    } on CloudSyncException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.message;
      });
    }
  }

  void _unlockLocalAdmin() {
    final isValid = AdminAuthConfig.verify(
      _passwordController.text.trim(),
      overrideVerifier: widget.adminPasswordVerifier,
    );
    if (!isValid) {
      setState(() {
        _error = 'Parol noto\'g\'ri!';
      });
      return;
    }
    Navigator.of(context).pop(const _AdminSheetResult(enabledLocalDemo: true));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.isAdmin ? 'Admin boshqaruvi' : 'Admin kirish',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isAdmin
                ? 'Faol: ${widget.adminEmail ?? 'Admin'} — barcha o\'zgarishlarni boshqarasiz.'
                : 'Oddiy foydalanuvchilar saytni faqat ko\'ra oladi. Tahrirlash uchun Admin sifatida kiring.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (widget.isAdmin) ...[
            TextField(
              controller: _announcementController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ommaviy e\'lon (barcha foydalanuvchilar ko\'radi)',
                prefixIcon: Icon(Icons.campaign_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _wordRecallController,
              decoration: const InputDecoration(
                labelText: 'Dars platformasi havolasi',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'O\'quv resurslari ro\'yxati',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            ..._resources.map(
              (res) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_rounded, size: 18),
                title: Text(res.title, style: const TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  res.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: _resources.length > 1
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          setState(() {
                            _resources.removeWhere((r) => r.id == res.id);
                          });
                        },
                      )
                    : null,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('admin_new_resource_title'),
                    controller: _newResourceTitleController,
                    decoration: const InputDecoration(
                      labelText: 'Yangi resurs nomi',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('admin_new_resource_url'),
                    controller: _newResourceUrlController,
                    decoration: const InputDecoration(
                      labelText: 'URL manzili',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  key: const Key('admin_add_resource_btn'),
                  onPressed: _addStudyResource,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_admin_changes_btn'),
              onPressed: () => Navigator.of(context).pop(
                _AdminSheetResult(
                  updatedAnnouncement: _announcementController.text.trim(),
                  updatedWordRecallUrl: _wordRecallController.text.trim(),
                  updatedResources: _resources,
                ),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.cloud_upload_rounded),
              label: const Text('Saqlash va chop etish'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const Key('admin_open_pro_tools_btn'),
              onPressed: () => Navigator.of(context)
                  .pop(const _AdminSheetResult(openProTools: true)),
              icon: const Icon(Icons.workspace_premium_rounded),
              label: const Text('Pro boshqaruvi (kod yaratish)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('logout_admin_btn'),
              onPressed: () => Navigator.of(context)
                  .pop(const _AdminSheetResult(loggedOut: true)),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Admin rejimidan chiqish'),
            ),
          ] else if (widget.cloud.isConfigured) ...[
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Admin email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Parol',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: scheme.error, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isLoading ? null : _signIn,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login_rounded),
              label: const Text('Admin sifatida kirish'),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Faqat sayt egasi (Admin) uchun',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Boshqaruv panelini ochish va o\'zgartirishlar kiritish uchun admin parolini kiriting.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('local_admin_password_input'),
              controller: _passwordController,
              obscureText: _obscureLocalPassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _unlockLocalAdmin(),
              decoration: InputDecoration(
                labelText: 'Admin paroli',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscureLocalPassword
                      ? 'Parolni ko\'rsatish'
                      : 'Parolni yashirish',
                  onPressed: () {
                    setState(() {
                      _obscureLocalPassword = !_obscureLocalPassword;
                    });
                  },
                  icon: Icon(
                    _obscureLocalPassword
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: scheme.error, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('local_admin_login_btn'),
              onPressed: _unlockLocalAdmin,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.verified_user_rounded),
              label: const Text('Admin sifatida kirish'),
            ),
          ],
        ],
      ),
    );
  }
}

class _BlockerSheetResult {
  final List<BlockedApp> apps;
  final ScheduleBlockRule scheduleRule;
  final bool strictModeEnabled;
  final int? quickBlockMinutes;

  const _BlockerSheetResult({
    required this.apps,
    required this.scheduleRule,
    required this.strictModeEnabled,
    this.quickBlockMinutes,
  });
}

class _BlockerSettingsSheet extends StatefulWidget {
  final List<BlockedApp> initialApps;
  final ScheduleBlockRule initialSchedule;
  final bool initialStrictMode;
  final bool isShieldLocked;
  final bool isQuickBlockActive;
  final AppBlockerService blockerService;

  const _BlockerSettingsSheet({
    required this.initialApps,
    required this.initialSchedule,
    required this.initialStrictMode,
    required this.isShieldLocked,
    required this.isQuickBlockActive,
    required this.blockerService,
  });

  @override
  State<_BlockerSettingsSheet> createState() => _BlockerSettingsSheetState();
}

class _BlockerSettingsSheetState extends State<_BlockerSettingsSheet>
    with WidgetsBindingObserver {
  late List<BlockedApp> _apps;
  late ScheduleBlockRule _schedule;
  late bool _strictModeEnabled;
  late final Set<String> _initiallySelectedIds;
  BlockerPlatformStatus? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apps = List<BlockedApp>.from(widget.initialApps);
    _schedule = widget.initialSchedule;
    _strictModeEnabled = widget.initialStrictMode;
    _initiallySelectedIds = widget.initialApps
        .where((a) => a.isSelected)
        .map((a) => a.id)
        .toSet();
    unawaited(_loadPermissions());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadPermissions());
    }
  }

  Future<void> _loadPermissions() async {
    final status = await widget.blockerService.getPermissionStatus();
    if (!mounted) return;
    setState(() {
      _status = status;
    });
  }

  TimeOfDay _parseTime(String hhmm) {
    final parts = hhmm.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  String _formatTime(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickScheduleTime({required bool isStart}) async {
    final current =
        _parseTime(isStart ? _schedule.startTime : _schedule.endTime);
    final picked = await showTimePicker(context: context, initialTime: current);
    if (picked == null || !mounted) return;
    setState(() {
      _schedule = isStart
          ? _schedule.copyWith(startTime: _formatTime(picked))
          : _schedule.copyWith(endTime: _formatTime(picked));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = _status;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ilovalarni bloklash va jadval',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Belgilangan soatlarda yoki qo\'lda 2 soatga yopib qo\'yishingiz mumkin.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (widget.isShieldLocked) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('blocker_time_lock_banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: scheme.tertiary.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_clock_rounded,
                          size: 18,
                          color: scheme.onTertiaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Vaqt qulfi faol: muddat tugamaguncha bloklangan ilovalar va jadvalni o\'chirib bo\'lmaydi.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onTertiaryContainer,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Material(
                  color: scheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile.adaptive(
                          key: const Key('schedule_block_switch'),
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding: EdgeInsets.zero,
                          value: _schedule.enabled,
                          onChanged: widget.isShieldLocked
                              ? null
                              : (val) {
                                  setState(() {
                                    _schedule =
                                        _schedule.copyWith(enabled: val);
                                  });
                                },
                          title: const Text(
                            'Jadval bo\'yicha avtomatik bloklash',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Text(
                            'Har kuni ${_schedule.rangeLabel} orasida yopiq',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed:
                                    !widget.isShieldLocked && _schedule.enabled
                                        ? () => _pickScheduleTime(isStart: true)
                                        : null,
                                icon: const Icon(Icons.schedule_rounded, size: 16),
                                label: Text('Dan: ${_schedule.startTime}'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed:
                                    !widget.isShieldLocked && _schedule.enabled
                                        ? () => _pickScheduleTime(isStart: false)
                                        : null,
                                icon: const Icon(Icons.schedule_rounded, size: 16),
                                label: Text('Gacha: ${_schedule.endTime}'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              avatar:
                                  const Icon(Icons.lock_clock_rounded, size: 16),
                              label: const Text('1 soat yopish'),
                              onPressed: widget.isQuickBlockActive
                                  ? null
                                  : () => Navigator.of(context).pop(
                                        _BlockerSheetResult(
                                          apps: _apps,
                                          scheduleRule: _schedule,
                                          strictModeEnabled: _strictModeEnabled,
                                          quickBlockMinutes: 60,
                                        ),
                                      ),
                            ),
                            ActionChip(
                              avatar:
                                  const Icon(Icons.lock_clock_rounded, size: 16),
                              label: const Text('2 soat yopish'),
                              onPressed: widget.isQuickBlockActive
                                  ? null
                                  : () => Navigator.of(context).pop(
                                        _BlockerSheetResult(
                                          apps: _apps,
                                          scheduleRule: _schedule,
                                          strictModeEnabled: _strictModeEnabled,
                                          quickBlockMinutes: 120,
                                        ),
                                      ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (status != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: status.isNativeAndroid
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Android tizim ruxsatlari',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _PermissionRow(
                                title:
                                    'Maxsus imkoniyatlar (Redmi uchun tezkor blok)',
                                granted: status.accessibilityGranted,
                                onRequest: () async {
                                  if (status.accessibilityGranted) {
                                    await widget.blockerService
                                        .requestAccessibilityPermission();
                                  } else {
                                    await requestAccessibilityWithDisclosure(
                                      context,
                                      widget.blockerService,
                                    );
                                  }
                                  if (!mounted) return;
                                  await _loadPermissions();
                                },
                              ),
                              const SizedBox(height: 6),
                              _PermissionRow(
                                title: 'Ilovalardan foydalanish tarixi',
                                granted: status.usageStatsGranted,
                                onRequest: () async {
                                  await widget.blockerService
                                      .requestUsageStatsPermission();
                                  await _loadPermissions();
                                },
                              ),
                              const SizedBox(height: 6),
                              _PermissionRow(
                                title: 'Boshqa ilovalar ustida ko\'rsatish',
                                granted: status.overlayGranted,
                                onRequest: () async {
                                  await widget.blockerService
                                      .requestOverlayPermission();
                                  await _loadPermissions();
                                },
                              ),
                              const SizedBox(height: 6),
                              _PermissionRow(
                                title:
                                    'Batareya cheklovisiz (Redmi fonda o\'chmasin)',
                                granted: status.batteryUnrestricted,
                                onRequest: () async {
                                  await widget.blockerService
                                      .requestBatteryOptimization();
                                  await _loadPermissions();
                                },
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => widget.blockerService
                                        .openAppSettings(),
                                    icon: const Icon(
                                      Icons.settings_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Cheklangan ruxsat (⋮)'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => widget.blockerService
                                        .openOtherPermissions(),
                                    icon: const Icon(
                                      Icons.layers_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Fon qalqoni (Redmi)'),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : status.isNativeIOS
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'iOS tizim ruxsatlari',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _PermissionRow(
                                    title:
                                        'Fokus va vazifa bildirishnomalari',
                                    granted: status.notificationsGranted,
                                    onRequest: () async {
                                      await widget.blockerService
                                          .requestNotificationPermission();
                                      if (!mounted) return;
                                      await _loadPermissions();
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => widget.blockerService
                                        .openAppSettings(),
                                    icon: const Icon(
                                      Icons.settings_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('iOS sozlamalari'),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'iOS\'da fokus taymeri, fon tovushlari, eslatmalar va jadval ishlaydi. Boshqa ilovalarni tizim darajasida bloklash uchun Apple Screen Time (Family Controls) ruxsati talab qilinadi.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 11.5,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Veb-sayt rejimida fokus qalqoni va jadval saqlanadi; telefonda ilovalarni tizimli yopish uchun APK versiyadan foydalaniladi.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                const SizedBox(height: 8),
                ...List.generate(_apps.length, (index) {
                  final app = _apps[index];
                  final isAppLocked =
                      widget.isShieldLocked && _initiallySelectedIds.contains(app.id);
                  return SwitchListTile.adaptive(
                    key: Key('blocker_app_switch_${app.id}'),
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    value: app.isSelected,
                    onChanged: isAppLocked
                        ? null
                        : (value) {
                            setState(() {
                              _apps[index] = app.copyWith(isSelected: value);
                            });
                          },
                    title: Text(
                      app.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      isAppLocked ? '${app.subtitle} (Qulflangan)' : app.subtitle,
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  child: SwitchListTile.adaptive(
                    key: const Key('strict_mode_switch'),
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: scheme.outlineVariant),
                    ),
                    value: _strictModeEnabled,
                    onChanged: widget.isShieldLocked && widget.initialStrictMode
                        ? null
                        : (value) {
                            setState(() {
                              _strictModeEnabled = value;
                            });
                          },
                    title: const Text(
                      'Qat\'iy rejim (Qulf)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Fokus yoki tezkor himoyani erta o\'chirishda matematik amal so\'raydi',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(
              _BlockerSheetResult(
                apps: _apps,
                scheduleRule: _schedule,
                strictModeEnabled: _strictModeEnabled,
              ),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.shield_rounded),
            label: const Text('Himoya ro\'yxatini saqlash'),
          ),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  final String title;
  final bool granted;
  final VoidCallback onRequest;

  const _PermissionRow({
    required this.title,
    required this.granted,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(
          granted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
          size: 18,
          color: granted ? scheme.primary : scheme.tertiary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
        if (!granted)
          TextButton(
            onPressed: onRequest,
            child: const Text('Ruxsat berish'),
          )
        else
          Text(
            'Faol',
            style: TextStyle(
              color: scheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _MetaTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _MetaTag({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foregroundColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
