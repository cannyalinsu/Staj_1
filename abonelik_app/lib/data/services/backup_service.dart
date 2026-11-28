import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/subscription.dart';
import '../repositories/subscription_repository.dart';

/// Abonelikleri JSON dosyasına yedekler ve geri yükler.
///
/// Android'in otomatik Google yedeğine ek olarak, telefon değiştirirken ya
/// da yedek kapalıyken veriyi elde tutmak için.
class BackupService {
  BackupService({required this._repository});

  static const _format = 'subtrack-backup';
  static const _version = 1;

  final SubscriptionRepository _repository;

  /// Tüm abonelikleri JSON metnine çevirir.
  Future<String> encode() async {
    final all = await _repository.getAll();
    return const JsonEncoder.withIndent('  ').convert({
      'format': _format,
      'version': _version,
      'subscriptions': [for (final s in all) s.toMap()..remove('id')],
    });
  }

  /// Yedeği geçici klasöre yazar; paylaşmak için dosya yolunu döndürür.
  Future<String> exportToFile(DateTime now) async {
    final dir = await getTemporaryDirectory();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'subtrack-$stamp.json'));
    await file.writeAsString(await encode());
    return file.path;
  }

  /// Yedek metnini okur. Biçim tanınmazsa [FormatException] atar.
  List<Subscription> decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map || json['format'] != _format) {
      throw const FormatException('Subtrack yedeği değil');
    }
    final list = json['subscriptions'];
    if (list is! List) throw const FormatException('Abonelik listesi yok');
    return [
      for (final item in list)
        Subscription.fromMap({
          ...Map<String, Object?>.from(item as Map),
          'id': null,
        }),
    ];
  }

  /// Yedekteki abonelikleri yeni kayıt olarak ekler; eklenen sayısını
  /// döndürür. Mevcut kayıtlar silinmez.
  Future<int> restore(List<Subscription> subscriptions) async {
    for (final s in subscriptions) {
      await _repository.save(s);
    }
    return subscriptions.length;
  }
}
