import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_tracking_app/models/achievement.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/utils/app_clock.dart';

final _now = DateTime(2026, 9, 25, 17);

String _entry(String id, DateTime t) => jsonEncode(<String, dynamic>{
      'id': id,
      'timestamp': t.toUtc().toIso8601String(),
      'costDeducted': 0.3,
      'minutesLost': 11,
      'productId': 'p1',
    });

Future<MyTrackingProvider> _provider(
  Map<String, DateTime> entries, {
  int packRemaining = 10,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'tracked_products_v1': jsonEncode([
      <String, dynamic>{
        'id': 'p1',
        'name': 'Sigarette',
        'totalCost': 6.0,
        'pieces': 20,
        'packRemaining': packRemaining,
      },
    ]),
    'active_product_id': 'p1',
    'smoke_entries': <String>[
      for (final e in entries.entries) _entry(e.key, e.value),
    ],
  });
  final provider = MyTrackingProvider();
  await provider.init();
  provider.setForeground(false);
  return provider;
}

Future<List<String>> _savedIds() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs
      .getStringList('smoke_entries')!
      .map((raw) => (jsonDecode(raw) as Map)['id'] as String)
      .toList();
}

void main() {
  setUp(() => appNow = () => _now);
  tearDown(() => appNow = DateTime.now);

  // --- Registrazione con orario ---

  test('una registrazione nel passato va nel suo giorno e al suo posto',
      () async {
    final provider = await _provider({
      'a': DateTime(2026, 9, 24, 9),
      'b': DateTime(2026, 9, 25, 10),
    });

    final entry = await provider.logEntry(at: DateTime(2026, 9, 24, 21, 30));

    expect(entry, isNotNull);
    expect(entry!.timestamp, DateTime(2026, 9, 24, 21, 30));
    expect(provider.dailyCount, 1);
    expect(provider.countOnDayForProduct('p1', DateTime(2026, 9, 24)), 2);
    expect(provider.activeProduct.packRemaining, 9);
    expect(provider.entries.map((e) => e.id), ['a', entry.id, 'b']);
    expect(await _savedIds(), ['a', entry.id, 'b']);
    provider.dispose();
  });

  test('senza orario la registrazione resta adesso', () async {
    final provider = await _provider({'a': DateTime(2026, 9, 25, 10)});

    final entry = await provider.logEntry();

    expect(entry!.timestamp, _now);
    expect(provider.entries.last.id, entry.id);
    provider.dispose();
  });

  test("l'annulla di una voce retrodatata restituisce la scorta", () async {
    final provider = await _provider({
      'a': DateTime(2026, 9, 24, 9),
      'b': DateTime(2026, 9, 24, 12),
      'c': DateTime(2026, 9, 24, 15),
      'd': DateTime(2026, 9, 25, 10),
    }, packRemaining: 19);

    final entry = await provider.logEntry(at: DateTime(2026, 9, 24, 8));
    expect(provider.activeProduct.packRemaining, 18);

    final undone = await provider.deleteEntry(entry!.id, undo: true);

    expect(undone!.stockReturned, isTrue);
    expect(provider.activeProduct.packRemaining, 19);
    expect(provider.entries, hasLength(4));
    provider.dispose();
  });

  test('un orario futuro viene rifiutato', () async {
    final provider = await _provider({'a': DateTime(2026, 9, 25, 10)});

    final entry = await provider.logEntry(at: DateTime(2026, 9, 25, 17, 1));

    expect(entry, isNull);
    expect(provider.entries, hasLength(1));
    expect(provider.activeProduct.packRemaining, 10);
    provider.dispose();
  });

  // --- Modifica dell'orario ---

  test("cambiare l'orario sposta la voce senza toccare la scorta", () async {
    final provider = await _provider({
      'a': DateTime(2026, 9, 23, 9),
      'b': DateTime(2026, 9, 24, 9),
      'c': DateTime(2026, 9, 25, 10),
    });

    final ok = await provider.updateEntryTime('c', DateTime(2026, 9, 23, 8));

    expect(ok, isTrue);
    expect(provider.dailyCount, 0);
    expect(provider.countOnDayForProduct('p1', DateTime(2026, 9, 23)), 2);
    expect(provider.activeProduct.packRemaining, 10);
    expect(provider.entries.map((e) => e.id), ['c', 'a', 'b']);
    expect(provider.entries.first.costDeducted, 0.3);
    expect(provider.entries.first.minutesLost, 11);
    expect(await _savedIds(), ['c', 'a', 'b']);
    provider.dispose();
  });

  test('un orario futuro o una voce sconosciuta non cambiano nulla', () async {
    final provider = await _provider({'a': DateTime(2026, 9, 25, 10)});

    expect(
      await provider.updateEntryTime('a', DateTime(2026, 9, 25, 18)),
      isFalse,
    );
    expect(
      await provider.updateEntryTime('zzz', DateTime(2026, 9, 24, 18)),
      isFalse,
    );
    expect(provider.entries.single.timestamp, DateTime(2026, 9, 25, 10));
    provider.dispose();
  });

  test('spostare una voce sblocca i badge che ora risultano raggiunti',
      () async {
    final provider = await _provider({
      'a': DateTime(2026, 9, 23, 9),
      'b': DateTime(2026, 9, 25, 9),
      'c': DateTime(2026, 9, 25, 10),
    });
    bool streak3() => provider.allAchievements
        .firstWhere((a) => a.id == AchievementId.streak3)
        .isUnlocked;
    expect(streak3(), isFalse);

    await provider.updateEntryTime('c', DateTime(2026, 9, 24, 22));

    expect(streak3(), isTrue);
    provider.dispose();
  });
}
