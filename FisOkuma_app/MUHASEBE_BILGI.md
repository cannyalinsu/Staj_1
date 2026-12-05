# Muhasebe Bilgi Notu (fiş/fatura okuma uygulaması için)

Uygulamayı yazarken başvurulacak alan bilgisi. Rakamlar yıla bağlıdır: her satırda yıl ve
kaynak var. **Durum** sütunu: `resmî` = resmî metinden okundu, `ikincil` = meslek sitesi/
bülten, resmî metinle doğrulanmalı. Son güncelleme: 2026-12-05.

> Uygulama vergi danışmanlığı yapmaz. Hesap önerileri taslaktır; son kararı müşavir verir.
> Belirsiz kurallar (aşağıda ⚠ ile) kodda **ayar** olmalı, sabit kodlanmamalı.

---

## 1. Temel kavramlar

### Mükellef ve defter türleri
| Tür | Defter | Kayıt mantığı |
|---|---|---|
| 1. sınıf tüccar (şirketler, hadleri aşan şahıslar) | Bilanço esası: yevmiye, kebir (büyük defter), envanter | Çift taraflı kayıt, tekdüzen hesap planı |
| 2. sınıf tüccar (hadlerin altı) | İşletme hesabı defteri | Gider / hasılat sütunları, hesap kodu yok |
| Serbest meslek (avukat, doktor, müşavir…) | Serbest meslek kazanç defteri | Tahsil esası: gider / hasılat |
| Basit usul | Defter yok, belge saklar | — |

- Defterler çoğunlukla **e-defter** (bilanço esası) ya da **Defter Beyan Sistemi** (işletme/
  serbest meslek) üzerinden tutulur.
- **Çift taraflı kayıt:** her işlemde borç toplamı = alacak toplamı. Varlık ve gider hesapları
  borçla artar; kaynak, borç ve gelir hesapları alacakla artar.
- **KKEG** (kanunen kabul edilmeyen gider): ticari kârdan düşülemeyen gider. Kayda girer ama
  vergi matrahına eklenir; ayrı izlenmeli.

### Uygulamayı ilgilendiren takvim (genel bilgi, ikincil)
- KDV beyannamesi: izleyen ayın 28'i. Muhtasar/MUHSGK: izleyen ayın 26'sı.
- Belgeler 5 yıl saklanır (VUK 253). Kayıtlar gecikmeden işlenmeli (VUK 219: 10 gün).
- Ay sonu müşavirin işi: o ayın tüm alış/satış belgelerini topla, kaydet, KDV'yi hesapla.
  → Uygulamanın asıl değeri: **ay sonundan önce belgelerin eksiksiz ve okunmuş gelmesi.**

---

## 2. Belge türleri

| Belge | Nasıl tanınır | Gider yazılır mı | KDV indirilir mi |
|---|---|---|---|
| **e-Fatura** | Karekod, ETTN, "e-Fatura" ibaresi, no `ABC2026000000001` | Evet | Evet |
| **e-Arşiv fatura** | Karekod, senaryo `EARSIVFATURA` | Evet | Evet |
| **Kağıt fatura** | Matbu seri-sıra no | Evet | Evet |
| **ÖKC (yazar kasa) fişi** | "FİŞ NO", "Z NO", "EKÜ NO", "TOPKDV", "TOPLAM", MF kodu | Fatura sınırı altındaki işletme giderlerinde evet | KDV ayrıca gösterilmişse ve kanuni deftere kaydedilmişse evet (KDV GUT III/C-5) ⚠ |
| **Z raporu** | Gün sonu raporu, satıcının kendi satışı | Satış kaydı | Hesaplanan KDV |
| **Perakende satış fişi** (ÖKC dışı) | Elle düzenlenen fiş | Sınır altı evet | Fatura nizamında değilse hayır |
| **Gider pusulası** | Vergi mükellefi olmayandan alım | Evet | Hayır |
| **SMM / e-SMM** | Serbest meslek makbuzu, stopaj satırı | Evet | Evet |
| **Müstahsil makbuzu / e-MM** | Çiftçiden alım, stopaj | Evet | — |
| **İrsaliye** | Mal sevki | Kayıt belgesi değil | — |
| **Banka dekontu, bilet** | — | Duruma göre | Duruma göre |

