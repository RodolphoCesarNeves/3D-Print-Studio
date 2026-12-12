import 'package:flutter/foundation.dart';

@immutable
class FilamentSpool {
  const FilamentSpool({
    required this.id,
    required this.brand,
    required this.material,
    required this.color,
    required this.initialWeightGrams,
    required this.remainingWeightGrams,
    required this.pricePerKg,
  });

  final String id;
  final String brand;
  final String material;
  final String color;
  final double initialWeightGrams;
  final double remainingWeightGrams;
  final double pricePerKg;

  double get remainingPercent =>
      initialWeightGrams <= 0 ? 0 : remainingWeightGrams / initialWeightGrams * 100;

  double get remainingValue => remainingWeightGrams / 1000 * pricePerKg;

  FilamentSpool withRemainingWeight(double grams) => FilamentSpool(
        id: id,
        brand: brand,
        material: material,
        color: color,
        initialWeightGrams: initialWeightGrams,
        remainingWeightGrams: grams,
        pricePerKg: pricePerKg,
      );
}

/// In-memory spool inventory. Persistence/export will be added in a later cycle.
class SpoolInventory extends ChangeNotifier {
  final List<FilamentSpool> _spools = [];
  int _nextId = 1;

  List<FilamentSpool> get spools => List.unmodifiable(_spools);
  double get totalRemainingGrams =>
      _spools.fold(0, (total, spool) => total + spool.remainingWeightGrams);
  double get totalRemainingValue =>
      _spools.fold(0, (total, spool) => total + spool.remainingValue);

  FilamentSpool add({
    required String brand,
    required String material,
    required String color,
    required double initialWeightGrams,
    required double remainingWeightGrams,
    required double pricePerKg,
  }) {
    _validateText(brand, 'brand');
    _validateText(material, 'material');
    _validateText(color, 'color');
    _requirePositive(initialWeightGrams, 'initialWeightGrams');
    _requireNonNegative(remainingWeightGrams, 'remainingWeightGrams');
    _requireNonNegative(pricePerKg, 'pricePerKg');
    if (remainingWeightGrams > initialWeightGrams) {
      throw ArgumentError('Remaining weight cannot exceed initial weight.');
    }
    final spool = FilamentSpool(
      id: 'spool-${_nextId++}',
      brand: brand.trim(),
      material: material.trim(),
      color: color.trim(),
      initialWeightGrams: initialWeightGrams,
      remainingWeightGrams: remainingWeightGrams,
      pricePerKg: pricePerKg,
    );
    _spools.add(spool);
    notifyListeners();
    return spool;
  }

  /// Subtracts measured or slicer-reported consumption; never allows negative stock.
  bool consume(String id, double grams) {
    _requirePositive(grams, 'grams');
    final index = _spools.indexWhere((spool) => spool.id == id);
    if (index < 0 || grams > _spools[index].remainingWeightGrams) return false;
    _spools[index] = _spools[index]
        .withRemainingWeight(_spools[index].remainingWeightGrams - grams);
    notifyListeners();
    return true;
  }

  bool remove(String id) {
    final previousLength = _spools.length;
    _spools.removeWhere((spool) => spool.id == id);
    final removed = _spools.length != previousLength;
    if (removed) notifyListeners();
    return removed;
  }

  static void _validateText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'must not be empty');
    }
  }

  static void _requirePositive(double value, String name) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, name, 'must be finite and > 0');
    }
  }

  static void _requireNonNegative(double value, String name) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError.value(value, name, 'must be finite and >= 0');
    }
  }
}
