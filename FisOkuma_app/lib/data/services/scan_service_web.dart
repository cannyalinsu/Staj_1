import '../../domain/read_result.dart';

/// Web'de tarama yok; müşavir belgeleri mükellefin telefonundan gelir.
class ScanService {
  Future<String?> scan() async => null;
  Future<String?> pick() async => null;
  Future<ReadResult> read(String path) => throw UnsupportedError('Web sürümünde fiş okuma yok');
  Future<void> sweep(Set<String> used) async {}
}
