import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/chores_repository.dart';
import 'data/repositories/home_repository.dart';
import 'data/repositories/items_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    RoomiesApp(
      auth: FirebaseAuthRepository(),
      homes: FirestoreHomeRepository(),
      items: FirestoreItemsRepository(),
      chores: FirestoreChoresRepository(),
    ),
  );
}
