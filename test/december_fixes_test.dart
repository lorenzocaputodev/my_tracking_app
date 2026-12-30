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

Future<void> _pump(
  WidgetTester tester,
  MyTrackingProvider provider,
  Widget child,
) async {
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
        home: Scaffold(body: SingleChildScrollView(child: child)),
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
}
