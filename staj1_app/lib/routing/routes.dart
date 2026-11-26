/// Uygulamadaki sayfa adresleri. Adresleri tek yerde tutmak,
/// yazım hatalarını önler.
abstract final class Routes {
  static const home = '/';
  static const newNotePath = '/note/new';
  static const notePath = '/note/:id';
  static const drawing = '/drawing';

  static String note(int id) => '/note/$id';

  static String newNote({int? folderId}) =>
      folderId == null ? newNotePath : '$newNotePath?folder=$folderId';
}
