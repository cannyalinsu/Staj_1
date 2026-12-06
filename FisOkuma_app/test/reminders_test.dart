// Hatırlatma bildirimleri: hangi gün, hangi cümle; defter değişince yeniden kurulması.
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/reminder_service.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/reminders.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Doc doc(String company, DocStatus status) => Doc(
  id: '$company$status${status.index}${DateTime.now().microsecondsSinceEpoch}',
  companyId: company,
  type: DocType.receipt,
  partyName: 'Market',
  date: DateTime(2026, 12, 1),
  total: 100,
  payment: Payment.cash,
  createdAt: DateTime(2026, 12, 1),
  status: status,
);

class FakeSink implements ReminderSink {
  final calls = <List<Reminder>>[];
  var asked = 0;
  @override
  Future<void> replace(List<Reminder> list) async => calls.add(list);
  @override
  Future<bool> requestPermission() async {
    asked++;
    return true;
  }
}

void main() {
  final queue = [doc('a', DocStatus.sent), doc('a', DocStatus.sent), doc('b', DocStatus.sent), doc('c', DocStatus.approved)];

  group('müşavir', () {
    test('KDV son gününden 5 ve 1 gün önce, yakınsa onay bekleyen firma sayısıyla', () {
      // Kasım KDV'si 28 Aralık 2026 pazartesi.
      final r = reminders(now: DateTime(2026, 12, 20, 9), advisor: true, docs: queue);
      expect(r[0].at, DateTime(2026, 12, 23, 10));
      expect(r[0].title, 'KDV beyanına 5 gün kaldı');
      expect(r[0].body, '2 firmada 3 belge onay bekliyor.');
      expect(r[1].at, DateTime(2026, 12, 27, 10));
      expect(r[1].title, 'Yarın KDV beyanının son günü');
      // Ocak'taki hatırlatma uzak: sayı eskiyeceği için genel cümle.
      final jan = r.firstWhere((x) => x.at.month == 1);
      expect(jan.at, DateTime(2027, 1, 23, 10));
      expect(jan.body, 'Aralık 2026 dönemi. Onay bekleyen belgeleri kontrol edin.');
    });

    test('kuyruk boşsa söyler; geçmiş saat atlanır', () {
      final r = reminders(now: DateTime(2026, 12, 23, 11), advisor: true, docs: [doc('c', DocStatus.approved)]);
      expect(r.first.at, DateTime(2026, 12, 27, 10));
      expect(r.first.body, 'Kasım 2026 dönemi. Kuyrukta onay bekleyen belge yok.');
    });

    test('hafta sonuna düşen son gün pazartesiye kayar, hatırlatma da ona göre', () {
      // Şubat 2027 KDV'si 28 Mart pazar → 29 Mart pazartesi.
      final r = reminders(now: DateTime(2027, 3, 20), advisor: true, docs: const []);
      expect(r.map((x) => x.at), containsAll([DateTime(2027, 3, 24, 10), DateTime(2027, 3, 28, 10)]));
    });
  });

  group('mükellef', () {
    test('ay sonundan 3 gün önce ve son gün; gönderilmemiş ve notlu belge sayısı', () {
      final docs = [doc('a', DocStatus.draft), doc('a', DocStatus.draft), doc('a', DocStatus.question), doc('a', DocStatus.sent)];
      final r = reminders(now: DateTime(2026, 12, 26, 12), advisor: false, docs: docs);
      expect(r[0].at, DateTime(2026, 12, 28, 10));
      expect(r[0].title, 'Ay bitiyor');
      expect(r[0].body, '2 belge gönderilmedi, 1 belgede müşavirin notu var.');
      expect(r[1].at, DateTime(2026, 12, 31, 10));
      expect(r[1].title, 'Bugün ayın son günü');
      expect(r[2].at, DateTime(2027, 1, 28, 10));
      expect(r[2].body, 'Bu ayın fiş ve faturalarını müşavirine gönderdin mi?');
    });

    test('her şey gönderildiyse genel cümle; numaralar tekrar etmez', () {
      final r = reminders(now: DateTime(2026, 12, 27), advisor: false, docs: [doc('a', DocStatus.sent)]);
      expect(r.first.body, 'Bu ayın fiş ve faturalarını müşavirine gönderdin mi?');
      final both = [...r, ...reminders(now: DateTime(2026, 12, 1), advisor: true, docs: const [])];
      expect(both.map((x) => x.id).toSet(), hasLength(both.length));
    });
  });

  test('defter değişince yeniden kurulur, aynıysa kurulmaz; kapatınca ve çıkışta silinir', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final ledger = Ledger(await SqliteStore.open(path: inMemoryDatabasePath), null);
    await ledger.load();
    final sink = FakeSink();
    final s = ReminderScheduler(ledger, sink, delay: const Duration(hours: 1), clock: () => DateTime(2026, 12, 20, 9));
    addTearDown(s.dispose);

    await s.sync();
    expect(sink.calls.single, isEmpty); // rol seçilmedi
    expect(sink.asked, 0);

    await ledger.startDemo(Role.advisor);
    await s.sync();
    expect(sink.calls.last.first.title, 'KDV beyanına 5 gün kaldı');
    expect(sink.calls.last.first.body, contains('onay bekliyor'));
    expect(sink.asked, 1);

    final n = sink.calls.length;
    await s.sync();
    expect(sink.calls, hasLength(n));

    await ledger.setRemindersOn(false);
    await s.sync();
    expect(sink.calls.last, isEmpty);
    await ledger.setRemindersOn(true);
    await s.sync();
    expect(sink.calls.last, isNotEmpty);
    expect(sink.asked, 1); // izin bir kez sorulur

    await ledger.setRole(null);
    await s.sync();
    expect(sink.calls.last, isEmpty);
  });
}
