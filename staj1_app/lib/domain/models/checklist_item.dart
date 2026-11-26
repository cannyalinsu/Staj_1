import 'dart:convert';

/// Yapılacaklar listesindeki tek bir madde.
class ChecklistItem {
  const ChecklistItem({required this.id, required this.text, this.done = false});

  /// Yeni bir madde için benzersiz kimlik üretir.
  factory ChecklistItem.create([String text = '']) =>
      ChecklistItem(id: _newId(), text: text);

  /// Sıralama ve düzenleme sırasında maddeyi tanımak için kalıcı kimlik.
  final String id;
  final String text;
  final bool done;

  ChecklistItem copyWith({String? text, bool? done}) =>
      ChecklistItem(id: id, text: text ?? this.text, done: done ?? this.done);

  static int _counter = 0;
  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_counter++).toRadixString(36)}';

  // ---- Veritabanında saklamak için JSON ----

  static String listToJson(List<ChecklistItem> items) => jsonEncode([
        for (final i in items) {'id': i.id, 't': i.text, 'd': i.done},
      ]);

  static List<ChecklistItem> listFromJson(String source) => [
        for (final raw in jsonDecode(source) as List)
          ChecklistItem(
            id: (raw as Map<String, dynamic>)['id'] as String,
            text: raw['t'] as String,
            done: raw['d'] as bool,
          ),
      ];

  @override
  bool operator ==(Object other) =>
      other is ChecklistItem && other.id == id && other.text == text && other.done == done;

  @override
  int get hashCode => Object.hash(id, text, done);
}
