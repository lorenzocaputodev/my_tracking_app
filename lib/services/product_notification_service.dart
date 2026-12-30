import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../l10n/l10n.dart';
import '../models/app_reminder_settings.dart';
import '../theme/app_theme.dart';

@pragma('vm:entry-point')
void productNotificationCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await ProductNotificationService.ensureBackgroundInitialized();
    return ProductNotificationService.handleBackgroundTask(task, inputData);
  });
}

class ProductNotificationService {
  static const String reminderChannelId = 'tracking_reminders';

  static const String _globalReminderTask = 'global_app_reminder';
  static const String _globalReminderWorkName = 'global_tracking_reminder';
  static const String _legacyDailySummaryWorkName = 'global_daily_summary';

  static const String _globalReminderSettingsKey =
      'global_reminder_settings_v1';
  static const String _globalReminderFingerprintKey =
      'notification_global_reminder_fingerprint_v1';
  static const String _globalReminderNextAtKey =
      'notification_global_reminder_next_at_v1';
  static const String _globalReminderLastShownKey =
      'notification_global_reminder_last_shown_at_v1';
  static const String _legacyDailySummarySettingsKey =
      'global_daily_summary_settings_v1';
  static const String _legacyDailySummaryFingerprintKey =
      'notification_global_daily_summary_fingerprint_v1';
  static const String _legacyDailySummaryNextAtKey =
      'notification_global_daily_summary_next_at_v1';

  static const int _globalReminderNotificationId = 904001;
  static const int _legacyDailySummaryNotificationId = 904002;
  static const int _duplicateGuardMs = 2 * 60 * 1000;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _mainInitialized = false;

  static bool _legacyCleaned = false;
  static bool _scheduleVerified = false;
  static bool _backgroundInitialized = false;

  static const _statusBarIcon = '@drawable/ic_stat_logo';

  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool get isSupported =>
      debugSupportedOverride ?? (!kIsWeb && Platform.isAndroid);

  static Future<void>? _initializing;

  static Future<void> ensureInitialized() {
    if (!isSupported || _mainInitialized) return Future.value();
    return _initializing ??=
        _initialize().whenComplete(() => _initializing = null);
  }

  static Future<void> _initialize() async {
    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings(_statusBarIcon),
    );

