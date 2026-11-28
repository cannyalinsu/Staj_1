import 'package:material_ui/material_ui.dart';

import '../domain/models/subscription.dart';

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
  String get languageSystem => 'Telefonun dili';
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
  String get languageSystem => 'Phone language';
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
  String get languageSystem => 'Telefonsprache';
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
