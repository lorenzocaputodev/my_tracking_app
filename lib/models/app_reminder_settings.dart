class AppReminderSettings {
  static const int defaultQuietStartMinutes = 23 * 60;
  static const int defaultQuietEndMinutes = 8 * 60;

  final bool enabled;
  final int intervalMinutes;
  final bool quietEnabled;
  final int quietStartMinutes;
  final int quietEndMinutes;

  const AppReminderSettings({
    this.enabled = false,
    this.intervalMinutes = 120,
    this.quietEnabled = true,
    this.quietStartMinutes = defaultQuietStartMinutes,
    this.quietEndMinutes = defaultQuietEndMinutes,
  });

  AppReminderSettings copyWith({
    bool? enabled,
    int? intervalMinutes,
    bool? quietEnabled,
    int? quietStartMinutes,
    int? quietEndMinutes,
  }) {
    return AppReminderSettings(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      quietEnabled: quietEnabled ?? this.quietEnabled,
      quietStartMinutes: quietStartMinutes ?? this.quietStartMinutes,
      quietEndMinutes: quietEndMinutes ?? this.quietEndMinutes,
    );
  }

  // --- Fascia di silenzio ---

  bool get hasQuietHours =>
      quietEnabled && quietStartMinutes != quietEndMinutes;

  bool isQuietAt(DateTime time) {
    if (!hasQuietHours) return false;
    final local = time.toLocal();
    final minute = local.hour * 60 + local.minute;
    if (quietStartMinutes < quietEndMinutes) {
      return minute >= quietStartMinutes && minute < quietEndMinutes;
    }
    return minute >= quietStartMinutes || minute < quietEndMinutes;
  }

  DateTime quietEndAfter(DateTime time) {
    final local = time.toLocal();
    var end = DateTime(
      local.year,
      local.month,
      local.day,
      quietEndMinutes ~/ 60,
      quietEndMinutes % 60,
    );
    if (!end.isAfter(local)) {
      end = DateTime(
        local.year,
        local.month,
        local.day + 1,
        quietEndMinutes ~/ 60,
        quietEndMinutes % 60,
      );
    }
    return end;
  }

  DateTime nextReminderAfter(DateTime from) {
    final candidate = from.add(Duration(minutes: intervalMinutes));
    return isQuietAt(candidate) ? quietEndAfter(candidate) : candidate;
  }

  String get legacyScheduleFingerprint => 'on:$intervalMinutes';

  String get scheduleFingerprint => hasQuietHours
      ? '$legacyScheduleFingerprint:quiet:$quietStartMinutes-$quietEndMinutes'
      : legacyScheduleFingerprint;

  // --- Salvataggio ---

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'quietEnabled': quietEnabled,
        'quietStartMinutes': quietStartMinutes,
        'quietEndMinutes': quietEndMinutes,
      };

  static int clampMinuteOfDay(num? value, int fallback) {
    if (value == null) return fallback;
    final parsed = value.toInt();
    if (parsed < 0 || parsed >= 24 * 60) return fallback;
    return parsed;
  }

  factory AppReminderSettings.fromJson(Map<String, dynamic> json) {
    int clampInterval(num? value) {
      if (value == null) return 120;
      final parsed = value.toInt();
      if (parsed < 30) return 30;
      if (parsed > 720) return 720;
      return parsed;
    }

    return AppReminderSettings(
      enabled: json['enabled'] as bool? ?? false,
      intervalMinutes: clampInterval(json['intervalMinutes'] as num?),
      quietEnabled: json['quietEnabled'] as bool? ?? true,
      quietStartMinutes: clampMinuteOfDay(
        json['quietStartMinutes'] as num?,
        defaultQuietStartMinutes,
      ),
      quietEndMinutes: clampMinuteOfDay(
        json['quietEndMinutes'] as num?,
        defaultQuietEndMinutes,
      ),
    );
  }

  static AppReminderSettings migrateFromLegacyProductMaps(
    List<dynamic> rawProducts,
  ) {
    final enabledMinutes = <num?>[];
    for (final item in rawProducts) {
      if (item is! Map) continue;
      final rawSettings = item['notificationSettings'];
      if (rawSettings is! Map) continue;
      if (rawSettings['periodicReminderEnabled'] as bool? ?? false) {
        enabledMinutes.add(rawSettings['periodicReminderMinutes'] as num?);
      }
    }
    return fromLegacyIntervals(enabledMinutes);
  }

  static AppReminderSettings fromLegacyIntervals(
      Iterable<num?> enabledMinutes) {
    final distinctIntervals = enabledMinutes
        .map(
          (minutes) => AppReminderSettings.fromJson(
            <String, dynamic>{'enabled': true, 'intervalMinutes': minutes},
          ).intervalMinutes,
        )
        .toSet();
    if (distinctIntervals.length != 1) return defaults;
    return AppReminderSettings(
      enabled: true,
      intervalMinutes: distinctIntervals.first,
    );
  }

  static const AppReminderSettings defaults = AppReminderSettings();
}