    try {
      await _plugin.initialize(initializationSettings);
      await Workmanager().initialize(productNotificationCallbackDispatcher);
      await _createChannels();
      _mainInitialized = true;
    } catch (_) {}
  }

  static Future<void> ensureBackgroundInitialized() async {
    if (_backgroundInitialized) return;

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings(_statusBarIcon),
    );

    try {
      await _plugin.initialize(initializationSettings);
      await _createChannels();
      _backgroundInitialized = true;
    } catch (_) {}
  }

  static Future<AppLocalizations> _texts() async {
    final prefs = await SharedPreferences.getInstance();
    final preference =
        parseLanguagePreference(prefs.getString(appLanguagePreferenceKey));
    return lookupAppLocalizations(resolveAppLocale(preference));
  }

  static Future<void> _createChannels() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    final texts = await _texts();
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        reminderChannelId,
        texts.reminderChannelName,
        description: texts.reminderChannelDescription,
        importance: Importance.high,
      ),
    );
  }

  static Future<void> refreshChannel() async {
    if (!isSupported || !_mainInitialized) return;
    try {
      await _createChannels();
    } catch (_) {}
  }

  static Future<bool> ensurePermission() async {
    if (!isSupported) return false;
    await ensureInitialized();
    if (!_mainInitialized) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission();
    return granted ?? true;
  }

  static Future<void> syncAll({
    required AppReminderSettings globalReminderSettings,
  }) async {
    if (!isSupported) return;
    await ensureInitialized();
    if (!_mainInitialized) return;

    final prefs = await SharedPreferences.getInstance();
    if (!_legacyCleaned) {
      await _cleanupLegacyDailySummaryArtifacts(prefs);
      _legacyCleaned = true;
    }
    await _syncGlobalReminder(globalReminderSettings, prefs: prefs);
  }

  static Future<bool> handleBackgroundTask(
    String task,
    Map<String, dynamic>? inputData,
  ) async {
    try {
      switch (task) {
        case _globalReminderTask:
          await _handleGlobalReminderTask();
          return true;
        default:
          return true;
      }
    } catch (_) {
      return true;
    }
  }

  static Future<void> _syncGlobalReminder(
    AppReminderSettings settings, {
    required SharedPreferences prefs,
  }) async {
    if (!settings.enabled) {
      await Workmanager().cancelByUniqueName(_globalReminderWorkName);
      await _plugin.cancel(_globalReminderNotificationId);
      await prefs.remove(_globalReminderFingerprintKey);
      await prefs.remove(_globalReminderNextAtKey);
      return;
    }

    final fingerprint = settings.scheduleFingerprint;
    var storedFingerprint = prefs.getString(_globalReminderFingerprintKey);
    var nextAtMs = prefs.getInt(_globalReminderNextAtKey);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (storedFingerprint == fingerprint &&
        nextAtMs != null &&
        nextAtMs <= nowMs) {
      await prefs.reload();
      nextAtMs = prefs.getInt(_globalReminderNextAtKey);
    }
    if (storedFingerprint == settings.legacyScheduleFingerprint &&
        storedFingerprint != fingerprint &&
        nextAtMs != null &&
        nextAtMs > nowMs) {
      await prefs.setString(_globalReminderFingerprintKey, fingerprint);
      storedFingerprint = fingerprint;
    }
    final needsSchedule = storedFingerprint != fingerprint ||
        nextAtMs == null ||
        nextAtMs <= nowMs;

    if (!needsSchedule) {
      if (_scheduleVerified) return;
      _scheduleVerified = true;
      if (await _isGlobalReminderScheduled()) return;
    }

    await _scheduleGlobalReminder(settings, prefs: prefs);
  }

  static Future<bool> _isGlobalReminderScheduled() async {
    try {
      return await Workmanager().isScheduledByUniqueName(
        _globalReminderWorkName,
      );
    } catch (_) {
      return true;
    }
  }

  @visibleForTesting
  static bool isDuplicateReminder(int nowMs, int lastShownMs) =>
      (nowMs - lastShownMs).abs() <= _duplicateGuardMs;

  static Future<void> _handleGlobalReminderTask() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = _loadGlobalReminderSettings(prefs);
    if (!settings.enabled) return;

    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    if (settings.isQuietAt(now)) {
      await _scheduleGlobalReminder(
        settings,
        prefs: prefs,
        at: settings.quietEndAfter(now),
      );
      return;
    }
    final lastShownMs = prefs.getInt(_globalReminderLastShownKey) ?? 0;
    try {
      if (!isDuplicateReminder(nowMs, lastShownMs)) {
        final texts = await _texts();
        await _plugin.show(
          _globalReminderNotificationId,
          '\u{1F4CD} ${texts.reminderNotificationTitle}',
          texts.reminderNotificationBody,
          NotificationDetails(
            android: AndroidNotificationDetails(
              reminderChannelId,
              texts.reminderChannelName,
              channelDescription: texts.reminderChannelDescription,
              importance: Importance.high,
              priority: Priority.high,
              icon: _statusBarIcon,
              color: AppTheme.darkPrimary,
            ),
          ),
        );
        await prefs.setInt(_globalReminderLastShownKey, nowMs);
      }
    } finally {
      await _scheduleGlobalReminder(settings, prefs: prefs);
    }
  }

  static Future<void> _scheduleGlobalReminder(
    AppReminderSettings settings, {
    required SharedPreferences prefs,
    DateTime? at,
  }) async {
    final now = DateTime.now();
    final next = at ?? settings.nextReminderAfter(now);
    final delay = next.isAfter(now) ? next.difference(now) : Duration.zero;
    await prefs.setString(
      _globalReminderFingerprintKey,
      settings.scheduleFingerprint,
    );
    await prefs.setInt(
      _globalReminderNextAtKey,
      next.millisecondsSinceEpoch,
    );
    await Workmanager().registerOneOffTask(
      _globalReminderWorkName,
      _globalReminderTask,
      initialDelay: delay,
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }

  static AppReminderSettings _loadGlobalReminderSettings(
    SharedPreferences prefs,
  ) {
    final raw = prefs.getString(_globalReminderSettingsKey);
    if (raw == null || raw.trim().isEmpty) {
      return AppReminderSettings.defaults;
    }

    try {
      return AppReminderSettings.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      return AppReminderSettings.defaults;
    }
  }

  static Future<void> _cleanupLegacyDailySummaryArtifacts(
    SharedPreferences prefs,
  ) async {
    await Workmanager().cancelByUniqueName(_legacyDailySummaryWorkName);
    await _plugin.cancel(_legacyDailySummaryNotificationId);
    await prefs.remove(_legacyDailySummarySettingsKey);
    await prefs.remove(_legacyDailySummaryFingerprintKey);
    await prefs.remove(_legacyDailySummaryNextAtKey);
  }
}
