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

  test('iOS no conserva ninguna configuración del enlace forzado', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    final appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();

    expect(infoPlist, isNot(contains('<key>CFBundleURLTypes</key>')));
    expect(infoPlist, isNot(contains('<string>seguridadvial</string>')));
    expect(infoPlist, isNot(contains('<key>FlutterDeepLinkingEnabled</key>')));
    expect(appDelegate, isNot(contains('appLaunchScheme')));
    expect(appDelegate, isNot(contains('open url: URL')));
  });
}
