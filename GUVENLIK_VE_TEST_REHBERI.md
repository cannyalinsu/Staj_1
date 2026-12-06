# Güvenlik ve Test Rehberi (tüm uygulamalar)

Mizan'da (FisOkuma_app) yayın öncesi yapılan test ve güvenlik çalışmasından çıkan, başka uygulamalarda da
uygulanacak yöntem ve kontrol listesi. Örnek kodun yeri her maddede yazılı; oradan kopyalanıp uyarlanabilir.
Mizan'a özel kayıt: [FisOkuma_app/TEST_VE_GUVENLIK.md](FisOkuma_app/TEST_VE_GUVENLIK.md).

## 1. Çalışma yöntemi

1. **İstekleri tek listeye yaz.** "Bitti" demek için ölçüt yazılı olmalı. Kod işi ile konsol/hukuk/uzman işini ayır.
2. **Küçük adım.** Her madde ayrı commit. Büyük tek commit kimse tarafından incelenemez.
3. **Önce kırmızı test.** Önce testi yaz, kodu boş bir taslakla (stub) bırak, testin kırmızı yandığını gör, sonra kodu yaz.
   Hiç kırmızı yanmamış test bir şey yakaladığını kanıtlamaz.
4. **Mutasyon kontrolü.** Test kod yazıldıktan sonra eklendiyse kodu geçici olarak bozup (ör. `must ?` → `false ?`)
   testin kırmızı yandığını gör, sonra geri al.
5. **Bağımsız inceleme.** Kodu yazmayan bir inceleme ajanı (ör. `caveman:cavecrew-reviewer`) ya da bir insan baksın.
   Mizan'da bu adım 4 kritik hata buldu; 3'ü aynı oturumda yazılmış koddaydı.
6. **Geri alma yolu.** Kurallar git'te sürümlü (tek komutla geri yüklenir), uygulama için zorunlu güncelleme,
   veri için yedek (PITR). Geri alma yoksa yayın kumardır.

Yayından önce 5 soru (birine "hayır" ise bekle): ne istendiği yazılı mı, iş küçük adımlara bölündü mü,
her test önce kırmızı yandı mı, yazandan başkası baktı mı, bozulursa geri alınabiliyor mu?

## 2. Test türleri

| Tür | Ne işe yarar | Mizan'daki örnek |
|---|---|---|
| Senaryo (tohumlu rastgele dünya) | 5 tohum × 200 işlem; her adımdan sonra değişmezler (borç = alacak, mizan denk, KDV özeti = 191/391, cari = 120+320) | `test/scenarios_test.dart` |
| Rastgele girdi (fuzz) | Bozuk/kötü niyetli girdilerle çökmeme (2000 deneme) | `scenarios_test.dart` karekod bölümü |
| Cihaz testi, üretilmiş görsellerle | Gerçek ML Kit okuması; görseller Python ile üretilip base64 olarak teste gömülür, her belge 3 kez okunup tutarlılık denetlenir | `tool/make_fixtures.py`, `integration_test/scan_test.dart` |
| Cihaz testi, gerçek fotoğraflarla | Üretilmiş görselin yakalamadığı hatalar (yazıcı yazı tipi, nokta vuruşlu baskı). Açık lisanslı fotoğraf (Commons) indirilir, depoya konmaz; ML Kit'in ham metni birim teste kopyalanır | `tool/real_fixtures.py`, `integration_test/real_scan_test.dart`, `test/real_ocr_test.dart` |
| İnternet veri seti ölçümü | Açık lisanslı 30 belge; beklenen değerler manifestte. Cihaz ham okumayı çıkarır, ölçüm cihazsız tekrarlanır. Ölçüt: doğru / işaretli / sessiz yanlış; sessiz yanlış 0, doğru sayısı mandal | `tool/receipts_dataset.py`, `integration_test/dataset_ocr_test.dart`, `test/dataset_test.dart` |
| Sahte Firestore | Bulut deposu mantığı, Firebase'siz | `fake_cloud_firestore`, `test/firestore_store_test.dart` |
| Sahte Firestore + kurallar | "Sunucu reddederse" yolları | `FakeFirebaseFirestore(securityRules: ..., authObject: Stream.value({'uid': 'u1'}))` |
| Bellekte SQLite | Yerel depo; `open({String? path})` ile `inMemoryDatabasePath` | `sqflite_common_ffi`, `test/delete_company_test.dart` |
| Canlı kural saldırısı | Yabancı/üye/müşavir hesaplarıyla REST üzerinden izin/red beklentisi, sonunda temizlik | `tool/rules_attack.mjs` (şifre `MIZAN_TEST_PASSWORD` ortam değişkeninden) |
| Cihazda gerçek Firebase | Geçici hesap açar, akışı uçtan uca dener, hesabı siler | `integration_test/signout_test.dart`, `account_delete_test.dart` |
| Widget testi | Akış kuralları (onaysız kayıt yok, güncelleme ekranı) | `test/privacy_test.dart`, `test/update_check_test.dart` |
| Yayın kapısı | Doldurulmamış alan kaldıysa kırmızı; şimdilik `skip` ile bekler | `privacy_test.dart` |

