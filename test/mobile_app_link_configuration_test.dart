import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android acepta seguridadvial://open como enlace navegable', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(manifest, contains('android.intent.action.VIEW'));
    expect(manifest, contains('android.intent.category.BROWSABLE'));
    expect(manifest, contains('android:scheme="seguridadvial"'));
    expect(manifest, contains('android:host="open"'));
    expect(manifest, contains('flutter_deeplinking_enabled'));
  });

  test('iOS registra seguridadvial y conserva el arranque por AuthGate', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(infoPlist, contains('<key>CFBundleURLTypes</key>'));
    expect(infoPlist, contains('<string>seguridadvial</string>'));
    expect(infoPlist, contains('<key>FlutterDeepLinkingEnabled</key>'));
    expect(infoPlist, contains('<false/>'));
  });
}
