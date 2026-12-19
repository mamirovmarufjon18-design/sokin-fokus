import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/blocked_app.dart';
import '../models/study_resource.dart';
import '../models/task.dart';
import '../services/app_blocker_service.dart';
import '../services/audio_picker_service.dart';
import '../services/sound_service.dart';
import '../widgets/strict_unlock_dialog.dart';
import 'wordrecall_screen.dart';

class FocusTimerScreen extends StatefulWidget {
  final Task task;
  final List<BlockedApp> blockedApps;
  final AppBlockerService? blockerService;
  final bool strictModeEnabled;
  final List<StudyResource> studyResources;
  final String wordRecallUrl;
  final SoundService? soundService;
  final int breakDurationSeconds;
  final int? initialSecondsOverride;
  final Future<PickedAudioTrack?> Function()? audioPicker;

  const FocusTimerScreen({
    super.key,
    required this.task,
    this.blockedApps = const [],
    this.blockerService,
    this.strictModeEnabled = false,
    this.studyResources = const [],
    this.wordRecallUrl = 'https://wordrecalluz.netlify.app/',
    this.soundService,
    this.breakDurationSeconds = 300,
    this.initialSecondsOverride,
    this.audioPicker,
  });

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> {
  static const List<int> _basePresets = [25, 45, 60, 120];

  late final AppBlockerService _blockerService;
  late final SoundService _soundService;
  late final List<int> _presetMinutes;
  late final ValueNotifier<int> _remainingNotifier;
  int _selectedMinutes = 25;
  late int _remainingSeconds;
  Timer? _timer;
  bool _isRunning = false;
  bool _hasStarted = false;
  bool _isCompleted = false;
  bool _isPomodoroEnabled = false;
  bool _isBreakPhase = false;
  int _completedRounds = 0;
  int _accumulatedFocusMinutes = 0;
  AmbientSoundMode _ambientMode = AmbientSoundMode.off;
  double _ambientVolume = 0.7;
  String? _customAudioTitle;

  @override
  void initState() {
    super.initState();
    _blockerService = widget.blockerService ?? AppBlockerService();
    _soundService = widget.soundService ?? SoundService.instance;
    _ambientVolume = _soundService.volume;
    _customAudioTitle = _soundService.customTitle;

    final planned = widget.task.plannedMinutes;
    if (planned >= 5 && planned <= 180 && !_basePresets.contains(planned)) {
      _presetMinutes = [..._basePresets, planned];
    } else {
      _presetMinutes = _basePresets;
    }

    _remainingSeconds = widget.initialSecondsOverride ?? (_selectedMinutes * 60);
    _remainingNotifier = ValueNotifier<int>(_remainingSeconds);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _remainingNotifier.dispose();
    unawaited(_soundService.stopAmbient());
    unawaited(_blockerService.stopBlocking());
    super.dispose();
  }

  void _updateRemainingSeconds(int value) {
    _remainingSeconds = value;
    _remainingNotifier.value = value;
  }

  int get _totalSeconds {
    if (_isBreakPhase) return widget.breakDurationSeconds;
    return widget.initialSecondsOverride ?? (_selectedMinutes * 60);
  }

  double get _progress {
    if (_totalSeconds == 0) return 0;
    return 1.0 - (_remainingSeconds / _totalSeconds);
  }

  String get _formattedTime {
    final hours = _remainingSeconds ~/ 3600;
    final minutes = ((_remainingSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remainingSeconds % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  String get _statusLabel {
    if (_isBreakPhase) return 'Tanaffus';
    if (_isCompleted) return 'Yakunlandi';
    if (_isRunning) return 'Fokusda';
    if (_hasStarted) return 'Pauzada';
    return 'Tayyor';
  }

  String get _sessionSubtitle {
    if (_isBreakPhase) return '$_completedRounds-raunddan keyingi dam';
    if (_isPomodoroEnabled) {
      return 'Pomodoro • ${_completedRounds + 1}-raund ($_selectedMinutes daq)';
    }
    if (_selectedMinutes == 120) return '2 soatlik chuqur fokus';
    return '$_selectedMinutes daqiqalik sessiya';
  }

  List<String> get _blockedPackageNames {
    if (!widget.task.blockDistractions) return const [];
    return widget.blockedApps
        .where((app) => app.isSelected)
        .expand((app) => app.androidPackages)
        .toList();
  }

  List<String> get _blockedAppNames {
    if (!widget.task.blockDistractions) return const [];
    return widget.blockedApps
        .where((app) => app.isSelected)
        .map((app) => app.name)
        .toList();
  }

  void _selectDuration(int minutes) {
    if ((_hasStarted && !_isCompleted) || _isBreakPhase) return;
    _timer?.cancel();
    setState(() {
      _selectedMinutes = minutes;
      _updateRemainingSeconds(widget.initialSecondsOverride ?? (minutes * 60));
      _isRunning = false;
      _hasStarted = false;
      _isCompleted = false;
    });
  }

  void _togglePomodoro(bool enabled) {
    if (_hasStarted || _isBreakPhase) return;
    setState(() {
      _isPomodoroEnabled = enabled;
      if (enabled && _selectedMinutes != 25 && widget.initialSecondsOverride == null) {
        _selectedMinutes = 25;
        _updateRemainingSeconds(25 * 60);
      }
    });
  }

  Future<void> _selectAmbientMode(AmbientSoundMode mode) async {
    if (mode == AmbientSoundMode.custom &&
        (_customAudioTitle == null || _soundService.customUri == null)) {
      await _pickAndPlayCustomAudio();
      return;
    }
    setState(() {
      _ambientMode = mode;
    });
    await _soundService.setAmbientMode(mode);
  }

  Future<void> _pickAndPlayCustomAudio() async {
    final track = await (widget.audioPicker?.call() ?? pickAudioTrack());
    if (!mounted || track == null) return;
    setState(() {
      _customAudioTitle = track.title;
      _ambientMode = AmbientSoundMode.custom;
    });
    await _soundService.setCustomTrack(uri: track.uri, title: track.title);
  }

  Future<void> _changeAmbientVolume(double value) async {
    setState(() {
      _ambientVolume = value;
    });
    await _soundService.setVolume(value);
  }

  void _startCountdownLoop() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_remainingSeconds <= 1) {
        _handlePhaseFinished(timer);
      } else {
        setState(() {
          _updateRemainingSeconds(_remainingSeconds - 1);
        });
      }
    });
  }