**Kural:** Tutarı fatura sınırını (2026: 12.000 TL) aşan alım fişle belgelenemez, fatura
gerekir. Uygulama böyle fişi **uyarıyla** işaretlemeli.

---

## 3. Fiş (ÖKC) okuma

### Fişte aranacak alanlar ve etiketler
| Alan | Tipik etiket / desen | Not |
|---|---|---|
| Satıcı ünvan, adres | Fişin ilk 2–4 satırı | Büyük harf, ünvan sonu "LTD. ŞTİ.", "A.Ş." |
| Vergi dairesi + VKN/TCKN | `V.D.`, `VKN`, `VERGİ NO`, 10 ya da 11 hane | Kontrol hanesiyle doğrula (§5) |
| Tarih | `TARİH` + `dd.MM.yyyy` ya da `dd/MM/yyyy` | |
| Saat | `SAAT` + `HH:mm` | |
| Fiş no | `FİŞ NO` | Mükerrer kontrolünde anahtar |
| Z no, EKÜ no | `Z NO`, `EKÜ NO` | |
| Kalemler | `ÜRÜN ADI ... %20 *125,00` | Oran `%1 / %10 / %20`, tutar `*` önekli |
| KDV toplamı | `TOPKDV` ya da `KDV` | Oran başına ayrı satır olabilir |
| Genel toplam | `TOPLAM` ya da `TOP` | `*` önekli |
| Ödeme | `NAKİT`, `KREDİ KARTI`, `K.KARTI` | Hesap seçimine etki eder (100 / 108 / 300) |
| Cihaz | `MF` + seri no (YN ÖKC) | |

### Sayı ve metin biçimi
- Ondalık **virgül**, binlik **nokta**: `1.234,56`. Başta `*` olabilir: `*1.234,56`.
- OCR karışıklıkları: `0↔O`, `1↔I↔l`, `5↔S`, `8↔B`, `,↔.`, `İ↔I`, `Ş↔S`. Sayı alanlarında
  harfi rakama çevir, sonra doğrula.
- Etiketler Türkçe büyük harftir; karşılaştırmayı `tr` büyük harf dönüşümüyle yap (`i→İ`).

### Kaynaklar
- GİB YN ÖKC fiş ve e-belge biçimleri kılavuzu (taslak 16.12.2025):
  https://ynokc.gib.gov.tr/UploadedFiles/Files/yn-okc-fis-ve-e-belge-formatlari-kilavuz_taslak_16122025.pdf
- VUK Genel Tebliği 435 (ÖKC fişi zorunlu bilgileri, eski ama etiketler hâlâ geçerli).

---

## 4. Fatura okuma: karekod (önce bunu dene)

1 Eylül 2023'ten beri e-Fatura, e-Arşiv, e-SMM, e-MM ve e-irsaliyede karekod zorunlu. İçerik
**JSON**, okunursa OCR hatası olmaz. Kaynak: GİB Karekod Standardı Kılavuzu v1.1, Temmuz 2023
(**resmî**, metinden okundu):
https://ebelge.gib.gov.tr/dosyalar/kilavuzlar/Karekod_Standardi_Kilavuzu_V.1.1.pdf

### e-Fatura / e-Arşiv alanları
| Anahtar | Anlam |
|---|---|
| `vkntckn` | Gönderen (satıcı) VKN 10 hane / TCKN 11 hane |
| `avkntckn` | Alıcı VKN/TCKN |
| `senaryo` | `TEMELFATURA`, `TICARIFATURA`, `EARSIVFATURA`, `IHRACAT`, `KAMU`, `YOLCUBERABERFATURA`, `HKS`… |
| `tip` | `SATIS`, `IADE`, `TEVKIFAT`, `TEVKIFATIADE`, `ISTISNA`, `OZELMATRAH`, `IHRACKAYITLI` |
| `tarih` | `yyyy-MM-dd` |
| `no` | 16 karakter: 3 alfanümerik birim kodu + 4 hane yıl + 9 hane sıra (`GIB2026000000001`) |
| `ettn` | UUID |
| `parabirimi` | `TRY`, `USD`, `EUR` |
| `malhizmettoplam` | Mal/hizmet toplamı |
| `kdvmatrah(20)` | Oran başına matrah; oran parantez içinde, her oran ayrı anahtar |
| `hesaplanankdv(20)` | Oran başına KDV |
| `vergidahil` | Vergiler dahil toplam |
| `odenecek` | Ödenecek tutar |

