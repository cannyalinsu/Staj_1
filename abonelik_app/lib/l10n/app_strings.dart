import 'package:material_ui/material_ui.dart';

import '../domain/models/subscription.dart';
import '../domain/models/usage_check.dart';

/// Uygulamanın tüm metinleri. Her dil bu sınıfı uygular; derleyici eksik
/// çeviriyi yakalar.
abstract class AppStrings {
  const AppStrings();

  static const supportedLocales = [Locale('tr'), Locale('en'), Locale('de')];

  static const delegate = _AppStringsDelegate();

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings)!;

  /// Desteklenmeyen dillerde İngilizce kullanılır.
  static AppStrings forLocale(Locale locale) => switch (locale.languageCode) {
    'tr' => const AppStringsTr(),
    'de' => const AppStringsDe(),
    _ => const AppStringsEn(),
  };

  String get localeName;

  /// Dile uygun büyük harf (Türkçede i → İ).
  String upper(String text) => text.toUpperCase();

  // Ana ekran
  String get thisMonth;
  String remaining(String amount);
  String perYear(String amount);
  String get otherCurrencies;
  String get thisWeek;
  String get laterThisMonth;
  String get later;
  String get today;
  String get tomorrow;
  String inDays(int days);
  String get emptyTitle;
  String get emptyBody;
  String get addSubscription;
  String get settings;
  String activeCount(int count);

  // Döngü
  String cycleLabel(CycleUnit unit, int count);
  String unitName(CycleUnit unit, int count);
  String get weekly;
  String get monthly;
  String get yearly;
  String get custom;
  String get every;

  // Düzenleme
  String get newSubscription;
  String get editSubscription;
  String get name;
  String get nameHint;
  String get currency;
  String get cycle;
  String get firstPayment;
  String get category;
  String get color;
  String get reminder;
  String get reminderOff;
  String get reminderSameDay;
  String reminderDaysBefore(int days);
  String get note;
  String get save;
  String get delete;
  String get cancel;
  String get deleteTitle;
  String deleteBody(String name);
  String get nameRequired;
  String get amountRequired;
  String nextPaymentOn(String date);
  String categoryName(SubscriptionCategory category);

  // Sekmeler, özet, tasarruf
  String get tabOverview;
  String get tabSubscriptions;
  String get tabSavings;
  String get yearlySavings;
  String perMonthPlus(String amount);
  String cancelledCount(int count);
  String get dueThisMonth;
  String get leftThisMonth;
  String get yearlyCost;
  String get upcomingPayments;
  String nextDays(int days);
  String get total;
  String get noUpcoming;
  String get firstSavingHint;
  String get markCancelled;
  String get markCancelledTitle;
  String markCancelledBody(String name, String amount);
  String get reactivate;
  String get activeSection;
  String get cancelledSection;
  String get sortedByCost;
  String cancelledOn(String date);
  String get receiptTitle;
  String receiptNo(int number, String date);
  String get yearlyGain;
  String get noBankNote;
  String get stampCancelled;
  String get savingsEmptyTitle;
  String get savingsEmptyBody;
  String get goToSubscriptions;

  // Son iptal günü, iptal asistanı, dilekçe, yedek
  String deadlineTitle(String name);
  String deadlineBodyTrial(String date);
  String deadlineBodyContract(String date);
  String get alertTrial;
  String get alertContract;
  String trialChargesOn(String date);
  String contractRenewsOn(String date);
  String contractEndsOn(String date);
  String get daysShort;
  String get quickAdd;
  String get trialLabel;
  String get trialEnds;
  String get contractSection;
  String get commitmentEnd;
  String get noCommitment;
  String get noticePeriod;
  String get noticeNone;
  String noticeDaysLabel(int days);
  String noticeMonthsLabel(int months);
  String get renewal;
  String get renewNone;
  String get renewMonthly;
  String get renewYearly;
  String get cancelUrlLabel;
  String get remove;
  String get howToCancel;
  String get cancelAssistant;
  String get stepsTitle;
  List<String> get cancelSteps;
  String get openCancelPage;
  String get openPlay;
  String get playHint;
  String get letterTitle;
  String get letterHint;
  String get createLetter;
  String get letterFullName;
  String get letterCustomerNo;
  String get letterAddress;
  String get letterCreate;
  String get notLegalAdvice;
  String linkCheckedOn(String date);
  String get linkOpenFailed;
  String letterSubject(String name);
  String get letterGreeting;
  String letterBody(String name);
  String letterCustomerLine(String number);
  String get letterClosing;
  String get backupSection;
  String get backupExport;
  String get backupImport;
  String get backupHint;
  String get importConfirmTitle;
  String importConfirmBody(int count);
  String importDone(int count);
  String get importFailed;

  // Değer kontrolü
  String get valueCheck;
  String pendingDecisions(int count);
  String get start;
  String get worthIt;
  String usageQuestion(SubscriptionCategory category);
  String get verdictPrompt;
  String verdictUnused(String amount);
  String verdictPerUse(String amount);
  String decisionLabel(UsageDecision decision);
  String decisionShort(UsageDecision decision);
  String get checkDone;
  String get couldSaveYearly;
  String get cancelNow;
  String get checkDoneHint;
  String get unusedBadge;
  String get valueCheckNotifTitle;
  String get valueCheckNotifBody;
  String get close;

  // Zam radarı, fatura, taksit
  String get priceRadar;
  String priceIncreasesCount(int count);
  String extraPerYear(String amount);
  String get priceRadarHero;
  String get last12Months;
  String get noPriceChanges;
  String sinceDate(String date);
  String percent(double value);
  String get amountHistoryTitle;
  String get variableLabel;
  String get estimated;
  String get enterBill;
  String get billDate;
  String get installmentLabel;
  String get installmentCount;
  String get installmentAmountHint;
  String installmentTotal(String amount);
  String installmentProgress(int paid, int total);
  String get endedSection;
  String get ended;

  // Pro, paylaşım, widget
  String get proTagline;
  List<String> get proFeatures;
  String freeLimitReached(int count);
  String get planYearly;
  String get planLifetime;
  String yearlyPrice(String price);
  String lifetimePrice(String price);
  String get recommended;
  String get buyPro;
  String get restorePurchases;
  String get storeUnavailable;
  String get subscriptionTerms;
  String get youArePro;
  String get seePro;
  String get share;
  String get widgetNext;
  String get widgetLocked;
  String get widgetHint;
  String get addWidget;

  // Ayarlar
  String get theme;
  String get themeSystem;
  String get themeLight;
  String get themeDark;
  String get language;
  String get languageSystem;
  String get mainCurrency;
  String get mainCurrencyHelp;
  String get notifications;
  String get notificationsAllow;
  String get notificationsDenied;

  // Bildirim
  String get reminderChannel;
  String reminderTitle(String name);
  String reminderBodyToday(String amount);
  String reminderBodyOn(String amount, String date);
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings.forLocale(locale);

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

class AppStringsTr extends AppStrings {
  const AppStringsTr();

  @override
  String upper(String text) =>
      text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

