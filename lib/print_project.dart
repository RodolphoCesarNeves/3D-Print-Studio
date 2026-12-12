import 'package:flutter/foundation.dart';

@immutable
class PrintObject {
  const PrintObject({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.depthMm,
    required this.heightMm,
    this.color = 0xFF4FC3F7,
  });

  final String id;
  final String name;
  final double widthMm;
  final double depthMm;
  final double heightMm;
  final int color;

  double get boundingBoxVolumeCm3 =>
      widthMm * depthMm * heightMm / 1000;

  PrintObject copyWith({
    String? id,
    String? name,
    double? widthMm,
    double? depthMm,
    double? heightMm,
    int? color,
  }) => PrintObject(
        id: id ?? this.id,
        name: name ?? this.name,
        widthMm: widthMm ?? this.widthMm,
        depthMm: depthMm ?? this.depthMm,
        heightMm: heightMm ?? this.heightMm,
        color: color ?? this.color,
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

class PrintProject extends ChangeNotifier {
  final List<PrintObject> _objects = <PrintObject>[];
  int _nextId = 1;
  List<PrintObject> get objects => List.unmodifiable(_objects);
  double get totalBoundingBoxVolumeCm3 =>
      _objects.fold(0, (sum, object) => sum + object.boundingBoxVolumeCm3);

  /// Returns a snapshot of pieces that exceed the selected printer envelope.
  List<PrintObject> objectsOutsideBuildVolume(PrinterProfile profile) =>
      List.unmodifiable(_objects.where((object) => !profile.fits(object)));

  /// Counts color transitions in the current object order.
  int get colorChangeCount {
    var changes = 0;
    for (var i = 1; i < _objects.length; i++) {
      if (_objects[i - 1].color != _objects[i].color) changes++;
    }
    return changes;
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

  void duplicateObject(PrintObject object) {
    if (!_objects.any((item) => item.id == object.id)) return;
    final copyNumber = _nextId++;
    _objects.add(object.copyWith(
      id: 'object-$copyNumber',
      name: '${object.name} (cópia)',
    ));
    notifyListeners();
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
    _objects[index] = _objects[index].copyWith(
      widthMm: widthMm,
      depthMm: depthMm,
      heightMm: heightMm,
    );
    notifyListeners();
  }
}
