import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/ar_service.dart';
import '../../../../domain/models/room.dart';
import '../../../core/providers.dart';

final roomsProvider = StreamProvider<List<Room>>(
  (ref) => ref.watch(roomRepositoryProvider).watchAll(),
);

final roomProvider = StreamProvider.family<Room?, int>(
  (ref, id) => ref.watch(roomRepositoryProvider).watch(id),
);

/// ARCore durumu. Play Store'dan dönünce (uygulama öne gelince) yeniden sorar.
class ArStatusNotifier extends AsyncNotifier<ArStatus> {
  @override
  Future<ArStatus> build() {
    final listener = AppLifecycleListener(
      onResume: () {
        if (state.value != ArStatus.ready) ref.invalidateSelf();
      },
    );
    ref.onDispose(listener.dispose);
    return ref.read(arServiceProvider).availability();
  }

  Future<void> install() async {
    state = await AsyncValue.guard(
      () => ref.read(arServiceProvider).requestInstall(),
    );
  }
}

final arStatusProvider = AsyncNotifierProvider<ArStatusNotifier, ArStatus>(
  ArStatusNotifier.new,
);
