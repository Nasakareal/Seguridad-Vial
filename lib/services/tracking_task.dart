import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import 'auth_service.dart';
import 'delegacion_distance_service.dart';
import 'location_service.dart';
import 'location_flag_service.dart';
import 'tracking_guard_constants.dart';
import 'tracking_guard_notification_service.dart';
import 'suspicious_place_local_tracker.dart';
import 'response_route_recorder.dart';

class TrackingTaskHandler extends TaskHandler {
  TrackingTaskHandler(this.apiBase);

  final String apiBase;
  static const String panicButtonId = 'panic_symbolic';
  static const String panicPressedAtKey = 'panic_symbolic_pressed_at';

  bool _sending = false;
  DateTime? _lastSentAt;
  bool? _enabledByCommander;
  DateTime? _enabledByCommanderCheckedAt;

  static const Duration kMinInterval = Duration(seconds: 32);
  static const Duration kStillInterval = Duration(minutes: 3);
  static const Duration kSlowInterval = Duration(seconds: 90);
  static const Duration kMoveInterval = Duration(seconds: 40);

  static const Duration kExtendedMinInterval = Duration(minutes: 7);
  static const Duration kExtendedStillInterval = Duration(minutes: 10);
  static const Duration kExtendedSlowInterval = Duration(minutes: 9);
  static const Duration kHourlyInterval = Duration(hours: 1);

  static Duration normalIntervalForSpeed(double speedMps) {
    if (!speedMps.isFinite || speedMps < 0) return kSlowInterval;
    if (speedMps <= 0.5) return kStillInterval;
    if (speedMps <= 2.0) return kSlowInterval;
    return kMoveInterval;
  }

  Duration _intervalForSpeed(double speedMps, {required String profile}) {
    if (profile == AuthService.locationTrackingIntervalHourly ||
        profile == AuthService.locationTrackingIntervalVialidadesUrbanas) {
      return kHourlyInterval;
    }

    final extended = profile == AuthService.locationTrackingIntervalExtended;
    if (extended) {
      if (!speedMps.isFinite || speedMps < 0) return kExtendedSlowInterval;
      if (speedMps <= 0.5) return kExtendedStillInterval;
      if (speedMps <= 2.0) return kExtendedSlowInterval;
      return kExtendedMinInterval;
    }

    return normalIntervalForSpeed(speedMps);
  }

  Duration _minIntervalForProfile(String profile) {
    if (profile == AuthService.locationTrackingIntervalHourly) {
      return kHourlyInterval;
    }

    if (profile == AuthService.locationTrackingIntervalExtended) {
      return kExtendedMinInterval;
    }

    if (profile == AuthService.locationTrackingIntervalVialidadesUrbanas) {
      return kHourlyInterval;
    }

    return kMinInterval;
  }

  bool _shouldSendNow(Duration wanted, {required String profile}) {
    final last = _lastSentAt;
    if (last == null) return true;

    final elapsed = DateTime.now().difference(last);
    final minInterval = _minIntervalForProfile(profile);
    if (elapsed < minInterval) return false;
    if (elapsed < wanted) return false;

    return true;
  }

  Future<bool> _canShareLocationNow() async {
    final checkedAt = _enabledByCommanderCheckedAt;
    if (checkedAt != null &&
        DateTime.now().difference(checkedAt) < const Duration(seconds: 45) &&
        _enabledByCommander != null) {
      return _enabledByCommander!;
    }

    try {
      final enabled = await LocationFlagService.isEnabledForMe();
      _enabledByCommander = enabled;
      _enabledByCommanderCheckedAt = DateTime.now();
      return enabled;
    } catch (_) {
      return _enabledByCommander ?? false;
    }
  }

  Future<void> _sendLocationOnce() async {
    if (_sending) return;
    _sending = true;

    try {
      final canShareLocation = await AuthService.canShareLocationTracking();
      if (!canShareLocation) return;

      final token = await AuthService.getToken();
      if (token == null || token.isEmpty) return;

      final canShare = await _canShareLocationNow();
      if (!canShare) return;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        ),
      );

      if (pos.accuracy.isNaN || !pos.accuracy.isFinite || pos.accuracy > 150) {
        return;
      }

      final age = DateTime.now().difference(pos.timestamp);
      if (age.inMinutes >= 2) return;

      await ResponseRouteRecorder.record(pos, apiBase: apiBase);

      await DelegacionDistanceService.recordLocalMileagePoint(
        lat: pos.latitude,
        lng: pos.longitude,
        accuracyMeters: pos.accuracy,
        capturedAt: pos.timestamp,
      );

      await SuspiciousPlaceLocalTracker.processPosition(
        lat: pos.latitude,
        lng: pos.longitude,
        accuracyMeters: pos.accuracy,
        capturedAt: pos.timestamp,
        apiBase: apiBase,
      );

      final intervalProfile =
          await AuthService.getLocationTrackingIntervalProfile();

      final wantedInterval = _intervalForSpeed(
        pos.speed,
        profile: intervalProfile,
      );
      if (!_shouldSendNow(wantedInterval, profile: intervalProfile)) return;

      final sent = await LocationService(
        apiBase: apiBase,
      ).sendOnce(positionOverride: pos, checkRemoteFlag: false);

      if (sent) {
        _lastSentAt = DateTime.now();
      }
    } catch (_) {
    } finally {
      _sending = false;
    }
  }

  Future<void> _refreshGuardPresence() async {
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: trackingGuardNotificationTitle,
        notificationText: trackingGuardNotificationText,
      );
    } catch (_) {}

    try {
      await TrackingGuardNotificationService.show();
    } catch (_) {}
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    unawaited(ResponseRouteRecorder.flushPending(apiBase: apiBase));
    unawaited(_refreshGuardPresence());
    unawaited(_sendLocationOnce());
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_refreshGuardPresence());
    unawaited(_sendLocationOnce());
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await TrackingGuardNotificationService.cancel();
  }

  @override
  void onNotificationButtonPressed(String id) {
    if (id != panicButtonId) return;

    FlutterForegroundTask.saveData(
      key: panicPressedAtKey,
      value: DateTime.now().toIso8601String(),
    );
    FlutterForegroundTask.launchApp('/');
  }

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp('/');
  }
}

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(
    TrackingTaskHandler(AuthService.baseUrl),
  );
}
