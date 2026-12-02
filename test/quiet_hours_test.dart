import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/l10n/app_localizations.dart';
import 'package:my_tracking_app/models/achievement.dart';
import 'package:my_tracking_app/models/app_reminder_settings.dart';
import 'package:my_tracking_app/models/reduction_plan.dart';
import 'package:my_tracking_app/models/smoke_entry.dart';
import 'package:my_tracking_app/models/tracked_product.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/screens/settings_screen.dart';
import 'package:my_tracking_app/services/product_notification_service.dart';
import 'package:my_tracking_app/theme/app_theme.dart';
import 'package:my_tracking_app/utils/app_backup_csv.dart';

const _on = AppReminderSettings(enabled: true);

AppBackupData _backup(AppReminderSettings reminders) => AppBackupData(
      backupVersion: AppBackupCsv.backupVersion,
      exportedAt: DateTime.utc(2026, 9, 25, 8),
      activeProductId: 'p1',
      themePreferenceName: 'dark',
      onboardingDone: true,
      hasCompletedSetup: true,
      globalReminderSettings: reminders,
      products: const <TrackedProduct>[
        TrackedProduct(id: 'p1', name: 'Sigarette', totalCost: 6, pieces: 20),
      ],
      entries: const <SmokeEntry>[],
      achievements: const <Achievement>[],
      reductionPlans: const <ReductionPlan>[],
    );

