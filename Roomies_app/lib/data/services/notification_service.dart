import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Bildirime dokununca açılacak sekme; kanal da buna göre seçilir.
enum AlertTab { lists, chores, expenses }

class Reminder {
  const Reminder({
    required this.key,
    required this.title,
    required this.body,
    required this.at,
  });

  /// Aynı iş için hep aynı; bildirim kimliği buradan üretilir.
  final String key;
  final String title;
  final String body;
  final DateTime at;
}

abstract interface class NotificationService {
  /// Dokunulan bildirimin sekmesi.
  Stream<AlertTab> get taps;

  /// Uygulama bildirimden açıldıysa sekmesi; bir kez okunur.
  AlertTab? takeLaunchTab();

  Future<void> init();

  Future<void> requestPermission();

  Future<void> show(AlertTab tab, String title, String body);

  /// Kurulu hatırlatmaların yerine [reminders] geçer.
  Future<void> setReminders(List<Reminder> reminders);

  Future<void> cancelAll();
}

/// Sunucusuz (kartsız) bildirim: hepsi telefonda üretilir.
class LocalNotificationService implements NotificationService {
  final _taps = StreamController<AlertTab>.broadcast();
  AndroidFlutterLocalNotificationsPlugin? _android;
  AlertTab? _launch;
  int _nextId = 0;

  @override
  Stream<AlertTab> get taps => _taps.stream;

  @override
  AlertTab? takeLaunchTab() {
    final tab = _launch;
    _launch = null;
    return tab;
  }

  static AlertTab? _tab(String? payload) =>
      AlertTab.values.asNameMap()[payload];

  @override
  Future<void> init() async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    await android.initialize(
      settings: const AndroidInitializationSettings(
        '@drawable/ic_notification',
      ),
      onDidReceiveNotificationResponse: (response) {
        final tab = _tab(response.payload);
        if (tab != null) _taps.add(tab);
      },
    );
    final details = await android.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      _launch = _tab(details?.notificationResponse?.payload);
    }
    _android = android;
  }

  @override
  Future<void> requestPermission() async {
    await _android?.requestNotificationsPermission();
  }

  static AndroidNotificationDetails _details(AlertTab tab) => switch (tab) {
    AlertTab.lists => const AndroidNotificationDetails(
      'lists',
      'Ortak listeler',
      channelDescription: 'Ev arkadaşların listeye bir şey ekleyince',
      importance: Importance.high,
      priority: Priority.high,
    ),
    AlertTab.chores => const AndroidNotificationDetails(
      'chores',
      'Ev işleri',
      channelDescription: 'Sıra sana gelince',
      importance: Importance.high,
      priority: Priority.high,
    ),
    AlertTab.expenses => const AndroidNotificationDetails(
      'expenses',
      'Masraflar',
      channelDescription: 'Seni ilgilendiren masraf veya ödeme eklenince',
      importance: Importance.high,
      priority: Priority.high,
    ),
  };

  // Hatırlatmalar 0–2^30, anlık bildirimler üstünde; çakışmazlar.
  @override
  Future<void> show(AlertTab tab, String title, String body) async {
    await _android?.show(
      id:
          0x40000000 |
          ((DateTime.now().millisecondsSinceEpoch + _nextId++) & 0x3fffffff),
      title: title,
      body: body,
      payload: tab.name,
      notificationDetails: _details(tab),
    );
  }

  /// `String.hashCode` sürümler arasında değişebilir; bu sabittir (FNV-1a).
  static int _reminderId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x3fffffff;
  }

  @override
  Future<void> setReminders(List<Reminder> reminders) async {
    final android = _android;
    if (android == null) return;
    await android.cancelAllPendingNotifications();
    for (final r in reminders) {
      await android.zonedSchedule(
        id: _reminderId(r.key),
        title: r.title,
        body: r.body,
        // Tek seferlik an; saat dilimi veritabanı gerekmez.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        payload: AlertTab.chores.name,
        notificationDetails: _details(AlertTab.chores),
        scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> cancelAll() async => _android?.cancelAll();
}
