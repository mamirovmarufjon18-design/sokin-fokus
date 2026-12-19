class FocusAchievement {
  final String id;
  final String title;
  final String description;
  final bool unlocked;

  const FocusAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.unlocked,
  });
}

class DailyFocusEntry {
  final String dateKey;
  final String dayLabel;
  final int minutes;
  final bool isToday;

  const DailyFocusEntry({
    required this.dateKey,
    required this.dayLabel,
    required this.minutes,
    required this.isToday,
  });
}

class FocusStats {
  static const List<String> _shortWeekdays = [
    'Du',
    'Se',
    'Ch',
    'Pa',
    'Ju',
    'Sh',
    'Ya',
  ];

  final Map<String, int> dailyFocusMinutes;
  final Map<String, int> dailyCompletedTasks;
  final int blockedAttempts;
  final int dailyGoalMinutes;

  const FocusStats({
    this.dailyFocusMinutes = const {},
    this.dailyCompletedTasks = const {},
    this.blockedAttempts = 0,
    this.dailyGoalMinutes = 120,
  });

  static String dateKeyFor(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int minutesFor(DateTime date) => dailyFocusMinutes[dateKeyFor(date)] ?? 0;

  int completedTasksFor(DateTime date) =>
      dailyCompletedTasks[dateKeyFor(date)] ?? 0;

  int get totalFocusMinutes =>
      dailyFocusMinutes.values.fold(0, (sum, value) => sum + value);

  int currentStreak(DateTime now) {
    var streak = 0;
    var cursor = DateTime(now.year, now.month, now.day);

    // If today has 0 focus minutes so far, keep streak alive from yesterday.
    if (minutesFor(cursor) <= 0) {
      cursor = cursor.subtract(const Duration(days: 1));
    }

    while (minutesFor(cursor) > 0) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  List<DailyFocusEntry> last7Days(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return List.generate(7, (i) {
      final date = today.subtract(Duration(days: 6 - i));
      final key = dateKeyFor(date);
      return DailyFocusEntry(
        dateKey: key,
        dayLabel: _shortWeekdays[date.weekday - 1],
        minutes: dailyFocusMinutes[key] ?? 0,
        isToday: i == 6,
      );
    });
  }

  double dailyGoalProgress(DateTime date) {
    if (dailyGoalMinutes <= 0) return 0;
    return (minutesFor(date) / dailyGoalMinutes).clamp(0.0, 1.0);
  }

  List<FocusAchievement> achievementsFor(DateTime now) {
    final total = totalFocusMinutes;
    final today = minutesFor(now);
    final streak = currentStreak(now);
    return [
      FocusAchievement(
        id: 'first_session',
        title: 'Ilk qadam',
        description: 'Kamida 25 daqiqa fokus qiling',
        unlocked: total >= 25,
      ),
      FocusAchievement(
        id: 'daily_goal',
        title: 'Kunlik g\'alaba',
        description: 'Bugungi $dailyGoalMinutes daq maqsadga yeting',
        unlocked: today >= dailyGoalMinutes,
      ),
      FocusAchievement(
        id: 'streak_3',
        title: '3 kunlik intizom',
        description: 'Ketma-ket 3 kun fokus saqlang',
        unlocked: streak >= 3,
      ),
      FocusAchievement(
        id: 'shield_master',
        title: 'Qalqon ustasi',
        description: '5 marta chalg\'ituvchi ilovani to\'sing',
        unlocked: blockedAttempts >= 5,
      ),
      FocusAchievement(
        id: 'marathon',
        title: 'Fokus ustasi',
        description: 'Jami 300 daqiqa fokus to\'plang',
        unlocked: total >= 300,
      ),
    ];
  }

  FocusStats addFocusMinutes(DateTime date, int minutes) {
    if (minutes <= 0) return this;
    final key = dateKeyFor(date);
    final updated = Map<String, int>.from(dailyFocusMinutes);
    updated[key] = (updated[key] ?? 0) + minutes;
    return FocusStats(
      dailyFocusMinutes: updated,
      dailyCompletedTasks: dailyCompletedTasks,
      blockedAttempts: blockedAttempts,
      dailyGoalMinutes: dailyGoalMinutes,
    );
  }

  FocusStats incrementCompletedTasks(DateTime date, int delta) {
    final key = dateKeyFor(date);
    final updated = Map<String, int>.from(dailyCompletedTasks);
    updated[key] = ((updated[key] ?? 0) + delta).clamp(0, 999);
    return FocusStats(
      dailyFocusMinutes: dailyFocusMinutes,
      dailyCompletedTasks: updated,
      blockedAttempts: blockedAttempts,
      dailyGoalMinutes: dailyGoalMinutes,
    );
  }

  FocusStats copyWith({
    Map<String, int>? dailyFocusMinutes,
    Map<String, int>? dailyCompletedTasks,
    int? blockedAttempts,
    int? dailyGoalMinutes,
  }) {
    return FocusStats(
      dailyFocusMinutes: dailyFocusMinutes ?? this.dailyFocusMinutes,
      dailyCompletedTasks: dailyCompletedTasks ?? this.dailyCompletedTasks,
      blockedAttempts: blockedAttempts ?? this.blockedAttempts,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dailyFocusMinutes': dailyFocusMinutes,
      'dailyCompletedTasks': dailyCompletedTasks,
      'blockedAttempts': blockedAttempts,
      'dailyGoalMinutes': dailyGoalMinutes,
    };
  }

  factory FocusStats.fromJson(Map<String, dynamic> json) {
    final rawMinutes = json['dailyFocusMinutes'];
    final rawTasks = json['dailyCompletedTasks'];
    final parsedGoal = (json['dailyGoalMinutes'] as num?)?.toInt() ?? 120;
    return FocusStats(
      dailyFocusMinutes: rawMinutes is Map
          ? rawMinutes.map(
              (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
            )
          : const {},
      dailyCompletedTasks: rawTasks is Map
          ? rawTasks.map(
              (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
            )
          : const {},
      blockedAttempts: (json['blockedAttempts'] as num?)?.toInt() ?? 0,
      dailyGoalMinutes: parsedGoal >= 15 ? parsedGoal : 120,
    );
  }
}
