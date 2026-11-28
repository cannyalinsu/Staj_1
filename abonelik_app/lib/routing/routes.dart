/// Uygulamadaki adresler.
abstract final class Routes {
  static const home = '/';
  static const subscriptions = '/subscriptions';
  static const savings = '/savings';
  static const newSubscription = '/new';
  static const editPath = '/edit/:id';
  static const settings = '/settings';

  static String edit(int id) => '/edit/$id';
}
