import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:subtrack/data/catalog/popular_services.dart';
import 'package:subtrack/data/services/backup_service.dart';
import 'package:subtrack/data/services/letter_service.dart';
import 'package:subtrack/data/services/link_service.dart';
import 'package:subtrack/domain/models/subscription.dart';
import 'package:subtrack/l10n/app_strings.dart';
import 'package:subtrack/ui/features/cancel/view_models/cancel_assistant_view_model.dart';
import 'package:subtrack/ui/features/edit/view_models/edit_view_model.dart';

import 'testing/fakes.dart';

class _FakeLinks implements LinkService {
  final opened = <String>[];

  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return true;
  }
}

void main() {
  final today = DateTime(2026, 11, 28);

  setUpAll(initializeDateFormatting);

  group('son iptal günü', () {
    test('deneme: ilk ödeme günü, geçince yok', () {
      final s = sub(start: DateTime(2026, 12, 3)).copyWith(isTrial: true);
      final d = s.cancelDeadline(today)!;
      expect(d.kind, DeadlineKind.trial);
      expect(d.date, DateTime(2026, 12, 3));
      expect(d.daysLeft(today), 5);
      expect(s.cancelDeadline(DateTime(2026, 12, 4)), isNull);
    });

    test('sözleşme: bitişten bildirim süresi kadar önce', () {
      final s = sub(start: DateTime(2026)).copyWith(
        commitmentEnd: () => DateTime(2027, 1, 31),
        noticeDays: 30,
        renewMonths: () => 12,
      );
      final d = s.cancelDeadline(today)!;
      expect(d.kind, DeadlineKind.contract);
      expect(d.date, DateTime(2027, 1, 1));
      expect(d.endsOn, DateTime(2027, 1, 31));
    });

    test('kaçırılan sözleşme bir sonraki döneme kayar', () {
      final s = sub(start: DateTime(2025)).copyWith(
        commitmentEnd: () => DateTime(2026, 12, 10),
        noticeDays: 30,
        renewMonths: () => 12,
      );
      // 10 Kas geçti → sözleşme 10 Ara 2027'ye uzar, son gün 10 Kas 2027.
      expect(s.cancelDeadline(today)!.date, DateTime(2027, 11, 10));
    });

    test('uzamayan, süresi geçmiş sözleşme ve iptal edilmiş abonelik', () {
      final ended = sub(
        start: DateTime(2025),
      ).copyWith(commitmentEnd: () => DateTime(2026, 12, 10), noticeDays: 30);
      expect(ended.cancelDeadline(today), isNull);
      final cancelled = sub(start: DateTime(2026, 12, 3))
          .copyWith(isTrial: true, cancelledAt: () => today);
      expect(cancelled.cancelDeadline(today), isNull);
    });

    test('yeni alanlar veritabanı satırına yazılıp okunur', () {
      final s = sub(id: 1, start: DateTime(2026)).copyWith(
        isTrial: true,
        commitmentEnd: () => DateTime(2027, 3, 1),
        noticeDays: 90,
        renewMonths: () => 1,
        cancelUrl: 'https://example.com/cancel',
      );
      expect(Subscription.fromMap(s.toMap()).toMap(), s.toMap());
    });
  });

  test('hızlı ekleme servisin bilgilerini doldurur', () async {
    final repo = FakeSubscriptionRepository();
    final vm = EditViewModel(
      repository: repo,
      defaultCurrency: 'EUR',
      locale: 'en',
      clock: () => today,
    );
    await pumpEventQueue();
    final duolingo = popularServices.firstWhere((s) => s.name == 'Duolingo');
    vm
      ..applyService(duolingo)
      ..setAmount('83.99');
    expect(await vm.save(), isTrue);
    final saved = repo.items.values.single;
    expect(saved.name, 'Duolingo');
    expect(saved.cycleUnit, CycleUnit.year);
    expect(saved.category, SubscriptionCategory.education);
    expect(saved.cancelUrl, googlePlaySubscriptionsUrl);
  });

  test('iptal asistanı: bağlantı açar ve iptal ettim der', () async {
    final repo = FakeSubscriptionRepository();
    final s = await repo.save(
      sub(start: DateTime(2026)).copyWith(cancelUrl: 'https://x.example'),
    );
    final links = _FakeLinks();
    final vm = CancelAssistantViewModel(
      repository: repo,
      links: links,
      letters: LetterService(),
      subscriptionId: s.id!,
      clock: () => today,
    );
    await pumpEventQueue();
    expect(vm.hasCancelUrl, isTrue);
    expect(await vm.openCancelPage(), isTrue);
    await vm.openPlay();
    expect(links.opened, ['https://x.example', googlePlaySubscriptionsUrl]);
    await vm.markCancelled();
    expect(repo.items[s.id]!.cancelledAt, today);
    vm.dispose();
  });

  test('dilekçe metni: müşteri no ve adres varsa eklenir', () {
    const s = AppStringsDe();
    final letter = CancelLetter(
      serviceName: 'Fitness First',
      fullName: 'Anna Muster',
      customerNo: '12345',
      address: 'Hauptstr. 1, Berlin',
      date: today,
    );
    final lines = letter.lines(s);
    expect(lines.first, 'Anna Muster');
    expect(lines, contains('Kunden- / Vertragsnummer: 12345'));
    expect(lines.any((l) => l.contains('Fitness First')), isTrue);
    expect(lines.last, 'Anna Muster');
    final short = CancelLetter(
      serviceName: 'X',
      fullName: 'A',
      date: today,
    ).lines(s);
    expect(short.any((l) => l.contains('Kunden')), isFalse);
  });

  test(
    'yedek: dışa aktarılır, geri okunur, yeni kayıt olarak eklenir',
    () async {
      final repo = FakeSubscriptionRepository();
      await repo.save(sub(name: 'A', start: DateTime(2026)));
      await repo.save(
        sub(
          name: 'B',
          start: DateTime(2026),
        ).copyWith(cancelledAt: () => today, noticeDays: 14),
      );
      final backup = BackupService(repository: repo);
      final text = await backup.encode();

      final other = FakeSubscriptionRepository();
      final restoreTo = BackupService(repository: other);
      final items = restoreTo.decode(text);
      expect(items.map((s) => s.name), ['A', 'B']);
      expect(items.every((s) => s.id == null), isTrue);
      expect(await restoreTo.restore(items), 2);
      expect(other.items.values.last.cancelledAt, today);
      expect(other.items.values.last.noticeDays, 14);

      expect(() => backup.decode('{"format":"other"}'), throwsFormatException);
    },
  );
}
