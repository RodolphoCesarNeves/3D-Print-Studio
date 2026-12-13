import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'model_mesh_importer.dart';

@immutable
class PrintObject {
  const PrintObject({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.depthMm,
    required this.heightMm,
    this.color = 0xFF4FC3F7,
    this.positionXmm = 0,
    this.positionYmm = 0,
    this.positionZmm = 0,
    this.rotationZDegrees = 0,
    this.meshVolumeCm3,
    this.meshTriangles = const [],
  });

  final String id;
  final String name;
  final double widthMm;
  final double depthMm;
  final double heightMm;
  final int color;
  final double positionXmm;
  final double positionYmm;
  final double positionZmm;
  final double rotationZDegrees;
  /// Mesh-derived solid volume; null for manually-created placeholder objects.
  final double? meshVolumeCm3;
  final List<MeshTriangle> meshTriangles;
  double get footprintWidthMm => rotationZDegrees % 180 == 0 ? widthMm : depthMm;
  double get footprintDepthMm => rotationZDegrees % 180 == 0 ? depthMm : widthMm;

  double get boundingBoxVolumeCm3 =>
      widthMm * depthMm * heightMm / 1000;

  PrintObject copyWith({
    String? id,
    String? name,
    double? widthMm,
    double? depthMm,
    double? heightMm,
    int? color,
    double? positionXmm,
    double? positionYmm,
    double? positionZmm,
    double? rotationZDegrees,
    double? meshVolumeCm3,
    List<MeshTriangle>? meshTriangles,
  }) => PrintObject(
        id: id ?? this.id,
        name: name ?? this.name,
        widthMm: widthMm ?? this.widthMm,
        depthMm: depthMm ?? this.depthMm,
        heightMm: heightMm ?? this.heightMm,
        color: color ?? this.color,
        positionXmm: positionXmm ?? this.positionXmm,
        positionYmm: positionYmm ?? this.positionYmm,
        positionZmm: positionZmm ?? this.positionZmm,
        rotationZDegrees: rotationZDegrees ?? this.rotationZDegrees,
        meshVolumeCm3: meshVolumeCm3 ?? this.meshVolumeCm3,
        meshTriangles: meshTriangles ?? this.meshTriangles,
      );
}

/// Physical build envelope for a printer, expressed in millimeters.
@immutable
class PrinterProfile {
  const PrinterProfile({
    required this.name,
    required this.widthMm,
    required this.depthMm,
    required this.heightMm,
  });

  final String name;
  final double widthMm;
  final double depthMm;
  final double heightMm;

  static const ad5x = PrinterProfile(
    name: 'FlashForge AD5X',
    widthMm: 220,
    depthMm: 220,
    heightMm: 220,
  );

  /// Rejects malformed geometry as well as pieces outside the build envelope.
  /// This prevents NaN, infinity, zero and negative dimensions from being
  /// accidentally reported as printable.
  bool fits(PrintObject object) {
    final dimensions = [
      object.widthMm,
      object.depthMm,
      object.heightMm,
      widthMm,
      depthMm,
      heightMm,
    ];
    if (dimensions.any((value) => !value.isFinite || value <= 0)) {
      return false;
    }
    return object.widthMm <= widthMm &&
        object.depthMm <= depthMm &&
        object.heightMm <= heightMm;
  }
}

@immutable
class BedArrangementResult {
  const BedArrangementResult({
    required this.success,
    required this.placedCount,
    required this.unplacedNames,
  });

  final bool success;
  final int placedCount;
  final List<String> unplacedNames;
}

class PrintProject extends ChangeNotifier {
  final List<PrintObject> _objects = <PrintObject>[];
  int _nextId = 1;
  List<PrintObject> get objects => List.unmodifiable(_objects);
  double get totalBoundingBoxVolumeCm3 =>
      _objects.fold(0, (sum, object) => sum + object.boundingBoxVolumeCm3);
  /// Uses measured mesh volume when available, otherwise the box approximation.
  double get totalModelVolumeCm3 => _objects.fold(
    0,
    (sum, object) => sum + (object.meshVolumeCm3 ?? object.boundingBoxVolumeCm3),
  );

  /// Returns a snapshot of pieces that exceed the selected printer envelope.
  List<PrintObject> objectsOutsideBuildVolume(PrinterProfile profile) =>
      List.unmodifiable(_objects.where((object) => !profile.fits(object)));

  /// Pieces whose footprint or position exceeds the usable bed rectangle.
  List<PrintObject> objectsOutsideBed(PrinterProfile profile) => List.unmodifiable(
    _objects.where((o) =>
      ![o.positionXmm, o.positionYmm, o.footprintWidthMm, o.footprintDepthMm].every((v) => v.isFinite) ||
      o.positionXmm < 0 || o.positionYmm < 0 ||
      o.positionXmm + o.footprintWidthMm > profile.widthMm + 0.000001 ||
      o.positionYmm + o.footprintDepthMm > profile.depthMm + 0.000001),
  );

