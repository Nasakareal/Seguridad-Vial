import 'package:flutter_test/flutter_test.dart';
import 'package:seguridad_vial_app/services/location_flag_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'aplica comandos FCM individuales y masivos sin consultar la red',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'auth_user_id': 7,
      });

      expect(
        await LocationFlagService.applyPushData(<String, dynamic>{
          'type': 'LOCATION_TRACKING_CONTROL',
          'user_ids': '[6,7,8]',
          'enabled': '1',
          'issued_at': '1000',
        }),
        isTrue,
      );
      expect(await LocationFlagService.isEnabledForMe(), isTrue);

      expect(
        await LocationFlagService.applyPushData(<String, dynamic>{
          'type': 'LOCATION_TRACKING_CONTROL',
          'user_id': '7',
          'enabled': '0',
          'issued_at': '2000',
        }),
        isTrue,
      );
      expect(await LocationFlagService.isEnabledForMe(), isFalse);

      expect(
        await LocationFlagService.applyPushData(<String, dynamic>{
          'type': 'LOCATION_TRACKING_CONTROL',
          'user_id': '7',
          'enabled': '1',
          'issued_at': '1500',
        }),
        isTrue,
      );
      expect(
        await LocationFlagService.isEnabledForMe(),
        isFalse,
        reason: 'un comando atrasado no debe reactivar el rastreo',
      );
      expect(
        LocationFlagService.fallbackRefreshInterval,
        const Duration(minutes: 15),
      );
    },
  );
}