  @override
  String get localeName => 'tr';
  @override
  String get thisMonth => 'Bu ay';
  @override
  String remaining(String amount) => 'Kalan $amount';
  @override
  String perYear(String amount) => 'Yılda $amount';
  @override
  String get otherCurrencies => 'Diğer para birimleri';
  @override
  String get thisWeek => 'Bu hafta';
  @override
  String get laterThisMonth => 'Bu ay içinde';
  @override
  String get later => 'Daha sonra';
  @override
  String get today => 'Bugün';
  @override
  String get tomorrow => 'Yarın';
  @override
  String inDays(int days) => '$days gün';
  @override
  String get emptyTitle => 'Henüz abonelik yok';
  @override
  String get emptyBody =>
      'Netflix, kira, telefon faturası… Düzenli ödemelerini ekle; '
      'ne zaman ne ödeyeceğini tek bakışta gör.';
  @override
  String get addSubscription => 'Abonelik ekle';
  @override
  String get settings => 'Ayarlar';
  @override
  String activeCount(int count) => '$count abonelik';

  @override
  String cycleLabel(CycleUnit unit, int count) {
    if (count == 1) {
      return switch (unit) {
        CycleUnit.day => 'Günlük',
        CycleUnit.week => 'Haftalık',
        CycleUnit.month => 'Aylık',
        CycleUnit.year => 'Yıllık',
      };
    }
    final suffix = switch (unit) {
      CycleUnit.day => 'günde',
      CycleUnit.week => 'haftada',
      CycleUnit.month => 'ayda',
      CycleUnit.year => 'yılda',
    };
    return 'Her $count $suffix bir';
  }

  @override
  String unitName(CycleUnit unit, int count) => switch (unit) {
    CycleUnit.day => 'gün',
    CycleUnit.week => 'hafta',
    CycleUnit.month => 'ay',
    CycleUnit.year => 'yıl',
  };
  @override
  String get weekly => 'Haftalık';
  @override
  String get monthly => 'Aylık';
  @override
  String get yearly => 'Yıllık';
  @override
  String get custom => 'Özel';
  @override
  String get every => 'Her';

  @override
  String get newSubscription => 'Yeni abonelik';
  @override
  String get editSubscription => 'Aboneliği düzenle';
  @override
  String get name => 'Ad';
  @override
  String get nameHint => 'ör. Netflix';
  @override
  String get currency => 'Para birimi';
  @override
  String get cycle => 'Ödeme döngüsü';
  @override
  String get firstPayment => 'İlk ödeme';
  @override
  String get category => 'Kategori';
  @override
  String get color => 'Renk';
  @override
  String get reminder => 'Hatırlatma';
  @override
  String get reminderOff => 'Kapalı';
  @override
  String get reminderSameDay => 'Aynı gün';
  @override
  String reminderDaysBefore(int days) => '$days gün önce';
  @override
  String get note => 'Not';
  @override
  String get save => 'Kaydet';
  @override
  String get delete => 'Sil';
  @override
  String get cancel => 'Vazgeç';
  @override
  String get deleteTitle => 'Silinsin mi?';
  @override
  String deleteBody(String name) =>
      '“$name” ve hatırlatmaları kalıcı olarak silinecek.';
  @override
  String get nameRequired => 'Bir ad yaz';
  @override
  String get amountRequired => 'Geçerli bir tutar yaz';
  @override
  String nextPaymentOn(String date) => 'Sonraki ödeme: $date';
  @override
  String categoryName(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'Dizi & film',
    SubscriptionCategory.music => 'Müzik',
    SubscriptionCategory.software => 'Yazılım',
    SubscriptionCategory.cloud => 'Bulut',
    SubscriptionCategory.gaming => 'Oyun',
    SubscriptionCategory.news => 'Haber & dergi',
    SubscriptionCategory.fitness => 'Spor',
    SubscriptionCategory.phone => 'Telefon & internet',
    SubscriptionCategory.utilities => 'Fatura',
    SubscriptionCategory.housing => 'Kira & aidat',
    SubscriptionCategory.insurance => 'Sigorta',
    SubscriptionCategory.education => 'Eğitim',
    SubscriptionCategory.other => 'Diğer',
  };

  @override
  String get tabOverview => 'Özet';
  @override
  String get tabSubscriptions => 'Abonelikler';
  @override
  String get tabSavings => 'Tasarruf';
  @override
  String get yearlySavings => 'Yıllık kazancın';
  @override
  String perMonthPlus(String amount) => '+$amount/ay';
  @override
  String cancelledCount(int count) => '$count iptal';
  @override
  String get dueThisMonth => 'Bu ay ödenecek';
  @override
  String get leftThisMonth => 'Bu ay kalan';
  @override
  String get yearlyCost => 'Yıllık';
  @override
  String get upcomingPayments => 'Yaklaşan ödemeler';
  @override
  String nextDays(int days) => '$days gün';
  @override
  String get total => 'Toplam';
  @override
  String get noUpcoming => 'Önümüzdeki 30 günde ödeme yok.';
  @override
  String get firstSavingHint =>
      'Kullanmadığın bir aboneliği iptal et; kurtardığın para burada büyür.';
  @override
  String get markCancelled => 'İptal ettim';
  @override
  String get markCancelledTitle => 'İptal edildi olarak işaretlensin mi?';
  @override
  String markCancelledBody(String name, String amount) =>
      '“$name” için hatırlatmalar durur ve yılda $amount kazancına eklenir.';
  @override
  String get reactivate => 'Yeniden başlat';
  @override
  String get activeSection => 'Aktif';
  @override
  String get cancelledSection => 'İptal edilenler';
  @override
  String get sortedByCost => 'Aylık maliyete göre';
  @override
  String cancelledOn(String date) => 'İptal · $date';
  @override
  String get receiptTitle => '*** TASARRUF FİŞİ ***';
  @override
  String receiptNo(int number, String date) =>
      '$date · FİŞ NO ${number.toString().padLeft(4, '0')}';
  @override
  String get yearlyGain => 'Yıllık kazanç';
  @override
  String get noBankNote => 'Banka bilgisi istemeden hesaplandı';
  @override
  String get stampCancelled => 'İptal\nedildi';
  @override
  String get savingsEmptyTitle => 'Fişin henüz boş';
  @override
  String get savingsEmptyBody =>
      'Kullanmadığın bir aboneliği iptal ettiğinde, düzenleme ekranında '
      '“İptal ettim” de. Kurtardığın para burada fişe dönüşür.';
  @override
  String get goToSubscriptions => 'Aboneliklere git';