Kılavuzdaki örnek (e-Arşiv):
```json
{"vkntckn":"1111111111","avkntckn":"1111111111","senaryo":"EARSIVFATURA","tip":"SATIS",
 "tarih":"2022-08-17","no":"GIB2022000000011","ettn":"04e26a62-7c00-45d0-968c-6f7c60834525",
 "parabirimi":"TRY","malhizmettoplam":"500.00","kdvmatrah(8)":"500.00",
 "hesaplanankdv (8)":"40.00","vergidahil":"540.00","odenecek":"540.00"}
```
**Ayrıştırırken dikkat:**
- Örnekte bile `"hesaplanankdv (8)"` boşluklu yazılmış. Anahtarları boşluksuz ve küçük harfle normalize et.
- Oran `(20)`, `(20.00)`, `(%20)` biçiminde gelebilir. Sayıyı regex ile çek.
- Tutarlar `.` ondalıklı string. Yazılımdan yazılıma alan adları sapabilir; bilinmeyen anahtarları koru.
- **Ünvan karekodda yok.** VKN'den ünvanı bulmak için daha önce kaydedilmiş cari listesine bak; yoksa
  OCR ile faturanın üst kısmından al.

### e-SMM ek alanları
`brutucret`, `tahsilkdv`, `kdvtevkifat`, `gvstopaj`, `kdvtutari`, `netucret`, `tahsilat`.

### Karekod yoksa
OCR'la. Faturada `ETTN`, `Fatura No`, `Fatura Tarihi`, `VKN`, `Mal Hizmet Toplam Tutarı`,
`Hesaplanan KDV(%20)`, `Vergiler Dahil Toplam Tutar`, `Ödenecek Tutar` etiketlerini ara.
Tevkifatlı faturada `KDV Tevkifat (5/10)` satırı olur.

---

## 5. Doğrulama kuralları

### VKN (10 hane) kontrol hanesi
```
d = 10 rakam
toplam = 0
i = 0..8 için:
  t = (d[i] + 9 - i) % 10
  v = (t * 2^(9 - i)) % 9
  t != 0 ve v == 0 ise v = 9
  toplam += v
geçerli = ((10 - toplam % 10) % 10) == d[9]
```

### TCKN (11 hane)
```
d[0] != 0
d[9]  == (((d0+d2+d4+d6+d8)*7 - (d1+d3+d5+d7)) % 10 + 10) % 10
d[10] == (d0+…+d9) % 10
```
`1111111111` (VKN) ve `11111111111` (TCKN) "nihai tüketici" yer tutucularıdır; geçerli say, işaretle.

### Tutar tutarlılığı (kuruş toleransı ±0,05 TL)
- Her oran için `matrah × oran / 100 ≈ KDV`.
- `Σ matrah + Σ KDV ≈ toplam`. Fişte KDV dahil fiyatlar: `KDV = toplam × oran / (100 + oran)`.
- Tutmuyorsa kayıt **kontrol kuyruğuna** düşer, otomatik onaylanmaz.

### Diğer kontroller
- **Mükerrer:** anahtar `VKN + belge no (ya da fiş no + Z no) + tarih + toplam`. e-belgede `ettn` tek başına yeter.
- **Tarih:** gelecekte olamaz; kapanmış döneme (KDV beyanı verilmiş ay) düşüyorsa uyar.
- **Fatura sınırı:** fiş toplamı > 12.000 TL (2026) ise "fatura alınmalıydı" uyarısı.
- **Alıcı kontrolü:** faturada `avkntckn` mükellefin kendi VKN'si değilse uyar (başkasının faturası).
- **Oran kontrolü:** oran {0, 1, 10, 20} dışında ise uyar (eski %8/%18 = 2023 öncesi belge).

