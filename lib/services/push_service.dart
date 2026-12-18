import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'fcm_registration_service.dart';

class PushService {
  static bool _refreshListenerInstalled = false;
  static bool _registering = false;
  static bool _suspended = false;

  static int _registrationVersion = 0;

  static DateTime? _lastSuccessAt;
  static DateTime? _lastAttemptAt;
  static String? _lastSubmittedToken;
  static String? _lastSubmittedOwnerKey;

  static bool get isSupportedPlatform {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  static Future<void> ensurePermissions() async {
    if (!isSupportedPlatform || _suspended) return;

    try {
      final logged = await AuthService.isLoggedIn();

      if (!logged) return;

      if (await AuthService.shouldSuppressPushNotifications()) {
        await _unregisterFidSafely();
        return;
      }

      if (await AuthService.isVialidadesUrbanasNoWazeRole()) {
        return;
      }

      if (_suspended) return;

      final messaging = FirebaseMessaging.instance;

      await messaging.setAutoInitEnabled(true);

      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}
  }

  static void listenTokenRefresh() {
    if (!isSupportedPlatform) return;
    if (_refreshListenerInstalled) return;

    _refreshListenerInstalled = true;

    FcmRegistrationService.onRegistered.listen((fid) async {
      await registerDeviceToken(reason: 'token_refresh', installationId: fid);
    }, onError: (Object error) {});
  }

  static Future<void> registerDeviceToken({
    String reason = 'manual',
    String? installationId,
  }) async {
    if (!isSupportedPlatform) return;

    if (reason == 'login') {
      _suspended = false;
    }

    if (_suspended || _registering) return;

    final last = _lastSuccessAt;

    if (last != null && reason != 'login' && installationId == null) {
      final diff = DateTime.now().difference(last);

      if (diff.inSeconds < 20) return;
    }

    _registering = true;

    final registrationVersion = _registrationVersion;

    try {
      final logged = await AuthService.isLoggedIn();

      if (!logged) return;

      if (await AuthService.shouldSuppressPushNotifications()) {
        await _unregisterFidSafely();
        return;
      }

      if (await AuthService.isVialidadesUrbanasNoWazeRole()) {
        return;
      }

      final apiToken = await AuthService.getToken();

      if (apiToken == null || apiToken.isEmpty) return;

      final ownerKey = await AuthService.getSessionOwnerKey();

      await ensurePermissions();

      if (_suspended || registrationVersion != _registrationVersion) {
        return;
      }

      final maxWait = !kIsWeb && (Platform.isIOS || Platform.isMacOS)
          ? const Duration(seconds: 15)
          : const Duration(seconds: 6);

      final fid = installationId ?? await _getFidSafely(maxWait: maxWait);

      if (fid == null || fid.isEmpty) return;

      final lastAttempt = _lastAttemptAt;

      if (lastAttempt != null &&
          _lastSubmittedToken == fid &&
          _lastSubmittedOwnerKey == ownerKey &&
          DateTime.now().difference(lastAttempt).inMinutes < 10) {
        return;
      }

      final currentToken = await AuthService.getToken();
      final currentOwner = await AuthService.getSessionOwnerKey();

      if (currentToken != apiToken ||
          currentOwner != ownerKey ||
          _suspended ||
          registrationVersion != _registrationVersion) {
        return;
      }

      _lastAttemptAt = DateTime.now();
      _lastSubmittedToken = fid;
      _lastSubmittedOwnerKey = ownerKey;

      final uri = Uri.parse('${AuthService.baseUrl}/device-tokens');

      final mobileSession = await AuthService.mobileSessionPayload();

      if (_suspended || registrationVersion != _registrationVersion) {
        return;
      }

      final resp = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $apiToken',
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              ...mobileSession,
              'token': fid,
              'target_type': 'fid',
              'platform': _platform(),
              'reason': reason,
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (_suspended || registrationVersion != _registrationVersion) {
        return;
      }

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        _lastSuccessAt = DateTime.now();
      }
    } catch (_) {
    } finally {
      _registering = false;
    }
  }

  static Future<void> unregisterDeviceToken() async {
    _suspended = true;
    _registrationVersion++;

    await _unregisterFidSafely();
  }

  static String _platform() {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }

  static Future<void> _unregisterFidSafely() async {
    if (!isSupportedPlatform) return;

    try {
      await FirebaseMessaging.instance.setAutoInitEnabled(false);
    } catch (_) {}

    try {
      await FirebaseMessaging.instance.unregister();
    } catch (_) {}

    _lastSuccessAt = null;
    _lastAttemptAt = null;
    _lastSubmittedToken = null;
    _lastSubmittedOwnerKey = null;
  }

  static Future<String?> _getFidSafely({required Duration maxWait}) async {
    if (!isSupportedPlatform) return null;

    final messaging = FirebaseMessaging.instance;
    final start = DateTime.now();
    int i = 0;

    while (DateTime.now().difference(start) < maxWait) {
      if (_suspended) return null;

      i++;

      try {
        if (!kIsWeb && (Platform.isIOS || Platform.isMacOS)) {
          try {
            final apns = await messaging.getAPNSToken();

            if (apns == null || apns.isEmpty) {
              await Future.delayed(Duration(milliseconds: 200 * i));

              continue;
            }
          } catch (_) {}
        }

        final remaining = maxWait - DateTime.now().difference(start);

        if (remaining <= Duration.zero) return null;

        final fid = await FcmRegistrationService.obtain(timeout: remaining);

        if (fid != null && fid.isNotEmpty) return fid;
      } catch (e) {
        final s = e.toString();

        if (s.contains('apns-token-not-set') ||
            s.contains('APNS token has not been received')) {
          await Future.delayed(Duration(milliseconds: 200 * i));

          continue;
        }

        return null;
      }

      await Future.delayed(Duration(milliseconds: 200 * i));
    }

    return null;
  }
}
