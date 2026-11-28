import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/subscription.dart';
import '../../l10n/app_strings.dart';
import '../../utils/money.dart';

/// Ödeme hatırlatmaları (zamanlanmış bildirimler).
abstract class ReminderService {
  /// Bildirime dokunulunca açılması istenen aboneliğin kimliği.
  Stream<int> get taps;

  /// Uygulama bir bildirimle açıldıysa o aboneliğin kimliği.
  int? get launchedSubscriptionId;

  Future<void> init();

  /// Bildirim iznini ister (Android 13+). İzin verildiyse `true`.
  Future<bool> requestPermission();

  /// [subscription]'ın sonraki ödemeleri için bildirimleri yeniden kurar.
  Future<void> sync(Subscription subscription);

  Future<void> cancel(int subscriptionId);
}

/// [ReminderService]'in flutter_local_notifications ile çalışan hali.
///
/// Uygulama uzun süre açılmasa da bildirim kaçmasın diye her abonelik için
/// sonraki [_ahead] ödeme zamanlanır. Bildirimler saat [_hour]'da gelir ve
/// "yaklaşık" zamanlanır (özel alarm izni gerekmez).
class LocalReminderService implements ReminderService {
  LocalReminderService({required this._strings});

  static const _channelId = 'payment_reminders';
  static const _ahead = 3;
  static const _hour = 10;

  final AppStrings Function() _strings;
  final _taps = StreamController<int>.broadcast();
  AndroidFlutterLocalNotificationsPlugin? _android;
  int? _launchedId;

  @override
  Stream<int> get taps => _taps.stream;

  @override
  int? get launchedSubscriptionId => _launchedId;

  @override
  Future<void> init() async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    _android = android;
    if (android == null) return;
    await android.initialize(
      settings: const AndroidInitializationSettings(
        '@drawable/ic_notification',
      ),
      onDidReceiveNotificationResponse: (response) {
        final id = int.tryParse(response.payload ?? '');
        if (id != null) _taps.add(id);
      },
    );
    final details = await android.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      _launchedId = int.tryParse(details?.notificationResponse?.payload ?? '');
    }
  }

  @override
  Future<bool> requestPermission() async {
    final android = _android;
    if (android == null) return false;
    return await android.requestNotificationsPermission() ??
        await android.areNotificationsEnabled() ??
        false;
  }

  @override
  Future<void> sync(Subscription subscription) async {
    final android = _android;
    final id = subscription.id;
    if (android == null || id == null) return;
    await cancel(id);
    final daysBefore = subscription.remindDaysBefore;
    if (daysBefore == null || !subscription.isActive) return;

    final strings = _strings();
    final now = DateTime.now();
    final amount = formatMoney(
      subscription.amountMinor,
      subscription.currency,
      strings.localeName,
    );
    final dateFormat = DateFormat.MMMMd(strings.localeName);

    // Bildirim zamanı geçmiş ödemeleri atla; sonraki _ahead tanesini kur.
    var due = subscription.nextPayment(now);
    var slot = 0;
    var guard = 0;
    while (slot < _ahead && guard < 50) {
      guard++;
      final at = DateTime(due.year, due.month, due.day - daysBefore, _hour);
      if (at.isAfter(now)) {
        await android.zonedSchedule(
          id: id * 4 + slot,
          title: strings.reminderTitle(subscription.name),
          body: daysBefore == 0
              ? strings.reminderBodyToday(amount)
              : strings.reminderBodyOn(amount, dateFormat.format(due)),
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          payload: '$id',
          notificationDetails: AndroidNotificationDetails(
            _channelId,
            strings.reminderChannel,
            importance: Importance.high,
            priority: Priority.high,
          ),
          scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        slot++;
      }
      due = subscription.nextPayment(
        DateTime(due.year, due.month, due.day + 1),
      );
    }
  }

  @override
  Future<void> cancel(int subscriptionId) async {
    final android = _android;
    if (android == null) return;
    for (var slot = 0; slot < _ahead; slot++) {
      await android.cancel(id: subscriptionId * 4 + slot);
    }
  }
}
