import 'package:flutter/widgets.dart';
import 'native_messaging_state.dart';
import '../services/push_service.dart';
import '../services/offline_sync_service.dart';
import '../services/tracking_service.dart';
import '../services/auth_service.dart';

class AppLifecycleObserver with WidgetsBindingObserver {
  static bool _installed = false;

  static void ensureInstalled() {
    if (_installed) return;
    _installed = true;
    WidgetsBinding.instance.addObserver(AppLifecycleObserver());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        AuthService.refreshSessionContext();
      } catch (_) {}
      if (nativeMessagingReady.value) {
        try {
          PushService.registerDeviceToken(reason: 'app_resumed');
        } catch (_) {}
      }
      try {
        OfflineSyncService.flushPending();
      } catch (_) {}
      try {
        TrackingService.ensureAndroidPersistentGuard();
      } catch (_) {}
    }
  }
}