Dikkat edilecekler:
- Tutarlılık testleri (mizan denk vb.) **yanlış vergi oranını yakalamaz**; hesap tutarlı ama yanlış olur.
  Doğruluk için uzmanın elle hesapladığı gerçek örnekler test olarak eklenmeli.
- `fake_cloud_firestore` kurallarında `rules_version = '2';` satırı ve `create` sözcüğü desteklenmez (`read, update, write, delete, list` kullan).
- Canlı testlerde kimlikleri her çalıştırmada benzersiz yap (zaman damgası); sabit kimlik önceki çalıştırmanın verisiyle çakışır.
- Kırmızı yanan canlı test temizlik yapamaz; geride sahipsiz test verisi kalır. Temizliği `try/finally` ile kur.
- Test görselinin kendisi hatalı olabilir (Mizan'da karekod sayfanın dışına taşmıştı). Önce ham çıktıyı yazdır.
- Emülatör kendiliğinden kapanabilir: `adb devices` boşsa yeniden başlat.

## 3. Güvenlik kontrol listesi

### Firestore kuralları
- [ ] Her koleksiyon ve alt koleksiyonda alan beyaz listesi: `request.resource.data.keys().hasOnly([...])`. Listeyi modeldeki alanlarla aynı tut.
- [ ] Alt kayıtta firma kimliği yoldan doğrulanır: `request.resource.data.companyId == cid`. Okurken de kimliği yoldan al, belgedekine güvenme.
- [ ] Davet kodu tek kullanımlık: katılma ve kodun silinmesi aynı toplu yazmada, kuralda `!existsAfter(invitePath(code))`.
- [ ] Davet süresi sınırlı (`expiresAt <= request.time + 7 gün`), kod biçimi kuralda zorunlu (`code.matches('^[A-HJ-NP-Z2-9]{8}$')`, 32^8 olasılık).
- [ ] Yetkili rolün de sınırı var: müşavir firmayı başkasına devredemez, kodsuz üye ekleyemez (`memberUids.hasOnly(resource.data.memberUids)`).
- [ ] Hiçbir yol kaydı sahipsiz bırakmaz (son üye ayrılamaz; önce silmeli).
- [ ] Onaylanmış kayıt ve kanıt (görsel) yalnız yetkili tarafından değiştirilir.
- [ ] Uygulama ayarı belgesi (`config/app`) herkesçe okunur, yazmaya kapalıdır.
- [ ] Her kural değişikliğinde canlı saldırı betiği: önce yeni saldırılar eski kurallara karşı (kırmızı), sonra yükle, sonra 0 açık.

### İstemci (uygulama)
- [ ] Genel hata yönetimi: `FlutterError.onError`, `PlatformDispatcher.instance.onError`, canlıda `ErrorWidget.builder` Türkçe mesaj, canlıda `debugPrint` susar. → `lib/ui/core/error_handling.dart`
- [ ] Firebase açılamazsa çökme yok, yerel kip. → `tryCloud` (`auth_service.dart`)
- [ ] App Check: canlıda Play Integrity, hata ayıklamada debug sağlayıcı. → `cloud_init.dart`
- [ ] Zorunlu güncelleme: `config/app.minBuild` (`num` kabul et, bağlantı yoksa kilitleme). → `update_check.dart`
- [ ] Eski sürüm yeni alanları silmesin: bilinmeyen alanlar `extra` içinde saklanıp geri yazılır. Bilinen alan listesi koşullu yazılan alanları (`if (x.isNotEmpty) 'x': ...`) da içermeli, yoksa silinen değer geri gelir.
- [ ] CSV dışa aktarımda formül enjeksiyonu: `= + - @ \t \r` ile başlayan hücreye `'` ekle.
- [ ] Android: `allowBackup="false"`, `fullBackupContent="false"`, `dataExtractionRules` tüm alanları dışlar.
- [ ] Şifre politikası: en az 8 karakter, harf + rakam (istemcide ve konsolda).
- [ ] Çıkışta: önce gönderilmemiş yazmaları bekle (`waitForPendingWrites` + süre), varsa uyar; sonra `terminate()` + `clearPersistence()`, paylaşım dosyalarını sil.
- [ ] Paylaşılan dosyalar ayrı klasörde; açılışta, çıkışta ve her yeni paylaşımda temizlenir.
- [ ] Telefondaki dosya yolu buluta yazılmaz.
- [ ] Buluta yüklenen dosyanın telefon kopyası **yalnız sunucu onayından sonra** silinir; kuyruğa girmesi yetmez.
- [ ] Silme işlemleri sunucu sonucunu bekler; çevrimdışıyken yarım silme yapılmaz; başarısızsa kullanıcıya söylenir.
- [ ] Firestore alt koleksiyonları kendiliğinden silmez: önce alt kayıtlar, en son üst belge (kurallar üst belgeyi okur).
- [ ] Hesap silme (Play zorunlu kılıyor): şifreyle yeniden doğrulama, sorumlusu olunan kayıt varsa önce onlar, üyeliklerden çıkış, ayarlar, Auth hesabı, önbellek.

### Firebase konsolu
- [ ] App Check zorunlu (önce emülatörün debug jetonunu ekle; logcat'te `DebugAppCheckProvider`).
- [ ] API anahtarı uygulamanın SHA-1 imzasına kısıtlı.
- [ ] E-posta numaralandırma koruması ve şifre politikası açık.
- [ ] Blaze plan, bütçe uyarısı, Firestore yedeği (PITR).

## 4. KVKK / GDPR: veri yaşam döngüsü

Kişisel veri yalnız modelde değil, bütün hattadır. Her uygulama için bu tabloyu doldur: veri nereden girer, nerede durur,
ne kadar kalır, kim erişir, silinince her katmandan gider mi?

| Katman | Veri | Saklama | Silme yolu |
|---|---|---|---|
| Telefondaki dosyalar | | | |
| Yerel veritabanı | | | |
| Bulut veritabanı (bölge?) | | | |
| Bulut önbelleği (telefonda) | | | |
| Giriş hizmeti (Firebase Auth ABD'de işleyebilir) | | | |
| Loglar / hata izleme | | | |
| Paylaşılan / dışa aktarılan dosyalar | | | |
| Yedekler | | | |

Ayrıca:
- [ ] Aydınlatma metni KVKK 10. madde öğelerini içerir: veri sorumlusu, amaç, hukuki sebep (5. madde), toplama yöntemi, aktarım ve yurt dışı aktarım, saklama süresi, 11. madde hakları. → `lib/domain/privacy_text.dart` (taslak; avukat onayı gerekir)
- [ ] Silme ile yasal saklama çelişmesin (ör. VUK 5 yıl): hesap silinir, işin kaydı yükümlülüğü olanda kalır.
- [ ] Başkalarına ait veri (personel, karşı taraf) varsa veri sorumlusu/işleyen rolleri yazılı.
- [ ] Yurt dışı aktarım: standart sözleşme, imzadan sonra 5 iş günü içinde Kurul'a bildirim.
- [ ] Yapay zekâ eklenirse: model sağlayıcısı, embedding, vektör veritabanı, prompt logları ve önbellek de tabloya girer; maskeleme tek başına yetmez.

## 5. Sık yapılan hatalar (Mizan'da gerçekten çıkanlar)

- Kullanılmış davet koduyla yabancı firmaya katılabiliyordu (kod tek kullanımlık değildi).
- Başka firmanın kimliğiyle belge yazılabiliyordu.
- Model `set()` ile yazılınca sunucunun eklediği alan (`usedInvite`) siliniyor, kurallar yazmayı reddediyordu (düzenleme sessizce kayboluyordu).
- Koşullu yazılan alanlar bilinen alan listesinde yoktu; silinen fatura kalemleri geri geliyordu.
- Görselin telefon kopyası yükleme kuyruğa girer girmez siliniyordu; sunucu reddedince görsel kayboluyordu.
- OCR: ondalıktan sonra boşluk (`*2.169, 15`), `N0` okunan fiş no, eğik fotoğrafta tutarın ayrı satıra düşmesi.
- OCR (yalnız gerçek fotoğrafta): çizgili sıfırın 8/9 okunması, nokta vuruşlu baskıda virgülün `:` okunması ve etiketlerin hiç okunmaması. Üretilmiş test görseli tek başına yetmez.
