// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $RoomsTable extends Rooms with TableInfo<$RoomsTable, RoomRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoomsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 80,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ceilingHeightMeta = const VerificationMeta(
    'ceilingHeight',
  );
  @override
  late final GeneratedColumn<double> ceilingHeight = GeneratedColumn<double>(
    'ceiling_height',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(2.7),
  );
  static const VerificationMeta _polygonMeta = const VerificationMeta(
    'polygon',
  );
  @override
  late final GeneratedColumn<String> polygon = GeneratedColumn<String>(
    'polygon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    ceilingHeight,
    polygon,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rooms';
  @override
  VerificationContext validateIntegrity(
    Insertable<RoomRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('ceiling_height')) {
      context.handle(
        _ceilingHeightMeta,
        ceilingHeight.isAcceptableOrUnknown(
          data['ceiling_height']!,
          _ceilingHeightMeta,
        ),
      );
    }
    if (data.containsKey('polygon')) {
      context.handle(
        _polygonMeta,
        polygon.isAcceptableOrUnknown(data['polygon']!, _polygonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RoomRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoomRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      ceilingHeight: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}ceiling_height'],
      )!,
      polygon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}polygon'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $RoomsTable createAlias(String alias) {
    return $RoomsTable(attachedDatabase, alias);
  }
}

class RoomRow extends DataClass implements Insertable<RoomRow> {
  final int id;
  final String name;
  final double ceilingHeight;

