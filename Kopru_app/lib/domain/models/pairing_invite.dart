import 'dart:convert';

/// Bilgisayar portu.
const defaultPort = 47820;

/// Bilgisayarın QR koduyla verdiği davet. Telefon bununla hem adresi bulur
/// hem de bilgisayarın açık anahtarını önceden bilir (araya giren olamaz).
class PairingInvite {
  const PairingInvite({
    required this.name,
    required this.addresses,
    required this.port,
    required this.hostKey,
    required this.token,
  });

  final String name;
  final List<String> addresses;
  final int port;
  final List<int> hostKey;

  /// Tek kullanımlık uzun gizli değer.
  final String token;

  String toUri() => Uri(
    scheme: 'kopru',
    host: 'pair',
    queryParameters: {
      'n': name,
      'a': addresses.join(','),
      'p': '$port',
      'k': base64Url.encode(hostKey),
      't': token,
    },
  ).toString();

  static PairingInvite? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'kopru' || uri.host != 'pair') return null;
    final q = uri.queryParameters;
    final addresses = (q['a'] ?? '').split(',').where((a) => a.isNotEmpty);
    final port = int.tryParse(q['p'] ?? '');
    final token = q['t'];
    List<int>? key;
    try {
      key = base64Url.decode(q['k'] ?? '');
    } on FormatException {
      key = null;
    }
    if (addresses.isEmpty || port == null || token == null) return null;
    if (key == null || key.length != 32) return null;
    return PairingInvite(
      name: q['n'] ?? 'Bilgisayar',
      addresses: addresses.toList(),
      port: port,
      hostKey: key,
      token: token,
    );
  }
}