  @override
  String deadlineTitle(String name) => '$name: son iptal günü yaklaşıyor';
  @override
  String deadlineBodyTrial(String date) =>
      'Deneme $date tarihinde bitiyor. İstemiyorsan önce iptal et.';
  @override
  String deadlineBodyContract(String date) =>
      'İptal için son gün $date. Kaçırırsan sözleşme uzar.';
  @override
  String get alertTrial => 'Deneme bitiyor';
  @override
  String get alertContract => 'Son iptal günü';
  @override
  String trialChargesOn(String date) => 'Ücret $date tarihinde başlıyor';
  @override
  String contractRenewsOn(String date) => 'Kaçırırsan $date tarihinde uzar';
  @override
  String contractEndsOn(String date) => 'Sözleşme $date tarihinde bitiyor';
  @override
  String get daysShort => 'gün';
  @override
  String get quickAdd => 'Hızlı ekle';
  @override
  String get trialLabel => 'Ücretsiz deneme sürümündeyim';
  @override
  String get trialEnds => 'Deneme bitişi (ilk ödeme)';
  @override
  String get contractSection => 'Taahhüt';
  @override
  String get commitmentEnd => 'Taahhüt bitişi';
  @override
  String get noCommitment => 'Taahhüt yok';
  @override
  String get noticePeriod => 'İptal bildirim süresi';
  @override
  String get noticeNone => 'Yok';
  @override
  String noticeDaysLabel(int days) => '$days gün';
  @override
  String noticeMonthsLabel(int months) => '$months ay';
  @override
  String get renewal => 'Süresinde iptal edilmezse';
  @override
  String get renewNone => 'Biter';
  @override
  String get renewMonthly => 'Aylık uzar';
  @override
  String get renewYearly => 'Yıllık uzar';
  @override
  String get cancelUrlLabel => 'İptal sayfası bağlantısı';
  @override
  String get remove => 'Kaldır';
  @override
  String get howToCancel => 'Nasıl iptal edilir?';
  @override
  String get cancelAssistant => 'İptal asistanı';
  @override
  String get stepsTitle => 'Adımlar';
  @override
  List<String> get cancelSteps => const [
    'Servisin hesap sayfasını aç ve giriş yap.',
    '“Abonelik”, “Üyelik” ya da “Plan” bölümüne git.',
    'İptal et ve onay e-postasını sakla.',
    'Sonra burada “İptal ettim” de; kazancın fişe yazılsın.',
  ];
  @override
  String get openCancelPage => 'İptal sayfasını aç';
  @override
  String get openPlay => 'Google Play aboneliklerim';
  @override
  String get playHint => 'Google Play ile ödüyorsan iptal oradan yapılır.';
  @override
  String get letterTitle => 'İptal dilekçesi';
  @override
  String get letterHint =>
      'Yazılı iptal isteyen servisler için hazır metin (PDF). '
      'E-postayla ya da postayla kendin gönderirsin.';
  @override
  String get createLetter => 'Dilekçe oluştur';
  @override
  String get letterFullName => 'Ad soyad';
  @override
  String get letterCustomerNo => 'Müşteri / sözleşme no (varsa)';
  @override
  String get letterAddress => 'Adres (isteğe bağlı)';
  @override
  String get letterCreate => 'PDF oluştur ve paylaş';
  @override
  String get notLegalAdvice => 'Bu metin hukuki tavsiye değildir.';
  @override
  String linkCheckedOn(String date) => 'Bağlantılar son kontrol: $date';
  @override
  String get linkOpenFailed => 'Bağlantı açılamadı.';
  @override
  String letterSubject(String name) => 'Konu: $name aboneliğinin iptali';
  @override
  String get letterGreeting => 'Sayın yetkili,';
  @override
  String letterBody(String name) =>
      'Adıma kayıtlı $name aboneliğimi / sözleşmemi en erken tarihte sona '
      'erdirmek istiyorum. Bu tarihten sonra herhangi bir ücret '
      'alınmamasını ve iptalin bitiş tarihiyle birlikte yazılı olarak '
      'onaylanmasını rica ederim.';
  @override
  String letterCustomerLine(String number) => 'Müşteri / sözleşme no: $number';
  @override
  String get letterClosing => 'Saygılarımla,';
  @override
  String get backupSection => 'Yedek';
  @override
  String get backupExport => 'Yedeği dosyaya kaydet';
  @override
  String get backupImport => 'Yedekten geri yükle';
  @override
  String get backupHint =>
      'Telefonun Google yedeği açıksa veriler ayrıca otomatik yedeklenir.';
  @override
  String get importConfirmTitle => 'Yedek geri yüklensin mi?';
  @override
  String importConfirmBody(int count) =>
      '$count abonelik eklenecek. Mevcut kayıtlar silinmez.';
  @override
  String importDone(int count) => '$count abonelik geri yüklendi.';
  @override
  String get importFailed => 'Dosya okunamadı. Subtrack yedeği mi?';

  @override
  String get valueCheck => 'Değer kontrolü';
  @override
  String pendingDecisions(int count) => '$count abonelik kararını bekliyor';
  @override
  String get start => 'Başla';
  @override
  String get worthIt => 'Değiyor mu?';
  @override
  String usageQuestion(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'Bu ay kaç kez izledin?',
    SubscriptionCategory.music => 'Bu ay kaç gün dinledin?',
    SubscriptionCategory.fitness => 'Bu ay kaç kez gittin?',
    SubscriptionCategory.gaming => 'Bu ay kaç kez oynadın?',
    SubscriptionCategory.news ||
    SubscriptionCategory.education => 'Bu ay kaç kez açtın?',
    _ => 'Bu ay kaç kez kullandın?',
  };
  @override
  String get verdictPrompt =>
      'Bir seçenek işaretle; kullanım başına maliyeti hesaplayalım.';
  @override
  String verdictUnused(String amount) => 'Hiç kullanmadın: $amount boşa gitti.';
  @override
  String verdictPerUse(String amount) => 'Kullanım başına ≈ $amount';
  @override
  String decisionLabel(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'İptal et',
    UsageDecision.later => 'Düşüneyim',
    UsageDecision.keep => 'Kalsın',
  };
  @override
  String decisionShort(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'İptal',
    UsageDecision.later => 'Düşün',
    UsageDecision.keep => 'Kalsın',
  };
  @override
  String get checkDone => 'Kontrol bitti';
  @override
  String get couldSaveYearly => 'Yılda kurtarabileceğin';
  @override
  String get cancelNow => 'Şimdi iptal et';
  @override
  String get checkDoneHint =>
      'İptal etmeye karar verdiklerin için asistan seni adım adım götürür.';
  @override
  String get unusedBadge => 'Kullanılmadı';
  @override
  String get valueCheckNotifTitle => 'Değer kontrolü zamanı';
  @override
  String get valueCheckNotifBody =>
      'Abonelikler bu ay değdi mi? Bir dakikanı al.';
  @override
  String get close => 'Kapat';

  @override
  String get priceRadar => 'Zam radarı';
  @override
  String priceIncreasesCount(int count) => '$count abonelik zamlandı';
  @override
  String extraPerYear(String amount) => 'Yılda +$amount fazla';
  @override
  String get priceRadarHero => 'Zamların yıllık etkisi';
  @override
  String get last12Months => 'Son 12 ay';
  @override
  String get noPriceChanges =>
      'Son 12 ayda zam yok. Bir abonelik zamlandığında tutarını güncelle; '
      'radar farkı burada gösterir.';
  @override
  String sinceDate(String date) => '$date tarihinden beri';
  @override
  String percent(double value) {
    final n = value.abs().round();
    return value >= 0 ? '+%$n' : '-%$n';
  }

  @override
  String get amountHistoryTitle => 'Tutar geçmişi';
  @override
  String get variableLabel => 'Tutarı her ay değişiyor (fatura)';
  @override
  String get estimated => 'Tahmini';
  @override
  String get enterBill => 'Fatura tutarı gir';
  @override
  String get billDate => 'Fatura dönemi';
  @override
  String get installmentLabel => 'Taksitli alışveriş';
  @override
  String get installmentCount => 'Taksit sayısı';
  @override
  String get installmentAmountHint =>
      'Yukarıdaki tutar alanına bir taksitin tutarını yaz.';
  @override
  String installmentTotal(String amount) => 'Toplam $amount';
  @override
  String installmentProgress(int paid, int total) => '$paid/$total taksit';
  @override
  String get endedSection => 'Biten taksitler';
  @override
  String get ended => 'Bitti';

