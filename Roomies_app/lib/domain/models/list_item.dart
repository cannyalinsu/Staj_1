/// Evin iki ortak listesi. Adlar veritabanında saklanır, değiştirme.
enum ListKind { shopping, todo }

class ListItem {
  const ListItem({
    required this.id,
    required this.list,
    required this.text,
    required this.createdBy,
    required this.createdAt,
    this.doneBy,
    this.pending = false,
  });

  final String id;
  final ListKind list;
  final String text;
  final String createdBy;
  final DateTime createdAt;

  /// Tamamlayan kişi; `null` ise madde açık.
  final String? doneBy;

  /// Değişiklik henüz sunucuya ulaşmadı.
  final bool pending;

  bool get done => doneBy != null;
}
