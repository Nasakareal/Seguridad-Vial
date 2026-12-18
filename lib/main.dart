import 'dart:async';
import 'package:material_ui/material_ui.dart';

import 'bootstrap/boot_app.dart';
import 'core/globals.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      runApp(const BootApp());
    },
    (error, stack) {
      reportAppIssue('ZONED: $error\n\n$stack');
    },
  );
}
