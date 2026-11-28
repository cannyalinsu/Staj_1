/// Uygulamadaki adresler.
abstract final class Routes {
  static const home = '/';
  static const subscriptions = '/subscriptions';
  static const savings = '/savings';
  static const newSubscription = '/new';
  static const editPath = '/edit/:id';
  static const settings = '/settings';
  static const cancelPath = '/cancel/:id';
  static const valueCheck = '/check';
  static const prices = '/prices';
  static const pro = '/pro';

  static String edit(int id) => '/edit/$id';
  static String cancel(int id) => '/cancel/$id';
}
