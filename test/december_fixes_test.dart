import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/l10n/app_localizations.dart';
import 'package:my_tracking_app/models/pack_config.dart';
import 'package:my_tracking_app/models/reduction_plan.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/screens/achievements_screen.dart';
import 'package:my_tracking_app/services/product_notification_service.dart';
import 'package:my_tracking_app/theme/app_theme.dart';
import 'package:my_tracking_app/utils/app_clock.dart';
import 'package:my_tracking_app/utils/calendar_days.dart';
import 'package:my_tracking_app/widgets/history_period_list.dart';
import 'package:my_tracking_app/widgets/week_bars.dart';

Map<String, dynamic> _product({
  int pieces = 20,
  int packRemaining = 20,
  bool tracksInventory = true,
}) =>
    <String, dynamic>{
      'id': 'p1',
      'name': 'Sigarette',
      'totalCost': 6.0,
      'pieces': pieces,
      'packRemaining': packRemaining,
      'minutesLost': 11,
      'tracksInventory': tracksInventory,
    };

List<String> _entries(Map<DateTime, int> perDay, {String productId = 'p1'}) => [
      for (final day in perDay.entries)
        for (var i = 0; i < day.value; i++)
          jsonEncode(<String, dynamic>{
            'id': '$productId-${day.key.toIso8601String()}-$i',
            'timestamp':
                day.key.add(Duration(hours: 6, minutes: i)).toIso8601String(),
            'costDeducted': 0.3,
            'minutesLost': 11,
            'productId': productId,
          }),
    ];

Map<DateTime, int> _daily(DateTime first, DateTime last, int count) => {
      for (var day = first; !day.isAfter(last); day = addDays(day, 1))
        day: count,
    };

Future<MyTrackingProvider> _provider({
  Map<String, dynamic>? product,
  List<String> entries = const [],
  ReductionPlan? plan,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'tracked_products_v1': jsonEncode([product ?? _product()]),
    'active_product_id': 'p1',
    'smoke_entries': entries,
    if (plan != null)
      'reduction_plans_v2': jsonEncode(<String, dynamic>{'p1': plan.toJson()}),
  });
  final provider = MyTrackingProvider();
  await provider.init();
  provider.setForeground(false);
  return provider;
}

