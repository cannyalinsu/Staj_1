import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../data/services/notification_service.dart';
import '../../../../domain/models/chore.dart';
import '../../../../domain/models/expense.dart';
import '../../../../domain/models/home.dart';
import '../../../../domain/models/list_item.dart';
import '../../../../domain/money.dart';
import 'chores_view_model.dart';

/// Evdeki değişiklikleri bildirime çevirir.
///
/// Sunucu yok: canlı bildirimler uygulama çalışırken gelir, "sıra sende"
/// hatırlatması ise telefona önceden kurulur ve uygulama kapalıyken de çalar.
class HomeAlerts {
  HomeAlerts({required this._service, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// Hatırlatma saati.
  static const hour = 10;

  final NotificationService _service;
  final DateTime Function() _now;

  List<String>? _scheduled;
  Future<void> _queue = Future.value();
  bool _asked = false;

  Stream<AlertTab> get taps => _service.taps;
  AlertTab? takeLaunchTab() => _service.takeLaunchTab();

  /// İzin, bildirime konu olacak bir şey olunca bir kez istenir.
  void askPermission() {
    if (_asked) return;
    _asked = true;
    _run(_service.requestPermission);
  }

  /// Ev arkadaşlarının eklediği maddeler.
  void itemsAdded(List<ListItem> items, Home home) {
    if (items.isEmpty) return;
    final authors = {for (final i in items) i.createdBy};
    final who = authors.length == 1
        ? _name(authors.single, home)
        : 'Ev arkadaşların';
    final lists = {for (final i in items) i.list};
    final where = lists.length > 1
        ? 'listelere'
        : lists.single == ListKind.shopping
        ? 'alışverişe'
        : 'yapılacaklara';
    _run(
      () => _service.show(
        AlertTab.lists,
        '$who $where ekledi',
        items.map((i) => i.text).join(', '),
      ),
    );
  }

  /// Sıra, başkasının işlemiyle bana geçti.
  void turnToMe(Chore chore, int daysLeft) => _run(
    () => _service.show(
      AlertTab.chores,
      'Sıra sende: ${chore.title}',
      switch (daysLeft) {
        < 0 => '${-daysLeft} gün gecikti',
        0 => 'Bugün yapılacak',
        1 => 'Yarın yapılacak',
        _ => '$daysLeft gün sonra yapılacak',
      },
    ),
  );

  /// Başkasının eklediği, beni ilgilendiren masraf veya ödeme.
  void expenseAdded(Expense e, String userId, Home home) {
    final amount = Money.format(e.amount);
    final who = _name(e.createdBy, home);
    final (title, body) = e.kind == ExpenseKind.payment
        ? e.paidBy == userId
              ? ('$who ödemeni kaydetti', '$amount borcundan düşüldü')
              : ('$who sana ödedi', '$amount alacağından düşüldü')
        : (
            '$who masraf ekledi: ${e.title}',
            'Toplam $amount, payın ${Money.format(e.shareOf(userId))}',
          );
    _run(() => _service.show(AlertTab.expenses, title, body));
  }

  /// Sırası bende olan her iş için tek hatırlatma kurar.
  void syncReminders(ChoresViewModel chores, Home home) {
    if (!chores.loaded) return;
    final now = _now();
    final reminders = [
      for (final c in chores.chores)
        if (chores.isMine(c, home))
          Reminder(
            key: c.id,
            title: 'Sıra sende: ${c.title}',
            body: 'Yapınca Roomies’te işaretle, sıra ilerlesin.',
            at: reminderTime(c.due, now),
          ),
    ];
    final signature = [
      for (final r in reminders) '${r.key}|${r.title}|${r.at}',
    ];
    if (listEquals(signature, _scheduled)) return;
    _scheduled = signature;
    _run(() => _service.setReminders(reminders));
  }

  /// Son günün sabahı; geçtiyse bir sonraki sabah.
  static DateTime reminderTime(String due, DateTime now) {
    final d = DateTime.parse(due);
    final at = DateTime(d.year, d.month, d.day, hour);
    if (at.isAfter(now)) return at;
    final today = DateTime(now.year, now.month, now.day, hour);
    return today.isAfter(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1, hour);
  }

  static String _name(String id, Home home) {
    for (final m in home.members) {
      if (m.id == id) return m.name.split(' ').first;
    }
    return 'Ev arkadaşın';
  }

  // Sırayla çalışır; bildirim hatası uygulamayı etkilemez.
  void _run(Future<void> Function() work) {
    _queue = _queue.then((_) => work()).catchError((Object e) {
      debugPrint('Bildirim hatası: $e');
    });
  }
}
