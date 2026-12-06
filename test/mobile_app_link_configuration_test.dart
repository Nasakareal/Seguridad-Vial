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

  test('iOS arranca sin el esquema que causó la regresión', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(infoPlist, isNot(contains('<key>CFBundleURLTypes</key>')));
    expect(infoPlist, isNot(contains('<key>FlutterDeepLinkingEnabled</key>')));
  });
}
