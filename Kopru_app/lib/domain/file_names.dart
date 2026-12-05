import 'text_safety.dart';

/// Karşıdan gelen dosya adını güvenli hale getirir: klasör yolu, Windows'ta
/// yasak karakterler ve ayrılmış adlar atılır.
String safeFileName(String raw) {
  // Yön çeviren karakterler uzantıyı gizleyebilir (exe'yi pdf gösterir).
  var name = stripHidden(raw).split(RegExp(r'[/\\]')).last;
  name = name.replaceAll(RegExp(r'[<>:"|?*\x00-\x1F]'), '_').trim();
  // Sondaki nokta ve boşluklar Windows'ta sorun çıkarır.
  name = name.replaceAll(RegExp(r'[. ]+$'), '');
  final stem = name.split('.').first.toUpperCase();
  if (RegExp(r'^(CON|PRN|AUX|NUL|COM\d|LPT\d)$').hasMatch(stem)) {
    name = '_$name';
  }
  if (name.isEmpty || name.startsWith('.')) name = 'dosya$name';
  if (name.length > 120) {
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 && name.length - dot <= 10 ? name.substring(dot) : '';
    name = name.substring(0, 120 - ext.length) + ext;
  }
  return name;
}

/// "rapor.pdf" varsa "rapor (1).pdf", "rapor (2).pdf"...
String numberedName(String name, int n) {
  if (n == 0) return name;
  final dot = name.lastIndexOf('.');
  return dot > 0
      ? '${name.substring(0, dot)} ($n)${name.substring(dot)}'
      : '$name ($n)';
}

String fileSize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 || v >= 100 ? 0 : 1)} ${units[i]}';
}
