// lib/widgets/alerts_listener.dart
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../app/routes.dart';
import '../services/alert_service.dart';
import '../services/auth_service.dart';
import '../core/globals.dart' show navigatorKey;

class AlertsListener extends StatefulWidget {
  const AlertsListener({super.key, required this.child});

  final Widget child;

  @override
  State<AlertsListener> createState() => _AlertsListenerState();
}

class _AlertsListenerState extends State<AlertsListener>
    with WidgetsBindingObserver {
  // Las alertas operativas también llegan por FCM. Este sondeo es únicamente
  // un respaldo por si Android demora o descarta un push.
  static const Duration _pollInterval = Duration(minutes: 5);

  Timer? _timer;
  bool _busy = false;
  int? _lastShownAlertId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // arranca 3s después para dar tiempo a que cargue token/pantalla
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      _checkOnce();
      _startPolling();
    });
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(_pollInterval, (_) => _checkOnce());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkOnce();
      _startPolling();
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkOnce() async {
    if (_busy) return;
    _busy = true;

    try {
      final token = await AuthService.getToken();
      if (token == null || token.isEmpty) return;

      final alerts = await AlertService.fetchAlerts();

      // Solo no leídas
      final unread = alerts.where((a) => a['read_at'] == null).toList();
      if (unread.isEmpty) return;

      final alert = unread.first;
      final int alertId = (alert['id'] as num).toInt();

      // Evita mostrar la misma una y otra vez
      if (_lastShownAlertId == alertId) return;
      _lastShownAlertId = alertId;

      final title = (alert['title'] ?? 'Alerta').toString();
      final message = (alert['message'] ?? '').toString();
      final data = alert['data'];
      final canOpenRevision =
          data is Map &&
          (data['type'] ?? '').toString() == 'GUARDIANES_REVISION';

      final ctx = navigatorKey.currentContext;
      if (ctx == null) return;

      if (!mounted || !ctx.mounted) return;

      showDialog(
        context: ctx,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () async {
                await AlertService.markRead(alertId);
                if (navigatorKey.currentState?.canPop() == true) {
                  navigatorKey.currentState!.pop();
                }
              },
              child: const Text('Aceptar'),
            ),
            if (canOpenRevision)
              FilledButton(
                onPressed: () async {
                  await AlertService.markRead(alertId);
                  if (navigatorKey.currentState?.canPop() == true) {
                    navigatorKey.currentState!.pop();
                  }
                  navigatorKey.currentState?.pushNamed(
                    AppRoutes.dispositivosRevision,
                  );
                },
                child: const Text('Ver pendientes'),
              ),
          ],
        ),
      );
    } catch (_) {
      // silencioso, para no spamear logs
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
