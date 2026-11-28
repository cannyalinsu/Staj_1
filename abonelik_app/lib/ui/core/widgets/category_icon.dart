import 'package:material_ui/material_ui.dart';

import '../../../domain/models/subscription.dart';

IconData categoryIcon(SubscriptionCategory category) => switch (category) {
  SubscriptionCategory.streaming => Icons.movie_outlined,
  SubscriptionCategory.music => Icons.music_note_outlined,
  SubscriptionCategory.software => Icons.apps_outlined,
  SubscriptionCategory.cloud => Icons.cloud_outlined,
  SubscriptionCategory.gaming => Icons.sports_esports_outlined,
  SubscriptionCategory.news => Icons.newspaper_outlined,
  SubscriptionCategory.fitness => Icons.fitness_center_outlined,
  SubscriptionCategory.phone => Icons.wifi_outlined,
  SubscriptionCategory.utilities => Icons.bolt_outlined,
  SubscriptionCategory.housing => Icons.home_outlined,
  SubscriptionCategory.insurance => Icons.shield_outlined,
  SubscriptionCategory.education => Icons.school_outlined,
  SubscriptionCategory.other => Icons.category_outlined,
};
