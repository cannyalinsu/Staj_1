import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/reminders.dart';
import '../repositories/ledger.dart';

/// Hatırlatmaları telefona kuran taraf; testte sahtesi kullanılır.
abstract class ReminderSink {
  /// Önceki hatırlatmaların yerine bunları kurar (boş liste hepsini siler).
  Future<void> replace(List<Reminder> list);

  /// Android 13+ bildirim izni; izin verilmediyse false.
  Future<bool> requestPermission();
}

class LocalReminders implements ReminderSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= () async {
    tzdata.initializeTimeZones();
    // Uygulama Türkiye için; telefonun saat dilimi farklı olsa da son günler Türkiye saatiyle.
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_mizan')));
  }();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'hatirlatma',
      'Hatırlatmalar',
      channelDescription: 'Ay sonu ve beyan son günü hatırlatmaları',
      icon: 'ic_stat_mizan',
    ),
  );

  @override
  Future<void> replace(List<Reminder> list) async {
    await _init();
    await _plugin.cancelAll();
    for (final r in list) {
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime(tz.local, r.at.year, r.at.month, r.at.day, r.at.hour, r.at.minute),
        notificationDetails: _details,
        // Tam saat gerekmiyor; kesin alarm izni istemeden pil dostu zamanlama.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
      );
    }
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }
}

/// Defter değiştikçe hatırlatmaları yeniden kurar. Aynı liste tekrar kurulmaz.
class ReminderScheduler {
  ReminderScheduler(this._ledger, this._sink, {this.delay = const Duration(seconds: 2), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _ledger.addListener(_changed);
    _changed();
  }

  final Ledger _ledger;
  final ReminderSink _sink;
  final Duration delay;
  final DateTime Function() _clock;
  Timer? _timer;
  String? _last;

  void _changed() {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(sync()));
  }

  /// Hemen kurar (uygulama öne gelince de çağrılır).
  Future<void> sync() async {
    final list = _ledger.remindersOn ? _ledger.reminders(_clock()) : const <Reminder>[];
    final key = list.join('\n');
    if (key == _last) return;
    _last = key;
    try {
      // İzin bir kez sorulur. Reddedilse de kurulur: izin sonradan ayarlardan verilirse görünür.
      if (list.isNotEmpty && !_ledger.remindersAsked) {
        await _ledger.setRemindersAsked();
        await _sink.requestPermission();
      }
      await _sink.replace(list);
    } catch (e) {
      _last = null;
      debugPrint('hatırlatma: $e');
    }
  }

  void dispose() {
    _timer?.cancel();
    _ledger.removeListener(_changed);
  }
}