  void _handlePhaseFinished(Timer timer) {
    unawaited(_soundService.playCompletionChime());

    if (_isBreakPhase) {
      timer.cancel();
      setState(() {
        _isBreakPhase = false;
        _isRunning = false;
        _hasStarted = false;
        _updateRemainingSeconds(
          widget.initialSecondsOverride ?? (_selectedMinutes * 60),
        );
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tanaffus yakunlandi! Keyingi fokus raundini boshlashingiz mumkin.'),
          ),
        );
      }
      return;
    }

    unawaited(_blockerService.stopBlocking());

    if (_isPomodoroEnabled) {
      setState(() {
        _completedRounds += 1;
        _accumulatedFocusMinutes += _selectedMinutes;
        _isBreakPhase = true;
        _isRunning = true;
        _hasStarted = true;
        _updateRemainingSeconds(widget.breakDurationSeconds);
      });
      return;
    }

    timer.cancel();
    setState(() {
      _accumulatedFocusMinutes += _selectedMinutes;
      _updateRemainingSeconds(0);
      _isRunning = false;
      _isCompleted = true;
    });
    _showCompletionDialog();
  }

  void _toggleStartPause() {
    if (_isCompleted) {
      Navigator.of(context).pop(
        _accumulatedFocusMinutes > 0 ? _accumulatedFocusMinutes : _selectedMinutes,
      );
      return;
    }

    if (_isRunning) {
      _timer?.cancel();
      if (!_isBreakPhase) {
        unawaited(_blockerService.stopBlocking());
      }
      setState(() {
        _isRunning = false;
      });
      return;
    }

    setState(() {
      _isRunning = true;
      _hasStarted = true;
    });

    if (!_isBreakPhase) {
      unawaited(
        _blockerService.startBlocking(
          packages: _blockedPackageNames,
          durationSeconds: _remainingSeconds,
          taskTitle: widget.task.title,
        ),
      );
    }

    _startCountdownLoop();
  }

  void _resetTimer() {
    _timer?.cancel();
    unawaited(_blockerService.stopBlocking());
    setState(() {
      _isBreakPhase = false;
      _updateRemainingSeconds(
        widget.initialSecondsOverride ?? (_selectedMinutes * 60),
      );
      _isRunning = false;
      _hasStarted = false;
      _isCompleted = false;
    });
  }

  Future<void> _openWordRecall() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WordRecallScreen(
          url: widget.wordRecallUrl,
          resources: widget.studyResources,
          isShieldActive: _isRunning && !_isBreakPhase && _blockedAppNames.isNotEmpty,
          shieldLabel: _formattedTime,
          activeTimerSecondsListenable: _remainingNotifier,
          activeTaskTitle: widget.task.title,
        ),
      ),
    );
  }

  Future<void> _showCompletionDialog() async {
    if (!mounted) return;
    final earned =
        _accumulatedFocusMinutes > 0 ? _accumulatedFocusMinutes : _selectedMinutes;
    final shouldReturn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          icon: Icon(
            Icons.verified_rounded,
            size: 40,
            color: scheme.primary,
          ),
          title: const Text('Fokus sessiyasi yakunlandi!'),
          content: Text(
            '"${widget.task.title}" vazifasiga $earned daqiqa fokus vaqti qo\'shiladi.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Saqlash va qaytish'),
            ),
          ],
        );
      },
    );

    if (shouldReturn == true && mounted) {
      Navigator.of(context).pop(earned);
    }
  }

  Future<void> _handleExitAttempt() async {
    if (_isCompleted) {
      Navigator.of(context).pop(
        _accumulatedFocusMinutes > 0 ? _accumulatedFocusMinutes : _selectedMinutes,
      );
      return;
    }

    if (!_hasStarted) {
      Navigator.of(context).pop(
        _accumulatedFocusMinutes > 0 ? _accumulatedFocusMinutes : null,
      );
      return;
    }

    final bool shouldLeave;
    if (widget.strictModeEnabled && !_isBreakPhase) {
      shouldLeave = await showStrictUnlockDialog(
        context,
        actionTitle: 'Fokusdan chiqish (Qat\'iy rejim)',
        description:
            'Qat\'iy rejim yoqilgan. Sessiyani muddatidan oldin yakunlash uchun amalni yeching:',
      );
    } else {
      shouldLeave = await showDialog<bool>(
            context: context,
            builder: (dialogContext) {
              return AlertDialog(
                icon: const Icon(Icons.warning_amber_rounded, size: 36),
                title: Text(
                  _isBreakPhase ? 'Tanaffusni yakunlaysizmi?' : 'Fokusdan chiqasizmi?',
                ),
                content: Text(
                  _accumulatedFocusMinutes > 0
                      ? 'Hozirgacha $_accumulatedFocusMinutes daqiqa yakunlandi. Chiqsangiz shu vaqt saqlanadi.'
                      : 'Taymer hali tugamadi. Hozir chiqsangiz, bu sessiya daqiqalari vazifaga qo\'shilmaydi.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Qolish'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Chiqish'),
                  ),
                ],
              );
            },
          ) ??
          false;
    }

    if (shouldLeave && mounted) {
      _timer?.cancel();
      await _soundService.stopAmbient();
      await _blockerService.stopBlocking();
      if (mounted) {
        Navigator.of(context).pop(
          _accumulatedFocusMinutes > 0 ? _accumulatedFocusMinutes : null,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = _isBreakPhase
        ? const Color(0xFF38BDF8)
        : _isCompleted
            ? const Color(0xFF4FD1B5)
            : _isRunning
                ? const Color(0xFF4FD1B5)
                : const Color(0xFFF4A261);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleExitAttempt();
      },
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0C1815),
                Color(0xFF132621),
                Color(0xFF0E1B18),
              ],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxHeight < 680;
                final gap = isCompact ? 6.0 : 18.0;
                final dialSize = isCompact ? 152.0 : 244.0;

                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: isCompact ? 6 : 16,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                          (constraints.maxHeight - (isCompact ? 12 : 32))
                              .clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildTopBar(),
                            SizedBox(height: gap),
                            _buildTaskBanner(theme, compact: isCompact),
                            SizedBox(height: gap),
                            _buildDurationSelector(),
                            SizedBox(height: isCompact ? 6 : 10),
                            _buildFocusModeAndSoundRow(),
                            SizedBox(height: gap),
                            _buildTimerDial(
                              theme,
                              accentColor,
                              size: dialSize,
                            ),
                            SizedBox(height: gap),
                            _buildControls(accentColor),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: _handleExitAttempt,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            foregroundColor: Colors.white,
          ),
          tooltip: 'Orqaga',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.spa_rounded,
                size: 16,
                color: Color(0xFF4FD1B5),
              ),
              SizedBox(width: 8),
              Text(
                'Chalg\'imas fokus',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        TextButton.icon(
          key: const Key('open_wordrecall_from_timer'),
          onPressed: _openWordRecall,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF7BE3CC),
            backgroundColor: Colors.white.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          icon: const Icon(Icons.menu_book_rounded, size: 17),
          label: const Text(
            'Dars',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskBanner(ThemeData theme, {bool compact = false}) {
    final guardedNames = _blockedAppNames;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF4FD1B5).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.task.timeRangeLabel,
                  style: const TextStyle(
                    color: Color(0xFF7BE3CC),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.local_fire_department_rounded,
                size: 16,
                color: Color(0xFFF4A261),
              ),
              const SizedBox(width: 4),
              Text(
                '${widget.task.focusMinutes} daq jamg\'arilgan',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 10),
          Text(
            widget.task.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: (compact
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.titleLarge)
                ?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          if (guardedNames.isNotEmpty) ...[
            SizedBox(height: compact ? 6 : 8),
            Row(
              children: [
                Icon(
                  _isRunning ? Icons.shield_rounded : Icons.shield_outlined,
                  size: 15,
                  color: _isRunning
                      ? const Color(0xFF4FD1B5)
                      : const Color(0xFFF4A261),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _isRunning
                        ? 'Bloklangan: ${guardedNames.join(', ')}'
                        : 'Fokusda bloklanadi: ${guardedNames.join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDurationSelector() {
    final isLocked = _hasStarted && !_isCompleted;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: _presetMinutes.map((minutes) {
        final isSelected = _selectedMinutes == minutes;
        final label = minutes == 120 ? '120 daq' : '$minutes daq';
        return ChoiceChip(
          label: Text(label),
          selected: isSelected,
          onSelected: isLocked ? null : (_) => _selectDuration(minutes),
          showCheckmark: false,
          labelStyle: TextStyle(
            color: isSelected
                ? const Color(0xFF0C1815)
                : Colors.white.withValues(alpha: isLocked ? 0.45 : 0.9),
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
          selectedColor: const Color(0xFF4FD1B5),
          backgroundColor: Colors.white.withValues(alpha: 0.08),
          disabledColor: isSelected
              ? const Color(0xFF4FD1B5).withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.04),
          side: BorderSide(
            color: isSelected
                ? const Color(0xFF4FD1B5)
                : Colors.white.withValues(alpha: 0.16),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        );
      }).toList(),
    );
  }

  IconData _iconForAmbientMode(AmbientSoundMode mode) {
    return switch (mode) {
      AmbientSoundMode.off => Icons.volume_off_rounded,
      AmbientSoundMode.rain => Icons.grain_rounded,
      AmbientSoundMode.calm => Icons.spa_rounded,
      AmbientSoundMode.lofi => Icons.headphones_rounded,
      AmbientSoundMode.fireplace => Icons.local_fire_department_rounded,
      AmbientSoundMode.forest => Icons.park_rounded,
      AmbientSoundMode.custom => Icons.library_music_rounded,
    };
  }

  Widget _buildFocusModeAndSoundRow() {
    final pomodoroLocked = _hasStarted || _isBreakPhase;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                key: const Key('pomodoro_toggle_chip'),
                visualDensity: VisualDensity.compact,
                label: const Text('Pomodoro (25/5)'),
                avatar: Icon(
                  Icons.loop_rounded,
                  size: 16,
                  color: _isPomodoroEnabled
                      ? const Color(0xFF0C1815)
                      : const Color(0xFF7BE3CC),
                ),
                selected: _isPomodoroEnabled,
                onSelected: pomodoroLocked ? null : _togglePomodoro,
                showCheckmark: false,
                selectedColor: const Color(0xFF7BE3CC),
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                labelStyle: TextStyle(
                  color: _isPomodoroEnabled
                      ? const Color(0xFF0C1815)
                      : Colors.white.withValues(alpha: pomodoroLocked ? 0.5 : 0.9),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                side: BorderSide(
                  color: _isPomodoroEnabled
                      ? const Color(0xFF7BE3CC)
                      : Colors.white.withValues(alpha: 0.16),
                ),
              ),
              ...AmbientSoundMode.values.map((mode) {
                final selected = _ambientMode == mode;
                final chipLabel =
                    mode == AmbientSoundMode.custom && _customAudioTitle != null
                        ? _customAudioTitle!
                        : mode.label;
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    key: Key('ambient_chip_${mode.id}'),
                    visualDensity: VisualDensity.compact,
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: Text(
                        chipLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    avatar: Icon(
                      _iconForAmbientMode(mode),
                      size: 15,
                      color: selected
                          ? const Color(0xFF0C1815)
                          : Colors.white.withValues(alpha: 0.8),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => _selectAmbientMode(mode),
                    selectedColor: const Color(0xFFF4A261),
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    labelStyle: TextStyle(
                      color: selected
                          ? const Color(0xFF0C1815)
                          : Colors.white.withValues(alpha: 0.86),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFFF4A261)
                          : Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        if (_ambientMode != AmbientSoundMode.off)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.volume_up_rounded,
                    size: 16,
                    color: Color(0xFFF4A261),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        key: const Key('ambient_volume_slider'),
                        value: _ambientVolume,
                        min: 0.1,
                        max: 1.0,
                        activeColor: const Color(0xFFF4A261),
                        inactiveColor: Colors.white.withValues(alpha: 0.2),
                        onChanged: _changeAmbientVolume,
                      ),
                    ),
                  ),
                  Text(
                    '${(_ambientVolume * 100).round()}%',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_ambientMode == AmbientSoundMode.custom) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      key: const Key('pick_custom_audio_btn'),
                      onPressed: _pickAndPlayCustomAudio,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF7BE3CC),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Almashtirish',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTimerDial(
    ThemeData theme,
    Color accentColor, {
    double size = 244,
  }) {
    final isCompact = size < 220;
    final hasHours = _remainingSeconds >= 3600;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: _isRunning ? 0.16 : 0.06),
            blurRadius: _isRunning ? 36 : 18,
            spreadRadius: _isRunning ? 4 : 0,
          ),
        ],
      ),
      child: CustomPaint(
        painter: _FocusRingPainter(
          progress: _progress,
          accentColor: accentColor,
          trackColor: Colors.white.withValues(alpha: 0.1),
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 18 : 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 10 : 12,
                    vertical: isCompact ? 2 : 4,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel,
                    style: TextStyle(
                      color: accentColor,
                      fontSize: isCompact ? 11 : 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                SizedBox(height: isCompact ? 4 : 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _formattedTime,
                    style: (isCompact || hasHours
                            ? theme.textTheme.displaySmall
                            : theme.textTheme.displayLarge)
                        ?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: hasHours ? 1 : 2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                SizedBox(height: isCompact ? 2 : 4),
                Text(
                  _sessionSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: isCompact ? 10.5 : 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControls(Color accentColor) {
    final String primaryLabel;
    final IconData primaryIcon;

    if (_isCompleted) {
      primaryLabel = 'Vazifaga qaytish';
      primaryIcon = Icons.check_rounded;
    } else if (_isRunning) {
      primaryLabel = 'Pauza';
      primaryIcon = Icons.pause_rounded;
    } else if (_hasStarted) {
      primaryLabel = 'Davom ettirish';
      primaryIcon = Icons.play_arrow_rounded;
    } else {
      primaryLabel = 'Boshlash';
      primaryIcon = Icons.play_arrow_rounded;
    }

    return Wrap(
      spacing: 14,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: _toggleStartPause,
          style: FilledButton.styleFrom(
            backgroundColor: accentColor,
            foregroundColor: const Color(0xFF0C1815),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          icon: Icon(primaryIcon, size: 24),
          label: Text(primaryLabel),
        ),
        if (_hasStarted && !_isCompleted)
          OutlinedButton.icon(
            onPressed: _resetTimer,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Qayta'),
          ),
      ],
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  final double progress;
  final Color accentColor;
  final Color trackColor;

  const _FocusRingPainter({
    required this.progress,
    required this.accentColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 14;
    const strokeWidth = 12.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final clampedProgress = progress.clamp(0.0, 1.0);
    if (clampedProgress > 0) {
      final haloPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 6
        ..strokeCap = StrokeCap.round;

      final arcPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      final rect = Rect.fromCircle(center: center, radius: radius);
      const startAngle = -math.pi / 2;
      final sweepAngle = 2 * math.pi * clampedProgress;

      canvas.drawArc(rect, startAngle, sweepAngle, false, haloPaint);
      canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _FocusRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor;
  }
}
