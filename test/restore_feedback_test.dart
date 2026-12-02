import 'package:flutter_test/flutter_test.dart';
import 'package:my_tracking_app/l10n/l10n.dart';
import 'package:my_tracking_app/providers/my_tracking_provider.dart';
import 'package:my_tracking_app/widgets/backup_import.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('il messaggio di ripristino usa la lingua del backup', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      appLanguagePreferenceKey: 'english',
    });
    final source = MyTrackingProvider();
    await source.init();
    final csv = await source.exportFullBackupCsv();
    source.dispose();

    SharedPreferences.setMockInitialValues(<String, Object>{
      appLanguagePreferenceKey: 'italian',
    });
    final provider = MyTrackingProvider();
    await provider.init();
    expect(provider.languagePreference, AppLanguagePreference.italian);

    final outcome = await provider.restoreBackup(provider.readBackupCsv(csv));

    expect(provider.languagePreference, AppLanguagePreference.english);
    expect(
      restoreFeedback(provider.languagePreference, outcome,
          remindersOff: false),
      startsWith('Restore complete: '),
    );
    expect(
      restoreFeedback(provider.languagePreference, outcome, remindersOff: true),
      contains('Reminders turned off'),
    );

    provider.dispose();
  });

  test('in italiano il messaggio resta in italiano', () {
    const outcome = BackupImportOutcome(
      products: 2,
      entries: 380,
      unlockedAchievements: 0,
      reductionPlans: 1,
    );
    expect(
      restoreFeedback(AppLanguagePreference.italian, outcome,
          remindersOff: false),
      'Ripristino completato: 380 registrazioni e 2 prodotti.',
    );
  });
}