void main() {
  // --- Fascia di silenzio ---

  group('fascia di silenzio', () {
    test('di base è attiva dalle 23:00 alle 08:00', () {
      expect(AppReminderSettings.defaults.quietEnabled, isTrue);
      expect(AppReminderSettings.defaults.quietStartMinutes, 1380);
      expect(AppReminderSettings.defaults.quietEndMinutes, 480);
    });

    test('a cavallo della mezzanotte', () {
      expect(_on.isQuietAt(DateTime(2026, 9, 25, 22, 59)), isFalse);
      expect(_on.isQuietAt(DateTime(2026, 9, 25, 23)), isTrue);
      expect(_on.isQuietAt(DateTime(2026, 9, 26, 3)), isTrue);
      expect(_on.isQuietAt(DateTime(2026, 9, 26, 7, 59)), isTrue);
      expect(_on.isQuietAt(DateTime(2026, 9, 26, 8)), isFalse);
    });

    test('nello stesso giorno', () {
      final nap = _on.copyWith(quietStartMinutes: 780, quietEndMinutes: 900);
      expect(nap.isQuietAt(DateTime(2026, 9, 25, 12, 59)), isFalse);
      expect(nap.isQuietAt(DateTime(2026, 9, 25, 14)), isTrue);
      expect(nap.isQuietAt(DateTime(2026, 9, 25, 15)), isFalse);
      expect(nap.isQuietAt(DateTime(2026, 9, 25, 23, 30)), isFalse);
    });

    test('spenta o con inizio uguale alla fine non blocca nulla', () {
      final off = _on.copyWith(quietEnabled: false);
      final empty = _on.copyWith(quietStartMinutes: 600, quietEndMinutes: 600);
      for (final settings in [off, empty]) {
        expect(settings.hasQuietHours, isFalse);
        expect(settings.isQuietAt(DateTime(2026, 9, 26, 3)), isFalse);
        expect(settings.isQuietAt(DateTime(2026, 9, 26, 10)), isFalse);
      }
    });

    test('il prossimo promemoria salta la notte', () {
      expect(
        _on.nextReminderAfter(DateTime(2026, 9, 25, 20)),
        DateTime(2026, 9, 25, 22),
      );
      expect(
        _on.nextReminderAfter(DateTime(2026, 9, 25, 22)),
        DateTime(2026, 9, 26, 8),
      );
      expect(
        _on.nextReminderAfter(DateTime(2026, 9, 25, 21, 30)),
        DateTime(2026, 9, 26, 8),
      );
      expect(
        _on.nextReminderAfter(DateTime(2026, 9, 26, 5)),
        DateTime(2026, 9, 26, 8),
      );
      expect(
        _on.nextReminderAfter(DateTime(2026, 9, 26, 6, 30)),
        DateTime(2026, 9, 26, 8, 30),
      );
      expect(
        _on.nextReminderAfter(DateTime(2026, 10, 24, 22)),
        DateTime(2026, 10, 25, 8),
      );
    });

    test('con la fascia spenta il prossimo promemoria resta di notte', () {
      expect(
        _on.copyWith(quietEnabled: false).nextReminderAfter(
              DateTime(2026, 9, 25, 22),
            ),
        DateTime(2026, 9, 26),
      );
    });

    test('la fine della fascia è sempre dopo l\'orario dato', () {
      expect(
        _on.quietEndAfter(DateTime(2026, 9, 25, 23, 30)),
        DateTime(2026, 9, 26, 8),
      );
      expect(
        _on.quietEndAfter(DateTime(2026, 9, 26, 2)),
        DateTime(2026, 9, 26, 8),
      );
      expect(
        _on.quietEndAfter(DateTime(2026, 9, 26, 8)),
        DateTime(2026, 9, 27, 8),
      );
    });

    test('cambiare la fascia cambia la programmazione', () {
      final moved = _on.copyWith(quietStartMinutes: 1320);
      expect(moved.scheduleFingerprint, isNot(_on.scheduleFingerprint));
      expect(
        _on.copyWith(quietEnabled: false).scheduleFingerprint,
        'on:120',
      );
      expect(_on.legacyScheduleFingerprint, 'on:120');
      expect(_on.scheduleFingerprint, 'on:120:quiet:1380-480');
    });
  });

  // --- Lettura dei dati ---

  group('lettura', () {
    test('le impostazioni salvate prima valgono come 23:00-08:00', () {
      final old = AppReminderSettings.fromJson(<String, dynamic>{
        'enabled': true,
        'intervalMinutes': 60,
      });
      expect(old.quietEnabled, isTrue);
      expect(old.quietStartMinutes, 1380);
      expect(old.quietEndMinutes, 480);
    });

    test('orari fuori dal giorno tornano ai valori di base', () {
      final odd = AppReminderSettings.fromJson(<String, dynamic>{
        'quietEnabled': false,
        'quietStartMinutes': -5,
        'quietEndMinutes': 1440,
      });
      expect(odd.quietEnabled, isFalse);
      expect(odd.quietStartMinutes, 1380);
      expect(odd.quietEndMinutes, 480);
    });

    test('il backup conserva la fascia personalizzata', () {
      const custom = AppReminderSettings(
        enabled: true,
        intervalMinutes: 240,
        quietEnabled: false,
        quietStartMinutes: 1350,
        quietEndMinutes: 435,
      );
      final csv = AppBackupCsv.encode(_backup(custom));
      expect(
        csv,
        contains(
          'enabled,intervalMinutes,quietEnabled,quietStartMinutes,'
          'quietEndMinutes\ntrue,240,false,1350,435',
        ),
      );

      final read = AppBackupCsv.decode(csv).globalReminderSettings;
      expect(read.enabled, isTrue);
      expect(read.intervalMinutes, 240);
      expect(read.quietEnabled, isFalse);
      expect(read.quietStartMinutes, 1350);
      expect(read.quietEndMinutes, 435);
    });

    test('un backup senza fascia la considera attiva dalle 23 alle 8', () {
      final csv = AppBackupCsv.encode(_backup(_on)).replaceFirst(
        'enabled,intervalMinutes,quietEnabled,quietStartMinutes,'
            'quietEndMinutes\ntrue,120,true,1380,480',
        'enabled,intervalMinutes\ntrue,90',
      );
      expect(csv, contains('enabled,intervalMinutes\ntrue,90'));

      final read = AppBackupCsv.decode(csv).globalReminderSettings;
      expect(read.enabled, isTrue);
      expect(read.intervalMinutes, 90);
      expect(read.quietEnabled, isTrue);
      expect(read.quietStartMinutes, 1380);
      expect(read.quietEndMinutes, 480);
    });
  });

  // --- Impostazioni ---

  group('impostazioni', () {
    setUp(() => ProductNotificationService.debugSupportedOverride = true);
    tearDown(() => ProductNotificationService.debugSupportedOverride = null);

    Future<MyTrackingProvider> pumpSettings(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'tracked_products_v1': jsonEncode([
          const TrackedProduct(
            id: 'p1',
            name: 'Sigarette',
            totalCost: 6,
            pieces: 20,
          ).toJson(),
        ]),
        'active_product_id': 'p1',
        'global_reminder_settings_v1': jsonEncode(_on.toJson()),
      });
      final provider = MyTrackingProvider();
      await tester.runAsync(() => provider.init());
      provider.setForeground(false);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<MyTrackingProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.of(Brightness.dark),
            locale: const Locale('it'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: true,
              ),
              child: child!,
            ),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Alle'), 300);
      await tester.pumpAndSettle();
      return provider;
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> typeTime(
        WidgetTester tester, String hour, String minute) async {
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), hour);
      await tester.enterText(fields.at(1), minute);
      await tester.pump();
      await tester.tap(find.text('Conferma'));
      await tester.pumpAndSettle();
      await settle(tester);
    }

    testWidgets('mostra la fascia e la cambia', (tester) async {
      final provider = await pumpSettings(tester);

      expect(find.text('Silenzio notturno'), findsOneWidget);
      expect(find.text('23:00'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);

      await tester.tap(find.text('Dalle'));
      await tester.pumpAndSettle();
      await typeTime(tester, '22', '30');

      expect(provider.globalReminderSettings.quietStartMinutes, 1350);
      expect(find.text('22:30'), findsOneWidget);

      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      await typeTime(tester, '07', '15');

      expect(provider.globalReminderSettings.quietEndMinutes, 435);
      expect(find.text('07:15'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(
        prefs.getString('global_reminder_settings_v1')!,
      ) as Map<String, dynamic>;
      expect(saved['quietStartMinutes'], 1350);
      expect(saved['quietEndMinutes'], 435);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    testWidgets('rifiuta inizio uguale alla fine', (tester) async {
      final provider = await pumpSettings(tester);

      await tester.tap(find.text('Dalle'));
      await tester.pumpAndSettle();
      await typeTime(tester, '08', '00');

      expect(
        find.text("L'inizio e la fine devono essere orari diversi."),
        findsOneWidget,
      );
      expect(provider.globalReminderSettings.quietStartMinutes, 1380);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    testWidgets('spegnendo la fascia spariscono gli orari', (tester) async {
      final provider = await pumpSettings(tester);

      final quietSwitch = find.descendant(
        of: find.ancestor(
          of: find.text('Silenzio notturno'),
          matching: find.byType(InkWell),
        ),
        matching: find.byType(Switch),
      );
      await tester.tap(quietSwitch);
      await settle(tester);
      await tester.pumpAndSettle();

      expect(provider.globalReminderSettings.quietEnabled, isFalse);
      expect(find.text('Dalle'), findsNothing);
      expect(find.text('Alle'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  });
}