  /// Returns pairs of object IDs whose projected rectangles overlap.
  List<(String, String)> overlappingObjects() {
    final overlaps = <(String, String)>[];
    for (var i = 0; i < _objects.length; i++) {
      final a = _objects[i];
      for (var j = i + 1; j < _objects.length; j++) {
        final b = _objects[j];
        final separated = a.positionXmm + a.footprintWidthMm <= b.positionXmm ||
            b.positionXmm + b.footprintWidthMm <= a.positionXmm ||
            a.positionYmm + a.footprintDepthMm <= b.positionYmm ||
            b.positionYmm + b.footprintDepthMm <= a.positionYmm;
        if (!separated) overlaps.add((a.id, b.id));
      }
    }
    return List.unmodifiable(overlaps);
  }

  /// Counts color transitions in the current object order.
  int get colorChangeCount {
    var changes = 0;
    for (var i = 1; i < _objects.length; i++) {
      if (_objects[i - 1].color != _objects[i].color) changes++;
    }
    return changes;
  }

  void addImportedObject({
    required String name,
    required double widthMm,
    required double depthMm,
    required double heightMm,
    double? meshVolumeCm3,
    List<MeshTriangle> meshTriangles = const [],
    double positionXmm = 0,
    double positionYmm = 0,
    double positionZmm = 0,
  }) {
    if ([widthMm, depthMm, heightMm].any((v) => !v.isFinite || v <= 0) ||
        [positionXmm, positionYmm, positionZmm].any((v) => !v.isFinite) ||
        (meshVolumeCm3 != null && (!meshVolumeCm3.isFinite || meshVolumeCm3 <= 0))) {
      throw ArgumentError('Imported model dimensions must be finite and positive.');
    }
    final number = _nextId++;
    _objects.add(PrintObject(
      id: 'object-$number',
      name: name,
      widthMm: widthMm,
      depthMm: depthMm,
      heightMm: heightMm,
      positionXmm: positionXmm,
      positionYmm: positionYmm,
      positionZmm: positionZmm,
      meshVolumeCm3: meshVolumeCm3,
      meshTriangles: List.unmodifiable(meshTriangles),
    ));
    notifyListeners();
  }

  void addObject() {
    final number = _nextId++;
    _objects.add(PrintObject(
      id: 'object-$number',
      name: 'Peça $number',
      widthMm: 40,
      depthMm: 40,
      heightMm: 40,
    ));
    notifyListeners();
  }

  /// Creates one independent copy beside the source piece on the virtual bed.
  void duplicateObject(PrintObject object) {
    createReplicas(object.id, quantity: 1, spacingMm: 5);
  }

  /// Creates [quantity] additional copies in a compact grid beside the source.
  /// The original is preserved and each replica receives a unique ID/name.
  /// [quantity] is the number of extra copies, not including the original.
  List<PrintObject> createReplicas(String sourceId, {required int quantity, double spacingMm = 5}) {
    if (quantity < 1 || quantity > 100) {
      throw ArgumentError.value(quantity, 'quantity', 'must be between 1 and 100');
    }
    if (!spacingMm.isFinite || spacingMm < 0) {
      throw ArgumentError.value(spacingMm, 'spacingMm', 'must be finite and >= 0');
    }
    final sourceIndex = _objects.indexWhere((item) => item.id == sourceId);
    if (sourceIndex < 0) return const <PrintObject>[];
    final source = _objects[sourceIndex];
    final columns = math.sqrt(quantity).ceil();
    final created = <PrintObject>[];
    for (var i = 0; i < quantity; i++) {
      final copyNumber = _nextId++;
      final column = (i % columns) + 1;
      final row = i ~/ columns;
      final replica = source.copyWith(
        id: 'object-$copyNumber',
        name: '${source.name} (réplica ${i + 1})',
        positionXmm: source.positionXmm + column * (source.widthMm + spacingMm),
        positionYmm: source.positionYmm + row * (source.depthMm + spacingMm),
      );
      _objects.add(replica);
      created.add(replica);
    }
    notifyListeners();
    return List.unmodifiable(created);
  }

