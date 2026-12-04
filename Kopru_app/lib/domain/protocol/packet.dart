/// El sıkışmadan sonra şifreli kanaldan giden mesajlar.
sealed class Packet {
  const Packet();

  String get type;
  Map<String, Object?> get body => const {};

  Map<String, Object?> toJson() => {'t': type, ...body};

  static Packet fromJson(Map<String, Object?> m) {
    int i(String k) => (m[k] as num?)?.toInt() ?? 0;
    String? s(String k) => m[k] as String?;
    return switch (m['t']) {
      'ping' => Ping(i('at')),
      'pong' => Pong(i('at')),
      'pair' => PairRequest(token: s('token'), code: s('code')),
      'paired' => PairResult(ok: m['ok'] == true, reason: s('reason')),
      _ => UnknownPacket(m),
    };
  }
}

/// Gecikme ölçümü: karşı taraf aynı zamanı [Pong] ile geri yollar.
class Ping extends Packet {
  const Ping(this.at);
  final int at;
  @override
  String get type => 'ping';
  @override
  Map<String, Object?> get body => {'at': at};
}

class Pong extends Packet {
  const Pong(this.at);
  final int at;
  @override
  String get type => 'pong';
  @override
  Map<String, Object?> get body => {'at': at};
}

/// Telefonun ilk mesajı. Tanınan cihaz ikisini de boş yollar.
/// [token] QR'dan gelen uzun gizli değer; [code] elle girilen 6 hane.
class PairRequest extends Packet {
  const PairRequest({this.token, this.code});
  final String? token;
  final String? code;
  @override
  String get type => 'pair';
  @override
  Map<String, Object?> get body => {'token': ?token, 'code': ?code};
}

class PairResult extends Packet {
  const PairResult({required this.ok, this.reason});
  final bool ok;
  final String? reason;
  @override
  String get type => 'paired';
  @override
  Map<String, Object?> get body => {'ok': ok, 'reason': ?reason};
}

/// Bu sürümün tanımadığı mesaj (yeni sürümden gelmiş olabilir); yok sayılır.
class UnknownPacket extends Packet {
  const UnknownPacket(this.raw);
  final Map<String, Object?> raw;
  @override
  String get type => raw['t'] as String? ?? '?';
}
