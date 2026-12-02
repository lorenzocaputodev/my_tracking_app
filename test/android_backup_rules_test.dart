import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';
const _rules = 'android/app/src/main/res/xml/data_extraction_rules.xml';

String _section(String xml, String name) {
  final match = RegExp('<$name>(.*?)</$name>', dotAll: true).firstMatch(xml);
  expect(match, isNotNull, reason: 'sezione <$name> mancante');
  return match!.group(1)!;
}

void main() {
  test('il backup su cloud resta spento e le regole sono collegate', () {
    final manifest = File(_manifest).readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  test('il cloud esclude tutto, il trasferimento diretto solo i dati', () {
    final rules = File(_rules).readAsStringSync();

    final cloud = _section(rules, 'cloud-backup');
    expect(cloud, isNot(contains('<include')));
    for (final domain in ['root', 'file', 'database', 'sharedpref']) {
      expect(cloud, contains('<exclude domain="$domain" path="." />'));
    }

    final transfer = _section(rules, 'device-transfer');
    final includes = RegExp('<include[^>]*>').allMatches(transfer).toList();
    expect(includes, hasLength(1));
    expect(
      includes.single.group(0),
      '<include domain="sharedpref" path="FlutterSharedPreferences.xml" />',
    );
  });
}
