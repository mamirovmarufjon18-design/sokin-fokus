class Task {
  final String id;
  final String title;
  final String time;
  final String endTime;
  final bool isCompleted;
  final int focusMinutes;
  final bool blockDistractions;

  const Task({
    required this.id,
    required this.title,
    required this.time,
    this.endTime = '',
    this.isCompleted = false,
    this.focusMinutes = 0,
    this.blockDistractions = true,
  });

  String get timeRangeLabel => endTime.isEmpty ? time : '$time – $endTime';

  int get plannedMinutes {
    if (endTime.isEmpty) return 0;
    final start = _parseMinutes(time);
    final end = _parseMinutes(endTime);
    if (start == null || end == null) return 0;
    final diff = end >= start ? end - start : (24 * 60 - start) + end;
    return diff;
  }

  String get plannedDurationLabel {
    final mins = plannedMinutes;
    if (mins <= 0) return '';
    final hours = mins ~/ 60;
    final rem = mins % 60;
    if (hours > 0 && rem > 0) return '$hours soat $rem daq';
    if (hours > 0) return '$hours soat';
    return '$rem daq';
  }

  static int? _parseMinutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  Task copyWith({
    String? id,
    String? title,
    String? time,
    String? endTime,
    bool? isCompleted,
    int? focusMinutes,
    bool? blockDistractions,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      time: time ?? this.time,
      endTime: endTime ?? this.endTime,
      isCompleted: isCompleted ?? this.isCompleted,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      blockDistractions: blockDistractions ?? this.blockDistractions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'time': time,
      'endTime': endTime,
      'isCompleted': isCompleted,
      'focusMinutes': focusMinutes,
      'blockDistractions': blockDistractions,
    };
  }

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      time: json['time'] as String? ?? '09:00',
      endTime: json['endTime'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
      focusMinutes: (json['focusMinutes'] as num?)?.toInt() ?? 0,
      blockDistractions: json['blockDistractions'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Task &&
        other.id == id &&
        other.title == title &&
        other.time == time &&
        other.endTime == endTime &&
        other.isCompleted == isCompleted &&
        other.focusMinutes == focusMinutes &&
        other.blockDistractions == blockDistractions;
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        time,
        endTime,
        isCompleted,
        focusMinutes,
        blockDistractions,
      );
}