  /// Packs every piece inside the usable bed area using shelf-based
  /// placement. It tries 90-degree rotations and commits positions only when
  /// every object fits; a failed attempt leaves the project unchanged.
  BedArrangementResult arrangeOnBed(
    PrinterProfile profile, {
    double marginMm = 3,
    double spacingMm = 3,
  }) {
    if (!marginMm.isFinite || marginMm < 0 ||
        !spacingMm.isFinite || spacingMm < 0) {
      throw ArgumentError('Margin and spacing must be finite and non-negative.');
    }
    if (_objects.isEmpty) {
      return const BedArrangementResult(success: true, placedCount: 0, unplacedNames: []);
    }
    final usableWidth = profile.widthMm - marginMm * 2;
    final usableDepth = profile.depthMm - marginMm * 2;
    if (!usableWidth.isFinite || !usableDepth.isFinite || usableWidth <= 0 || usableDepth <= 0) {
      return BedArrangementResult(success: false, placedCount: 0, unplacedNames: _objects.map((o) => o.name).toList());
    }
    if (_objects.any((o) =>
        ![o.widthMm, o.depthMm, o.heightMm].every((v) => v.isFinite && v > 0) ||
        o.heightMm > profile.heightMm)) {
      final invalid = _objects.where((o) =>
        ![o.widthMm, o.depthMm, o.heightMm].every((v) => v.isFinite && v > 0) ||
        o.heightMm > profile.heightMm).map((o) => o.name).toList();
      return BedArrangementResult(success: false, placedCount: 0, unplacedNames: invalid);
    }

    final sorted = List<PrintObject>.from(_objects)
      ..sort((a, b) {
        final area = (b.widthMm * b.depthMm).compareTo(a.widthMm * a.depthMm);
        if (area != 0) return area;
        return math.max(b.widthMm, b.depthMm).compareTo(math.max(a.widthMm, a.depthMm));
      });
    final shelves = <({double y, double height, double nextX})>[];
    final placements = <String, ({double x, double y, double rotation})>{};

    for (final object in sorted) {
      final orientations = <({double width, double depth, double rotation})>[
        (width: object.widthMm, depth: object.depthMm, rotation: 0),
        if (object.widthMm != object.depthMm)
          (width: object.depthMm, depth: object.widthMm, rotation: 90),
      ];
      var bestShelf = -1;
      ({double width, double depth, double rotation})? bestOrientation;
      var bestRemainder = double.infinity;
      for (var i = 0; i < shelves.length; i++) {
        final shelf = shelves[i];
        for (final orientation in orientations) {
          final remaining = profile.widthMm - marginMm - shelf.nextX;
          if (orientation.depth <= shelf.height &&
              orientation.width <= remaining + 0.000001) {
            final remainder = remaining - orientation.width;
            if (remainder < bestRemainder) {
              bestShelf = i;
              bestOrientation = orientation;
              bestRemainder = remainder;
            }
          }
        }
      }
      if (bestShelf >= 0 && bestOrientation != null) {
        final shelf = shelves[bestShelf];
        placements[object.id] = (
          x: shelf.nextX,
          y: shelf.y,
          rotation: bestOrientation.rotation,
        );
        shelves[bestShelf] = (
          y: shelf.y,
          height: shelf.height,
          nextX: shelf.nextX + bestOrientation.width + spacingMm,
        );
        continue;
      }

      final nextY = shelves.isEmpty
          ? marginMm
          : shelves.map((s) => s.y + s.height).reduce((a, b) => a > b ? a : b) + spacingMm;
      final candidates = orientations
          .where((o) => o.width <= usableWidth && nextY + o.depth <= profile.depthMm - marginMm + 0.000001)
          .toList()
        ..sort((a, b) => a.depth.compareTo(b.depth));
      if (candidates.isEmpty) {
        final unplaced = sorted.where((o) => !placements.containsKey(o.id)).map((o) => o.name).toList();
        return BedArrangementResult(success: false, placedCount: placements.length, unplacedNames: unplaced);
      }
      final chosen = candidates.first;
      placements[object.id] = (x: marginMm, y: nextY, rotation: chosen.rotation);
      shelves.add((y: nextY, height: chosen.depth, nextX: marginMm + chosen.width + spacingMm));
    }

    for (var i = 0; i < _objects.length; i++) {
      final object = _objects[i];
      final placement = placements[object.id]!;
      _objects[i] = object.copyWith(
        positionXmm: placement.x,
        positionYmm: placement.y,
        rotationZDegrees: placement.rotation,
      );
    }
    notifyListeners();
    return BedArrangementResult(success: true, placedCount: _objects.length, unplacedNames: const []);
  }

