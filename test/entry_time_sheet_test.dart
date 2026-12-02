import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/l10n/app_localizations.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/screens/history_screen.dart';
import 'package:my_tracking_app/screens/home_screen.dart';
import 'package:my_tracking_app/theme/app_theme.dart';
import 'package:my_tracking_app/utils/app_clock.dart';
import 'package:my_tracking_app/widgets/entry_time_sheet.dart';

final _now = DateTime(2026, 9, 25, 17);

Map<String, Object> _prefs(List<DateTime> entries) => <String, Object>{
      'tracked_products_v1': jsonEncode([
        <String, dynamic>{
          'id': 'p1',
          'name': 'Sigarette',
          'totalCost': 6.0,
          'pieces': 20,
          'packRemaining': 13,
        },
      ]),
      'active_product_id': 'p1',
      'smoke_entries': <String>[
        for (var i = 0; i < entries.length; i++)
          jsonEncode(<String, dynamic>{
            'id': 'e$i',
            'timestamp': entries[i].toUtc().toIso8601String(),
            'costDeducted': 0.3,
            'minutesLost': 11,
            'productId': 'p1',
          }),
      ],
    };

Future<MyTrackingProvider> _pump(
  WidgetTester tester,
  Widget screen,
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return provider;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _typeTime(WidgetTester tester, String hour, String minute) async {
  await tester.tap(find.text('Ora'));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), hour);
  await tester.enterText(find.byType(TextField).at(1), minute);
  await tester.pump();
  await tester.tap(find.text('Conferma'));
  await tester.pumpAndSettle();
}

Finder entryRow(String time) => find.descendant(
      of: find.byType(Dismissible),
      matching: find.text(time),
    );

Future<void> _dispose(WidgetTester tester, MyTrackingProvider provider) async {
  await tester.pumpWidget(const SizedBox.shrink());
  provider.dispose();
}

void main() {
  setUpAll(() async {
    appNow = () => _now;
    await initializeDateFormatting('it');
  });
  tearDownAll(() => appNow = DateTime.now);

  // --- Home ---

  testWidgets('tenendo premuto HO USATO si registra ieri sera', (
    tester,
  ) async {
    final provider = await _pump(
      tester,
      const HomeScreen(),
      _prefs([DateTime(2026, 9, 25, 10)]),
    );

    await tester.longPress(find.text('HO USATO'));
    await tester.pumpAndSettle();
    expect(find.text('REGISTRA CON ORARIO'), findsOneWidget);
    expect(provider.entries, hasLength(1));

    await tester.tap(find.text('Ieri'));
    await tester.pumpAndSettle();
    await _typeTime(tester, '21', '30');
    expect(find.text('21:30'), findsOneWidget);

    await tester.tap(find.text('Registra'));
    await tester.pumpAndSettle();
    await _settle(tester);

    expect(provider.entries, hasLength(2));
    expect(provider.entries.first.timestamp, DateTime(2026, 9, 24, 21, 30));
    expect(provider.dailyCount, 1);
    expect(provider.activeProduct.packRemaining, 12);
    expect(find.text('Registrato ieri alle 21:30'), findsOneWidget);

    await _dispose(tester, provider);
  });

  testWidgets('un orario futuro blocca la registrazione', (tester) async {
    final provider = await _pump(tester, const HomeScreen(), _prefs([]));

    await tester.longPress(find.text('HO USATO'));
    await tester.pumpAndSettle();
    await _typeTime(tester, '23', '00');

    expect(find.text('Non puoi scegliere un orario futuro.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Registra'),
    );
    expect(button.onPressed, isNull);

    await tester.tap(find.text('Ieri'));
    await tester.pumpAndSettle();
    expect(find.text('Non puoi scegliere un orario futuro.'), findsNothing);
    expect(provider.entries, isEmpty);

    await _dispose(tester, provider);
  });

  testWidgets('una voce con data futura apre comunque il calendario', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('it'),
        theme: AppTheme.of(Brightness.dark),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showEntryTimeSheet(
                context,
                initial: DateTime(2026, 9, 26, 10),
                editing: true,
              ),
              child: const Text('apri'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('apri'));
    await tester.pumpAndSettle();
    expect(find.text('Non puoi scegliere un orario futuro.'), findsOneWidget);

    await tester.tap(find.text('26 set'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  // --- Cronologia ---

  testWidgets("toccando una registrazione se ne cambia l'orario", (
    tester,
  ) async {
    final provider = await _pump(
      tester,
      const HistoryScreen(),
      _prefs([DateTime(2026, 9, 25, 10)]),
    );

    await tester.scrollUntilVisible(find.text('Giorni'), 300);
    await tester.tap(find.text('Giorni'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('1 unità · '));
    await tester.pumpAndSettle();
    await tester.ensureVisible(entryRow('10:00'));
    await tester.pumpAndSettle();
    await tester.tap(entryRow('10:00'));
    await tester.pumpAndSettle();
    expect(find.text('MODIFICA ORARIO'), findsOneWidget);

    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(provider.entries.single.timestamp, DateTime(2026, 9, 25, 10));
    expect(find.textContaining('Orario aggiornato'), findsNothing);

    await tester.ensureVisible(entryRow('10:00'));
    await tester.pumpAndSettle();
    await tester.tap(entryRow('10:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ieri'));
    await tester.pumpAndSettle();
    await _typeTime(tester, '22', '15');
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    await _settle(tester);

    expect(provider.entries.single.timestamp, DateTime(2026, 9, 24, 22, 15));
    expect(provider.activeProduct.packRemaining, 13);
    expect(find.text('Orario aggiornato: ieri alle 22:15'), findsOneWidget);

    await _dispose(tester, provider);
  });
}