Future<void> _settleAsync(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pump(
  WidgetTester tester,
  MyTrackingProvider provider,
  Widget child, {
  bool scroll = true,
}) async {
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
        home: scroll
            ? Scaffold(body: SingleChildScrollView(child: child))
            : child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final today = DateTime(2026, 12, 10);

  setUpAll(() => initializeDateFormatting('it'));
  setUp(() => appNow = () => DateTime(2026, 12, 10, 8));
  tearDownAll(() => appNow = DateTime.now);

  // --- Cancella cronologia ---

  test('cancellare la cronologia toglie anche i piani', () async {
    final provider = await _provider(
      entries: _entries(_daily(DateTime(2026, 11, 1), today, 10)),
      plan: ReductionPlan(
        productId: 'p1',
        startAverage: 10,
        targetPerDay: 5,
        totalWeeks: 8,
        startDate: DateTime(2026, 11, 10, 9),
      ),
    );
    expect(provider.reductionPlanForProduct('p1'), isNotNull);

    await provider.clearHistory();
    expect(provider.reductionPlanForProduct('p1'), isNull);
    expect(provider.reductionPlanSavings('p1'), isNull);
    provider.dispose();

    final reloaded = MyTrackingProvider();
    await reloaded.init();
    expect(reloaded.reductionPlanForProduct('p1'), isNull);
    reloaded.dispose();
  });

  // --- Media di partenza del piano ---

  testWidgets('il primo giorno la media di partenza la sceglie chi usa l\'app', (
    tester,
  ) async {
    final provider = (await tester.runAsync(
      () => _provider(entries: _entries({today: 2})),
    ))!;
    expect(provider.hasMeasuredPlanBaseline('p1'), isFalse);
    await _pump(tester, provider, const AchievementsScreen(), scroll: false);
    await tester.scrollUntilVisible(
      find.text('Imposta piano di riduzione'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Imposta piano di riduzione'));
    await tester.pumpAndSettle();
    expect(find.text('Di solito: 10 unità/giorno'), findsOneWidget);

    final baseline = find.byType(Slider).first;
    tester.widget<Slider>(baseline).onChanged!(20);
    await tester.pumpAndSettle();
    expect(find.text('Di solito: 20 unità/giorno'), findsOneWidget);
    expect(find.text('Obiettivo finale: 10,0 unità/giorno'), findsOneWidget);

    await tester.tap(find.text('Imposta piano'));
    await _settleAsync(tester);
    final plan = provider.reductionPlanForProduct('p1')!;
    expect(plan.startAverage, 20);
    expect(plan.targetPerDay, 10);

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  test('un piano nato senza giorni completi si può correggere', () async {
    ReductionPlan plan(DateTime start) => ReductionPlan(
          productId: 'p1',
          startAverage: 1,
          targetPerDay: 0.5,
          totalWeeks: 8,
          startDate: start,
        );
    final entries = _entries(_daily(DateTime(2026, 12, 1), today, 20));

    final firstDay = await _provider(
      entries: entries,
      plan: plan(DateTime(2026, 12, 1, 9)),
    );
    expect(firstDay.hasMeasuredPlanBaseline('p1'), isFalse);
    await firstDay.setReductionPlan(
      productId: 'p1',
      startAverage: 20,
      targetPerDay: 10,
      totalWeeks: 8,
    );
    final corrected = firstDay.reductionPlanForProduct('p1')!;
    expect(corrected.startAverage, 20);
    expect(corrected.startDate, DateTime(2026, 12, 1, 9));
    firstDay.dispose();

    final measured = await _provider(
      entries: entries,
      plan: plan(DateTime(2026, 12, 8, 9)),
    );
    expect(measured.hasMeasuredPlanBaseline('p1'), isTrue);
    measured.dispose();
  });

  // --- Da senza scorta a con scorta ---

  test('attivando la scorta la confezione parte piena', () async {
    final provider = await _provider(product: _product(tracksInventory: false));
    await provider.updateProductConfig(
      const PackConfig(
        name: 'Sigarette',
        totalCost: 6,
        pieces: 30,
        minutesLost: 11,
        dailyLimit: 0,
        tracksInventory: true,
      ),
      productId: 'p1',
    );
    expect(provider.packRemaining, 30);
    provider.dispose();
  });

  // --- Medie sui giorni tracciati ---

  test('la media di 30 giorni conta solo i giorni tracciati', () async {
    final provider = await _provider(
      entries: _entries(_daily(DateTime(2026, 12, 1), today, 10)),
    );
    expect(
      provider.averageDailyCountForRange(
        productId: 'p1',
        start: addDays(today, -29),
        end: today,
      ),
      10,
    );
    expect(
      provider.averageDailyCountForRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 31),
      ),
      10,
    );
    expect(
      provider.averageDailyCountForRange(
        productId: 'p1',
        start: DateTime(2026, 10, 1),
        end: DateTime(2026, 10, 31),
      ),
      0,
    );
    provider.dispose();
  });

  testWidgets('la media della settimana parte dalla prima registrazione', (
    tester,
  ) async {
    final provider = (await tester.runAsync(
      () => _provider(
        entries: _entries(_daily(DateTime(2026, 12, 9), today, 6)),
      ),
    ))!;
    await _pump(tester, provider, WeekBars(entries: provider.visibleEntries));
    expect(find.text('media 6,0/giorno'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  // --- Oggi non è un giorno intero ---

  test('al mattino un consumo fisso non risulta in calo', () async {
    final provider = await _provider(
      entries: _entries(
        _daily(DateTime(2026, 11, 1), DateTime(2026, 12, 9), 14),
      ),
    );
    expect(provider.weeklyTrend(productId: 'p1').deltaPercent, 0);
    provider.dispose();
  });

  test('il giorno migliore non è oggi, appena iniziato', () async {
    final provider = await _provider(
      entries: _entries({
        DateTime(2026, 12, 8): 5,
        DateTime(2026, 12, 9): 7,
        today: 1,
      }),
    );
    final best = provider.bestDayForEntries(provider.visibleEntries);
    expect(best?.key, DateTime(2026, 12, 8));
    expect(best?.value, 5);
    provider.dispose();
  });

  test('la proiezione del mese usa i giorni completi', () async {
    final provider = await _provider(
      entries: _entries({
        ..._daily(DateTime(2026, 12, 1), DateTime(2026, 12, 9), 10),
        today: 1,
      }),
    );
    expect(provider.projectedMonthlyUnits(productId: 'p1'), 310);
    expect(provider.projectedMonthlyCost(productId: 'p1'), closeTo(93, 1e-6));
    provider.dispose();
  });

  // --- Obiettivo del piano ---

  testWidgets('con un uso basso l\'obiettivo non supera la media', (
    tester,
  ) async {
    final provider = (await tester.runAsync(
      () => _provider(
        entries: _entries({
          DateTime(2026, 11, 20): 1,
          DateTime(2026, 11, 27): 2,
          DateTime(2026, 12, 5): 2,
        }),
      ),
    ))!;
    final average = provider.recentDailyAverage('p1');
    expect(average, closeTo(4 / 14, 1e-9));
    await _pump(tester, provider, const AchievementsScreen(), scroll: false);
    await tester.scrollUntilVisible(
      find.text('Imposta piano di riduzione'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Imposta piano di riduzione'));
    await tester.pumpAndSettle();
    final goal = tester.widget<Slider>(find.byType(Slider).first);
    expect(goal.max, average);
    expect(goal.divisions, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  test('un obiettivo sopra la media viene riportato alla media', () async {
    final provider = await _provider(
      entries: _entries(
        _daily(DateTime(2026, 12, 1), DateTime(2026, 12, 9), 3),
      ),
    );
    await provider.setReductionPlan(targetPerDay: 5, totalWeeks: 8);
    expect(provider.reductionPlanForProduct('p1')!.targetPerDay, 3);
    provider.dispose();
  });

  // --- Promemoria ---

  test('una data del telefono riportata indietro non zittisce i promemoria',
      () {
    final now = DateTime(2026, 12, 10, 8).millisecondsSinceEpoch;
    const minute = 60 * 1000;
    bool duplicate(int last) =>
        ProductNotificationService.isDuplicateReminder(now, last);
    expect(duplicate(0), isFalse);
    expect(duplicate(now - minute), isTrue);
    expect(duplicate(now - 3 * minute), isFalse);
    expect(duplicate(now + 30 * 24 * 60 * minute), isFalse);
  });

  // --- Settimana a cavallo di due mesi ---

  testWidgets('dentro un mese la settimana mostra solo i giorni del mese', (
    tester,
  ) async {
    final provider = (await tester.runAsync(
      () => _provider(
        entries: _entries(
          _daily(DateTime(2026, 9, 28), DateTime(2026, 10, 11), 10),
        ),
      ),
    ))!;
    await _pump(
      tester,
      provider,
      HistoryPeriodList(entries: provider.visibleEntries, provider: provider),
    );
    await tester.tap(find.text('Mesi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ottobre 2026'));
    await tester.pumpAndSettle();

    final week = find.text('1 – 4 ott');
    expect(week, findsOneWidget);
    await tester.tap(week);
    await tester.pumpAndSettle();
    expect(find.textContaining('10 unità'), findsNWidgets(4));

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  // --- Backup con un prodotto illeggibile ---

  test('le voci di un prodotto illeggibile non rovinano il backup', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'tracked_products_v1': jsonEncode([
        _product(),
        <String, dynamic>{'id': 'rotto', 'name': 7},
      ]),
      'active_product_id': 'p1',
      'smoke_entries': [
        ..._entries({today: 2}),
        ..._entries({today: 3}, productId: 'rotto'),
      ],
    });
    final provider = MyTrackingProvider();
    await provider.init();
    final data = provider.readBackupCsv(await provider.exportFullBackupCsv());
    expect(data.entries, hasLength(2));
    provider.dispose();
  });
}