  @override
  String get proTagline => 'Her ay daha fazla para cebinde kalsın.';
  @override
  List<String> get proFeatures => const [
    'Sınırsız abonelik',
    'Zam radarı ayrıntıları',
    'İptal dilekçesi (PDF)',
    'Yedekleme ve geri yükleme',
    'Ana ekran widget\'ı',
    'Tasarruf fişini paylaşma',
  ];
  @override
  String freeLimitReached(int count) =>
      'Ücretsiz sürümde en fazla $count abonelik ekleyebilirsin.';
  @override
  String get planYearly => 'Yıllık';
  @override
  String get planLifetime => 'Ömür boyu';
  @override
  String yearlyPrice(String price) => '$price / yıl';
  @override
  String lifetimePrice(String price) => '$price · tek ödeme';
  @override
  String get recommended => 'Önerilen';
  @override
  String get buyPro => 'Pro\'ya geç';
  @override
  String get restorePurchases => 'Satın alımı geri yükle';
  @override
  String get storeUnavailable =>
      'Mağazaya ulaşılamadı. İnternet bağlantını ve Google Play hesabını '
      'kontrol et.';
  @override
  String get subscriptionTerms =>
      'Yıllık plan, iptal edilmediği sürece her yıl yenilenir. Google Play › '
      'Abonelikler bölümünden istediğin zaman iptal edebilirsin.';
  @override
  String get youArePro => 'Pro\'sun, teşekkürler!';
  @override
  String get seePro => 'Pro\'yu incele';
  @override
  String get share => 'Paylaş';
  @override
  String get widgetNext => 'Sonraki';
  @override
  String get widgetLocked => 'Widget Pro ile açılır';
  @override
  String get addWidget => 'Ana ekrana widget ekle';
  @override
  String get widgetHint =>
      'Widget: ana ekrana uzun bas › Widget\'lar › Subtrack.';

  @override
  String get theme => 'Tema';
  @override
  String get themeSystem => 'Sistem';
  @override
  String get themeLight => 'Açık';
  @override
  String get themeDark => 'Koyu';
  @override
  String get language => 'Dil';
  @override
  String get languageSystem => 'Otomatik (bölgeye göre)';
  @override
  String get mainCurrency => 'Ana para birimi';
  @override
  String get mainCurrencyHelp => 'Özet bu para biriminde gösterilir.';
  @override
  String get notifications => 'Bildirimler';
  @override
  String get notificationsAllow => 'Bildirimlere izin ver';
  @override
  String get notificationsDenied =>
      'İzin verilmedi. Telefon ayarlarından açabilirsin.';

  @override
  String get reminderChannel => 'Ödeme hatırlatmaları';
  @override
  String reminderTitle(String name) => '$name ödemesi yaklaşıyor';
  @override
  String reminderBodyToday(String amount) => 'Bugün $amount ödenecek';
  @override
  String reminderBodyOn(String amount, String date) =>
      '$date tarihinde $amount ödenecek';
}

class AppStringsEn extends AppStrings {
  const AppStringsEn();

  @override
  String get localeName => 'en';
  @override
  String get thisMonth => 'This month';
  @override
  String remaining(String amount) => '$amount left';
  @override
  String perYear(String amount) => '$amount a year';
  @override
  String get otherCurrencies => 'Other currencies';
  @override
  String get thisWeek => 'This week';
  @override
  String get laterThisMonth => 'Later this month';
  @override
  String get later => 'Later';
  @override
  String get today => 'Today';
  @override
  String get tomorrow => 'Tomorrow';
  @override
  String inDays(int days) => 'in $days days';
  @override
  String get emptyTitle => 'No subscriptions yet';
  @override
  String get emptyBody =>
      'Netflix, rent, your phone bill… Add your recurring payments and '
      'see what is due, and when, at a glance.';
  @override
  String get addSubscription => 'Add subscription';
  @override
  String get settings => 'Settings';
  @override
  String activeCount(int count) =>
      count == 1 ? '1 subscription' : '$count subscriptions';

  @override
  String cycleLabel(CycleUnit unit, int count) {
    if (count == 1) {
      return switch (unit) {
        CycleUnit.day => 'Daily',
        CycleUnit.week => 'Weekly',
        CycleUnit.month => 'Monthly',
        CycleUnit.year => 'Yearly',
      };
    }
    return 'Every $count ${unitName(unit, count)}';
  }

  @override
  String unitName(CycleUnit unit, int count) {
    final base = switch (unit) {
      CycleUnit.day => 'day',
      CycleUnit.week => 'week',
      CycleUnit.month => 'month',
      CycleUnit.year => 'year',
    };
    return count == 1 ? base : '${base}s';
  }

  @override
  String get weekly => 'Weekly';
  @override
  String get monthly => 'Monthly';
  @override
  String get yearly => 'Yearly';
  @override
  String get custom => 'Custom';
  @override
  String get every => 'Every';

  @override
  String get newSubscription => 'New subscription';
  @override
  String get editSubscription => 'Edit subscription';
  @override
  String get name => 'Name';
  @override
  String get nameHint => 'e.g. Netflix';
  @override
  String get currency => 'Currency';
  @override
  String get cycle => 'Billing cycle';
  @override
  String get firstPayment => 'First payment';
  @override
  String get category => 'Category';
  @override
  String get color => 'Color';
  @override
  String get reminder => 'Reminder';
  @override
  String get reminderOff => 'Off';
  @override
  String get reminderSameDay => 'Same day';
  @override
  String reminderDaysBefore(int days) =>
      days == 1 ? '1 day before' : '$days days before';
  @override
  String get note => 'Note';
  @override
  String get save => 'Save';
  @override
  String get delete => 'Delete';
  @override
  String get cancel => 'Cancel';
  @override
  String get deleteTitle => 'Delete?';
  @override
  String deleteBody(String name) =>
      '“$name” and its reminders will be deleted permanently.';
  @override
  String get nameRequired => 'Enter a name';
  @override
  String get amountRequired => 'Enter a valid amount';
  @override
  String nextPaymentOn(String date) => 'Next payment: $date';
  @override
  String categoryName(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'TV & movies',
    SubscriptionCategory.music => 'Music',
    SubscriptionCategory.software => 'Software',
    SubscriptionCategory.cloud => 'Cloud',
    SubscriptionCategory.gaming => 'Gaming',
    SubscriptionCategory.news => 'News & magazines',
    SubscriptionCategory.fitness => 'Fitness',
    SubscriptionCategory.phone => 'Phone & internet',
    SubscriptionCategory.utilities => 'Utilities',
    SubscriptionCategory.housing => 'Rent & housing',
    SubscriptionCategory.insurance => 'Insurance',
    SubscriptionCategory.education => 'Education',
    SubscriptionCategory.other => 'Other',
  };

