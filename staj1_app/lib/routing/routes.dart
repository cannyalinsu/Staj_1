/// Uygulamadaki sayfa adresleri. Adresleri tek yerde tutmak,
/// yazım hatalarını önler.
abstract final class Routes {
  static const home = '/';
  static const newNotePath = '/note/new';
  static const notePath = '/note/:id';
  static const drawing = '/drawing';
  static const imageViewer = '/images';
  static const pdfViewer = '/pdf';
  static const trash = '/trash';

  static String note(int id) => '/note/$id';

  /// Yeni not adresi. Klasör veya etiket görünümündeyken açılan not
  /// o klasöre / etikete ait olarak başlar.
  static String newNote({int? folderId, String? tag}) {
    final params = {'folder': ?folderId?.toString(), 'tag': ?tag};
    return params.isEmpty
        ? newNotePath
        : Uri(path: newNotePath, queryParameters: params).toString();
  }
}