---

## 6. Oranlar ve hadler (2026)

| Konu | 2026 değeri | Dayanak | Durum |
|---|---|---|---|
| KDV oranları | %1, %10, %20 (genel %20) | 7346 sayılı CK, 10.07.2023'ten beri; 2026'da değişiklik bulunamadı | ikincil |
| Fatura düzenleme sınırı (VUK 232) | 12.000 TL (2025: 9.900) | 588 Sıra No.lu VUK GT, RG 31.12.2025 | resmî (TÜRMOB bülteni) |
| Doğrudan gider yazılacak demirbaş (VUK 313) | 12.000 TL (2025: 9.900) | 588 VUK GT | resmî (TÜRMOB bülteni) |
| Şüpheli alacak (VUK 323) | 25.000 TL | 588 VUK GT | resmî (TÜRMOB bülteni) |
| Bilanço esası hadleri (VUK 177) | Alış 2.500.000 TL, satış 3.500.000 TL; iş hasılatı 1.200.000 TL; karma 2.500.000 TL | 588 VUK GT | alış/satış resmî; iş hasılatı ikincil |
| Yeniden değerleme oranı (2025) | %25,49 | 588 VUK GT | resmî (TÜRMOB bülteni) |
| e-Arşiv kağıt fatura sınırı | 3.000 TL; 2026'da bilanço esaslılarda tutar sınırı yok | e-Arşiv düzenlemesi | ikincil, çelişkili |
| e-Fatura geçiş haddi | Brüt satış 3.000.000 TL; e-ticaret, gayrimenkul, motorlu taşıt için 500.000 TL | VUK 509 | ikincil |
| Binek otomobil gideri | Giderlerin %70'i yazılır, %30'u KKEG | GVK 40/5 | ikincil |
| Binek kira sınırı | Aylık 46.000 TL (KDV hariç) | 332 Seri No.lu GVK GT, RG 31.12.2025 | ikincil |
| Binek ÖTV+KDV gider sınırı | 1.200.000 TL | 332 GVK GT | ikincil |
| Binek amortisman sınırı | 1.380.000 TL (ÖTV+KDV maliyete eklenmezse); 2.600.000 TL (eklenirse) | 332 GVK GT | ikincil |
| Gelir vergisi oranları | %15 / %20 / %27 / %35 / %40 | GVK 103, 332 GVK GT | ikincil |
| GV dilimleri, ücret | 190.000 / 400.000 / 1.500.000 / 5.300.000 TL | 332 GVK GT | ikincil |
| GV dilimleri, ücret dışı | 190.000 / 400.000 / 1.000.000 / 5.300.000 TL | 332 GVK GT | ikincil |
| Kurumlar vergisi | %25 | KVK 32 | ikincil |
| Stopaj | Serbest meslek %20, işyeri kirası %20, kâr payı %15, telif %17 | GVK 94 | ikincil |
| Damga vergisi | — | 71 Seri No.lu DV GT | **doğrulanmadı** |

### ⚠ Belirsiz ya da yoruma açık (ayar yap)
- **Binek araç %30 KKEG kısmının KDV'si** indirilebilir mi: görüşler farklı. Varsayılan:
  KDV'nin tamamı 191; müşavir değiştirebilir.
- **Binek araç alış KDV'si** (KDVK 30/b): araç kiralama/satış işi yapmıyorsa indirilemez, maliyete eklenir.
- **ÖKC fişiyle KDV indirimi:** sınır altı ve işletme tüketimi şartı. Bazı özelgeler (yayın
  alımı gibi) fişi gider belgesi saymıyor.
- **Temsil/ağırlama, yemek, hediye:** işletmeyle ilgisi belgelenmeli. Varsayılan gider; KKEG
  işaretini müşavir koyar.

### Güncelleme takvimi
- **Her 1 Ocak:** VUK hadleri (VUK GT, RG 31 Aralık), GV dilimleri ve binek sınırları (GVK GT),
  damga vergisi tutarları (DV GT). Uygulamada bu değerler **yıl anahtarlı bir tablodan** okunmalı
  (`rules[2026].faturaSiniri`); belge tarihine göre doğru yıl seçilir.