  @override
  String get tabOverview => 'Overview';
  @override
  String get tabSubscriptions => 'Subscriptions';
  @override
  String get tabSavings => 'Savings';
  @override
  String get yearlySavings => 'You save per year';
  @override
  String perMonthPlus(String amount) => '+$amount/mo';
  @override
  String cancelledCount(int count) => '$count cancelled';
  @override
  String get dueThisMonth => 'Due this month';
  @override
  String get leftThisMonth => 'Left this month';
  @override
  String get yearlyCost => 'Per year';
  @override
  String get upcomingPayments => 'Upcoming payments';
  @override
  String nextDays(int days) => '$days days';
  @override
  String get total => 'Total';
  @override
  String get noUpcoming => 'Nothing due in the next 30 days.';
  @override
  String get firstSavingHint =>
      'Cancel something you don’t use and watch your savings grow here.';
  @override
  String get markCancelled => 'I cancelled it';
  @override
  String get markCancelledTitle => 'Mark as cancelled?';
  @override
  String markCancelledBody(String name, String amount) =>
      'Reminders for “$name” stop and $amount a year is added to your savings.';
  @override
  String get reactivate => 'Reactivate';
  @override
  String get activeSection => 'Active';
  @override
  String get cancelledSection => 'Cancelled';
  @override
  String get sortedByCost => 'By monthly cost';
  @override
  String cancelledOn(String date) => 'Cancelled · $date';
  @override
  String get receiptTitle => '*** SAVINGS RECEIPT ***';
  @override
  String receiptNo(int number, String date) =>
      '$date · RECEIPT NO ${number.toString().padLeft(4, '0')}';
  @override
  String get yearlyGain => 'Saved per year';
  @override
  String get noBankNote => 'Calculated without bank access';
  @override
  String get stampCancelled => 'Cancelled';
  @override
  String get savingsEmptyTitle => 'Your receipt is empty';
  @override
  String get savingsEmptyBody =>
      'When you cancel something you don’t use, tap “I cancelled it” on its '
      'page. The money you save turns into a receipt here.';
  @override
  String get goToSubscriptions => 'Go to subscriptions';

  @override
  String deadlineTitle(String name) => '$name: cancel deadline coming up';
  @override
  String deadlineBodyTrial(String date) =>
      'Your trial ends on $date. Cancel before then if you don’t want it.';
  @override
  String deadlineBodyContract(String date) =>
      'Last day to cancel is $date. Miss it and the contract renews.';
  @override
  String get alertTrial => 'Trial ending';
  @override
  String get alertContract => 'Cancel deadline';
  @override
  String trialChargesOn(String date) => 'You’ll be charged from $date';
  @override
  String contractRenewsOn(String date) => 'Miss it and it renews on $date';
  @override
  String contractEndsOn(String date) => 'Contract ends on $date';
  @override
  String get daysShort => 'days';
  @override
  String get quickAdd => 'Quick add';
  @override
  String get trialLabel => 'I’m on a free trial';
  @override
  String get trialEnds => 'Trial ends (first payment)';
  @override
  String get contractSection => 'Contract';
  @override
  String get commitmentEnd => 'Minimum term ends';
  @override
  String get noCommitment => 'No minimum term';
  @override
  String get noticePeriod => 'Notice period';
  @override
  String get noticeNone => 'None';
  @override
  String noticeDaysLabel(int days) => '$days days';
  @override
  String noticeMonthsLabel(int months) =>
      months == 1 ? '1 month' : '$months months';
  @override
  String get renewal => 'If not cancelled in time';
  @override
  String get renewNone => 'Ends';
  @override
  String get renewMonthly => 'Renews monthly';
  @override
  String get renewYearly => 'Renews yearly';
  @override
  String get cancelUrlLabel => 'Cancellation page link';
  @override
  String get remove => 'Remove';
  @override
  String get howToCancel => 'How to cancel';
  @override
  String get cancelAssistant => 'Cancel assistant';
  @override
  String get stepsTitle => 'Steps';
  @override
  List<String> get cancelSteps => const [
    'Open the service’s account page and sign in.',
    'Go to “Subscription”, “Membership” or “Plan”.',
    'Cancel and keep the confirmation email.',
    'Then tap “I cancelled it” here so your savings get on the receipt.',
  ];
  @override
  String get openCancelPage => 'Open cancellation page';
  @override
  String get openPlay => 'My Google Play subscriptions';
  @override
  String get playHint => 'If you pay through Google Play, cancel it there.';
  @override
  String get letterTitle => 'Cancellation letter';
  @override
  String get letterHint =>
      'A ready-made text (PDF) for services that want cancellation in '
      'writing. You send it yourself by email or post.';
  @override
  String get createLetter => 'Create letter';
  @override
  String get letterFullName => 'Full name';
  @override
  String get letterCustomerNo => 'Customer / contract no. (if any)';
  @override
  String get letterAddress => 'Address (optional)';
  @override
  String get letterCreate => 'Create PDF and share';
  @override
  String get notLegalAdvice => 'This text is not legal advice.';
  @override
  String linkCheckedOn(String date) => 'Links last checked: $date';
  @override
  String get linkOpenFailed => 'Couldn’t open the link.';
  @override
  String letterSubject(String name) =>
      'Subject: Cancellation of my $name subscription';
  @override
  String get letterGreeting => 'Dear Sir or Madam,';
  @override
  String letterBody(String name) =>
      'I hereby cancel my $name subscription / contract at the earliest '
      'possible date. Please do not charge me after that date and confirm '
      'the cancellation and its effective end date in writing.';
  @override
  String letterCustomerLine(String number) =>
      'Customer / contract no.: $number';
  @override
  String get letterClosing => 'Kind regards,';
  @override
  String get backupSection => 'Backup';
  @override
  String get backupExport => 'Save backup to a file';
  @override
  String get backupImport => 'Restore from backup';
  @override
  String get backupHint =>
      'If your phone’s Google backup is on, your data is also backed up '
      'automatically.';
  @override
  String get importConfirmTitle => 'Restore backup?';
  @override
  String importConfirmBody(int count) =>
      '$count subscriptions will be added. Existing ones are kept.';
  @override
  String importDone(int count) => '$count subscriptions restored.';
  @override
  String get importFailed => 'Couldn’t read the file. Is it a Subtrack backup?';

  @override
  String get valueCheck => 'Value check';
  @override
  String pendingDecisions(int count) => count == 1
      ? '1 subscription awaits your verdict'
      : '$count subscriptions await your verdict';
  @override
  String get start => 'Start';
  @override
  String get worthIt => 'Worth it?';
  @override
  String usageQuestion(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'How often did you watch this month?',
    SubscriptionCategory.music => 'On how many days did you listen?',
    SubscriptionCategory.fitness => 'How often did you go this month?',
    SubscriptionCategory.gaming => 'How often did you play this month?',
    SubscriptionCategory.news ||
    SubscriptionCategory.education => 'How often did you open it?',
    _ => 'How often did you use it this month?',
  };
  @override
  String get verdictPrompt => 'Pick one and we’ll work out the cost per use.';
  @override
  String verdictUnused(String amount) =>
      'You didn’t use it: $amount went to waste.';
  @override
  String verdictPerUse(String amount) => 'About $amount per use';
  @override
  String decisionLabel(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'Cancel',
    UsageDecision.later => 'Not sure',
    UsageDecision.keep => 'Keep',
  };
  @override
  String decisionShort(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'Cancel',
    UsageDecision.later => 'Maybe',
    UsageDecision.keep => 'Keep',
  };
  @override
  String get checkDone => 'Check complete';
  @override
  String get couldSaveYearly => 'You could save per year';
  @override
  String get cancelNow => 'Cancel now';
  @override
  String get checkDoneHint =>
      'The assistant walks you through cancelling the ones you chose.';
  @override
  String get unusedBadge => 'Unused';
  @override
  String get valueCheckNotifTitle => 'Time for your value check';
  @override
  String get valueCheckNotifBody =>
      'Were your subscriptions worth it this month? Take a minute.';
  @override
  String get close => 'Close';

