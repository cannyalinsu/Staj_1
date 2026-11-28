import 'package:url_launcher/url_launcher.dart';

/// Bağlantıları telefonun tarayıcısında/uygulamasında açar.
abstract class LinkService {
  /// Açıldıysa `true`.
  Future<bool> open(String url);
}

class UrlLauncherLinkService implements LinkService {
  @override
  Future<bool> open(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
