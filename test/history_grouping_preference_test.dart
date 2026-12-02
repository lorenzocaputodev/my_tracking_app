import 'package:flutter_test/flutter_test.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/utils/history_grouping.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('senza una scelta salvata la cronologia parte dalle settimane',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final provider = MyTrackingProvider();
    await provider.init();

    expect(provider.historyGrouping, HistoryGrouping.weeks);

    provider.dispose();
  });

  test('il raggruppamento scelto resta alla riapertura', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = MyTrackingProvider();
    await first.init();
    await first.setHistoryGrouping(HistoryGrouping.days);
    first.dispose();

    final reopened = MyTrackingProvider();
    await reopened.init();
    expect(reopened.historyGrouping, HistoryGrouping.days);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('history_grouping'), 'days');

    reopened.dispose();
  });

  test('un valore sconosciuto torna alle settimane', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'history_grouping': 'anni',
    });
    final provider = MyTrackingProvider();
    await provider.init();

    expect(provider.historyGrouping, HistoryGrouping.weeks);

    provider.dispose();
  });
}