- **KDV oranı değişikliği:** Cumhurbaşkanı Kararı, her an gelebilir. Oran listesi koddan ayrı tutulmalı.
- **Temmuz:** e-dönüşüm geçiş tarihleri.

---

## 7. Tekdüzen hesap planı: uygulamanın kullanacağı hesaplar

| Kod | Hesap | Ne zaman |
|---|---|---|
| 100 | Kasa | Nakit ödenen fiş |
| 102 | Bankalar | Havale/EFT |
| 108 | Diğer hazır değerler | Kredi kartı tahsilatı (satış) |
| 120 / 320 | Alıcılar / Satıcılar | Vadeli satış / alış (cari) |
| 153 | Ticari mallar | Satmak için alınan mal |
| 191 | İndirilecek KDV | Alışta ödenen KDV |
| 254 / 255 | Taşıtlar / Demirbaşlar | 12.000 TL üstü demirbaş (2026) |
| 300 / 309 | Banka kredileri / diğer mali borçlar | Şirket kredi kartıyla ödeme (müşavire göre değişir) |
| 360 | Ödenecek vergi ve fonlar | Stopaj |
| 391 | Hesaplanan KDV | Satışta |
| 600 | Yurt içi satışlar | Satış faturası |
| 740 | Hizmet üretim maliyeti | Hizmet işletmesinde doğrudan maliyet |
| 760 | Pazarlama satış dağıtım gid. | Kargo, reklam, satış ekibi aracı |
| 770 | Genel yönetim giderleri | Kırtasiye, temizlik, kira, elektrik, telefon, yemek, akaryakıt… |
| 689 / 9'lu nazım | KKEG izleme | Uygulamada sık 689 ya da `770.99`. Resmî KKEG hesabı **yok**; müşavirin tercihi ayar olmalı |

Alt hesaplar (`770.01 Kırtasiye`, `770.04 Taşıt` gibi) **müşavirin kendi planıdır.** Uygulama
sabit alt kod dayatmamalı; firma başına eşleme tablosu tutmalı.

### Gider kategorisi → varsayılan hesap
| Kategori (OCR'dan tahmin) | Hesap | Özel kural |
|---|---|---|
| Akaryakıt | 770 (taşıt) | Binek araçsa %70 / %30 KKEG ayrımı; araç plakası sorulabilir |
| Yemek, restoran | 770 | KDV %10 |
| Market, temizlik, mutfak | 770 | Karışık oran (%1 / %10 / %20) satır satır |
| Kırtasiye, ofis malzemesi | 770 | |
| Elektrik, su, doğalgaz, internet, telefon | 770 | Genelde fatura (e-Arşiv) |
| Kargo | 760 | |
| Otopark, köprü-otoyol | 770 (taşıt) | Binekse kısıtlama |
| Demirbaş (> 12.000 TL) | 255 | Amortisman; altıysa 770 |
| Ticari mal | 153 | |

---

## 8. Örnek kayıtlar (doğrulama testleri için)

**a) Kırtasiye ÖKC fişi, 1.200 TL KDV dahil, %20, nakit**
| Hesap | Borç | Alacak |
|---|---|---|
| 770 Genel yön. gid. | 1.000,00 | |
| 191 İndirilecek KDV | 200,00 | |
| 100 Kasa | | 1.200,00 |

**b) Binek otomobil akaryakıt fişi, 2.400 TL KDV dahil, %20, kredi kartı**
Matrah 2.000, KDV 400. Gider: %70 = 1.400 (770); %30 = 600 KKEG.
| Hesap | Borç | Alacak |
|---|---|---|
| 770 Taşıt gid. | 1.400,00 | |
| 689 (ya da 770.99) KKEG | 600,00 | |
| 191 İndirilecek KDV | 400,00 | |
| 300/309 (kart, müşavire göre) | | 2.400,00 |

**c) Market fişi, karışık oran:** %1 matrahı 500 (KDV 5), %10 matrahı 300 (KDV 30), %20 matrahı
200 (KDV 40). 770 borç 1.000, 191 borç 75, 100 alacak 1.075. Oranlar 191 alt hesaplarına ayrılabilir.

