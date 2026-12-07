/// KVKK 10. madde aydınlatma metni (taslak). Köşeli parantezli alanlar yayından önce doldurulmalı ve
/// metin bir hukukçuya onaylatılmalı; test/privacy_test.dart'taki "yayın kapısı" testi o zaman açılır.
/// Aynı metin Play Store için gizlilik politikası adresinde de yayımlanmalı.
const privacySections = <(String, String)>[
  (
    'Veri sorumlusu',
    'Mizan uygulamasını sunan [Şirket unvanı], [adres] ("biz"), 6698 sayılı Kişisel Verilerin Korunması Kanunu '
        '(KVKK) kapsamında hesap bilgilerin için veri sorumlusudur. Firmaya ait muhasebe kayıtlarında (belgeler, '
        'personel, cari) veri sorumlusu firmanın kendisi ve müşaviridir; biz bu kayıtları onlar adına işleriz.',
  ),
  (
    'Hangi verileri işliyoruz',
    'Hesap: ad soyad, e-posta adresi ve şifrenin özeti (şifrenin kendisini görmeyiz).\n'
        'Muhasebe kayıtları: fiş ve fatura görüntüleri ile içerikleri (tutar, KDV, tarih, karşı tarafın unvanı ve '
        'VKN/TCKN numarası), demirbaş, cari ve çek/senet kayıtları.\n'
        'Personel: bordro için girilen çalışan adı, TCKN, unvanı, brüt ücreti ve işe giriş-çıkış tarihleri. '
        'Bu veriler başkalarına aittir; onları girmeden önce ilgili kişileri bilgilendirmek firmanın sorumluluğundadır.',
  ),
  (
    'Amaç ve hukuki sebep',
    'Veriler; uygulamanın çalışması, fiş ve faturaların okunup muhasebe kaydına hazırlanması, firmanın müşaviriyle '
        'paylaşılması ve hesabın güvenliği amacıyla işlenir. Hukuki sebepler KVKK 5. madde kapsamında: sözleşmenin '
        'kurulması ve ifası (5/2-c), vergi mevzuatından doğan hukuki yükümlülük (5/2-ç) ve hizmetin güvenliği için '
        'meşru menfaat (5/2-f). Açık rızaya dayanan bir işleme yoktur.',
  ),
  (
    'Toplama yöntemi',
    'Veriler uygulamaya senin girdiğin bilgilerden ve çektiğin fotoğraflardan elektronik ortamda toplanır. '
        'Fiş ve faturalar telefonunda okunur; görüntü ve metin okuma için dışarı gönderilmez. Hesapsız kullanımda '
        'veriler yalnız bu telefonda kalır.',
  ),
  (
    'Kimlere aktarılır',
    'Hesapla kullanımda veriler, hizmet sağlayıcımız Google\'ın Firebase altyapısında saklanır. Belgeler '
        'Avrupa Birliği\'ndeki veri merkezlerinde (eur3) tutulur; giriş bilgileri (e-posta) Google tarafından ABD dahil '
        'yurt dışında işlenebilir. Bu yurt dışı aktarım KVKK 9. madde uyarınca standart sözleşmeyle yapılır. '
        'Firma kayıtlarını yalnız firmanın kullanıcıları ve bağladığı müşavir görür. Dışa aktarılan dosyalar '
        '(CSV, PDF, XML) yalnız senin seçtiğin kişi ve uygulamalarla paylaşılır. Veriler reklam ya da yapay zekâ '
        'eğitimi için kullanılmaz, satılmaz.',
  ),
  (
    'Saklama süresi',
    'Hesap bilgilerin hesabını silene kadar saklanır; hesabı uygulamadaki ayarlardan silebilirsin. Firmaya '
        'gönderilen belgeler firmanın muhasebe kaydıdır: Vergi Usul Kanunu 253. madde gereği 5 yıl saklama '
        'yükümlülüğü firmaya aittir ve firma silinene kadar firmanın hesabında kalır.',
  ),
  (
    'Hakların',
    'KVKK 11. madde uyarınca; verilerinin işlenip işlenmediğini öğrenme, işlenmişse bilgi isteme, amacını ve '
        'amaca uygun kullanılıp kullanılmadığını öğrenme, aktarıldığı üçüncü kişileri bilme, eksik ya da yanlışsa '
        'düzeltilmesini, şartları oluştuğunda silinmesini veya yok edilmesini ve bunların aktarılanlara bildirilmesini '
        'isteme, yalnız otomatik sistemlerle analiz sonucu aleyhine bir sonuca itiraz etme ve kanuna aykırı işleme '
        'nedeniyle zararının giderilmesini talep etme hakların vardır. Başvurularını [başvuru e-postası] adresine '
        'iletebilirsin; en geç 30 gün içinde yanıtlanır.',
  ),
];

/// Mizan sunucusuna bağlı kipte (`MIZAN_API`) metin: veriler Firebase'de değil müşavirin kullandığı Mizan
/// sunucusunda. Barındırma yeri yayından önce doldurulmalı (yurt dışındaysa 9. madde paragrafı eklenir).
final serverPrivacySections = <(String, String)>[
  for (final (title, body) in privacySections)
    switch (title) {
      'Hangi verileri işliyoruz' => (
        title,
        '$body\n'
            'Güvenlik: oturum kayıtları (açılış ve yenileme zamanı), şifre yenileme için e-postana gönderilen '
            'tek kullanımlık kod. Deneme sayısını sınırlamak için IP adresi birkaç dakika bellekte tutulur, kaydedilmez.',
      ),
      'Toplama yöntemi' => (
        title,
        'Veriler uygulamaya senin girdiğin bilgilerden ve çektiğin fotoğraflardan elektronik ortamda toplanır. '
            'Fiş ve faturalar telefonunda okunur. Fotoğraf sunucuya yüklenmeden önce küçültülür; konum, cihaz ve '
            'çekim zamanı gibi gömülü bilgiler (EXIF) telefonda ve sunucuda ayrıca silinir.',
      ),
      'Kimlere aktarılır' => (
        title,
        'Hesapla kullanımda veriler Mizan sunucusunda saklanır: [barındırma sağlayıcısı], [veri merkezinin bulunduğu '
            'şehir], Türkiye. Veriler yurt dışına aktarılmaz. Şifre yenileme e-postası [e-posta hizmeti] üzerinden '
            'gönderilir. Firma kayıtlarını yalnız firmanın kullanıcıları ve firmanın bağlı olduğu müşavir bürosu görür; '
            'büroda yalnız firmaya atanan çalışanlar ve büro sahibi. Dışa aktarılan dosyalar (CSV, PDF, XML) yalnız '
            'senin seçtiğin kişi ve uygulamalarla paylaşılır. Veriler reklam ya da yapay zekâ eğitimi için kullanılmaz, '
            'satılmaz.',
      ),
      'Saklama süresi' => (
        title,
        '$body Hesabını sildiğinde oturumların ve firma üyeliklerin de silinir; eklediğin belgeler ve görüntüleri '
            'firmanın kaydı olarak firmada kalır. Taslak silindiğinde görüntüsü de sunucudan silinir.',
      ),
      _ => (title, body),
    },
];

/// Uygulamanın çalıştığı kipe göre metin.
List<(String, String)> privacySectionsFor({required bool server}) => server ? serverPrivacySections : privacySections;
