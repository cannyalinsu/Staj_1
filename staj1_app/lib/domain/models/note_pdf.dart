import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;

import 'drawing.dart';

/// Nota eklenmiş bir PDF ve sayfalarının üzerine alınan el yazısı notlar.
class NotePdf {
  const NotePdf({
    required this.file,
    required this.title,
    this.annotations = const {},
  });

  /// Uygulama klasöründeki dosya adı.
  final String file;

  /// Kullanıcıya gösterilen ad (ör. "Fizik ders notları.pdf").
  final String title;

  /// Sayfa numarası (1'den başlar) → o sayfanın üzerine çizilenler.
  /// Koordinatlar sayfa genişliğine oranlıdır; sayfa hangi yakınlaştırmada
  /// gösterilirse gösterilsin çizim yerinde kalır.
  final Map<int, Drawing> annotations;

  /// Üzerine not alınmış sayfa sayısı.
  int get annotatedPageCount => annotations.values.where((d) => !d.isEmpty).length;

  NotePdf copyWith({Map<int, Drawing>? annotations}) =>
      NotePdf(file: file, title: title, annotations: annotations ?? this.annotations);

  // ---- Veritabanında saklamak için JSON ----

  String toJson() => jsonEncode({
        'file': file,
        'title': title,
        'pages': {
          for (final e in annotations.entries)
            if (!e.value.isEmpty) '${e.key}': e.value.toJson(),
        },
      });

  factory NotePdf.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final pages = (json['pages'] as Map<String, dynamic>? ?? const {});
    return NotePdf(
      file: json['file'] as String,
      title: json['title'] as String,
      annotations: {
        for (final e in pages.entries) int.parse(e.key): Drawing.fromJson(e.value as String),
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotePdf &&
      other.file == file &&
      other.title == title &&
      mapEquals(other.annotations, annotations);

  @override
  int get hashCode => Object.hash(
        file,
        title,
        Object.hashAllUnordered(annotations.entries.map((e) => Object.hash(e.key, e.value))),
      );
}