  @override
  String get priceRadar => 'Price radar';
  @override
  String priceIncreasesCount(int count) => count == 1
      ? '1 subscription got pricier'
      : '$count subscriptions got pricier';
  @override
  String extraPerYear(String amount) => '+$amount a year more';
  @override
  String get priceRadarHero => 'Yearly cost of price rises';
  @override
  String get last12Months => 'Last 12 months';
  @override
  String get noPriceChanges =>
      'No price rises in the last 12 months. When a subscription gets '
      'pricier, update its amount and the radar shows the difference here.';
  @override
  String sinceDate(String date) => 'since $date';
  @override
  String percent(double value) {
    final n = value.abs().round();
    return value >= 0 ? '+$n%' : '-$n%';
  }

  @override
  String get amountHistoryTitle => 'Amount history';
  @override
  String get variableLabel => 'Amount changes every time (bill)';
  @override
  String get estimated => 'Estimated';
  @override
  String get enterBill => 'Enter bill amount';
  @override
  String get billDate => 'Billing date';
  @override
  String get installmentLabel => 'Paid in instalments';
  @override
  String get installmentCount => 'Number of instalments';
  @override
  String get installmentAmountHint =>
      'Enter the amount of one instalment in the amount field above.';
  @override
  String installmentTotal(String amount) => 'Total $amount';
  @override
  String installmentProgress(int paid, int total) => '$paid/$total paid';
  @override
  String get endedSection => 'Paid off';
  @override
  String get ended => 'Paid off';

  @override
  String get proTagline => 'Keep more of your money every month.';
  @override
  List<String> get proFeatures => const [
    'Unlimited subscriptions',
    'Price radar details',
    'Cancellation letter (PDF)',
    'Backup and restore',
    'Home screen widget',
    'Share your savings receipt',
  ];
  @override
  String freeLimitReached(int count) =>
      'The free version holds up to $count subscriptions.';
  @override
  String get planYearly => 'Yearly';
  @override
  String get planLifetime => 'Lifetime';
  @override
  String yearlyPrice(String price) => '$price / year';
  @override
  String lifetimePrice(String price) => '$price · one-time';
  @override
  String get recommended => 'Recommended';
  @override
  String get buyPro => 'Get Pro';
  @override
  String get restorePurchases => 'Restore purchase';
  @override
  String get storeUnavailable =>
      'Couldn’t reach the store. Check your connection and Google Play account.';
  @override
  String get subscriptionTerms =>
      'The yearly plan renews every year until cancelled. You can cancel any '
      'time in Google Play › Subscriptions.';
  @override
  String get youArePro => 'You’re Pro. Thank you!';
  @override
  String get seePro => 'See Pro';
  @override
  String get share => 'Share';
  @override
  String get widgetNext => 'Next';
  @override
  String get widgetLocked => 'Widget unlocks with Pro';
  @override
  String get addWidget => 'Add widget to home screen';
  @override
  String get widgetHint =>
      'Widget: long-press your home screen › Widgets › Subtrack.';

  @override
  String get theme => 'Theme';
  @override
  String get themeSystem => 'System';
  @override
  String get themeLight => 'Light';
  @override
  String get themeDark => 'Dark';
  @override
  String get language => 'Language';
  @override
  String get languageSystem => 'Automatic (by region)';
  @override
  String get mainCurrency => 'Main currency';
  @override
  String get mainCurrencyHelp => 'The summary is shown in this currency.';
  @override
  String get notifications => 'Notifications';
  @override
  String get notificationsAllow => 'Allow notifications';
  @override
  String get notificationsDenied =>
      'Not allowed. You can turn them on in your phone settings.';

  @override
  String get reminderChannel => 'Payment reminders';
  @override
  String reminderTitle(String name) => '$name payment coming up';
  @override
  String reminderBodyToday(String amount) => '$amount is due today';
  @override
  String reminderBodyOn(String amount, String date) =>
      '$amount is due on $date';
}

class AppStringsDe extends AppStrings {
  const AppStringsDe();

  @override
  String get localeName => 'de';
  @override
  String get thisMonth => 'Diesen Monat';
  @override
  String remaining(String amount) => 'Noch $amount';
  @override
  String perYear(String amount) => '$amount pro Jahr';
  @override
  String get otherCurrencies => 'Andere Währungen';
  @override
  String get thisWeek => 'Diese Woche';
  @override
  String get laterThisMonth => 'Später im Monat';
  @override
  String get later => 'Danach';
  @override
  String get today => 'Heute';
  @override
  String get tomorrow => 'Morgen';
  @override
  String inDays(int days) => 'in $days Tagen';
  @override
  String get emptyTitle => 'Noch keine Abos';
  @override
  String get emptyBody =>
      'Netflix, Miete, Handyvertrag… Trage deine regelmäßigen Zahlungen ein '
      'und sieh auf einen Blick, was wann fällig ist.';
  @override
  String get addSubscription => 'Abo hinzufügen';
  @override
  String get settings => 'Einstellungen';
  @override
  String activeCount(int count) => count == 1 ? '1 Abo' : '$count Abos';

  @override
  String cycleLabel(CycleUnit unit, int count) {
    if (count == 1) {
      return switch (unit) {
        CycleUnit.day => 'Täglich',
        CycleUnit.week => 'Wöchentlich',
        CycleUnit.month => 'Monatlich',
        CycleUnit.year => 'Jährlich',
      };
    }
    return 'Alle $count ${unitName(unit, count)}';
  }

  @override
  String unitName(CycleUnit unit, int count) => switch (unit) {
    CycleUnit.day => count == 1 ? 'Tag' : 'Tage',
    CycleUnit.week => count == 1 ? 'Woche' : 'Wochen',
    CycleUnit.month => count == 1 ? 'Monat' : 'Monate',
    CycleUnit.year => count == 1 ? 'Jahr' : 'Jahre',
  };
  @override
  String get weekly => 'Wöchentlich';
  @override
  String get monthly => 'Monatlich';
  @override
  String get yearly => 'Jährlich';
  @override
  String get custom => 'Eigene';
  @override
  String get every => 'Alle';

  @override
  String get newSubscription => 'Neues Abo';
  @override
  String get editSubscription => 'Abo bearbeiten';
  @override
  String get name => 'Name';
  @override
  String get nameHint => 'z. B. Netflix';
  @override
  String get currency => 'Währung';
  @override
  String get cycle => 'Abrechnungszeitraum';
  @override
  String get firstPayment => 'Erste Zahlung';
  @override
  String get category => 'Kategorie';
  @override
  String get color => 'Farbe';
  @override
  String get reminder => 'Erinnerung';
  @override
  String get reminderOff => 'Aus';
  @override
  String get reminderSameDay => 'Am selben Tag';
  @override
  String reminderDaysBefore(int days) =>
      days == 1 ? '1 Tag vorher' : '$days Tage vorher';
  @override
  String get note => 'Notiz';
  @override
  String get save => 'Speichern';
  @override
  String get delete => 'Löschen';
  @override
  String get cancel => 'Abbrechen';
  @override
  String get deleteTitle => 'Löschen?';
  @override
  String deleteBody(String name) =>
      '„$name“ und die Erinnerungen werden endgültig gelöscht.';
  @override
  String get nameRequired => 'Gib einen Namen ein';
  @override
  String get amountRequired => 'Gib einen gültigen Betrag ein';
  @override
  String nextPaymentOn(String date) => 'Nächste Zahlung: $date';
  @override
  String categoryName(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'Serien & Filme',
    SubscriptionCategory.music => 'Musik',
    SubscriptionCategory.software => 'Software',
    SubscriptionCategory.cloud => 'Cloud',
    SubscriptionCategory.gaming => 'Gaming',
    SubscriptionCategory.news => 'News & Magazine',
    SubscriptionCategory.fitness => 'Fitness',
    SubscriptionCategory.phone => 'Handy & Internet',
    SubscriptionCategory.utilities => 'Nebenkosten',
    SubscriptionCategory.housing => 'Miete & Wohnen',
    SubscriptionCategory.insurance => 'Versicherung',
    SubscriptionCategory.education => 'Bildung',
    SubscriptionCategory.other => 'Sonstiges',
  };

