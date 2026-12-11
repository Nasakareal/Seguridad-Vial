import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/globals.dart';
import '../core/safe_payload.dart';
import '../services/comunicacion_notification_service.dart';
import '../services/waze_notification_service.dart';
import 'push_handlers.dart';

const AndroidNotificationChannel svAlertasChannel = AndroidNotificationChannel(
  'SV_ALERTAS',
  'Alertas de Hechos',
  description: 'Notificaciones de 48h / 72h y recordatorios',
  importance: Importance.high,
  playSound: true,
  enableVibration: true,
);

const AndroidNotificationChannel svGuardiaChannel = AndroidNotificationChannel(
  'SV_GUARDIA',
  'Guardia en segundo plano',
  description: 'Mantiene visible la guardia activa y el botón de pánico',
  importance: Importance.low,
  playSound: false,
  enableVibration: false,
);

Future<void> initLocalNotifications() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
    return;
  }

  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

  const iosInit = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );

  const initSettings = InitializationSettings(
    android: androidInit,
    iOS: iosInit,
  );

  await localNotifications.initialize(
    settings: initSettings,
    onDidReceiveNotificationResponse: (NotificationResponse resp) {
      final data = safeDecodePayload(resp.payload);
      if (_esPayloadComunicacion(data)) {
        ComunicacionNotificationService.instance.procesarPayloadAbierto(
          resp.payload,
        );
        return;
      }
      if (data.isNotEmpty) handlePushTap(data);
    },
  );

  final launchDetails = await localNotifications
      .getNotificationAppLaunchDetails();
  final launchData = safeDecodePayload(
    launchDetails?.notificationResponse?.payload,
  );
  if (launchDetails?.didNotificationLaunchApp == true &&
      launchData.isNotEmpty) {
    if (_esPayloadComunicacion(launchData)) {
      ComunicacionNotificationService.instance.procesarPayloadAbierto(
        launchDetails?.notificationResponse?.payload,
      );
    } else {
      queuePushTap(launchData);
    }
  }

  final androidPlugin = localNotifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  if (androidPlugin != null) {
    await androidPlugin.createNotificationChannel(svAlertasChannel);
    await androidPlugin.createNotificationChannel(svGuardiaChannel);
    await androidPlugin.createNotificationChannel(
      WazeNotificationService.channel,
    );
  }
}

bool _esPayloadComunicacion(Map<String, dynamic> data) {
  final modulo = data['modulo']?.toString().trim().toLowerCase();
  return modulo == 'comunicaciones' ||
      modulo == 'comunicacion' ||
      data.containsKey('comunicacion_id') ||
      data.containsKey('remitente_user_id');
}
