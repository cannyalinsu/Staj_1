import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../../domain/heat_field.dart';
import '../../../../domain/models/plan.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this._repo);
  final PlanRepository _repo;

  bool loading = true;
  List<Plan> plans = const [];
  Plan? current;
  HeatField? field;

  Future<void> load({int? select}) async {
    plans = await _repo.plans();
    final want = select ?? current?.id;
    current = plans.where((p) => p.id == want).firstOrNull ?? plans.firstOrNull;
    field = current == null ? null : HeatField(current!);
    loading = false;
    notifyListeners();
  }

  void select(Plan plan) {
    current = plan;
    field = HeatField(plan);
    notifyListeners();
  }

  Future<int> create(String name) async {
    final id = await _repo.create(name.trim().isEmpty ? 'Evim' : name.trim());
    await load(select: id);
    return id;
  }

  Future<void> openDemo() async => load(select: await _repo.createDemo());

  Future<void> delete(Plan plan) async {
    await _repo.delete(plan.id);
    if (current?.id == plan.id) current = null;
    await load();
  }

  Future<void> clearSamples() async {
    if (current == null) return;
    await _repo.clearSamples(current!.id);
    await load();
  }
}
