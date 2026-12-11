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
    expect(infoPlist, isNot(contains('<key>FlutterDeepLinkingEnabled</key>')));
    expect(appDelegate, isNot(contains('appLaunchScheme')));
    expect(appDelegate, isNot(contains('open url: URL')));
    expect(appDelegate, isNot(contains('registerForRemoteNotifications')));
    expect(
      appDelegate,
      contains('UNUserNotificationCenter.current().delegate'),
    );
    expect(
      appDelegate.indexOf('UNUserNotificationCenter.current().delegate'),
      lessThan(appDelegate.indexOf('GeneratedPluginRegistrant.register')),
    );
  });

  test('iOS muestra la app antes de inicializar Firebase y APNs', () {
    final bootstrap = File('lib/bootstrap/bootstrap.dart').readAsStringSync();
    final platformSupport = File(
      'lib/core/platform_support.dart',
    ).readAsStringSync();

    expect(bootstrap, contains('final deferNativeMessaging = Platform.isIOS'));
    expect(bootstrap, contains('addPostFrameCallback'));
    expect(bootstrap, contains('_initializeIosMessagingAfterLaunch'));
    expect(
      platformSupport,
      contains(
        'return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;',
      ),
    );
  });

  test('navegación no toca Firebase hasta que mensajería esté lista', () {
    final nav = File('lib/app/nav.dart').readAsStringSync();

    final readinessGuard = nav.indexOf('!nativeMessagingReady.value');
    final firebaseAccess = nav.indexOf('FirebaseMessaging.instance');
    final communicationAccess = nav.indexOf(
      'ComunicacionNotificationService.instance',
    );

    expect(nav, contains('nativeMessagingReady.addListener'));
    expect(readinessGuard, greaterThanOrEqualTo(0));
    expect(firebaseAccess, greaterThan(readinessGuard));
    expect(communicationAccess, greaterThan(readinessGuard));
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

  test('iOS adopta UIScene y registra plugins en el motor implícito', () {
    final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    final appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();

    expect(infoPlist, contains('<key>UIApplicationSceneManifest</key>'));
    expect(infoPlist, contains('<key>UISceneConfigurations</key>'));
    expect(infoPlist, contains('<string>FlutterSceneDelegate</string>'));
    expect(infoPlist, contains('<string>Main</string>'));
    expect(
      appDelegate,
      contains('FlutterAppDelegate, FlutterImplicitEngineDelegate'),
    );
    expect(appDelegate, contains('didInitializeImplicitFlutterEngine'));
    expect(
      appDelegate,
      contains(
        'GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)',
      ),
    );
    expect(
      appDelegate,
      isNot(contains('GeneratedPluginRegistrant.register(with: self)')),
    );
  });
}
