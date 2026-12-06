# Mizan: Test ve Güvenlik Kaydı

Mizan için yapılan test ve güvenlik çalışmasının kaydı (Aralık 2026). Genel yöntem ve diğer uygulamalarda
kullanılacak kontrol listesi: [../GUVENLIK_VE_TEST_REHBERI.md](../GUVENLIK_VE_TEST_REHBERI.md).

## Testleri çalıştırma

| Ne | Komut |
|---|---|
| Birim ve widget testleri (167 test, 1 bilerek atlanıyor) | `flutter test` |
| Fiş/fatura okuma, cihazda (6 belge × 3) | `python tool/make_fixtures.py <geçici klasör>` (Pillow, qrcode gerekir), sonra `flutter test integration_test/scan_test.dart -d <cihaz>` |
| Gerçek fiş fotoğrafları, cihazda (Commons, 2 belge × 3) | `python tool/real_fixtures.py`, sonra `flutter test integration_test/real_scan_test.dart -d <cihaz>` |
| İnternet veri seti, 30 fiş/fatura (Commons + CORD) | `python tool/receipts_dataset.py download`, `embed`, cihaz testi `integration_test/dataset_ocr_test.dart`, `collect`, sonra `flutter test test/dataset_test.dart` (ayrıntı betiğin başında) |
| Web müşavir masası (örnek verilerle) | `flutter build web`, `build/web` klasörünü yerelde sun (ör. `python -m http.server`); bulut için derlemeye `--dart-define=FIREBASE_WEB_APP_ID=... --dart-define=FIREBASE_WEB_API_KEY=...` |
| Çıkışta önbellek ve dosya temizliği, cihazda gerçek Firebase | `flutter test integration_test/signout_test.dart -d <cihaz>` |
| Firma ve hesap silme, canlı kurallarla | `flutter test integration_test/account_delete_test.dart -d <cihaz>` |
| Kural saldırı denemesi (58 durum) | `MIZAN_TEST_PASSWORD=... node tool/rules_attack.mjs android/app/google-services.json` |
| Kuralları yükleme | `firebase deploy --only firestore:rules` |

Notlar:
- `integration_test/fixtures.g.dart` ve `real.g.dart` üretilen dosyalardır, git dışındadır (gerçek fotoğraflar CC BY-SA 4.0).
- App Check zorunlu kılınınca cihaz testleri için emülatörün hata ayıklama jetonu konsola eklenmeli.

## Ne yapıldı

**Doğruluk testleri** (`test/scenarios_test.dart`)
- 5 farklı fiş: akaryakıt, lokanta, eczane, kırtasiye, otopark.
- Karekod ve kötü niyetli karekod girdileri; 2000 rastgele girdi.
- 5 tohumlu, 200 işlemlik senaryolar. Her senaryoda denetlenenler:
  - Mizan ve bilanço denkliği.
  - KDV özeti ile 191/391 hesaplarının uyumu, devreden KDV zinciri.
  - Cari toplamı ile 120 + 320 hesaplarının uyumu.
  - Bordro eşitlikleri.
  - UBL-TR çıktısının geçerli XML olması.
  - CSV dosyasının biçimi.

**Cihazda bulunan OCR hataları (düzeltildi)**
- Ondalıktan sonra boşluk.
- `N0` okunan fiş/Z no.
- Eğik fotoğrafta satır birleştirme (`lib/domain/ocr_rows.dart`).