  /// Rotates a piece clockwise in 90-degree increments on the virtual bed.
  /// Returns false for an unknown ID and rejects non-quarter-turn angles.
  bool rotateObject(String id, {double degrees = 90}) {
    if (!degrees.isFinite || degrees == 0 || degrees % 90 != 0) {
      throw ArgumentError.value(degrees, 'degrees', 'must be a non-zero multiple of 90');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    final normalized = (_objects[index].rotationZDegrees + degrees) % 360;
    _objects[index] = _objects[index].copyWith(
      rotationZDegrees: normalized < 0 ? normalized + 360 : normalized,
    );
    notifyListeners();
    return true;
  }

  bool setObjectRotation(String id, double degrees) {
    if (!degrees.isFinite) throw ArgumentError.value(degrees, 'degrees');
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    final normalized = degrees % 360;
    _objects[index] = _objects[index].copyWith(
      rotationZDegrees: normalized < 0 ? normalized + 360 : normalized,
    );
    notifyListeners();
    return true;
  }

  bool setObjectPosition(String id, {required double xMm, required double yMm}) {
    if (![xMm, yMm].every((value) => value.isFinite)) {
      throw ArgumentError('Object position must be finite.');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    _objects[index] = _objects[index].copyWith(
      positionXmm: xMm.clamp(0, math.max(0, PrinterProfile.ad5x.widthMm - _objects[index].footprintWidthMm)).toDouble(),
      positionYmm: yMm.clamp(0, math.max(0, PrinterProfile.ad5x.depthMm - _objects[index].footprintDepthMm)).toDouble(),
    );
    notifyListeners();
    return true;
  }

  void rotateAllObjects({double degrees = 180}) {
    if (!degrees.isFinite) throw ArgumentError.value(degrees, 'degrees');
    for (var i = 0; i < _objects.length; i++) {
      final value = (_objects[i].rotationZDegrees + degrees) % 360;
      _objects[i] = _objects[i].copyWith(
        rotationZDegrees: value < 0 ? value + 360 : value,
      );
    }
    if (_objects.isNotEmpty) notifyListeners();
  }

  void restoreAllOrientations() {
    var changed = false;
    for (var i = 0; i < _objects.length; i++) {
      if (_objects[i].rotationZDegrees != 0) {
        _objects[i] = _objects[i].copyWith(rotationZDegrees: 0);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void removeObject(String id) {
    final previousLength = _objects.length;
    _objects.removeWhere((object) => object.id == id);
    if (_objects.length != previousLength) notifyListeners();
  }

  /// Moves a piece one position in the ordered project list.
  /// Returns false when the piece does not exist or is already at the edge.
  bool moveObject(String id, {required int offset}) {
    if (offset != -1 && offset != 1) {
      throw ArgumentError.value(offset, 'offset', 'must be -1 or 1');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    final target = index + offset;
    if (index < 0 || target < 0 || target >= _objects.length) return false;
    final object = _objects.removeAt(index);
    _objects.insert(target, object);
    notifyListeners();
    return true;
  }

  void updateObjectColor(String id, int color) {
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0 || _objects[index].color == color) return;
    _objects[index] = _objects[index].copyWith(color: color);
    notifyListeners();
  }

  void renameObject(String id, String name) {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0 || _objects[index].name == normalizedName) return;
    _objects[index] = _objects[index].copyWith(name: normalizedName);
    notifyListeners();
  }

  /// Applies a uniform scale factor to all axes while preserving mesh shape.
  /// Invalid factors are rejected before the project is modified.
  bool scaleObjectUniformly(String id, double factor) {
    if (!factor.isFinite || factor <= 0) {
      throw ArgumentError.value(factor, 'factor', 'must be finite and greater than zero');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    final current = _objects[index];
    updateDimensions(
      id,
      widthMm: current.widthMm * factor,
      depthMm: current.depthMm * factor,
      heightMm: current.heightMm * factor,
    );
    return true;
  }

  void updateDimensions(
    String id, {
    required double widthMm,
    required double depthMm,
    required double heightMm,
  }) {
    if ([widthMm, depthMm, heightMm].any((v) => !v.isFinite || v <= 0)) {
      throw ArgumentError('All dimensions must be finite and greater than zero.');
    }
    final index = _objects.indexWhere((object) => object.id == id);
    if (index < 0) return;
    final current = _objects[index];
    final scaledMeshVolume = current.meshVolumeCm3 == null
        ? null
        : current.meshVolumeCm3! *
            (widthMm / current.widthMm) *
            (depthMm / current.depthMm) *
            (heightMm / current.heightMm);
    final scaleX = widthMm / current.widthMm;
    final scaleY = depthMm / current.depthMm;
    final scaleZ = heightMm / current.heightMm;
    final scaledTriangles = current.meshTriangles.map((t) => MeshTriangle(
      t.ax * scaleX, t.ay * scaleY, t.az * scaleZ,
      t.bx * scaleX, t.by * scaleY, t.bz * scaleZ,
      t.cx * scaleX, t.cy * scaleY, t.cz * scaleZ,
    )).toList(growable: false);
    _objects[index] = current.copyWith(
      widthMm: widthMm,
      depthMm: depthMm,
      heightMm: heightMm,
      meshVolumeCm3: scaledMeshVolume,
      meshTriangles: scaledTriangles,
    );
    notifyListeners();
  }
}
