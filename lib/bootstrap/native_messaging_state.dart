import 'package:flutter/foundation.dart';

/// Evita que la capa de navegación toque Firebase antes de que exista una
/// FirebaseApp y los servicios de notificaciones hayan terminado de arrancar.
final ValueNotifier<bool> nativeMessagingReady = ValueNotifier<bool>(false);

void markNativeMessagingReady() {
  if (!nativeMessagingReady.value) {
    nativeMessagingReady.value = true;
  }
}
