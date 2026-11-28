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

  /// Aylık değer kontrolü hatırlatması (her ayın 25'i akşamı). [enabled]
  /// yanlışsa iptal edilir.
  Future<void> scheduleValueCheck({required bool enabled});

  /// Değer kontrolü bildiriminin [taps] akışındaki değeri.
  static const valueCheckTap = -1;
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

  /// Son iptal günü bildirimi bu yuvada (ödemeler 0..2).
  static const _deadlineSlot = 3;

  /// Son iptal gününden kaç gün önce uyarılır.
  static const _deadlineLead = 3;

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
    if (!subscription.isActive) return;

    final strings = _strings();
    final now = DateTime.now();
    final details = AndroidNotificationDetails(
      _channelId,
      strings.reminderChannel,
      importance: Importance.high,
      priority: Priority.high,
    );
    await _scheduleDeadline(android, subscription, strings, now, details);

    final daysBefore = subscription.remindDaysBefore;
    if (daysBefore == null) return;
    final amount = formatMoney(
      subscription.amountMinor,
      subscription.currency,
      strings.localeName,
    );
    final dateFormat = DateFormat.MMMMd(strings.localeName);

    // Bildirim zamanı geçmiş ödemeleri atla; sonraki _ahead tanesini kur.
    // Taksitler bitince ödeme kalmaz.
    final upcoming = subscription.paymentsBetween(
      now,
      DateTime(now.year + 2, now.month, now.day),
    );
    var slot = 0;
    for (final due in upcoming) {
      if (slot >= _ahead) break;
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
          notificationDetails: details,
          scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        slot++;
      }
    }
  }

  /// Deneme bitişi ya da sözleşme iptal süresi için tek bildirim: son günden
  /// [_deadlineLead] gün önce; o geçtiyse son gün sabahı.
  Future<void> _scheduleDeadline(
    AndroidFlutterLocalNotificationsPlugin android,
    Subscription subscription,
    AppStrings strings,
    DateTime now,
    AndroidNotificationDetails details,
  ) async {
    final deadline = subscription.cancelDeadline(now);
    if (deadline == null) return;
    final d = deadline.date;
    var at = DateTime(d.year, d.month, d.day - _deadlineLead, _hour);
    if (!at.isAfter(now)) at = DateTime(d.year, d.month, d.day, _hour);
    if (!at.isAfter(now)) return;
    final date = DateFormat.MMMMd(strings.localeName).format(d);
    await android.zonedSchedule(
      id: subscription.id! * 4 + _deadlineSlot,
      title: strings.deadlineTitle(subscription.name),
      body: deadline.kind == DeadlineKind.trial
          ? strings.deadlineBodyTrial(date)
          : strings.deadlineBodyContract(date),
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      payload: '${subscription.id}',
      notificationDetails: details,
      scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  static const _valueCheckId = 2000000000;

  @override
  Future<void> scheduleValueCheck({required bool enabled}) async {
    final android = _android;
    if (android == null) return;
    await android.cancel(id: _valueCheckId);
    if (!enabled) return;
    final strings = _strings();
    final now = DateTime.now();
    var at = DateTime(now.year, now.month, 25, 19);
    if (!at.isAfter(now)) at = DateTime(now.year, now.month + 1, 25, 19);
    await android.zonedSchedule(
      id: _valueCheckId,
      title: strings.valueCheckNotifTitle,
      body: strings.valueCheckNotifBody,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      payload: '${ReminderService.valueCheckTap}',
      notificationDetails: AndroidNotificationDetails(
        _channelId,
        strings.reminderChannel,
      ),
      scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int subscriptionId) async {
    final android = _android;
    if (android == null) return;
    for (var slot = 0; slot <= _deadlineSlot; slot++) {
      await android.cancel(id: subscriptionId * 4 + slot);
    }
  }
}