**Gerçek fiş fotoğraflarında bulunan OCR hataları** (`test/real_ocr_test.dart`; üretilmiş fişlerde hiç çıkmamıştı)
- Çizgili sıfırlı (Ø) yazıcı: sıfır 8 ya da 9 okunuyor (`98/82/2816`, `*4,98`). Geçersiz tarih ve KDV ile tutmayan tutar, 8/9 → 0 adaylarıyla onarılıyor; yalnız tek aday tutarsa. Onarılan alan "emin değil" işaretli.
- Nokta vuruşlu baskı: virgül `:` okunuyor (`15:99`); saat olamayan değer tutar sayılıyor. "Toplam" etiketleri hiç okunmuyor: toplam ödeme satırından, oran metindeki KDV tutarından bulunuyor.
- `TOP` ve tek başına `KDV` (OCR'da `KDŲ`) etiketleri.
- Onarılamayanlar: geçerli ama yanlış okunan yıl (2018 → 2012) ve `B047` okunan fiş no. Bunları kullanıcı fotoğrafla karşılaştırarak düzeltir.

**İnternet veri seti** (`test_data/receipts/manifest.json`: kaynak, lisans, yazar, beklenen değer; görseller git dışı)
- 30 belge: 23 Commons fotoğrafı (Türkiye, Almanya, Fransa, Polonya, Hırvatistan, ABD, Kanada, Ürdün, Hindistan, Endonezya; fiş, adisyon, fatura, el yazısı, 1939 faturası), 6 CORD fişi.
- Ölçüt: alan başına doğru / işaretli (boş ya da "emin değil") / sessiz yanlış. Sessiz yanlış 0 olmalı; doğru sayısı mandalla korunur.
- Başlangıç: toplam 1 doğru, 1 sessiz yanlış; tarih 5 doğru, 1 sessiz yanlış. Sonra: toplam 12, tarih 13 doğru, sessiz yanlış 0.
- Eklenenler: yabancı toplam etiketleri (TOTAL, SUMME, SUMA, MONTANT DÛ, BALANCE DUE), ISO / 2 haneli yıllı / İngilizce aylı tarih, VISA/CARD ödeme satırı, kalemle doğrulanamayan toplamın metinde iki kez geçme şartı, kötü okumada tarihin de işaretlenmesi.
- Bilerek okunmayanlar: kuruşsuz ya da 3 ondalıklı para birimleri (rupi, dinar), el yazısı, çok uzaktan çekim, ABD tarihi (ay/gün). Bunlar işaretli kalır, uydurulmaz.

**Güvenlik ve yayın hazırlığı**

| Commit | İş |
|---|---|
| ef70303 | Kurallar: tek kullanımlık davet, başka firmaya yazma engeli, alan beyaz listesi; CSV formül enjeksiyonu; Android yedeği kapalı; şifre politikası |
| 02fd5e8 | Çıkışta Firestore önbelleği ve paylaşım dosyaları silinir; görsel yolu buluta gitmez |
| 0acb94d | Genel hata yönetimi |
| 5a2e29e | Firebase açılamazsa yerel kip |
| de28a10 | Bilinmeyen alanların korunması (usedInvite hatası) |
| 5c3567d | Görselin telefon kopyasının silinmesi |
| 2ccf18a | Firma silme (alt kayıtlarla, VUK 5 yıl uyarısı) |
| 6e50d7e | Hesap silme |
| 3e5ef73 | Davet kodu 8 karakter |
| 8319c63 | App Check |
| 05a1c40 | Zorunlu güncelleme (`config/app.minBuild`) |
| 90e8492 | Aydınlatma metni ve kayıtta onay |
| 1754b10–9e14c23 | Bağımsız incelemenin bulgularının düzeltilmesi (aşağıda) |

**Bağımsız inceleme** 4 kritik, 9 riskli bulgu döndürdü. Düzeltilenler:
- Silinen fatura kalemleri kayıtta geri geliyordu.
- Görsel, sunucu onayından önce telefondan siliniyordu.
- Bulut kipinde açılıştaki temizlik, buluta ulaşmamış görselleri de siliyordu.
- Hesap silme, gönderilmemiş değişiklikleri kaybedebiliyordu.
- Firma silme sunucunun sonucunu beklemiyordu.
- Kurallar: müşavir firmayı devredebiliyor ve kodsuz üye ekleyebiliyordu; son üye firmayı sahipsiz bırakabiliyordu; alt kayıtlarda alan denetimi yoktu.
- Ondalık `minBuild` değeri okunmuyordu.

Bilerek bırakılan riskler:
- Müşavirsiz firmada mükellef müşavir daveti üretebiliyor (tasarım gereği).
- Önbellek silinemezse yalnız loga yazılıyor.
- App Check açılamazsa yalnız loga yazılıyor.
- OCR'da ondalık birleştirme nadiren yanlış birleştirme yapabilir.
- Kurallar için emülatör test takımı yok; yerine canlı saldırı betiği var.
- OCR aynı fişin farklı kodlanmış kopyasında rakam değiştirebiliyor (10.09 → 19.09). Fiş iki kez okunuyor (ikincisi 1,5 kat büyütülmüş kopya), farklı çıkan alan "kontrol et" oluyor; okuma süresi yaklaşık iki katı. Çok büyük fotoğraflarda ikinci kopya küçültülüyor, bu dal veri setinde ölçülmedi.

## Açık işler (yayından önce)

- **Firebase konsolu:**
  - App Check'i zorunlu yap (önce debug jetonu).
  - API anahtarını SHA-1 imzasıyla sınırla.
  - E-posta numaralandırma korumasını aç.
  - Blaze plan, bütçe uyarısı ve PITR yedeğini kur.
- **Hukuk:**
  - `lib/domain/privacy_text.dart` dosyasındaki köşeli parantezli alanları doldur.
  - Metni avukata onaylat, sonra `test/privacy_test.dart` içindeki yayın kapısı testini aç.
  - Yurt dışı aktarım için standart sözleşme ve Kurul'a bildirim.
- **Play:** gizlilik politikası ve hesap silme web adresleri, kademeli yayın.
- **Doğruluk:** müşavirin elle hesapladığı gerçek bordro, KDV-1 ve yevmiye örnekleri test olarak eklenecek. Mevcut testler yanlış oranı yakalamaz.
- **Aktarım şablonu:** "Fiş aktarımı" biçimi yaygın bir muhasebe programının Excel Veri Aktarımı yardım sayfasından tahmin edildi (alanlar, `;` ayraç, Fiş No + Fiş Tarihi gruplama, dosya başına 50 fiş, fiş başına 400 satır, Windows-1254). Gerçek programda "Şablon indir" ile alınan dosyayla karşılaştırılmalı; farklıysa müşavir "Dosya biçimi" ekranından düzeltir (`test/export_test.dart`, `test/export_layout_screen_test.dart`).
- **Hatırlatmalar:** telefonda kurulur (sunucu yok), sayılar uygulamanın son açıldığı andaki durumdur; 7 günden uzak hatırlatmada sayı yazılmaz. Android pil tasarrufu için bildirim 10.00–11.00 arasında düşer. Resmî tatil kaymaları hesaba katılmaz (`test/reminders_test.dart`).
- **Web paneli:** Firebase konsolunda projeye web uygulaması eklenmeli, verdiği `appId` ve `apiKey` derlemeye verilmeli (bkz. `lib/data/services/cloud_init.dart`). Yayın adresi Authentication > Yetkili alan adlarına eklenmeli. App Check zorunlu yapılmadan önce web için reCAPTCHA anahtarı eklenmeli, yoksa web bloklanır. Web'de fiş tarama yok; yalnız müşavir rolü açılır.
- **Temizlik:** ilk kırmızı canlı denemelerden kalan geçici test hesapları ve firmalar (mizan-test.dev) konsoldan silinmeli.
