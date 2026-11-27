import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/note.dart';

/// Notlar için zamanlanmış bildirimler (hatırlatıcılar).
abstract class ReminderService {
  /// Bildirime dokunulunca açılması istenen notun kimliği.
  Stream<int> get taps;

  /// Uygulama bir bildirime dokunularak açıldıysa o notun kimliği.
  int? get launchedNoteId;

  Future<void> init();

  /// Bildirim iznini ister (Android 13+). İzin verildiyse `true`.
  Future<bool> requestPermission();

  /// [note] için bildirimi günceller: hatırlatıcısı gelecekteyse zamanlar,
  /// aksi halde (hatırlatıcı yok, geçmiş ya da not çöpte) iptal eder.
  Future<void> sync(Note note);

  Future<void> cancel(int noteId);
}

/// [ReminderService]'in Android'de flutter_local_notifications ile
/// çalışan hali.
///
/// Zamanlama "yaklaşık" yapılır (`inexactAllowWhileIdle`): bildirim birkaç
/// dakika kayabilir ama özel "tam zamanlı alarm" izni gerekmez.
class LocalReminderService implements ReminderService {
  static const _channelId = 'reminders';

  final _taps = StreamController<int>.broadcast();
  AndroidFlutterLocalNotificationsPlugin? _android;
  int? _launchedNoteId;

  @override
  Stream<int> get taps => _taps.stream;

  @override
  int? get launchedNoteId => _launchedNoteId;

  @override
  Future<void> init() async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    _android = android;
    if (android == null) return;
    await android.initialize(
      settings: const AndroidInitializationSettings('@drawable/ic_notification'),
      onDidReceiveNotificationResponse: (response) {
        final id = int.tryParse(response.payload ?? '');
        if (id != null) _taps.add(id);
      },
    );
    final details = await android.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      _launchedNoteId = int.tryParse(
        details?.notificationResponse?.payload ?? '',
      );
    }
  }

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<void> sync(Note note) async {
    final android = _android;
    final id = note.id;
    if (android == null || id == null) return;
    final at = note.reminderAt;
    if (at == null || note.deletedAt != null || !at.isAfter(DateTime.now())) {
      await android.cancel(id: id);
      return;
    }
    final title = note.title.trim();
    final firstLine = note.content.trim().split('\n').first.trim();
    await android.zonedSchedule(
      id: id,
      title: title.isNotEmpty ? title : 'Notlarım hatırlatıcısı',
      body: firstLine.isNotEmpty ? firstLine : 'Notu açmak için dokun',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      payload: '$id',
      notificationDetails: const AndroidNotificationDetails(
        _channelId,
        'Hatırlatıcılar',
        channelDescription: 'Notlara eklediğin hatırlatıcılar',
        importance: Importance.high,
        priority: Priority.high,
      ),
      scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int noteId) async => _android?.cancel(id: noteId);
}
