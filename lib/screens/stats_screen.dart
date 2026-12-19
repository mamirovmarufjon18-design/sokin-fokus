import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/focus_stats.dart';

class StatsScreen extends StatelessWidget {
  final FocusStats stats;
  final int todayCompletedTasks;
  final int todayTotalTasks;
  final bool strictModeEnabled;
  final bool isProUnlocked;
  final ValueChanged<int>? onChangeDailyGoal;
  final VoidCallback? onOpenProSheet;
  final DateTime? nowOverride;

  const StatsScreen({
    super.key,
    required this.stats,
    required this.todayCompletedTasks,
    required this.todayTotalTasks,
    required this.strictModeEnabled,
    this.isProUnlocked = false,
    this.onChangeDailyGoal,
    this.onOpenProSheet,
    this.nowOverride,
  });

  Future<void> _showShareSummaryDialog(
    BuildContext context, {
    required int todayMinutes,
    required int streakDays,
    required int savedMinutes,
  }) async {
    final shareText =
        'Sokin Fokus natijam:\n'
        '• Bugungi fokus: $todayMinutes / ${stats.dailyGoalMinutes} daq\n'
        '• Bajarilgan vazifalar: $todayCompletedTasks / $todayTotalTasks\n'
        '• Kunlik seriya: $streakDays kun\n'
        '• Qalqon tejagan vaqt: ~$savedMinutes daq (${stats.blockedAttempts} ta chalg\'ish to\'sildi)\n'
        '#SokinFokus';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Natijani ulashish'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const Key('share_summary_card'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF0C1815),
                      Color.lerp(
                        const Color(0xFF0C1815),
                        scheme.primary,
                        0.45,
                      )!,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SOKIN FOKUS NATIJAM',
                      style: TextStyle(
                        color: Color(0xFF4FD1B5),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Bugun $todayMinutes daqiqa chalg\'imasdan o\'qidim!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Seriya: $streakDays kun • Vazifalar: $todayCompletedTasks/$todayTotalTasks • To\'silgan chalg\'ishlar: ${stats.blockedAttempts}',
                      style: const TextStyle(
                        color: Color(0xFFC6D4CF),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Matnni nusxalab Telegram yoki Instagram Story da ulashishingiz mumkin.',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Yopish'),
            ),
            FilledButton.icon(
              key: const Key('copy_share_summary_btn'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: shareText));
                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Natija matni nusxalandi — endi istalgan joyda ulashing!',
                      ),
                    ),
                  );
              },
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: const Text('Nusxalash'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = nowOverride ?? DateTime.now();
    final weekEntries = stats.last7Days(now);
    final weekTotalMinutes = weekEntries.fold<int>(
      0,
      (sum, entry) => sum + entry.minutes,
    );
    final maxBarMinutes = math.max(
      30,
      weekEntries.fold<int>(0, (m, e) => math.max(m, e.minutes)),
    );
    final streakDays = stats.currentStreak(now);
    final todayMinutes = stats.minutesFor(now);
    final estimatedSavedMinutes = stats.blockedAttempts * 8;
    final goalProgress = stats.dailyGoalProgress(now);
    final achievements = stats.achievementsFor(now);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Fokus statistikasi',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              'Haftalik natijalar va qalqon samarasi',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (onOpenProSheet != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ActionChip(
                key: const Key('stats_pro_badge'),
                avatar: Icon(
                  isProUnlocked
                      ? Icons.workspace_premium_rounded
                      : Icons.star_outline_rounded,
                  size: 16,
                  color: isProUnlocked ? Colors.amber.shade700 : scheme.primary,
                ),
                label: Text(isProUnlocked ? 'Pro faol' : 'Pro'),
                visualDensity: VisualDensity.compact,
                onPressed: onOpenProSheet,
              ),
            ),
          IconButton(
            key: const Key('stats_share_btn'),
            tooltip: 'Natijani ulashish',
            onPressed: () => _showShareSummaryDialog(
              context,
              todayMinutes: todayMinutes,
              streakDays: streakDays,
              savedMinutes: estimatedSavedMinutes,
            ),
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary,
                  Color.lerp(scheme.primary, scheme.tertiary, 0.35)!,
                ],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: scheme.onPrimary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    color: scheme.onPrimary,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$streakDays kunlik seriya',
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        streakDays > 0
                            ? 'Ajoyib izchillik! Har kuni chalg\'ishsiz fokus qilyapsiz.'
                            : 'Bugun ilk fokus sessiyasini boshlab seriyani yoqing!',
                        style: TextStyle(
                          color: scheme.onPrimary.withValues(alpha: 0.9),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.timelapse_rounded,
                  label: 'Bugungi fokus',
                  value: '$todayMinutes daq',
                  tint: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.task_alt_rounded,
                  label: 'Bugun bajarildi',
                  value: '$todayCompletedTasks / $todayTotalTasks',
                  tint: scheme.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.shield_rounded,
                  label: 'To\'silgan kirishlar',
                  value: '${stats.blockedAttempts} marta',
                  subtitle: estimatedSavedMinutes > 0
                      ? '~$estimatedSavedMinutes daq tejaldi'
                      : 'Instagram/TikTok nazoratda',
                  tint: const Color(0xFF0E7490),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.workspace_premium_rounded,
                  label: 'Umumiy fokus',
                  value: '${stats.totalFocusMinutes} daq',
                  subtitle: strictModeEnabled
                      ? 'Qat\'iy rejim: Yoqilgan'
                      : 'Qat\'iy rejim: O\'chiq',
                  tint: const Color(0xFF7C3AED),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bar_chart_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'So\'nggi 7 kun',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$weekTotalMinutes daqiqa',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 152,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: weekEntries.map((entry) {
                      final ratio = entry.minutes <= 0
                          ? 0.06
                          : (entry.minutes / maxBarMinutes).clamp(0.1, 1.0);
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${entry.minutes}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: entry.isToday
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: entry.isToday
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: ratio,
                                    widthFactor: 0.72,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 300,
                                      ),
                                      decoration: BoxDecoration(
                                        color: entry.isToday
                                            ? scheme.primary
                                            : entry.minutes > 0
                                            ? scheme.primary.withValues(
                                                alpha: 0.45,
                                              )
                                            : scheme.outlineVariant.withValues(
                                                alpha: 0.5,
                                              ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                entry.dayLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: entry.isToday
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: entry.isToday
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.flag_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kunlik maqsad: $todayMinutes / ${stats.dailyGoalMinutes} daqiqa',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '${(goalProgress * 100).round()}%',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: goalProgress,
                    minHeight: 8,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
                if (onChangeDailyGoal != null) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [60, 90, 120, 180].map((goal) {
                      final selected = stats.dailyGoalMinutes == goal;
                      return ChoiceChip(
                        key: Key('daily_goal_chip_$goal'),
                        label: Text('$goal daq'),
                        selected: selected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => onChangeDailyGoal!(goal),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: scheme.tertiary),
                    const SizedBox(width: 8),
                    const Text(
                      'Yutuq nishonlari',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: achievements.map((badge) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: badge.unlocked
                            ? scheme.primaryContainer.withValues(alpha: 0.7)
                            : scheme.surfaceContainerHigh.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: badge.unlocked
                              ? scheme.primary.withValues(alpha: 0.45)
                              : scheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            badge.unlocked
                                ? Icons.verified_rounded
                                : Icons.lock_outline_rounded,
                            size: 16,
                            color: badge.unlocked
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                badge.title,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: badge.unlocked
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                badge.description,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;
  final Color tint;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: tint),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
