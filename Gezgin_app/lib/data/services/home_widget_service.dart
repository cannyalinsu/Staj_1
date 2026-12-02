import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../../domain/models/trip.dart';
import '../../domain/tr_text.dart';
import '../../ui/core/format.dart';

/// Ana ekran widget'ı ("bu ay X km"). Veriyi yazar, Android'e yenilemesini
/// söyler; çizimi Kotlin tarafı (GezginWidgetProvider) yapar.
class HomeWidgetService {
  static const _provider = 'com.murekkep.gezgin.GezginWidgetProvider';

  /// Bu ayın özeti: (başlık, mesafe, alt satır).
  static ({String label, String value, String detail}) summary(
    List<Trip> trips,
    DateTime now,
  ) {
    final month = trips.where(
      (t) => t.startedAt.year == now.year && t.startedAt.month == now.month,
    );
    final meters = month.fold(0.0, (s, t) => s + t.distanceM);
    return (
      label: trUpper('Gezgin · ${DateFormat('MMMM', 'tr').format(now)}'),
      value: Fmt.distance(meters),
      detail: month.isEmpty
          ? 'Bu ay henüz gezi yok'
          : '${month.length} gezi bu ay',
    );
  }

  Future<void> refresh(List<Trip> trips, {DateTime? now}) async {
    final s = summary(trips, now ?? DateTime.now());
    try {
      await HomeWidget.saveWidgetData('label', s.label);
      await HomeWidget.saveWidgetData('value', s.value);
      await HomeWidget.saveWidgetData('detail', s.detail);
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
    } catch (_) {
      // Widget eklenmemişse ya da platform desteklemiyorsa sessiz geç.
    }
  }
}
