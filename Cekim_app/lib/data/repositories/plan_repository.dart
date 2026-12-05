import '../../domain/demo_plan.dart';
import '../../domain/models/plan.dart';
import '../services/database_service.dart';

abstract class PlanRepository {
  /// Son değişene göre sıralı, odalar ve ölçümlerle birlikte.
  Future<List<Plan>> plans();
  Future<Plan?> plan(int id);
  Future<int> create(String name, {double width = 12, double height = 10});
  Future<int> createDemo();

  /// Ad, boyut, modem ve odaları kaydeder (odalar baştan yazılır).
  Future<void> save(Plan plan);
  Future<Sample> addSample(int planId, Sample sample);
  Future<void> deleteSample(int planId, int sampleId);
  Future<void> clearSamples(int planId);
  Future<void> delete(int id);
}

class LocalPlanRepository implements PlanRepository {
  LocalPlanRepository(this._service);
  final DatabaseService _service;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<List<Plan>> plans() async {
    final db = await _service.db;
    final rows = await db.query('plans', orderBy: 'updated_at DESC');
    return [for (final r in rows) await _load(r)];
  }

  @override
  Future<Plan?> plan(int id) async {
    final db = await _service.db;
    final rows = await db.query('plans', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _load(rows.first);
  }

  Future<Plan> _load(Map<String, Object?> r) async {
    final db = await _service.db;
    final id = r['id'] as int;
    final rooms = await db.query('rooms', where: 'plan_id = ?', whereArgs: [id], orderBy: 'id');
    final samples = await db.query('samples', where: 'plan_id = ?', whereArgs: [id], orderBy: 'id');
    return Plan(
      id: id,
      name: r['name'] as String,
      width: (r['width'] as num).toDouble(),
      height: (r['height'] as num).toDouble(),
      routerX: (r['router_x'] as num?)?.toDouble(),
      routerY: (r['router_y'] as num?)?.toDouble(),
      rooms: [
        for (final m in rooms)
          Room(
            id: m['id'] as int,
            name: m['name'] as String,
            x: (m['x'] as num).toDouble(),
            y: (m['y'] as num).toDouble(),
            w: (m['w'] as num).toDouble(),
            h: (m['h'] as num).toDouble(),
          ),
      ],
      samples: [
        for (final m in samples)
          Sample(
            id: m['id'] as int,
            x: (m['x'] as num).toDouble(),
            y: (m['y'] as num).toDouble(),
            rssi: (m['rssi'] as num).toDouble(),
            linkSpeed: m['link_speed'] as int?,
            frequency: m['frequency'] as int?,
            createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
          ),
      ],
    );
  }

  @override
  Future<int> create(String name, {double width = 12, double height = 10}) async {
    final db = await _service.db;
    return db.insert('plans', {
      'name': name,
      'width': width,
      'height': height,
      'updated_at': _now,
    });
  }

  @override
  Future<int> createDemo() async {
    final demo = demoPlan();
    final id = await create(demo.name, width: demo.width, height: demo.height);
    await save(demo.copyWith().withId(id));
    for (final s in demo.samples) {
      await addSample(id, s);
    }
    return id;
  }

  @override
  Future<void> save(Plan plan) async {
    final db = await _service.db;
    await db.transaction((tx) async {
      await tx.update(
        'plans',
        {
          'name': plan.name,
          'width': plan.width,
          'height': plan.height,
          'router_x': plan.routerX,
          'router_y': plan.routerY,
          'updated_at': _now,
        },
        where: 'id = ?',
        whereArgs: [plan.id],
      );
      await tx.delete('rooms', where: 'plan_id = ?', whereArgs: [plan.id]);
      for (final r in plan.rooms) {
        await tx.insert('rooms', {
          'plan_id': plan.id,
          'name': r.name,
          'x': r.x,
          'y': r.y,
          'w': r.w,
          'h': r.h,
        });
      }
    });
  }

  @override
  Future<Sample> addSample(int planId, Sample s) async {
    final db = await _service.db;
    final id = await db.insert('samples', {
      'plan_id': planId,
      'x': s.x,
      'y': s.y,
      'rssi': s.rssi,
      'link_speed': s.linkSpeed,
      'frequency': s.frequency,
      'created_at': s.createdAt.millisecondsSinceEpoch,
    });
    await _touch(planId);
    return Sample(
      id: id,
      x: s.x,
      y: s.y,
      rssi: s.rssi,
      linkSpeed: s.linkSpeed,
      frequency: s.frequency,
      createdAt: s.createdAt,
    );
  }

  @override
  Future<void> deleteSample(int planId, int sampleId) async {
    final db = await _service.db;
    await db.delete('samples', where: 'id = ?', whereArgs: [sampleId]);
    await _touch(planId);
  }

  @override
  Future<void> clearSamples(int planId) async {
    final db = await _service.db;
    await db.delete('samples', where: 'plan_id = ?', whereArgs: [planId]);
    await _touch(planId);
  }

  @override
  Future<void> delete(int id) async {
    final db = await _service.db;
    await db.delete('plans', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _touch(int planId) async {
    final db = await _service.db;
    await db.update('plans', {'updated_at': _now}, where: 'id = ?', whereArgs: [planId]);
  }
}

extension on Plan {
  Plan withId(int id) => Plan(
    id: id,
    name: name,
    width: width,
    height: height,
    routerX: routerX,
    routerY: routerY,
    rooms: rooms,
    samples: samples,
  );
}