  @override
  String get tabOverview => 'Übersicht';
  @override
  String get tabSubscriptions => 'Abos';
  @override
  String get tabSavings => 'Ersparnis';
  @override
  String get yearlySavings => 'Deine Ersparnis pro Jahr';
  @override
  String perMonthPlus(String amount) => '+$amount/Monat';
  @override
  String cancelledCount(int count) => '$count gekündigt';
  @override
  String get dueThisMonth => 'Diesen Monat fällig';
  @override
  String get leftThisMonth => 'Noch offen';
  @override
  String get yearlyCost => 'Pro Jahr';
  @override
  String get upcomingPayments => 'Anstehende Zahlungen';
  @override
  String nextDays(int days) => '$days Tage';
  @override
  String get total => 'Summe';
  @override
  String get noUpcoming => 'In den nächsten 30 Tagen ist nichts fällig.';
  @override
  String get firstSavingHint =>
      'Kündige, was du nicht nutzt – hier wächst deine Ersparnis.';
  @override
  String get markCancelled => 'Gekündigt';
  @override
  String get markCancelledTitle => 'Als gekündigt markieren?';
  @override
  String markCancelledBody(String name, String amount) =>
      'Erinnerungen für „$name“ stoppen und $amount pro Jahr zählen zu deiner '
      'Ersparnis.';
  @override
  String get reactivate => 'Wieder aktivieren';
  @override
  String get activeSection => 'Aktiv';
  @override
  String get cancelledSection => 'Gekündigt';
  @override
  String get sortedByCost => 'Nach Monatskosten';
  @override
  String cancelledOn(String date) => 'Gekündigt · $date';
  @override
  String get receiptTitle => '*** SPARBELEG ***';
  @override
  String receiptNo(int number, String date) =>
      '$date · BELEG-NR. ${number.toString().padLeft(4, '0')}';
  @override
  String get yearlyGain => 'Ersparnis pro Jahr';
  @override
  String get noBankNote => 'Ohne Bankzugang berechnet';
  @override
  String get stampCancelled => 'Gekündigt';
  @override
  String get savingsEmptyTitle => 'Dein Beleg ist noch leer';
  @override
  String get savingsEmptyBody =>
      'Wenn du ein ungenutztes Abo kündigst, tippe auf seiner Seite auf '
      '„Gekündigt“. Deine Ersparnis wird hier zum Beleg.';
  @override
  String get goToSubscriptions => 'Zu den Abos';

  @override
  String deadlineTitle(String name) => '$name: Kündigungsfrist läuft ab';
  @override
  String deadlineBodyTrial(String date) =>
      'Dein Probeabo endet am $date. Kündige vorher, wenn du es nicht willst.';
  @override
  String deadlineBodyContract(String date) =>
      'Letzter Kündigungstag ist der $date. Danach verlängert sich der Vertrag.';
  @override
  String get alertTrial => 'Probeabo endet';
  @override
  String get alertContract => 'Kündigungsfrist';
  @override
  String trialChargesOn(String date) => 'Kostenpflichtig ab $date';
  @override
  String contractRenewsOn(String date) => 'Sonst Verlängerung am $date';
  @override
  String contractEndsOn(String date) => 'Vertrag endet am $date';
  @override
  String get daysShort => 'Tage';
  @override
  String get quickAdd => 'Schnell hinzufügen';
  @override
  String get trialLabel => 'Ich bin im kostenlosen Probeabo';
  @override
  String get trialEnds => 'Probeabo endet (erste Zahlung)';
  @override
  String get contractSection => 'Vertrag';
  @override
  String get commitmentEnd => 'Mindestlaufzeit endet';
  @override
  String get noCommitment => 'Keine Mindestlaufzeit';
  @override
  String get noticePeriod => 'Kündigungsfrist';
  @override
  String get noticeNone => 'Keine';
  @override
  String noticeDaysLabel(int days) => '$days Tage';
  @override
  String noticeMonthsLabel(int months) =>
      months == 1 ? '1 Monat' : '$months Monate';
  @override
  String get renewal => 'Ohne rechtzeitige Kündigung';
  @override
  String get renewNone => 'Endet';
  @override
  String get renewMonthly => 'Monatlich verlängert';
  @override
  String get renewYearly => 'Jährlich verlängert';
  @override
  String get cancelUrlLabel => 'Link zur Kündigungsseite';
  @override
  String get remove => 'Entfernen';
  @override
  String get howToCancel => 'Wie kündige ich?';
  @override
  String get cancelAssistant => 'Kündigungshilfe';
  @override
  String get stepsTitle => 'Schritte';
  @override
  List<String> get cancelSteps => const [
    'Öffne die Kontoseite des Dienstes und melde dich an.',
    'Gehe zu „Abo“, „Mitgliedschaft“ oder „Tarif“.',
    'Kündige und bewahre die Bestätigungs-E-Mail auf.',
    'Tippe danach hier auf „Gekündigt“, damit es auf deinem Sparbeleg landet.',
  ];
  @override
  String get openCancelPage => 'Kündigungsseite öffnen';
  @override
  String get openPlay => 'Meine Google-Play-Abos';
  @override
  String get playHint => 'Zahlst du über Google Play, kündigst du dort.';
  @override
  String get letterTitle => 'Kündigungsschreiben';
  @override
  String get letterHint =>
      'Fertiger Text (PDF) für Anbieter, die eine schriftliche Kündigung '
      'wollen. Du verschickst ihn selbst per E-Mail oder Post.';
  @override
  String get createLetter => 'Schreiben erstellen';
  @override
  String get letterFullName => 'Vor- und Nachname';
  @override
  String get letterCustomerNo => 'Kunden- / Vertragsnummer (falls vorhanden)';
  @override
  String get letterAddress => 'Adresse (optional)';
  @override
  String get letterCreate => 'PDF erstellen und teilen';
  @override
  String get notLegalAdvice => 'Dieser Text ist keine Rechtsberatung.';
  @override
  String linkCheckedOn(String date) => 'Links zuletzt geprüft: $date';
  @override
  String get linkOpenFailed => 'Link konnte nicht geöffnet werden.';
  @override
  String letterSubject(String name) =>
      'Betreff: Kündigung meines Abos bei $name';
  @override
  String get letterGreeting => 'Sehr geehrte Damen und Herren,';
  @override
  String letterBody(String name) =>
      'hiermit kündige ich meinen Vertrag / mein Abonnement bei $name '
      'fristgerecht zum nächstmöglichen Zeitpunkt. Bitte bestätigen Sie mir '
      'die Kündigung sowie den Beendigungszeitpunkt schriftlich. Weiteren '
      'Abbuchungen nach diesem Zeitpunkt widerspreche ich.';
  @override
  String letterCustomerLine(String number) =>
      'Kunden- / Vertragsnummer: $number';
  @override
  String get letterClosing => 'Mit freundlichen Grüßen';
  @override
  String get backupSection => 'Sicherung';
  @override
  String get backupExport => 'Sicherung als Datei speichern';
  @override
  String get backupImport => 'Aus Sicherung wiederherstellen';
  @override
  String get backupHint =>
      'Ist die Google-Sicherung deines Handys aktiv, werden deine Daten '
      'zusätzlich automatisch gesichert.';
  @override
  String get importConfirmTitle => 'Sicherung wiederherstellen?';
  @override
  String importConfirmBody(int count) =>
      '$count Abos werden hinzugefügt. Vorhandene bleiben erhalten.';
  @override
  String importDone(int count) => '$count Abos wiederhergestellt.';
  @override
  String get importFailed =>
      'Datei konnte nicht gelesen werden. Ist es eine Subtrack-Sicherung?';

