import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mizan/data/repositories/ledger.dart';
import 'package:mizan/data/services/api_auth.dart';
import 'package:mizan/data/services/api_client.dart';
import 'package:mizan/data/services/api_store.dart';
import 'package:mizan/data/services/sqlite_store.dart';
import 'package:mizan/domain/models/company.dart';
import 'package:mizan/domain/models/document.dart';
import 'package:mizan/domain/models/asset.dart';
import 'package:mizan/domain/models/employee.dart';
import 'package:mizan/domain/models/move.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_mizan_api.dart';

// Mizan sunucusuna bağlı kip: jeton yenileme, oturum düşmesi, belge eşitleme ve durum geçişleri.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late FakeMizanApi server;
  late MemorySessionVault vault;
  late ApiClient api;
  late SqliteStore local;
  late String companyId;

  setUp(() async {
    server = FakeMizanApi()..addUser('mehmet@ornek.com', 'uzun-bir-sifre');
    companyId = server.addCompany('Deniz Gıda', hasCar: true);
    server.members[companyId]!.add('u1');
    vault = MemorySessionVault();
    api = ApiClient('https://api.test', vault, client: server.client);
    local = await SqliteStore.open(path: inMemoryDatabasePath);
    await local.clear(); // bellekteki veritabanı testler arasında paylaşılır
  });

  Future<Ledger> signedIn() async {
    final auth = ApiAuth(api);
    expect(await auth.signIn('mehmet@ornek.com', 'uzun-bir-sifre'), isNull);
    final ledger = Ledger(local, auth, cloudStore: (u) => ApiStore(api, local, u.uid, poll: const Duration(hours: 1)));
    await ledger.useCloud();
    return ledger;
  }

  /// EXIF'li (marka, 90° döndürülmüş) küçük fotoğraf dosyası: 4×8 piksel, gerçek yönü 8×4.
  File jpegFile() {
    final image = img.Image(width: 4, height: 8);
    image.exif.imageIfd.make = 'Telefon Marka';
    image.exif.imageIfd.orientation = 6;
    final f = File('${Directory.systemTemp.createTempSync('mizan-foto').path}/foto.jpg')..writeAsBytesSync(img.encodeJpg(image));
    addTearDown(() => f.parent.deleteSync(recursive: true));
    return f;
  }

  Doc receipt({DocStatus status = DocStatus.sent, double total = 1200}) => Doc(
    companyId: companyId,
    status: status,
    source: DocSource.ocr,
    partyName: 'Lokanta',
    partyTaxId: '1234567890',
    number: '0042',
    date: DateTime(2026, 12, 3),
    lines: [VatLine.fromGross(10, total)],
    total: total,
    payment: Payment.card,
    category: Category.food,
    uncertain: const {'date'},
    createdAt: DateTime(2026, 12, 7),
  );

  group('firma ve büro', () {
    test('büro sahibi telefondan firma ekler ve düzenler; kimliği sunucu verir', () async {
      server.owners.add('u1');
      final ledger = await signedIn();
      final id = await ledger.saveCompany(
        const Company(name: 'Mavi Kırtasiye', taxId: '1111111111', bookType: BookType.business, hasCar: true),
      );
      expect(id, 'c2', reason: 'sunucunun verdiği kimlik');
      expect(server.companies[id], containsPair('bookType', 'business'));
      expect(ledger.company(id).name, 'Mavi Kırtasiye');

      await ledger.saveCompany(ledger.company(id).copyWith(name: 'Mavi Kırtasiye Ltd'));
      expect(server.companies[id]!['name'], 'Mavi Kırtasiye Ltd');
      expect(server.companies.length, 2, reason: 'düzenleme yeni firma açmaz');
      expect(server.requests, contains('PUT api/firmalar/$id'));
    });

    test('mükellef firma bilgisini değiştiremez; sunucunun iletisi gelir', () async {
      final ledger = await signedIn();
      await expectLater(
        ledger.saveCompany(ledger.company(companyId).copyWith(name: 'Başka')),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('müşavir bürosu'))),
      );
      expect(server.companies[companyId]!['name'], 'Deniz Gıda');
    });

    test('çalışan koduyla katılan müşavir rolüne geçer', () async {
      final ledger = await signedIn();
      server.staffInvites.add('ABCDEFGHJK');
      expect(await ledger.join('ABCDEFGHJK'), isNull);
      expect(ledger.role, Role.advisor);
      expect(server.staff, contains('u1'));
    });

    test('düzenleme sürümle gider; arada başkası değiştirdiyse üstüne yazmaz', () async {
      server.owners.add('u1');
      final ledger = await signedIn();
      await ledger.setRole(Role.advisor);
      await ledger.saveCompany(ledger.company(companyId).copyWith(name: 'Deniz Gıda AŞ'));
      expect(server.companies[companyId]!['name'], 'Deniz Gıda AŞ');

      server.companies[companyId]!.addAll({'name': 'Web\'de değişti', 'version': 999}); // başka cihaz
      await expectLater(
        ledger.saveCompany(ledger.company(companyId).copyWith(name: 'Eski form')),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('bu arada'))),
      );
      expect(server.companies[companyId]!['name'], 'Web\'de değişti');
    });

    test('büro sahibi boş firmayı siler; belgeli firma silinmez, sunucunun iletisi gösterilir', () async {
      server.owners.add('u1');
      final ledger = await signedIn();
      await ledger.setRole(Role.advisor);
      final empty = await ledger.saveCompany(const Company(name: 'Yanlış Firma', taxId: '1111111111', bookType: BookType.business));
      expect(ledger.canDeleteCompany(ledger.company(empty)), isTrue);
      expect(await ledger.deleteCompany(empty), isNull);
      expect(server.companies.containsKey(empty), isFalse);
      expect(ledger.companies.map((c) => c.id), isNot(contains(empty)));

      await ledger.saveDoc(receipt());
      expect(await ledger.deleteCompany(companyId), contains('silinemez'));
      expect(server.companies.containsKey(companyId), isTrue);

      // Gönderilmemiş (kuyruktaki) belgesi olan firma sunucuya sorulmadan reddedilir: belge kaybolmaz.
      final other = await ledger.saveCompany(const Company(name: 'Kuyruklu Firma', taxId: '2222222222', bookType: BookType.business));
      server.offline = true;
      final queued = await ledger.saveDoc(receipt().copyWith(companyId: other));
      expect(ledger.queued(queued), isTrue);
      server.offline = false;
      expect(await ledger.deleteCompany(other), contains('Gönderilmeyi bekleyen'));
      expect(server.companies.containsKey(other), isTrue);
    });

    test('büro sahibi çalışan kodu üretir, firmaya atar, bürodan çıkarır', () async {
      server.owners.add('u1');
      final ledger = await signedIn();
      await ledger.setRole(Role.advisor);
      expect(ledger.isOfficeOwner(companyId), isTrue);

      final teams = await ledger.teams();
      final code = await ledger.invite(teams.single.id, InviteRole.staff);
      expect(server.staffInvites, contains(code));

      server.addUser('elif@ornek.com', 'uzun-bir-sifre', name: 'Elif Kaya');
      final elif = server.users['elif@ornek.com']!.uid;
      server.staff.add(elif);
      expect((await ledger.teams()).single.staff.single.name, 'Elif Kaya');

      expect((await ledger.companyStaff(companyId)).single.assigned, isFalse);
      expect(await ledger.setAssignment(companyId, elif, assigned: true), isNull);
      expect(server.assignments[companyId], {elif});
      expect((await ledger.companyStaff(companyId)).single.assigned, isTrue);

      expect(await ledger.removeStaff(teams.single.id, elif), isNull);
      expect(server.staff, isEmpty);
      expect(server.assignments[companyId], isEmpty);
    });

    test('mükellef büro ekibini yönetemez, firmayı silemez', () async {
      final ledger = await signedIn();
      expect((ledger.isOfficeOwner(companyId), ledger.canDeleteCompany(ledger.company(companyId))), (false, false));
      expect(await ledger.teams(), isEmpty);
      expect(await ledger.setAssignment(companyId, 'u9', assigned: true), isNotNull);
      expect(await ledger.deleteCompany(companyId), isNotNull);
      expect(server.companies.containsKey(companyId), isTrue);
    });
  });

  group('giriş ve jeton', () {
    test('giriş jetonu ve kullanıcıyı saklar, açılışta geri yükler', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      expect((vault.value!.uid, vault.value!.email, vault.value!.name), ('u1', 'mehmet@ornek.com', 'Mehmet Demir'));

      final again = ApiClient('https://api.test', vault, client: server.client);
      await again.restore();
      expect(ApiAuth(again).user?.uid, 'u1');
    });

    test('yanlış şifrede sunucunun Türkçe iletisi döner', () async {
      expect(await ApiAuth(api).signIn('mehmet@ornek.com', 'yanlis'), 'E-posta ya da şifre hatalı.');
      expect(vault.value, isNull);
    });

    test('süresi dolan erişim jetonu bir kez yenilenir, eski yenileme jetonu bir daha kullanılmaz', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      final first = vault.value!.refresh;
      server.expireAccess();

      // Aynı anda iki istek: yenileme tek kez yapılır (yenileme jetonu tek kullanımlık).
      await Future.wait([api.call('GET', 'api/ben'), api.call('GET', 'api/ben')]);

      expect(server.requests.where((r) => r == 'POST api/hesap/yenile'), hasLength(1));
      expect(vault.value!.refresh, isNot(first));
    });

    test('oturum başka cihazdan kapatılınca jetonlar silinir, uygulamaya haber verilir', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      var lost = 0;
      api.onSessionLost = () => lost++;
      final other = ApiClient('https://api.test', MemorySessionVault(), client: server.client);
      await other.login('mehmet@ornek.com', 'uzun-bir-sifre');
      await other.logout(); // sunucu tüm oturumları kapatır

      await expectLater(api.call('GET', 'api/ben'), throwsA(isA<SessionLost>()));
      expect((vault.value, lost), (null, 1));
    });

    test('ağ yoksa anlaşılır ileti, oturum silinmez', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      server.offline = true;
      await expectLater(
        api.call('GET', 'api/ben'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('İnternet bağlantını'))),
      );
      expect(vault.value, isNotNull);
    });

    test('davet koduyla kayıt; kodsuz ya da kısa şifreyle sunucuya gitmez', () async {
      server.invites['ABCDEFGHJK'] = companyId;
      final auth = ApiAuth(api);
      expect(await auth.register('Ali Veli', 'ali@ornek.com', 'uzun-bir-sifre'), contains('davet kodunu'));
      expect(await auth.register('Ali Veli', 'ali@ornek.com', 'kisa', invite: 'ABCDEFGHJK'), contains('10 karakter'));
      expect(server.requests, isEmpty);

      expect(await auth.register('Ali Veli', 'ali@ornek.com', 'uzun-bir-sifre', invite: 'ABCDEFGHJK'), isNull);
      expect(auth.user?.displayName, 'Ali Veli');
      expect(
        await auth.register('Ayşe', 'ayse@ornek.com', 'uzun-bir-sifre', invite: 'ABCDEFGHJK'),
        'Davet kodu geçersiz ya da süresi dolmuş.',
      );
    });
  });

  group('çevrimdışı', () {
    test('ağsız eklenen belge sırada bekler, bağlantı gelince bir kez gönderilir, görüntüsü de gider', () async {
      final ledger = await signedIn();
      final photo = jpegFile();
      server.offline = true;

      final id = await ledger.saveDoc(receipt(status: DocStatus.draft).copyWith(imagePath: () => photo.path));
      expect((ledger.doc(id)!.status, ledger.queued(id)), (DocStatus.draft, true));
      expect(server.docs, isEmpty);
      // Sıradaki belge düzeltilir ve gönderilir (yine ağsız).
      await ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 1500, lines: [VatLine.fromGross(10, 1500)]));
      await ledger.setStatus([id], DocStatus.sent);
      expect((ledger.doc(id)!.total, ledger.doc(id)!.status), (1500.0, DocStatus.sent));

      server.offline = false;
      await _store(ledger).sync();
      await ledger.load();

      expect(server.docs, hasLength(1));
      final sent = server.docs.values.single;
      expect((sent['total'], sent['status'], sent['hasImage']), (1500.0, 'sent', true));
      expect(server.requests.where((r) => r.startsWith('POST api/firmalar')), hasLength(1));
      expect((ledger.doc(id), ledger.queued(sent['id'] as String), photo.existsSync()), (null, false, false));
      expect(ledger.doc(sent['id'] as String)!.status, DocStatus.sent);
    });

    test('uygulama ağsız açılınca son firma ve belge listesi ile sıradakiler görünür', () async {
      final ledger = await signedIn();
      final sentId = await ledger.saveDoc(receipt());
      await _store(ledger).sync();
      server.offline = true;
      final queuedId = await ledger.saveDoc(receipt(status: DocStatus.draft, total: 300));

      final reopened = ApiStore(api, local, 'u1', poll: const Duration(hours: 1));
      addTearDown(reopened.close);
      await reopened.firstSync;
      expect((await reopened.companies()).single.id, companyId);
      expect({for (final d in await reopened.docs()) d.id}, {sentId, queuedId});
      expect(reopened.isQueued(queuedId), isTrue);
      expect(reopened.lastError, isNotNull);
    });

    test('sıradaki belge silinirse hiç gönderilmez; çıkışta sırada belge varsa önce sorulur', () async {
      final ledger = await signedIn();
      server.offline = true;
      final dropped = await ledger.saveDoc(receipt(status: DocStatus.draft));
      await ledger.deleteDoc(dropped);
      await ledger.saveDoc(receipt(status: DocStatus.draft, total: 50));

      expect(await ledger.signOut(), isFalse); // sırada belge var, ağ yok
      server.offline = false;
      expect(await ledger.signOut(), isTrue); // önce gönderilir, sonra çıkılır
      expect(server.docs.values.map((d) => d['total']), [50.0]);
    });

    /// Oturumu başka cihazdan kapatır; bir sonraki istekte uygulamanın verdiği tepki ([Ledger.sessionLost]) beklenir.
    Future<int> loseSession(Ledger ledger) async {
      final lost = Completer<int>();
      api.onSessionLost = () => lost.complete(ledger.sessionLost());
      final other = ApiClient('https://api.test', MemorySessionVault(), client: server.client);
      await other.login('mehmet@ornek.com', 'uzun-bir-sifre');
      await other.logout(); // sunucu tüm oturumları kapatır
      await _store(ledger).sync();
      return lost.future;
    }

    /// Ağsız bir belge (fotoğraflı) ve bir demirbaş ekler: telefonda iki gönderilmemiş değişiklik.
    Future<File> addPending(Ledger ledger) async {
      final photo = jpegFile();
      server.offline = true;
      await ledger.saveDoc(receipt(status: DocStatus.draft, total: 80).copyWith(imagePath: () => photo.path));
      await ledger.saveAsset(Asset(companyId: companyId, name: 'Forklift', cost: 250000, date: DateTime(2026, 2, 1), life: 5));
      server.offline = false;
      return photo;
    }

    test('oturum düşünce gönderilmemiş değişiklik silinmez; aynı hesapla girince gönderilir', () async {
      final ledger = await signedIn();
      final photo = await addPending(ledger);

      await ledger.saveEmployee(
        Employee(companyId: companyId, name: 'Ali Veli', tckn: '10000000146', gross: 40000, start: DateTime(2026, 1, 1)),
      );
      server.records.clear(); // sunucudan inmiş, gönderilmiş kayıt gibi dursun
      expect(await loseSession(ledger), 2);
      expect((ledger.cloud, ledger.leftover), (false, (email: 'mehmet@ornek.com', count: 2)));
      // Yalnız gönderilecekler kalır: sunucu önbelleği ve gönderilmiş personel kaydı silinir.
      final kept = await local.settings();
      expect(kept.keys.where((k) => k.startsWith('api.onbellek.')), isEmpty);
      expect((await local.records('employees')).length, 0);
      expect((await local.assets()).single.name, 'Forklift');
      expect(ledger.keptImages, contains(photo.path)); // açılıştaki temizlik silmesin
      expect([...server.docs.values, ...server.records.values.expand((t) => t.values)], isEmpty);

      expect(await ApiAuth(api).signIn('mehmet@ornek.com', 'uzun-bir-sifre'), isNull);
      await ledger.useCloud();

      expect(server.docs.values.map((d) => (d['total'], d['hasImage'])), [(80.0, true)]);
      expect(server.records.values.expand((t) => t.values).single['name'], 'Forklift');
      expect(ApiStore.pendingIn(await local.settings()), 0);
    });

    test('oturum düşünce kalan değişiklik başka hesapla girilirse gönderilmeden silinir', () async {
      server.addUser('ayse@ornek.com', 'uzun-bir-sifre', name: 'Ayşe Kaya');
      server.members[companyId]!.add('u2');
      final ledger = await signedIn();
      final photo = await addPending(ledger);
      expect(await loseSession(ledger), 2);
      server.requests.clear(); // reddedilen (401) gönderim denemesi sayılmaz

      expect(await ApiAuth(api).signIn('ayse@ornek.com', 'uzun-bir-sifre'), isNull);
      await ledger.useCloud();

      expect([...server.docs.values, ...server.records.values.expand((t) => t.values)], isEmpty);
      expect(server.requests.where((r) => r.startsWith('POST api/firmalar') || r.startsWith('PUT api/firmalar')), isEmpty);
      expect((ApiStore.pendingIn(await local.settings()), photo.existsSync(), (await local.assets()).length), (0, false, 0));
      expect(jsonDecode((await local.settings())['api.sahip']!), {'uid': 'u2', 'email': 'ayse@ornek.com'});
    });

    test('kapanan depo telefona yazmaz; sahibi belli olmayan bekleyen gönderilmeden silinir', () async {
      final ledger = await signedIn();
      final store = _store(ledger);
      expect(await loseSession(ledger), 0);
      server.offline = true;
      await expectLater(
        store.saveDoc(receipt(status: DocStatus.draft).copyWith(id: '11111111-1111-4111-8111-111111111111')),
        throwsA(isA<SessionLost>()),
      );
      expect(ApiStore.pendingIn(await local.settings()), 0);

      // Eski bir yarıştan kalmış, sahipsiz sıra kaydı: yeni giren hesap adına gitmemeli.
      await local.setSetting(
        'api.sira.${'0' * 8}-0000-4000-8000-${'0' * 12}',
        jsonEncode({
          'companyId': companyId,
          'document': fieldsJson(receipt()),
          'source': 'ocr',
          'status': 'draft',
          'createdAt': DateTime.utc(2026, 12, 7).toIso8601String(),
        }),
      );
      server.offline = false;
      server.requests.clear();
      expect(await ApiAuth(api).signIn('mehmet@ornek.com', 'uzun-bir-sifre'), isNull);
      await ledger.useCloud();
      expect(server.docs, isEmpty);
      expect(server.requests.where((r) => r.startsWith('POST api/firmalar')), isEmpty);
    });

    test('oturum düşünce bekleyen yoksa telefon temizlenir; bekleyen kullanıcı isterse silinir', () async {
      final ledger = await signedIn();
      expect(await loseSession(ledger), 0);
      expect(((await local.settings()).keys.where((k) => k.startsWith('api.')).length, ledger.leftover), (0, null));

      final again = await signedIn();
      final photo = await addPending(again);
      expect(await loseSession(again), 2);
      await again.discardLeftover();
      expect((again.leftover, photo.existsSync(), (await local.assets()).length), (null, false, 0));
    });

    test('erişimi kalkan firmanın sıradaki belgesi silinir ve söylenir, diğerleri gider', () async {
      final ledger = await signedIn();
      final other = server.addCompany('Eski Firma');
      server.members[other]!.add('u1');
      await _store(ledger).sync();
      server.offline = true;
      final rejected = await ledger.saveDoc(receipt(status: DocStatus.draft).copyWith(companyId: other));
      final ok = await ledger.saveDoc(receipt(status: DocStatus.draft, total: 70));
      server.members[other]!.remove('u1'); // müşavir firmadan çıkardı
      server.offline = false;

      await _store(ledger).sync();
      expect(server.docs.values.map((d) => d['total']), [70.0]);
      expect((_store(ledger).isQueued(rejected), _store(ledger).isQueued(ok)), (false, false));
      expect(_store(ledger).lastError, contains('telefondan silindi'));
      expect((await local.settings()).keys.where((k) => k.startsWith('api.sira.')), isEmpty);
      await _store(ledger).sync();
      expect(_store(ledger).lastError, isNull);
    });

    test('yanıtı kaybolan ekleme: sıradaki düzeltme ve gönderme yine uygulanır, belge çoğalmaz', () async {
      final ledger = await signedIn();
      server.loseNextCreateResponse = true;
      final id = await ledger.saveDoc(receipt(status: DocStatus.draft));
      expect((server.docs.length, ledger.queued(id)), (1, true)); // sunucuda taslak oluştu, telefon bilmiyor
      server.offline = true;
      await ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 900, lines: [VatLine.fromGross(10, 900)]));
      await ledger.setStatus([id], DocStatus.sent);
      server.offline = false;

      await _store(ledger).sync();
      final d = server.docs.values.single;
      expect((d['total'], d['status']), (900.0, 'sent'));
    });

    test('aynı anda iki eşitleme sıradaki belgeyi bir kez gönderir; gönderilirken silinen belge sunucudan da silinir', () async {
      final ledger = await signedIn();
      server.offline = true;
      final id = await ledger.saveDoc(receipt(status: DocStatus.draft));
      server.offline = false;

      final a = _store(ledger).sync(), b = _store(ledger).sync();
      final deleting = ledger.deleteDoc(id); // eski (istek) kimliğiyle, gönderim sürerken
      await Future.wait([a, b, deleting]);

      expect(server.requests.where((r) => r.startsWith('POST api/firmalar')), hasLength(1));
      expect(server.docs, isEmpty);
    });

    test('önbellek başka kullanıcınınsa ağsız açılışta gösterilmez', () async {
      final ledger = await signedIn();
      await ledger.saveDoc(receipt());
      await _store(ledger).sync();
      server.offline = true;

      final other = ApiStore(api, local, 'u2', poll: const Duration(hours: 1));
      addTearDown(other.close);
      await other.firstSync;
      expect(await other.companies(), isEmpty);
      expect(await other.docs(), isEmpty);
    });
  });

  group('demirbaş, personel, cari sunucuda', () {
    Employee ali() => Employee(companyId: companyId, name: 'Ali Veli', tckn: '10000000146', gross: 30000, start: DateTime(2026, 1, 1));

    test('kaydedilen personel sunucuya gider; sunucudaki değişiklik ve silme telefona iner', () async {
      final ledger = await signedIn();
      await ledger.saveEmployee(ali());
      final id = ledger.employeesOf(companyId).single.id!;
      expect(server.records['$companyId/personel']![id]!['name'], 'Ali Veli');
      expect(id, matches(RegExp(r'^[0-9a-f]{8}-'))); // sunucu kimliği GUID

      server.records['$companyId/personel']![id]!['gross'] = 35000;
      server.records['$companyId/cari'] = {
        '0b7e2f6a-1c2d-4e5f-8a9b-0c1d2e3f4a5b': Move(
          companyId: companyId,
          kind: MoveKind.collection,
          partyName: 'Müşteri',
          date: DateTime(2026, 12, 1),
          amount: 500,
        ).toMap(),
      };
      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.employeesOf(companyId).single.gross, 35000);
      expect(ledger.movesOf(companyId).single.partyName, 'Müşteri');

      server.records['$companyId/personel']!.clear();
      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.employeesOf(companyId), isEmpty);
    });

    test('ağsız değişiklik telefonda kalır, eşitleme onu ezmez, bağlantı gelince gider; demirbaş silinir', () async {
      final ledger = await signedIn();
      server.offline = true;
      await ledger.saveAsset(Asset(companyId: companyId, name: 'Forklift', cost: 250000, date: DateTime(2026, 2, 1), life: 5));
      final asset = ledger.assetsOf(companyId).single;
      expect(server.records['$companyId/demirbas'] ?? const {}, isEmpty);

      server.offline = false;
      await _store(ledger).sync();
      await ledger.load();
      expect(server.records['$companyId/demirbas']![asset.id]!['name'], 'Forklift');
      expect(ledger.assetsOf(companyId).single.name, 'Forklift');

      await ledger.deleteAsset(asset);
      expect(server.records['$companyId/demirbas'], isEmpty);
    });

    test('gönderilemeyen değişiklik eşitlemede sunucudaki eski hâlle ezilmez', () async {
      final ledger = await signedIn();
      await ledger.saveEmployee(ali());
      final e = ledger.employeesOf(companyId).single;
      server.dropRecordWrites = true;
      await ledger.saveEmployee(Employee.fromMap(e.id!, {...e.toMap(), 'gross': 41000}));

      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.employeesOf(companyId).single.gross, 41000);

      server.dropRecordWrites = false;
      await _store(ledger).sync();
      expect(server.records['$companyId/personel']![e.id]!['gross'], 41000);
    });

    test('sunucu geçici hata verirse kayıt telefonda kalır ve yeniden gider; reddederse silinmez, düzeltilince gider', () async {
      final ledger = await signedIn();
      server.recordWriteStatus = 503;
      await ledger.saveEmployee(ali());
      await _store(ledger).sync();
      await ledger.load();
      final e = ledger.employeesOf(companyId).single; // ne PUT ne eşitleme sildi

      server.recordWriteStatus = 400;
      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.employeesOf(companyId), hasLength(1));
      expect(_store(ledger).lastError, contains('gönderilemedi'));
      final puts = server.requests.where((r) => r.startsWith('PUT')).length;
      await _store(ledger).sync();
      expect(server.requests.where((r) => r.startsWith('PUT')).length, puts); // reddedilen bir daha gitmez
      await ledger.load();
      expect(ledger.employeesOf(companyId), hasLength(1));

      server.recordWriteStatus = null;
      await ledger.saveEmployee(e); // kullanıcı yeniden kaydeder
      expect(server.records['$companyId/personel']!.keys, [e.id]);
    });

    test('dönem kilitliyse (409) değişiklik ve silme bırakılır, sunucudaki hâl telefona geri iner', () async {
      final ledger = await signedIn();
      await ledger.saveEmployee(ali());
      final e = ledger.employeesOf(companyId).single;

      server.recordWriteStatus = 409;
      await ledger.saveEmployee(Employee.fromMap(e.id!, {...e.toMap(), 'gross': 41000}));
      await ledger.load();
      expect(ledger.employeesOf(companyId).single.gross, 30000); // eşitleme beklemeden geri yazıldı
      expect(_store(ledger).lastError, contains('geri alındı'));
      await _store(ledger).sync();
      expect(_store(ledger).lastError, contains('geri alındı')); // eşitleme iletiyi silmez

      await ledger.deleteEmployee(ledger.employeesOf(companyId).single);
      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.employeesOf(companyId).single.id, e.id); // silme geri alındı
      final writes = server.requests.where((r) => r.startsWith('PUT') || r.startsWith('DELETE')).length;
      await _store(ledger).sync();
      expect(server.requests.where((r) => r.startsWith('PUT') || r.startsWith('DELETE')).length, writes); // yeniden denenmez
    });

    test('firmadan çıkarılınca o firmanın kayıtları telefondan silinir; taşıma bir daha yapılmaz', () async {
      final ledger = await signedIn();
      await ledger.saveEmployee(ali());
      server.members[companyId]!.remove('u1');
      await _store(ledger).sync();
      expect(await local.records('employees'), isEmpty);

      await ledger.signOut(force: true);
      expect((await local.settings())['api-kayit-tasindi'], isNotNull);
    });

    test('sunucu kaydından önce telefona girilmiş kayıtlar bir kez gönderilir, eski kimlik GUID olur', () async {
      await local.saveRecord('employees', 'eskiKimlik20karakter', ali().toMap());
      final ledger = await signedIn();
      await _store(ledger).firstSync;
      await ledger.load();

      final sent = server.records['$companyId/personel']!;
      expect(sent.values.single['name'], 'Ali Veli');
      expect(ledger.employeesOf(companyId).single.id, sent.keys.single);
    });
  });

  group('şifre yenileme', () {
    test('e-postadaki kodla yeni şifre; eski oturumlar düşer', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      final auth = ApiAuth(ApiClient('https://api.test', MemorySessionVault(), client: server.client));
      expect(auth.resetWithCode, isTrue);

      expect(await auth.resetPassword(''), 'Önce e-posta adresini yaz.');
      expect(await auth.resetPassword('yok@ornek.com'), isNull); // hesap olmasa da aynı yanıt
      expect(await auth.resetPassword(' mehmet@ornek.com '), isNull);
      final code = server.resetCodes['mehmet@ornek.com']!;

      expect(await auth.confirmReset('mehmet@ornek.com', '12', 'yepyeni-bir-sifre'), 'E-postadaki 6 haneli kodu yaz.');
      expect(await auth.confirmReset('mehmet@ornek.com', code, 'kisa'), contains('en az 10'));
      expect(await auth.confirmReset('mehmet@ornek.com', '000000', 'yepyeni-bir-sifre'), 'Kod hatalı ya da süresi dolmuş.');
      expect(server.requests.where((r) => r == 'POST api/hesap/sifre-yenile'), hasLength(1)); // biçimce hatalı olanlar gitmez

      expect(await auth.confirmReset('mehmet@ornek.com', ' $code ', 'yepyeni-bir-sifre'), isNull);
      await expectLater(api.call('GET', 'api/ben'), throwsA(isA<SessionLost>()));
      expect(await auth.signIn('mehmet@ornek.com', 'yepyeni-bir-sifre'), isNull);
    });
  });

  group('güvenlik', () {
    test('yayın derlemesi düz HTTP sunucuya bağlanmaz', () {
      expect(() => ApiClient('http://api.test', vault, release: true), throwsStateError);
      expect(ApiClient('https://api.test', vault, release: true), isNotNull);
    });

    test('çıkışta jeton önce silinir; arada biten yenileme jetonu geri yazmaz', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      server.expireAccess();
      final pending = expectLater(api.call('GET', 'api/ben'), throwsA(isA<SessionLost>())); // yenileme başladı
      await api.logout();
      await pending;
      expect((vault.value, api.session), (null, null));
    });

    test('yolda olan yenileme çıkıştan sonra biterse jetonu geri yazmaz', () async {
      await api.login('mehmet@ornek.com', 'uzun-bir-sifre');
      server
        ..expireAccess()
        ..holdRefresh = Completer<void>();
      final pending = expectLater(api.call('GET', 'api/ben'), throwsA(isA<SessionLost>()));
      while (!server.requests.contains('POST api/hesap/yenile')) {
        await Future<void>.delayed(Duration.zero);
      }

      await api.logout();
      server.holdRefresh!.complete();
      await pending;

      expect((vault.value, api.session), (null, null));
    });

    test('çıkışta bu hesabın telefondaki kişisel verisi silinir, yerel kipinki kalır', () async {
      final ledger = await signedIn();
      await ledger.saveEmployee(
        Employee(companyId: companyId, name: 'Ali Veli', tckn: '10000000146', gross: 30000, start: DateTime(2026, 1, 1)),
      );
      await local.saveRecord(
        'employees',
        'yerel',
        Employee(companyId: 'yerel-firma', name: 'Yerel Kişi', gross: 30000, start: DateTime(2026, 1, 1)).toMap(),
      );
      await ledger.saveDoc(receipt(status: DocStatus.draft).copyWith(imagePath: () => '/yok/foto.jpg'));
      expect(ledger.employeesOf(companyId), hasLength(1));

      await ledger.signOut();

      final left = await local.records('employees');
      expect(left.map((r) => r.$1), ['yerel']);
      expect((await local.settings()).keys.where((k) => k.startsWith('api.')), isEmpty);
    });

    test('hesap şifreyle silinir; yanlış şifrede hesap kalır', () async {
      final ledger = await signedIn();
      expect(await ledger.deleteAccount('yanlis'), 'Şifre yanlış.');
      expect(ledger.cloud, isTrue);

      expect(await ledger.deleteAccount('uzun-bir-sifre'), isNull);
      expect((ledger.cloud, vault.value), (false, null));
      expect(server.users.containsKey('mehmet@ornek.com'), isFalse);
    });
  });

  group('belgeler', () {
    test('girişte mükellef rolü ve firması kendiliğinden seçilir, firma bilgisi sunucudan gelir', () async {
      final ledger = await signedIn();
      expect((ledger.api, ledger.role, ledger.myCompany?.id), (true, Role.client, companyId));
      expect((ledger.myCompany!.name, ledger.myCompany!.hasCar), ('Deniz Gıda', true));
      expect(ledger.canDeleteCompany(ledger.myCompany!), isFalse); // firma müşavirin
    });

    test('yeni belge tek istekte gönderilir; kimliği sunucu verir, telefonunki istek kimliği olur', () async {
      final ledger = await signedIn();
      final id = await ledger.saveDoc(receipt());

      expect(id, startsWith('d')); // sunucunun kimliği
      expect(server.requests.where((r) => r.startsWith('POST api/firmalar')), ['POST api/firmalar/$companyId/belgeler']);
      expect(server.docs[id]!['status'], 'sent');
      expect(ledger.doc(id)!.status, DocStatus.sent);
    });

    test('soru gelen belge düzeltilip yeniden gönderilir: önce düzeltme, sonra gönderme, sürümler doğru', () async {
      final ledger = await signedIn();
      final id = await ledger.saveDoc(receipt());
      server.docs[id]!
        ..['status'] = 'question'
        ..['note'] = 'Tutar 1.250 olmalı'
        ..['version'] = 500;
      await _store(ledger).sync();
      await ledger.load();
      expect(ledger.doc(id)!.note, 'Tutar 1.250 olmalı');
      server.requests.clear();

      final d = ledger.doc(id)!;
      await ledger.saveDoc(d.copyWith(total: () => 1250, lines: [VatLine.fromGross(10, 1250)]));
      await ledger.setStatus([id], DocStatus.sent);

      expect(server.requests, ['PUT api/belgeler/$id', 'GET api/belgeler/$id', 'POST api/belgeler/$id/gonder', 'GET api/belgeler/$id']);
      expect((server.docs[id]!['status'], server.docs[id]!['total']), ('sent', 1250));
      expect(ledger.doc(id)!.status, DocStatus.sent);
    });

    test('tek kayıtta hem düzeltme hem gönderme: gönderme düzeltmenin verdiği yeni sürümle yapılır', () async {
      final ledger = await signedIn();
      final id = await ledger.saveDoc(receipt(status: DocStatus.draft));
      server.requests.clear();

      await ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 1300, status: DocStatus.sent));

      expect(server.requests, ['PUT api/belgeler/$id', 'POST api/belgeler/$id/gonder', 'GET api/belgeler/$id']);
      expect((server.docs[id]!['status'], server.docs[id]!['total']), ('sent', 1300));
    });

    test('gönderilmiş belgeyi düzeltme sunucunun iletisiyle reddedilir', () async {
      final ledger = await signedIn();
      final id = await ledger.saveDoc(receipt());
      await expectLater(
        ledger.saveDoc(ledger.doc(id)!.copyWith(total: () => 5)),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('gönderilmiş'))),
      );
    });

    test('taslak sürümüyle silinir; yüklenmemiş görüntü dosyası da silinir', () async {
      final ledger = await signedIn();
      final photo = jpegFile();
      server.failImages = true;
      final id = await ledger.saveDoc(receipt(status: DocStatus.draft).copyWith(imagePath: () => photo.path));
      // Belge kaydedildi ama görüntü yüklenemedi (sürüm çakışması gibi): kopya telefonda bekler.
      expect(server.docs[id]!.containsKey('imagePath'), isFalse);
      expect((photo.existsSync(), ledger.doc(id)!.imagePath, server.docs[id]!['hasImage']), (true, photo.path, false));

      final version = server.docs[id]!['version'];
      await ledger.deleteDoc(id);
      expect(server.requests.last, 'DELETE api/belgeler/$id?surum=$version');
      expect((server.docs.containsKey(id), ledger.doc(id)), (false, null));
      expect(photo.existsSync(), isFalse);
    });

    test('görüntü EXIF atılarak yüklenir; telefondaki kopya silinir, görüntü sunucudan okunur', () async {
      final ledger = await signedIn();
      final photo = jpegFile();
      expect(img.decodeJpg(photo.readAsBytesSync())!.exif.imageIfd.make, 'Telefon Marka');

      final id = await ledger.saveDoc(receipt().copyWith(imagePath: () => photo.path));

      final sent = img.decodeJpg(server.images[id]!)!;
      expect((sent.exif.isEmpty, sent.width, sent.height), (true, 8, 4)); // yön piksellere işlendi
      expect(server.requests.where((r) => r.startsWith('PUT')), [
        'PUT api/belgeler/$id/gorsel?surum=${(server.docs[id]!['version']! as int) - 1}',
      ]);
      expect(photo.existsSync(), isFalse);
      final d = ledger.doc(id)!;
      expect((d.imagePath, d.hasImage), (null, true));
      expect(await ledger.image(d), server.images[id]);
      expect((await local.settings()).keys.where((k) => k.startsWith('api.img.')), isEmpty);
    });

    test('görüntü yüklenemezse telefonda kalır, sonraki eşitlemede yüklenir', () async {
      final ledger = await signedIn();
      final photo = jpegFile();
      final id = await ledger.saveDoc(receipt().copyWith(imagePath: () => photo.path));
      server.images.remove(id);
      server.docs[id]!['hasImage'] = false;
      // Bir sonraki yükleme denemesi için bekleyen görüntüyü geri koy; ilk deneme ağsız.
      final again = jpegFile();
      await local.setSetting('api.img.$id', again.path);
      server.offline = true;
      await _store(ledger).sync();
      expect(again.existsSync(), isTrue);

      server.offline = false;
      await _store(ledger).sync();
      expect((server.images.containsKey(id), again.existsSync()), (true, false));
    });

    test('onaylanmış belgenin görüntüsü değiştirilmez; kopya telefonda kalır', () async {
      final ledger = await signedIn();
      final id = await ledger.saveDoc(receipt());
      server.docs[id]!['status'] = 'approved';
      await _store(ledger).sync();
      final photo = jpegFile();
      await local.setSetting('api.img.$id', photo.path);
      await _store(ledger).sync();
      expect((server.images.containsKey(id), photo.existsSync()), (false, true));
      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
    });

    test('sunucuya giden ve gelen belge aynı (kalemler, satırlar, emin olunmayan alanlar)', () {
      final d = receipt().copyWith(
        id: 'b1',
        direction: Direction.sale,
        items: const [InvoiceItem(name: 'Danışmanlık', qty: 2, price: 500, rate: 20)],
        partyAddress: 'Moda Cad. 1',
        partyTaxOffice: 'Kadıköy',
        note: () => 'not',
      );
      final back = docFromJson({
        ...fieldsJson(d),
        'id': 'b1',
        'companyId': companyId,
        'status': 'sent',
        'source': 'ocr',
        'note': 'not',
        'createdAt': DateTime(2026, 12, 7).toUtc().toIso8601String(),
        'version': 1,
      });
      expect(back.toMap(), d.toMap());
      expect(fieldsJson(d)['date'], '2026-12-03');
    });

    test('hesap ayarları yerel kiple karışmaz, çıkışta silinir', () async {
      await local.setSetting('role', 'advisor'); // yerel kipteki rol
      final ledger = await signedIn();
      expect(ledger.role, Role.client);

      await ledger.signOut();
      expect(ledger.cloud, isFalse);
      expect(ledger.role, Role.advisor);
      expect((await local.settings()).keys.where((k) => k.startsWith('api.')), isEmpty);
      expect(vault.value, isNull);
    });
  });

  group('belge istekleri', () {
    test('mükellef isteği görür, belgeyle ya da notla yanıtlar; başka firmanın isteği görünmez', () async {
      final other = server.addCompany('Başka Firma');
      final withDoc = server.addRequest(companyId, 'Kasım kira faturası', note: 'Kasım ayının', due: '2026-12-20');
      final withNote = server.addRequest(companyId, 'Banka ekstresi');
      server.addRequest(other, 'Gizli istek');
      final ledger = await signedIn();

      final list = await ledger.requests(companyId);
      expect(list.map((r) => r.title), ['Kasım kira faturası', 'Banka ekstresi']);
      final first = list.first;
      expect((first.open, first.note, first.due), (true, 'Kasım ayının', DateTime(2026, 12, 20)));
      expect(server.requests.last, 'GET api/istekler?firma=$companyId');

      // Boş yanıt ve sıradaki (sunucuda olmayan) belge kabul edilmez; sıradaki belge seçilecekler arasında yok.
      expect(await ledger.answerRequest(first), 'Bir belge seçin ya da not yazın.');
      server.offline = true;
      final queued = await ledger.saveDoc(receipt());
      server.offline = false;
      expect(ledger.answerableDocs(companyId).map((d) => d.id), isNot(contains(queued)));
      await _store(ledger).sync();
      // Liste yenilenmeden önce eski (sıradaki) kimlik seçilemez; yenilenince sunucu kimliğiyle gelir.
      expect(ledger.answerableDocs(companyId), isEmpty);
      await ledger.load();
      final sent = ledger.docsOf(companyId).single.id!;
      expect(server.docs.keys, [sent]);
      expect(ledger.answerableDocs(companyId).map((d) => d.id), [sent]);

      expect(await ledger.answerRequest(first, documentId: sent), isNull);
      expect((server.docRequests[withDoc]!['status'], server.docRequests[withDoc]!['documentId']), ('answered', sent));
      // Eski sürümle ikinci yanıt reddedilir (sunucu iletisi gösterilir).
      expect(await ledger.answerRequest(first, reply: 'tekrar'), contains('değişti'));

      final note = (await ledger.requests(companyId)).firstWhere((r) => r.id == withNote);
      expect(await ledger.answerRequest(note, reply: '  Bu ay hareket yok.  '), isNull);
      expect(server.docRequests[withNote]!['reply'], 'Bu ay hareket yok.');
      expect((await ledger.requests(companyId)).where((r) => r.open), isEmpty);
    });

    test('telefondaki kipte istek yok; bilinmeyen durum yanıtlanamaz sayılır', () async {
      final phone = Ledger(local, null);
      expect(await phone.requests('c1'), isEmpty);
      expect(await phone.answerRequest(DocRequest.fromJson(const {'id': 'r1', 'companyId': 'c1', 'title': 'x', 'status': 'open', 'version': 1})),
          'Önce hesapla giriş yap.');
      expect(DocRequest.fromJson(const {'id': 'r1', 'companyId': 'c1', 'title': 'x', 'status': 'archived', 'version': 1}).open, isFalse);
    });
  });
}

ApiStore _store(Ledger ledger) => ledger.storeForTest as ApiStore;
