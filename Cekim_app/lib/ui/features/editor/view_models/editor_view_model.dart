import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/plan_repository.dart';
import '../../../../domain/models/plan.dart';

enum EditTool { room, router }

class EditorViewModel extends ChangeNotifier {
  EditorViewModel(this._repo, this.planId);
  final PlanRepository _repo;
  final int planId;

  Plan? plan;
  EditTool tool = EditTool.room;
  Rect? draft;
  Offset? _start;
  int? selected;
  bool dirty = false;

  static const sizes = [(8.0, 8.0), (12.0, 10.0), (16.0, 12.0), (20.0, 14.0)];

  Room? get selectedRoom => selected == null ? null : plan!.rooms[selected!];

  Future<void> load() async {
    plan = await _repo.plan(planId);
    notifyListeners();
  }

  void _change(Plan p) {
    plan = p;
    dirty = true;
    notifyListeners();
  }

  static double snap(double v) => (v * 2).roundToDouble() / 2;

  void setTool(EditTool t) {
    tool = t;
    selected = null;
    notifyListeners();
  }

  void rename(String name) {
    if (name.trim().isEmpty || name.trim() == plan!.name) return;
    _change(plan!.copyWith(name: name.trim()));
  }

  /// Alanı değiştirir; odalar sığmazsa en az odaları kapsayacak kadar kalır.
  void setSize(double w, double h) {
    var maxX = 0.0, maxY = 0.0;
    for (final r in plan!.rooms) {
      maxX = math.max(maxX, r.x + r.w);
      maxY = math.max(maxY, r.y + r.h);
    }
    _change(plan!.copyWith(width: math.max(w, maxX.ceilToDouble()), height: math.max(h, maxY.ceilToDouble())));
  }

  void panStart(Offset m) {
    if (tool != EditTool.room) return;
    selected = null;
    _start = Offset(snap(m.dx), snap(m.dy));
    draft = Rect.fromPoints(_start!, _start!);
    notifyListeners();
  }

  void panUpdate(Offset m) {
    if (_start == null) return;
    draft = Rect.fromPoints(_start!, Offset(snap(m.dx), snap(m.dy)));
    notifyListeners();
  }

  /// Sürükleme bitince yeterince büyük taslağı döndürür (ad sorulacak).
  Rect? panEnd() {
    final d = draft;
    _start = null;
    draft = null;
    notifyListeners();
    return d != null && d.width >= 1 && d.height >= 1 ? d : null;
  }

  void addRoom(Rect r, String name) {
    _change(plan!.copyWith(rooms: [
      ...plan!.rooms,
      Room(name: name, x: r.left, y: r.top, w: r.width, h: r.height),
    ]));
    selected = plan!.rooms.length - 1;
  }

  void tap(Offset m) {
    if (tool == EditTool.router) {
      _change(plan!.copyWith(routerX: () => snap(m.dx), routerY: () => snap(m.dy)));
      return;
    }
    final room = plan!.roomAt(m.dx, m.dy);
    selected = room == null ? null : plan!.rooms.indexOf(room);
    notifyListeners();
  }

  void renameRoom(String name) {
    if (selected == null || name.trim().isEmpty) return;
    final rooms = [...plan!.rooms];
    rooms[selected!] = rooms[selected!].copyWith(name: name.trim());
    _change(plan!.copyWith(rooms: rooms));
  }

  void removeRoom() {
    if (selected == null) return;
    final rooms = [...plan!.rooms]..removeAt(selected!);
    selected = null;
    _change(plan!.copyWith(rooms: rooms));
  }

  void removeRouter() => _change(plan!.copyWith(routerX: () => null, routerY: () => null));

  Future<void> save() async {
    await _repo.save(plan!);
    dirty = false;
  }
}
