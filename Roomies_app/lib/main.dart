import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/chores_repository.dart';
import 'data/repositories/expenses_repository.dart';
import 'data/repositories/home_repository.dart';
import 'data/repositories/items_repository.dart';
import 'data/services/connectivity_service.dart';
import 'data/services/notification_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final notifications = LocalNotificationService();
  try {
    await notifications.init();
  } catch (e) {
    // Bildirim kurulamazsa uygulama yine açılır.
    debugPrint('Bildirim kurulamadı: $e');
  }
  runApp(
    RoomiesApp(
      auth: FirebaseAuthRepository(),
      homes: FirestoreHomeRepository(),
      items: FirestoreItemsRepository(),
      chores: FirestoreChoresRepository(),
      expenses: FirestoreExpensesRepository(),
      notifications: notifications,
      connectivity: DeviceConnectivityService(),
    ),
  );
}
