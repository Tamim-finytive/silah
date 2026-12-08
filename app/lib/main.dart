import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/services/notification_service.dart';
import 'app.dart';

Future<void> _initAppServices() async {
  try {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  } catch (e) {
    debugPrint('Orientation setup note: $e');
  }
  try {
    await NotificationService.instance.initialize();
  } catch (e) {
    debugPrint('Firebase init note: $e');
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: MasjidApp(),
    ),
  );
  unawaited(_initAppServices());
}