**d) İşletme hesabı mükellefi:** hesap kodu yok. Gider sütununa matrah, ayrı sütuna KDV yazılır.
Uygulama mükellef türüne göre iki farklı çıktı üretmeli.

---

## 9. Luca ve diğer programlara aktarım

- Luca: TÜRMOB/TESMER'in web tabanlı müşavir yazılımı. Excel ile fiş aktarımı ve kendi "QR ile
  Fatura Yükle" özelliği var:
  https://lucayazilim.freshdesk.com/support/solutions/articles/67000728967-e-belge-kare-kod-luca-mali-m%C3%BC%C5%9Favir-yaz-l-m-entegrasyonu
- **Excel içe aktarma kolon adları doğrulanamadı.** Rakip araçlar "Luca fiş aktarım kolonları"
  diyor ama adlarını yayınlamıyor. **Gerçek bir Luca aktarım şablonu alınmadan biçim uydurma.**
- Çıktı katmanı tak-çıkar olmalı: `LucaExporter`, `ZirveExporter`, `GenelExcelExporter`.
- Uygulamada Luca adı ve logosu kullanılmaz; yalnız "Luca'ya aktarılabilir Excel" denir.

---

## 10. Kaynaklar (ne için, nereden)

| Kaynak | Ne alınır | Adres |
|---|---|---|
| GİB mevzuat | Kanun, tebliğ, özelge | https://www.gib.gov.tr |
| GİB e-Belge | Karekod, UBL-TR, e-Arşiv kılavuzları | https://ebelge.gib.gov.tr |
| GİB YN ÖKC | Fiş biçimleri | https://ynokc.gib.gov.tr |
| Resmî Gazete | Yıllık tebliğler (31 Aralık), CK'lar | https://www.resmigazete.gov.tr |
| Mevzuat Bilgi Sistemi | Kanun metinleri (VUK, KDVK, GVK) | https://www.mevzuat.gov.tr |
| TÜRMOB e-kütüphane / sirküler | Yıllık had tabloları, pratik bilgiler | https://www.turmob.org.tr |
| KGK | Hesap planı | https://www.kgk.gov.tr |
| Defter Beyan Sistemi | İşletme / serbest meslek defteri kılavuzları | https://defterbeyan.gov.tr |
| PwC / EY vergi bültenleri | Oran tabloları, yıllık özetler | pwc.com.tr, ey.com/tr |
| Alomaliye, Muhasebenews | Uygulama örnekleri, kayıt örnekleri (ikincil) | alomaliye.com, muhasebenews.com |

Bu notta kullanılan ikincil kaynaklar:
- Binek 2026: https://pkf.com.tr/binek-otomobil-giderlerine-uygulanacak-kisitlama-tutarlari-2026/
- e-dönüşüm hadleri: https://sinemyavuz.com.tr/blog/e-fatura-e-arsiv-gecis-zorunlulugu
- GV dilimleri 2026: https://www.gzt.com/ekonomi/2026-gelir-vergisi-tarifesi-degisti-dilimler-yukseltildi-3826594
- KDV oranları: https://yismusavirlik.com.tr/kdv-oranlari-2026
- ÖKC fişiyle KDV indirimi: https://www.muhasebenews.com/?p=123953
- Stopaj: https://vergimerkezi.com.tr/stopaj-oranlari-tablosu
- 2026 hadler (TÜRMOB): https://www.turmob.org.tr/ekutuphane/download/12e620ef-36bd-454a-8f6c-87e866549c0c
- Hesap planı: https://www.alomaliye.com/2015/08/30/tek-duzen-hesap-plani/
- KKEG hesabı tartışması: https://www.muhasebenews.com/?p=142812

## 11. Açık sorular (müşavirle netleşecek)
1. Luca Excel aktarım şablonunun gerçek örneği.
2. KKEG hangi hesapta izlensin (689 / 770.99 / 9'lu)?
3. Şirket kredi kartıyla ödenen fiş hangi hesaba alacak yazılsın?
4. Binek KKEG kısmının KDV'si: tamamı mı indirilsin?
5. Damga vergisi 2026 oran ve tutarları.
