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

  test('iOS no expone el enlace forzado y siempre arranca por AuthGate', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    final appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();

    expect(infoPlist, isNot(contains('<key>CFBundleURLTypes</key>')));
    expect(infoPlist, isNot(contains('<string>seguridadvial</string>')));
    expect(infoPlist, contains('<key>FlutterDeepLinkingEnabled</key>'));
    expect(infoPlist, contains('<false/>'));
    expect(appDelegate, isNot(contains('appLaunchScheme')));
    expect(appDelegate, isNot(contains('open url: URL')));
    expect(appDelegate, isNot(contains('registerForRemoteNotifications')));
    expect(appDelegate, isNot(contains('UNUserNotificationCenter')));
  });

  test('iOS usa arranque seguro sin Firebase ni notificaciones nativas', () {
    final bootstrap = File('lib/bootstrap/bootstrap.dart').readAsStringSync();
    final platformSupport = File(
      'lib/core/platform_support.dart',
    ).readAsStringSync();

    expect(
      bootstrap,
      contains('final enableNativeMessaging = !Platform.isIOS'),
    );
    expect(
      bootstrap,
      contains('if (enableNativeMessaging && supportsPushMessaging)'),
    );
    expect(
      bootstrap,
      contains('if (enableNativeMessaging && supportsLocalNotifications)'),
    );
    expect(
      platformSupport,
      contains('return Platform.isAndroid || Platform.isMacOS;'),
    );
  });

  test('iOS declara soporte real para iPhone y iPad', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    final xcodeProject = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();

    expect(infoPlist, contains('<integer>1</integer>'));
    expect(infoPlist, contains('<integer>2</integer>'));
    expect(
      infoPlist,
      contains('<key>UISupportedInterfaceOrientations~ipad</key>'),
    );
    expect(xcodeProject, contains('TARGETED_DEVICE_FAMILY = "1,2";'));
  });
}