  @override
  String get valueCheck => 'Wertcheck';
  @override
  String pendingDecisions(int count) => count == 1
      ? '1 Abo wartet auf deine Entscheidung'
      : '$count Abos warten auf deine Entscheidung';
  @override
  String get start => 'Los';
  @override
  String get worthIt => 'Lohnt es sich?';
  @override
  String usageQuestion(SubscriptionCategory category) => switch (category) {
    SubscriptionCategory.streaming => 'Wie oft hast du diesen Monat geschaut?',
    SubscriptionCategory.music => 'An wie vielen Tagen hast du gehört?',
    SubscriptionCategory.fitness => 'Wie oft warst du diesen Monat dort?',
    SubscriptionCategory.gaming => 'Wie oft hast du diesen Monat gespielt?',
    SubscriptionCategory.news ||
    SubscriptionCategory.education => 'Wie oft hast du es geöffnet?',
    _ => 'Wie oft hast du es diesen Monat genutzt?',
  };
  @override
  String get verdictPrompt =>
      'Wähle eine Option – wir rechnen die Kosten pro Nutzung aus.';
  @override
  String verdictUnused(String amount) =>
      'Nicht genutzt: $amount waren umsonst.';
  @override
  String verdictPerUse(String amount) => 'Etwa $amount pro Nutzung';
  @override
  String decisionLabel(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'Kündigen',
    UsageDecision.later => 'Unsicher',
    UsageDecision.keep => 'Behalten',
  };
  @override
  String decisionShort(UsageDecision decision) => switch (decision) {
    UsageDecision.cancel => 'Kündigen',
    UsageDecision.later => 'Später',
    UsageDecision.keep => 'Behalten',
  };
  @override
  String get checkDone => 'Check abgeschlossen';
  @override
  String get couldSaveYearly => 'Mögliche Ersparnis pro Jahr';
  @override
  String get cancelNow => 'Jetzt kündigen';
  @override
  String get checkDoneHint =>
      'Die Kündigungshilfe führt dich Schritt für Schritt durch die gewählten Abos.';
  @override
  String get unusedBadge => 'Ungenutzt';
  @override
  String get valueCheckNotifTitle => 'Zeit für deinen Wertcheck';
  @override
  String get valueCheckNotifBody =>
      'Haben sich deine Abos diesen Monat gelohnt? Nimm dir eine Minute.';
  @override
  String get close => 'Schließen';

  @override
  String get priceRadar => 'Preisradar';
  @override
  String priceIncreasesCount(int count) =>
      count == 1 ? '1 Abo wurde teurer' : '$count Abos wurden teurer';
  @override
  String extraPerYear(String amount) => '+$amount pro Jahr mehr';
  @override
  String get priceRadarHero => 'Mehrkosten durch Preiserhöhungen';
  @override
  String get last12Months => 'Letzte 12 Monate';
  @override
  String get noPriceChanges =>
      'Keine Preiserhöhungen in den letzten 12 Monaten. Wird ein Abo teurer, '
      'aktualisiere den Betrag – das Radar zeigt hier den Unterschied.';
  @override
  String sinceDate(String date) => 'seit $date';
  @override
  String percent(double value) {
    final n = value.abs().round();
    return value >= 0 ? '+$n %' : '-$n %';
  }

  @override
  String get amountHistoryTitle => 'Betragsverlauf';
  @override
  String get variableLabel => 'Betrag ändert sich jedes Mal (Rechnung)';
  @override
  String get estimated => 'Geschätzt';
  @override
  String get enterBill => 'Rechnungsbetrag eingeben';
  @override
  String get billDate => 'Rechnungsdatum';
  @override
  String get installmentLabel => 'Ratenzahlung';
  @override
  String get installmentCount => 'Anzahl der Raten';
  @override
  String get installmentAmountHint =>
      'Gib oben im Betragsfeld den Betrag einer Rate ein.';
  @override
  String installmentTotal(String amount) => 'Gesamt $amount';
  @override
  String installmentProgress(int paid, int total) => '$paid/$total Raten';
  @override
  String get endedSection => 'Abbezahlt';
  @override
  String get ended => 'Abbezahlt';

  @override
  String get proTagline => 'Jeden Monat mehr Geld behalten.';
  @override
  List<String> get proFeatures => const [
    'Unbegrenzt viele Abos',
    'Preisradar im Detail',
    'Kündigungsschreiben (PDF)',
    'Sichern und wiederherstellen',
    'Startbildschirm-Widget',
    'Sparbeleg teilen',
  ];
  @override
  String freeLimitReached(int count) =>
      'In der Gratisversion sind bis zu $count Abos möglich.';
  @override
  String get planYearly => 'Jährlich';
  @override
  String get planLifetime => 'Lebenslang';
  @override
  String yearlyPrice(String price) => '$price / Jahr';
  @override
  String lifetimePrice(String price) => '$price · einmalig';
  @override
  String get recommended => 'Empfohlen';
  @override
  String get buyPro => 'Pro holen';
  @override
  String get restorePurchases => 'Kauf wiederherstellen';
  @override
  String get storeUnavailable =>
      'Store nicht erreichbar. Prüfe deine Verbindung und dein Google-Play-Konto.';
  @override
  String get subscriptionTerms =>
      'Der Jahresplan verlängert sich jährlich, bis du kündigst. Kündigen '
      'kannst du jederzeit unter Google Play › Abos.';
  @override
  String get youArePro => 'Du bist Pro. Danke!';
  @override
  String get seePro => 'Pro ansehen';
  @override
  String get share => 'Teilen';
  @override
  String get widgetNext => 'Nächste';
  @override
  String get widgetLocked => 'Widget mit Pro freischalten';
  @override
  String get addWidget => 'Widget hinzufügen';
  @override
  String get widgetHint =>
      'Widget: Startbildschirm lange drücken › Widgets › Subtrack.';

  @override
  String get theme => 'Design';
  @override
  String get themeSystem => 'System';
  @override
  String get themeLight => 'Hell';
  @override
  String get themeDark => 'Dunkel';
  @override
  String get language => 'Sprache';
  @override
  String get languageSystem => 'Automatisch (nach Region)';
  @override
  String get mainCurrency => 'Hauptwährung';
  @override
  String get mainCurrencyHelp =>
      'Die Übersicht wird in dieser Währung angezeigt.';
  @override
  String get notifications => 'Benachrichtigungen';
  @override
  String get notificationsAllow => 'Benachrichtigungen erlauben';
  @override
  String get notificationsDenied =>
      'Nicht erlaubt. Du kannst sie in den Handy-Einstellungen aktivieren.';

  @override
  String get reminderChannel => 'Zahlungserinnerungen';
  @override
  String reminderTitle(String name) => '$name wird bald fällig';
  @override
  String reminderBodyToday(String amount) => 'Heute werden $amount fällig';
  @override
  String reminderBodyOn(String amount, String date) =>
      'Am $date werden $amount fällig';
}
