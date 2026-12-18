import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

class FcmRegistrationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static Stream<String> get onRegistered => _messaging.onRegistered;

  static Future<String?> obtain({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final completer = Completer<String?>();

    final subscription = onRegistered.listen(
      (fid) {
        if (fid.trim().isNotEmpty && !completer.isCompleted) {
          completer.complete(fid);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
    );

    try {
      return await (() async {
        await _messaging.register();
        return await completer.future;
      })().timeout(timeout);
    } catch (_) {
      return null;
    } finally {
      if (!completer.isCompleted) {
        completer.complete(null);
      }

      await subscription.cancel();
    }
  }

  static Future<void> unregister() async {
    await _messaging.setAutoInitEnabled(false);
    await _messaging.unregister();
  }
}
