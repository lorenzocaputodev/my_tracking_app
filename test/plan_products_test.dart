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
import 'package:my_tracking_app/widgets/pill_selector.dart';

final _now = DateTime(2026, 9, 25, 17);

Map<String, dynamic> _product(String id, String name) => <String, dynamic>{
      'id': id,
      'name': name,
      'totalCost': 6.0,
      'pieces': 20,
      'packRemaining': 20,
    };

String _plan(String id, double startAverage) => jsonEncode(
      ReductionPlan(
        productId: id,
        startAverage: startAverage,
        targetPerDay: 2,
        totalWeeks: 8,
        startDate: DateTime(2026, 9, 20),
      ).toJson(),
    );

Future<MyTrackingProvider> _pump(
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

void main() {
  setUpAll(() async {
    appNow = () => _now;
    await initializeDateFormatting('it');
  });
  tearDownAll(() => appNow = DateTime.now);

  testWidgets('con più prodotti si sceglie di quale vedere il piano', (
    tester,
  ) async {
    final provider = await _pump(tester, <String, Object>{
      'tracked_products_v1': jsonEncode([
        _product('p1', 'Sigarette'),
        _product('p2', 'Svapo'),
        _product('p3', 'Sigaro'),
      ]),
      'active_product_id': 'p2',
      'reduction_plans_v2': '{"p1": ${_plan('p1', 12)}, '
          '"p2": ${_plan('p2', 7)}}',
    });

    expect(find.byType(PillSelector<String>), findsOneWidget);
    expect(find.text('Prodotto: Svapo'), findsOneWidget);
    expect(find.text('7,0'), findsNWidgets(2));

    await tester.tap(find.text('Sigarette'));
    await tester.pumpAndSettle();
    expect(find.text('Prodotto: Sigarette'), findsOneWidget);
    expect(find.text('12,0'), findsNWidgets(2));

    await tester.tap(find.text('Sigaro'));
    await tester.pumpAndSettle();
    expect(find.text('Imposta piano di riduzione'), findsOneWidget);
    expect(find.textContaining('Prodotto:'), findsNothing);
    expect(provider.activeProduct.id, 'p2');

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  testWidgets('con un solo prodotto il selettore non compare', (
    tester,
  ) async {
    final provider = await _pump(tester, <String, Object>{
      'tracked_products_v1': jsonEncode([_product('p1', 'Sigarette')]),
      'active_product_id': 'p1',
      'reduction_plans_v2': '{"p1": ${_plan('p1', 12)}}',
    });

    expect(find.byType(PillSelector<String>), findsNothing);
    expect(find.text('Prodotto: Sigarette'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });
}
