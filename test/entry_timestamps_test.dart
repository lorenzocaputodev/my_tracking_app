import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/models/achievement.dart';
import 'package:my_tracking_app/models/app_reminder_settings.dart';
import 'package:my_tracking_app/models/reduction_plan.dart';
import 'package:my_tracking_app/models/smoke_entry.dart';
import 'package:my_tracking_app/models/tracked_product.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/utils/app_backup_csv.dart';
import 'package:my_tracking_app/utils/app_clock.dart';

const _product = TrackedProduct(
  id: 'p1',
  name: 'Sigarette',
  totalCost: 6,
  pieces: 20,
  packRemaining: 10,
);

void main() {
  // --- Modello ---

  test('una registrazione si salva in UTC e si rilegge come ora locale', () {
    final entry = SmokeEntry(
      id: 'e1',
      timestamp: DateTime.utc(2026, 10, 25, 0, 30).toLocal(),
      costDeducted: 0.3,
      minutesLost: 11,
      productId: 'p1',
    );

    final stored = entry.toJson()['timestamp'] as String;
    expect(stored, '2026-10-25T00:30:00.000Z');

    final read = SmokeEntry.fromJson(entry.toJson());
    expect(read.timestamp.isUtc, isFalse);
    expect(read.timestamp.isAtSameMomentAs(DateTime.utc(2026, 10, 25, 0, 30)),
        isTrue);
  });

  // --- Backup ---

  test('il backup scrive gli orari in UTC e li rilegge come ora locale', () {
    final instant = DateTime.utc(2026, 3, 29, 1, 15);
    final csv = AppBackupCsv.encode(
      AppBackupData(
        backupVersion: AppBackupCsv.backupVersion,
        exportedAt: DateTime.utc(2026, 4, 3, 8, 30),
        activeProductId: 'p1',
        themePreferenceName: 'dark',
        onboardingDone: true,
        hasCompletedSetup: true,
        globalReminderSettings: AppReminderSettings.defaults,
        products: const <TrackedProduct>[_product],
        entries: <SmokeEntry>[
          SmokeEntry(
            id: 'e1',
            timestamp: instant.toLocal(),
            costDeducted: 0.3,
            minutesLost: 11,
            productId: 'p1',
          ),
        ],
        achievements: const <Achievement>[],
        reductionPlans: const <ReductionPlan>[],
      ),
    );

    expect(csv, contains('e1,2026-03-29T01:15:00.000Z,'));

    final entry = AppBackupCsv.decode(csv).entries.single;
    expect(entry.timestamp.isUtc, isFalse);
    expect(entry.timestamp.isAtSameMomentAs(instant), isTrue);
  });

  // --- Provider ---

  group('provider', () {
    tearDown(() => appNow = DateTime.now);

    test('una nuova registrazione viene salvata in UTC', () async {
      appNow = () => DateTime.utc(2026, 9, 25, 15).toLocal();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'tracked_products_v1': jsonEncode([_product.toJson()]),
        'active_product_id': 'p1',
      });
      final provider = MyTrackingProvider();
      await provider.init();
      provider.setForeground(false);

      await provider.logEntry();

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('smoke_entries')!;
      expect(saved, hasLength(1));
      expect(
        (jsonDecode(saved.single) as Map)['timestamp'],
        '2026-09-25T15:00:00.000Z',
      );
      provider.dispose();
    });

    test('voci del widget e dell\'app restano nell\'ordine reale', () async {
      appNow = () => DateTime.utc(2026, 9, 25, 15).toLocal();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'tracked_products_v1': jsonEncode([_product.toJson()]),
        'active_product_id': 'p1',
        'smoke_entries': <String>[
          jsonEncode(<String, dynamic>{
            'id': 'app',
            'timestamp': '2026-09-25T06:00:00.000Z',
            'costDeducted': 0.3,
            'minutesLost': 11,
            'productId': 'p1',
          }),
        ],
        'widget_pending_entry_v2_w1': jsonEncode(<String, dynamic>{
          'id': 'widget',
          'timestamp': '2026-09-25T10:00+05:00',
          'costDeducted': 0.3,
          'minutesLost': 11,
          'productId': 'p1',
          'deductStock': true,
        }),
      });
      final provider = MyTrackingProvider();
      await provider.init();
      provider.setForeground(false);

      expect(provider.entries.map((e) => e.id), ['widget', 'app']);
      expect(provider.activeProduct.packRemaining, 9);

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs
          .getStringList('smoke_entries')!
          .map((raw) => (jsonDecode(raw) as Map)['timestamp'])
          .toList();
      expect(saved, ['2026-09-25T05:00:00.000Z', '2026-09-25T06:00:00.000Z']);
      provider.dispose();
    });
  });
}