  /// Köşeler JSON olarak: [[x, y], ...] metre.
  final String? polygon;
  final DateTime createdAt;
  final DateTime updatedAt;
  const RoomRow({
    required this.id,
    required this.name,
    required this.ceilingHeight,
    this.polygon,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['ceiling_height'] = Variable<double>(ceilingHeight);
    if (!nullToAbsent || polygon != null) {
      map['polygon'] = Variable<String>(polygon);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  RoomsCompanion toCompanion(bool nullToAbsent) {
    return RoomsCompanion(
      id: Value(id),
      name: Value(name),
      ceilingHeight: Value(ceilingHeight),
      polygon: polygon == null && nullToAbsent
          ? const Value.absent()
          : Value(polygon),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory RoomRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoomRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      ceilingHeight: serializer.fromJson<double>(json['ceilingHeight']),
      polygon: serializer.fromJson<String?>(json['polygon']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'ceilingHeight': serializer.toJson<double>(ceilingHeight),
      'polygon': serializer.toJson<String?>(polygon),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  RoomRow copyWith({
    int? id,
    String? name,
    double? ceilingHeight,
    Value<String?> polygon = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => RoomRow(
    id: id ?? this.id,
    name: name ?? this.name,
    ceilingHeight: ceilingHeight ?? this.ceilingHeight,
    polygon: polygon.present ? polygon.value : this.polygon,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  RoomRow copyWithCompanion(RoomsCompanion data) {
    return RoomRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      ceilingHeight: data.ceilingHeight.present
          ? data.ceilingHeight.value
          : this.ceilingHeight,
      polygon: data.polygon.present ? data.polygon.value : this.polygon,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoomRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('ceilingHeight: $ceilingHeight, ')
          ..write('polygon: $polygon, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, ceilingHeight, polygon, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoomRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.ceilingHeight == this.ceilingHeight &&
          other.polygon == this.polygon &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class RoomsCompanion extends UpdateCompanion<RoomRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<double> ceilingHeight;
  final Value<String?> polygon;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const RoomsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.ceilingHeight = const Value.absent(),
    this.polygon = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  RoomsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.ceilingHeight = const Value.absent(),
    this.polygon = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : name = Value(name);
  static Insertable<RoomRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<double>? ceilingHeight,
    Expression<String>? polygon,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (ceilingHeight != null) 'ceiling_height': ceilingHeight,
      if (polygon != null) 'polygon': polygon,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  RoomsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<double>? ceilingHeight,
    Value<String?>? polygon,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return RoomsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      ceilingHeight: ceilingHeight ?? this.ceilingHeight,
      polygon: polygon ?? this.polygon,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (ceilingHeight.present) {
      map['ceiling_height'] = Variable<double>(ceilingHeight.value);
    }
    if (polygon.present) {
      map['polygon'] = Variable<String>(polygon.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoomsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('ceilingHeight: $ceilingHeight, ')
          ..write('polygon: $polygon, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $FurnitureItemsTable extends FurnitureItems
    with TableInfo<$FurnitureItemsTable, FurnitureRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FurnitureItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _roomIdMeta = const VerificationMeta('roomId');
  @override
  late final GeneratedColumn<int> roomId = GeneratedColumn<int>(
    'room_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES rooms (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<double> width = GeneratedColumn<double>(
    'width',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _depthMeta = const VerificationMeta('depth');
  @override
  late final GeneratedColumn<double> depth = GeneratedColumn<double>(
    'depth',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _xMeta = const VerificationMeta('x');
  @override
  late final GeneratedColumn<double> x = GeneratedColumn<double>(
    'x',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yMeta = const VerificationMeta('y');
  @override
  late final GeneratedColumn<double> y = GeneratedColumn<double>(
    'y',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _quarterTurnsMeta = const VerificationMeta(
    'quarterTurns',
  );
  @override
  late final GeneratedColumn<int> quarterTurns = GeneratedColumn<int>(
    'quarter_turns',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<double> height = GeneratedColumn<double>(
    'height',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _angleMeta = const VerificationMeta('angle');
  @override
  late final GeneratedColumn<double> angle = GeneratedColumn<double>(
    'angle',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _detectedMeta = const VerificationMeta(
    'detected',
  );
  @override
  late final GeneratedColumn<bool> detected = GeneratedColumn<bool>(
    'detected',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("detected" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    roomId,
    kind,
    name,
    width,
    depth,
    x,
    y,
    quarterTurns,
    height,
    angle,
    detected,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'furniture_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<FurnitureRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('room_id')) {
      context.handle(
        _roomIdMeta,
        roomId.isAcceptableOrUnknown(data['room_id']!, _roomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_roomIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('width')) {
      context.handle(
        _widthMeta,
        width.isAcceptableOrUnknown(data['width']!, _widthMeta),
      );
    } else if (isInserting) {
      context.missing(_widthMeta);
    }
    if (data.containsKey('depth')) {
      context.handle(
        _depthMeta,
        depth.isAcceptableOrUnknown(data['depth']!, _depthMeta),
      );
    } else if (isInserting) {
      context.missing(_depthMeta);
    }
    if (data.containsKey('x')) {
      context.handle(_xMeta, x.isAcceptableOrUnknown(data['x']!, _xMeta));
    } else if (isInserting) {
      context.missing(_xMeta);
    }
    if (data.containsKey('y')) {
      context.handle(_yMeta, y.isAcceptableOrUnknown(data['y']!, _yMeta));
    } else if (isInserting) {
      context.missing(_yMeta);
    }
    if (data.containsKey('quarter_turns')) {
      context.handle(
        _quarterTurnsMeta,
        quarterTurns.isAcceptableOrUnknown(
          data['quarter_turns']!,
          _quarterTurnsMeta,
        ),
      );
    }
    if (data.containsKey('height')) {
      context.handle(
        _heightMeta,
        height.isAcceptableOrUnknown(data['height']!, _heightMeta),
      );
    }
    if (data.containsKey('angle')) {
      context.handle(
        _angleMeta,
        angle.isAcceptableOrUnknown(data['angle']!, _angleMeta),
      );
    }
    if (data.containsKey('detected')) {
      context.handle(
        _detectedMeta,
        detected.isAcceptableOrUnknown(data['detected']!, _detectedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FurnitureRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FurnitureRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      roomId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}room_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      width: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}width'],
      )!,
      depth: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}depth'],
      )!,
      x: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}x'],
      )!,
      y: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}y'],
      )!,
      quarterTurns: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quarter_turns'],
      )!,
      height: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}height'],
      ),
      angle: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}angle'],
      )!,
      detected: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}detected'],
      )!,
    );
  }

  @override
  $FurnitureItemsTable createAlias(String alias) {
    return $FurnitureItemsTable(attachedDatabase, alias);
  }
}

class FurnitureRow extends DataClass implements Insertable<FurnitureRow> {
  final int id;
  final int roomId;
  final String kind;
  final String name;
  final double width;
  final double depth;

  /// Merkez, oda planı koordinatında (m).
  final double x;
  final double y;

  /// Eski sürümlerin 90° dönüşü; yerini [angle] aldı.
  final int quarterTurns;
  final double? height;

  /// Dikey eksen etrafında dönüş (radyan).
  final double angle;

  /// Taramada kameradan tahmin edildi.
  final bool detected;
  const FurnitureRow({
    required this.id,
    required this.roomId,
    required this.kind,
    required this.name,
    required this.width,
    required this.depth,
    required this.x,
    required this.y,
    required this.quarterTurns,
    this.height,
    required this.angle,
    required this.detected,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['room_id'] = Variable<int>(roomId);
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['width'] = Variable<double>(width);
    map['depth'] = Variable<double>(depth);
    map['x'] = Variable<double>(x);
    map['y'] = Variable<double>(y);
    map['quarter_turns'] = Variable<int>(quarterTurns);
    if (!nullToAbsent || height != null) {
      map['height'] = Variable<double>(height);
    }
    map['angle'] = Variable<double>(angle);
    map['detected'] = Variable<bool>(detected);
    return map;
  }

  FurnitureItemsCompanion toCompanion(bool nullToAbsent) {
    return FurnitureItemsCompanion(
      id: Value(id),
      roomId: Value(roomId),
      kind: Value(kind),
      name: Value(name),
      width: Value(width),
      depth: Value(depth),
      x: Value(x),
      y: Value(y),
      quarterTurns: Value(quarterTurns),
      height: height == null && nullToAbsent
          ? const Value.absent()
          : Value(height),
      angle: Value(angle),
      detected: Value(detected),
    );
  }

  factory FurnitureRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FurnitureRow(
      id: serializer.fromJson<int>(json['id']),
      roomId: serializer.fromJson<int>(json['roomId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      width: serializer.fromJson<double>(json['width']),
      depth: serializer.fromJson<double>(json['depth']),
      x: serializer.fromJson<double>(json['x']),
      y: serializer.fromJson<double>(json['y']),
      quarterTurns: serializer.fromJson<int>(json['quarterTurns']),
      height: serializer.fromJson<double?>(json['height']),
      angle: serializer.fromJson<double>(json['angle']),
      detected: serializer.fromJson<bool>(json['detected']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'roomId': serializer.toJson<int>(roomId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'width': serializer.toJson<double>(width),
      'depth': serializer.toJson<double>(depth),
      'x': serializer.toJson<double>(x),
      'y': serializer.toJson<double>(y),
      'quarterTurns': serializer.toJson<int>(quarterTurns),
      'height': serializer.toJson<double?>(height),
      'angle': serializer.toJson<double>(angle),
      'detected': serializer.toJson<bool>(detected),
    };
  }

  FurnitureRow copyWith({
    int? id,
    int? roomId,
    String? kind,
    String? name,
    double? width,
    double? depth,
    double? x,
    double? y,
    int? quarterTurns,
    Value<double?> height = const Value.absent(),
    double? angle,
    bool? detected,
  }) => FurnitureRow(
    id: id ?? this.id,
    roomId: roomId ?? this.roomId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    width: width ?? this.width,
    depth: depth ?? this.depth,
    x: x ?? this.x,
    y: y ?? this.y,
    quarterTurns: quarterTurns ?? this.quarterTurns,
    height: height.present ? height.value : this.height,
    angle: angle ?? this.angle,
    detected: detected ?? this.detected,
  );
  FurnitureRow copyWithCompanion(FurnitureItemsCompanion data) {
    return FurnitureRow(
      id: data.id.present ? data.id.value : this.id,
      roomId: data.roomId.present ? data.roomId.value : this.roomId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      width: data.width.present ? data.width.value : this.width,
      depth: data.depth.present ? data.depth.value : this.depth,
      x: data.x.present ? data.x.value : this.x,
      y: data.y.present ? data.y.value : this.y,
      quarterTurns: data.quarterTurns.present
          ? data.quarterTurns.value
          : this.quarterTurns,
      height: data.height.present ? data.height.value : this.height,
      angle: data.angle.present ? data.angle.value : this.angle,
      detected: data.detected.present ? data.detected.value : this.detected,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FurnitureRow(')
          ..write('id: $id, ')
          ..write('roomId: $roomId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('width: $width, ')
          ..write('depth: $depth, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('quarterTurns: $quarterTurns, ')
          ..write('height: $height, ')
          ..write('angle: $angle, ')
          ..write('detected: $detected')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    roomId,
    kind,
    name,
    width,
    depth,
    x,
    y,
    quarterTurns,
    height,
    angle,
    detected,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FurnitureRow &&
          other.id == this.id &&
          other.roomId == this.roomId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.width == this.width &&
          other.depth == this.depth &&
          other.x == this.x &&
          other.y == this.y &&
          other.quarterTurns == this.quarterTurns &&
          other.height == this.height &&
          other.angle == this.angle &&
          other.detected == this.detected);
}

class FurnitureItemsCompanion extends UpdateCompanion<FurnitureRow> {
  final Value<int> id;
  final Value<int> roomId;
  final Value<String> kind;
  final Value<String> name;
  final Value<double> width;
  final Value<double> depth;
  final Value<double> x;
  final Value<double> y;
  final Value<int> quarterTurns;
  final Value<double?> height;
  final Value<double> angle;
  final Value<bool> detected;
  const FurnitureItemsCompanion({
    this.id = const Value.absent(),
    this.roomId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.width = const Value.absent(),
    this.depth = const Value.absent(),
    this.x = const Value.absent(),
    this.y = const Value.absent(),
    this.quarterTurns = const Value.absent(),
    this.height = const Value.absent(),
    this.angle = const Value.absent(),
    this.detected = const Value.absent(),
  });
  FurnitureItemsCompanion.insert({
    this.id = const Value.absent(),
    required int roomId,
    required String kind,
    required String name,
    required double width,
    required double depth,
    required double x,
    required double y,
    this.quarterTurns = const Value.absent(),
    this.height = const Value.absent(),
    this.angle = const Value.absent(),
    this.detected = const Value.absent(),
  }) : roomId = Value(roomId),
       kind = Value(kind),
       name = Value(name),
       width = Value(width),
       depth = Value(depth),
       x = Value(x),
       y = Value(y);
  static Insertable<FurnitureRow> custom({
    Expression<int>? id,
    Expression<int>? roomId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<double>? width,
    Expression<double>? depth,
    Expression<double>? x,
    Expression<double>? y,
    Expression<int>? quarterTurns,
    Expression<double>? height,
    Expression<double>? angle,
    Expression<bool>? detected,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (roomId != null) 'room_id': roomId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (width != null) 'width': width,
      if (depth != null) 'depth': depth,
      if (x != null) 'x': x,
      if (y != null) 'y': y,
      if (quarterTurns != null) 'quarter_turns': quarterTurns,
      if (height != null) 'height': height,
      if (angle != null) 'angle': angle,
      if (detected != null) 'detected': detected,
    });
  }

  FurnitureItemsCompanion copyWith({
    Value<int>? id,
    Value<int>? roomId,
    Value<String>? kind,
    Value<String>? name,
    Value<double>? width,
    Value<double>? depth,
    Value<double>? x,
    Value<double>? y,
    Value<int>? quarterTurns,
    Value<double?>? height,
    Value<double>? angle,
    Value<bool>? detected,
  }) {
    return FurnitureItemsCompanion(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      width: width ?? this.width,
      depth: depth ?? this.depth,
      x: x ?? this.x,
      y: y ?? this.y,
      quarterTurns: quarterTurns ?? this.quarterTurns,
      height: height ?? this.height,
      angle: angle ?? this.angle,
      detected: detected ?? this.detected,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (roomId.present) {
      map['room_id'] = Variable<int>(roomId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (width.present) {
      map['width'] = Variable<double>(width.value);
    }
    if (depth.present) {
      map['depth'] = Variable<double>(depth.value);
    }
    if (x.present) {
      map['x'] = Variable<double>(x.value);
    }
    if (y.present) {
      map['y'] = Variable<double>(y.value);
    }
    if (quarterTurns.present) {
      map['quarter_turns'] = Variable<int>(quarterTurns.value);
    }
    if (height.present) {
      map['height'] = Variable<double>(height.value);
    }
    if (angle.present) {
      map['angle'] = Variable<double>(angle.value);
    }
    if (detected.present) {
      map['detected'] = Variable<bool>(detected.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FurnitureItemsCompanion(')
          ..write('id: $id, ')
          ..write('roomId: $roomId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('width: $width, ')
          ..write('depth: $depth, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('quarterTurns: $quarterTurns, ')
          ..write('height: $height, ')
          ..write('angle: $angle, ')
          ..write('detected: $detected')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $RoomsTable rooms = $RoomsTable(this);
  late final $FurnitureItemsTable furnitureItems = $FurnitureItemsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [rooms, furnitureItems];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rooms',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('furniture_items', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$RoomsTableCreateCompanionBuilder = RoomsCompanion Function({
  Value<int> id,
  required String name,
  Value<double> ceilingHeight,
  Value<String?> polygon,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$RoomsTableUpdateCompanionBuilder = RoomsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<double> ceilingHeight,
  Value<String?> polygon,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$RoomsTableReferences
    extends BaseReferences<_$AppDatabase, $RoomsTable, RoomRow> {
  $$RoomsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$FurnitureItemsTable, List<FurnitureRow>>
  _furnitureItemsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.furnitureItems,
    aliasName: 'rooms__id__furniture_items__room_id',
  );

  $$FurnitureItemsTableProcessedTableManager get furnitureItemsRefs {
    final manager = $$FurnitureItemsTableTableManager(
      $_db,
      $_db.furnitureItems,
    ).filter((f) => f.roomId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_furnitureItemsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$RoomsTableFilterComposer extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ceilingHeight => $composableBuilder(
    column: $table.ceilingHeight,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get polygon => $composableBuilder(
    column: $table.polygon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> furnitureItemsRefs(
    Expression<bool> Function($$FurnitureItemsTableFilterComposer f) f,
  ) {
    final $$FurnitureItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.furnitureItems,
      getReferencedColumn: (t) => t.roomId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FurnitureItemsTableFilterComposer(
            $db: $db,
            $table: $db.furnitureItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoomsTableOrderingComposer
    extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ceilingHeight => $composableBuilder(
    column: $table.ceilingHeight,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get polygon => $composableBuilder(
    column: $table.polygon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RoomsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RoomsTable> {
  $$RoomsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get ceilingHeight => $composableBuilder(
    column: $table.ceilingHeight,
    builder: (column) => column,
  );

  GeneratedColumn<String> get polygon =>
      $composableBuilder(column: $table.polygon, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> furnitureItemsRefs<T extends Object>(
    Expression<T> Function($$FurnitureItemsTableAnnotationComposer a) f,
  ) {
    final $$FurnitureItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.furnitureItems,
      getReferencedColumn: (t) => t.roomId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FurnitureItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.furnitureItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoomsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RoomsTable,
          RoomRow,
          $$RoomsTableFilterComposer,
          $$RoomsTableOrderingComposer,
          $$RoomsTableAnnotationComposer,
          $$RoomsTableCreateCompanionBuilder,
          $$RoomsTableUpdateCompanionBuilder,
          (RoomRow, $$RoomsTableReferences),
          RoomRow,
          PrefetchHooks Function({bool furnitureItemsRefs})
        > {
  $$RoomsTableTableManager(_$AppDatabase db, $RoomsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RoomsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RoomsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RoomsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> ceilingHeight = const Value.absent(),
                Value<String?> polygon = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => RoomsCompanion(
                id: id,
                name: name,
                ceilingHeight: ceilingHeight,
                polygon: polygon,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<double> ceilingHeight = const Value.absent(),
                Value<String?> polygon = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => RoomsCompanion.insert(
                id: id,
                name: name,
                ceilingHeight: ceilingHeight,
                polygon: polygon,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RoomsTable, RoomRow>(table),
                  $$RoomsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({furnitureItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (furnitureItemsRefs) db.furnitureItems,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (furnitureItemsRefs)
                    await $_getPrefetchedDataByColumns<
                      RoomRow,
                      $RoomsTable,
                      FurnitureRow,
                      $FurnitureItemsTable
                    >(
                      currentTable: table,
                      referencedTable: $$RoomsTableReferences
                          ._furnitureItemsRefsTable(db),
                      managerFromTypedResult: (p0) => $$RoomsTableReferences(
                        db,
                        table,
                        p0,
                      ).furnitureItemsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'room_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$RoomsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RoomsTable,
      RoomRow,
      $$RoomsTableFilterComposer,
      $$RoomsTableOrderingComposer,
      $$RoomsTableAnnotationComposer,
      $$RoomsTableCreateCompanionBuilder,
      $$RoomsTableUpdateCompanionBuilder,
      (RoomRow, $$RoomsTableReferences),
      RoomRow,
      PrefetchHooks Function({bool furnitureItemsRefs})
    >;
typedef $$FurnitureItemsTableCreateCompanionBuilder =
    FurnitureItemsCompanion Function({
      Value<int> id,
      required int roomId,
      required String kind,
      required String name,
      required double width,
      required double depth,
      required double x,
      required double y,
      Value<int> quarterTurns,
      Value<double?> height,
      Value<double> angle,
      Value<bool> detected,
    });
typedef $$FurnitureItemsTableUpdateCompanionBuilder =
    FurnitureItemsCompanion Function({
      Value<int> id,
      Value<int> roomId,
      Value<String> kind,
      Value<String> name,
      Value<double> width,
      Value<double> depth,
      Value<double> x,
      Value<double> y,
      Value<int> quarterTurns,
      Value<double?> height,
      Value<double> angle,
      Value<bool> detected,
    });

final class $$FurnitureItemsTableReferences
    extends BaseReferences<_$AppDatabase, $FurnitureItemsTable, FurnitureRow> {
  $$FurnitureItemsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $RoomsTable _roomIdTable(_$AppDatabase db) =>
      db.rooms.createAlias('furniture_items__room_id__rooms__id');

  $$RoomsTableProcessedTableManager get roomId {
    final $_column = $_itemColumn<int>('room_id')!;

    final manager = $$RoomsTableTableManager(
      $_db,
      $_db.rooms,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_roomIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$FurnitureItemsTableFilterComposer
    extends Composer<_$AppDatabase, $FurnitureItemsTable> {
  $$FurnitureItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get depth => $composableBuilder(
    column: $table.depth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get quarterTurns => $composableBuilder(
    column: $table.quarterTurns,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get angle => $composableBuilder(
    column: $table.angle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get detected => $composableBuilder(
    column: $table.detected,
    builder: (column) => ColumnFilters(column),
  );

  $$RoomsTableFilterComposer get roomId {
    final $$RoomsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableFilterComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FurnitureItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $FurnitureItemsTable> {
  $$FurnitureItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get depth => $composableBuilder(
    column: $table.depth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get quarterTurns => $composableBuilder(
    column: $table.quarterTurns,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get angle => $composableBuilder(
    column: $table.angle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get detected => $composableBuilder(
    column: $table.detected,
    builder: (column) => ColumnOrderings(column),
  );

  $$RoomsTableOrderingComposer get roomId {
    final $$RoomsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableOrderingComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FurnitureItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $FurnitureItemsTable> {
  $$FurnitureItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<double> get depth =>
      $composableBuilder(column: $table.depth, builder: (column) => column);

  GeneratedColumn<double> get x =>
      $composableBuilder(column: $table.x, builder: (column) => column);

  GeneratedColumn<double> get y =>
      $composableBuilder(column: $table.y, builder: (column) => column);

  GeneratedColumn<int> get quarterTurns => $composableBuilder(
    column: $table.quarterTurns,
    builder: (column) => column,
  );

  GeneratedColumn<double> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<double> get angle =>
      $composableBuilder(column: $table.angle, builder: (column) => column);

  GeneratedColumn<bool> get detected =>
      $composableBuilder(column: $table.detected, builder: (column) => column);

  $$RoomsTableAnnotationComposer get roomId {
    final $$RoomsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.roomId,
      referencedTable: $db.rooms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RoomsTableAnnotationComposer(
            $db: $db,
            $table: $db.rooms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FurnitureItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $FurnitureItemsTable,
          FurnitureRow,
          $$FurnitureItemsTableFilterComposer,
          $$FurnitureItemsTableOrderingComposer,
          $$FurnitureItemsTableAnnotationComposer,
          $$FurnitureItemsTableCreateCompanionBuilder,
          $$FurnitureItemsTableUpdateCompanionBuilder,
          (FurnitureRow, $$FurnitureItemsTableReferences),
          FurnitureRow,
          PrefetchHooks Function({bool roomId})
        > {
  $$FurnitureItemsTableTableManager(
    _$AppDatabase db,
    $FurnitureItemsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FurnitureItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FurnitureItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FurnitureItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> roomId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> width = const Value.absent(),
                Value<double> depth = const Value.absent(),
                Value<double> x = const Value.absent(),
                Value<double> y = const Value.absent(),
                Value<int> quarterTurns = const Value.absent(),
                Value<double?> height = const Value.absent(),
                Value<double> angle = const Value.absent(),
                Value<bool> detected = const Value.absent(),
              }) => FurnitureItemsCompanion(
                id: id,
                roomId: roomId,
                kind: kind,
                name: name,
                width: width,
                depth: depth,
                x: x,
                y: y,
                quarterTurns: quarterTurns,
                height: height,
                angle: angle,
                detected: detected,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int roomId,
                required String kind,
                required String name,
                required double width,
                required double depth,
                required double x,
                required double y,
                Value<int> quarterTurns = const Value.absent(),
                Value<double?> height = const Value.absent(),
                Value<double> angle = const Value.absent(),
                Value<bool> detected = const Value.absent(),
              }) => FurnitureItemsCompanion.insert(
                id: id,
                roomId: roomId,
                kind: kind,
                name: name,
                width: width,
                depth: depth,
                x: x,
                y: y,
                quarterTurns: quarterTurns,
                height: height,
                angle: angle,
                detected: detected,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FurnitureItemsTable, FurnitureRow>(table),
                  $$FurnitureItemsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({roomId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (roomId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.roomId,
                        referencedTable: $$FurnitureItemsTableReferences
                            ._roomIdTable(db),
                        referencedColumn: $$FurnitureItemsTableReferences
                            ._roomIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$FurnitureItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $FurnitureItemsTable,
      FurnitureRow,
      $$FurnitureItemsTableFilterComposer,
      $$FurnitureItemsTableOrderingComposer,
      $$FurnitureItemsTableAnnotationComposer,
      $$FurnitureItemsTableCreateCompanionBuilder,
      $$FurnitureItemsTableUpdateCompanionBuilder,
      (FurnitureRow, $$FurnitureItemsTableReferences),
      FurnitureRow,
      PrefetchHooks Function({bool roomId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$RoomsTableTableManager get rooms =>
      $$RoomsTableTableManager(_db, _db.rooms);
  $$FurnitureItemsTableTableManager get furnitureItems =>
      $$FurnitureItemsTableTableManager(_db, _db.furnitureItems);
}
