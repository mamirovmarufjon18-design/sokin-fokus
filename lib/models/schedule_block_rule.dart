class ScheduleBlockRule {
  final bool enabled;
  final String startTime;
  final String endTime;

  const ScheduleBlockRule({
    this.enabled = true,
    this.startTime = '09:00',
    this.endTime = '11:00',
  });

  int get startMinutes => _parseMinutes(startTime, fallback: 9 * 60);

  int get endMinutes => _parseMinutes(endTime, fallback: 11 * 60);

  String get rangeLabel => '$startTime – $endTime';

  bool isActiveAt(DateTime now) {
    if (!enabled) return false;
    final currentMinutes = now.hour * 60 + now.minute;
    final start = startMinutes;
    final end = endMinutes;
    if (start == end) return false;
    if (start < end) {
      return currentMinutes >= start && currentMinutes < end;
    }
    return currentMinutes >= start || currentMinutes < end;
  }

  static int _parseMinutes(String hhmm, {required int fallback}) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return fallback;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return fallback;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return fallback;
    return hour * 60 + minute;
  }

  ScheduleBlockRule copyWith({
    bool? enabled,
    String? startTime,
    String? endTime,
  }) {
    return ScheduleBlockRule(
      enabled: enabled ?? this.enabled,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'startTime': startTime,
      'endTime': endTime,
    };
  }

  factory ScheduleBlockRule.fromJson(Map<String, dynamic> json) {
    return ScheduleBlockRule(
      enabled: json['enabled'] as bool? ?? true,
      startTime: json['startTime'] as String? ?? '09:00',
      endTime: json['endTime'] as String? ?? '11:00',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ScheduleBlockRule &&
        other.enabled == enabled &&
        other.startTime == startTime &&
        other.endTime == endTime;
  }

  @override
  int get hashCode => Object.hash(enabled, startTime, endTime);
}
