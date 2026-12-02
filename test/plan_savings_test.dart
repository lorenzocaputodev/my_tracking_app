import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/l10n/app_localizations.dart';
import 'package:my_tracking_app/models/reduction_plan.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/screens/achievements_screen.dart';
import 'package:my_tracking_app/theme/app_theme.dart';
import 'package:my_tracking_app/utils/app_clock.dart';

final _now = DateTime(2026, 9, 25, 17);

Map<String, Object> _prefs({
  required Map<DateTime, int> perDay,
  DateTime? planStart,
  bool withCost = true,
}) {
  final entries = <String>[];
  for (final day in perDay.entries) {
    for (var i = 0; i < day.value; i++) {
      entries.add(jsonEncode(<String, dynamic>{
        'id': '${day.key.day}-$i',
        'timestamp': day.key.add(Duration(hours: 9 + i)).toIso8601String(),
        'costDeducted': 0.3,
        'minutesLost': 11,
        'productId': 'p1',
      }));
    }
  }
  return <String, Object>{
    'tracked_products_v1': jsonEncode([
      <String, dynamic>{
        'id': 'p1',
        'name': 'Sigarette',
        'totalCost': withCost ? 6.0 : 0.0,
        'pieces': 20,
        'packRemaining': 20,
        'tracksInventory': withCost,
      },
    ]),
    'active_product_id': 'p1',
    'smoke_entries': entries,
    if (planStart != null)
      'reduction_plans_v2': jsonEncode(<String, dynamic>{
        'p1': ReductionPlan(
          productId: 'p1',
          startAverage: 10,
          targetPerDay: 5,
          totalWeeks: 8,
          startDate: planStart,
        ).toJson(),
      }),
  };
}

Future<MyTrackingProvider> _provider(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final provider = MyTrackingProvider();
  await provider.init();
  provider.setForeground(false);
  return provider;
}

void main() {
  setUpAll(() async {
    appNow = () => _now;
    await initializeDateFormatting('it');
  });
  tearDownAll(() => appNow = DateTime.now);

  final fourPerDay = <DateTime, int>{
    DateTime(2026, 9, 19): 12,
    for (var d = 20; d <= 24; d++) DateTime(2026, 9, d): 4,
    DateTime(2026, 9, 25): 9,
  };

  // --- Calcolo ---

  test('conta i giorni completi dall\'inizio del piano fino a ieri', () async {
    final provider = await _provider(
      _prefs(perDay: fourPerDay, planStart: DateTime(2026, 9, 20, 10)),
    );

    // 5 giorni (20-24) x 10 di media iniziale = 50; usate 20; 30 x 0,30 = 9,00
    expect(provider.reductionPlanSavings('p1'), closeTo(9.0, 1e-9));
    provider.dispose();
  });

  test('se si usa più della media iniziale il risultato è negativo', () async {
    final provider = await _provider(
      _prefs(
        perDay: {DateTime(2026, 9, 24): 15},
        planStart: DateTime(2026, 9, 24, 8),
      ),
    );

    // 1 giorno x 10 = 10; usate 15; -5 x 0,30 = -1,50
    expect(provider.reductionPlanSavings('p1'), closeTo(-1.5, 1e-9));
    provider.dispose();
  });

  test('senza giorni completi, senza piano o senza costo non c\'è risparmio',
      () async {
    final today = await _provider(
      _prefs(perDay: fourPerDay, planStart: DateTime(2026, 9, 25, 8)),
    );
    expect(today.reductionPlanSavings('p1'), isNull);
    today.dispose();

    final noPlan = await _provider(_prefs(perDay: fourPerDay));
    expect(noPlan.reductionPlanSavings('p1'), isNull);
    noPlan.dispose();

    final noCost = await _provider(
      _prefs(
        perDay: fourPerDay,
        planStart: DateTime(2026, 9, 20, 10),
        withCost: false,
      ),
    );
    expect(noCost.reductionPlanSavings('p1'), isNull);
    noCost.dispose();
  });

  // --- Scheda del piano ---

  Future<MyTrackingProvider> pumpAchievements(
    WidgetTester tester,
    Map<String, Object> prefs,
  ) async {
    SharedPreferences.setMockInitialValues(prefs);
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
          home: const AchievementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  testWidgets('la scheda del piano mostra il risparmio positivo', (
    tester,
  ) async {
    final provider = await pumpAchievements(
      tester,
      _prefs(perDay: fourPerDay, planStart: DateTime(2026, 9, 20, 10)),
    );

    await tester.scrollUntilVisible(
      find.textContaining('Risparmiato'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text("Risparmiato dall'inizio del piano: 9,00 €"),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  testWidgets('la scheda del piano nasconde un risparmio negativo', (
    tester,
  ) async {
    final provider = await pumpAchievements(
      tester,
      _prefs(
        perDay: {DateTime(2026, 9, 24): 15},
        planStart: DateTime(2026, 9, 24, 8),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('PIANO DI RIDUZIONE'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Risparmiato'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });
}
