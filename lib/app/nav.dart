import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/globals.dart';
import '../core/platform_support.dart';
import '../bootstrap/native_messaging_state.dart';
import '../bootstrap/push_handlers.dart';
import '../services/comunicacion_notification_service.dart';
import '../services/auth_service.dart';
import '../services/location_flag_service.dart';
import '../services/waze_notification_service.dart';
import 'routes.dart';

class PushNavBinder extends StatefulWidget {
  final Widget child;
  const PushNavBinder({super.key, required this.child});

  @override
  State<PushNavBinder> createState() => _PushNavBinderState();
}

class _PushNavBinderState extends State<PushNavBinder> {
  StreamSubscription<RemoteMessage>? _subOnMessage;
  StreamSubscription<RemoteMessage>? _subOnOpen;
  StreamSubscription<ComunicacionPushEvento>? _subComunicaciones;
  bool _messagingBound = false;

  @override
  void initState() {
    super.initState();

    nativeMessagingReady.addListener(_bindMessagingWhenReady);
    _bindMessagingWhenReady();
  }

  void _bindMessagingWhenReady() {
    if (_messagingBound || !nativeMessagingReady.value || !mounted) {
      return;
    }
    _messagingBound = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      flushPendingPushTap();

      final inicial = ComunicacionNotificationService.instance
          .consumirEventoInicial();
      if (inicial != null) {
        _abrirComunicacion(inicial);
      }
    });

    _subComunicaciones = ComunicacionNotificationService.instance.eventos
        .listen((evento) {
          if (evento.accion == ComunicacionPushAccion.abierta) {
            _abrirComunicacion(evento);
          }
        });

    FirebaseMessaging.instance.getInitialMessage().then((msg) async {
      if (msg == null) return;
      if (await LocationFlagService.applyPushData(msg.data)) return;
      if (await _suppressWazeForVialidades(msg)) return;
      final data = msg.data.map((k, v) => MapEntry(k.toString(), v));
      handlePushTap(data);
    });

    _subOnMessage = FirebaseMessaging.onMessage.listen((
      RemoteMessage message,
    ) async {
      try {
        if (await LocationFlagService.applyPushData(message.data)) return;
        if (ComunicacionNotificationService.esComunicacion(message)) {
          return;
        }
        if (await _suppressWazeForVialidades(message)) return;
        if (WazeNotificationService.esWaze(message)) {
          await WazeNotificationService.mostrar(message);
          return;
        }

        final n = message.notification;
        final title = n?.title ?? 'Aviso';
        final body = n?.body ?? '';
        final payload = payloadFromData(
          message.data.map((k, v) => MapEntry(k.toString(), v)),
        );

        if (supportsLocalNotifications) {
          await localNotifications.show(
            id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
            title: title,
            body: body,
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                'SV_ALERTAS',
                'Alertas de Hechos',
                channelDescription:
                    'Notificaciones de 48h / 72h y recordatorios',
                importance: Importance.high,
                priority: Priority.high,
                playSound: true,
                enableVibration: true,
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
              ),
            ),
            payload: payload,
          );
        }
      } catch (e, st) {
        reportAppIssue('onMessage ERROR: $e\n\n$st');
      }
    });

    _subOnOpen = FirebaseMessaging.onMessageOpenedApp.listen((
      RemoteMessage message,
    ) async {
      try {
        if (await LocationFlagService.applyPushData(message.data)) return;
        if (ComunicacionNotificationService.esComunicacion(message)) {
          return;
        }
        if (await _suppressWazeForVialidades(message)) return;

        final data = message.data.map((k, v) => MapEntry(k.toString(), v));
        handlePushTap(data);
      } catch (e, st) {
        reportAppIssue('onMessageOpenedApp ERROR: $e\n\n$st');
      }
    });
  }

  Future<bool> _suppressWazeForVialidades(RemoteMessage message) async {
    final type = (message.data['type'] ?? '').toString().toUpperCase();
    if (type != 'WAZE_ACCIDENT' && type != 'WAZE_ROAD_CLOSED') {
      return false;
    }
    return AuthService.isVialidadesUrbanasUser();
  }

  @override
  void dispose() {
    nativeMessagingReady.removeListener(_bindMessagingWhenReady);
    _subOnMessage?.cancel();
    _subOnOpen?.cancel();
    _subComunicaciones?.cancel();
    super.dispose();
  }

  void _abrirComunicacion(ComunicacionPushEvento evento) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      if (evento.puedeAbrirConversacion) {
        Navigator.of(context).pushNamed(
          AppRoutes.comunicacionesConversacion,
          arguments: evento.remitenteUserId,
        );
        return;
      }

      if (evento.puedeAbrirDetalle) {
        Navigator.of(context).pushNamed(
          AppRoutes.comunicacionesDetalle,
          arguments: evento.comunicacionId,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
