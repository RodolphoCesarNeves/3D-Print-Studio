import 'dart:math' as math;

/// Filament properties and project-level consumption assumptions.
class FilamentMaterial {
  const FilamentMaterial({
    required this.name,
    required this.densityGPerCm3,
  });

  final String name;
  final double densityGPerCm3;

  static const defaults = <FilamentMaterial>[
    FilamentMaterial(name: 'PLA', densityGPerCm3: 1.24),
    FilamentMaterial(name: 'PETG', densityGPerCm3: 1.27),
    FilamentMaterial(name: 'ABS', densityGPerCm3: 1.04),
    FilamentMaterial(name: 'ASA', densityGPerCm3: 1.07),
    FilamentMaterial(name: 'TPU', densityGPerCm3: 1.21),
    FilamentMaterial(name: 'Nylon', densityGPerCm3: 1.14),
  ];
}

class FilamentEstimate {
  const FilamentEstimate({
    required this.modelMassGrams,
    required this.purgeMassGrams,
    required this.totalMassGrams,
    required this.totalMassKg,
    required this.filamentLengthMeters,
    required this.cost,
  });

  final double modelMassGrams;
  final double purgeMassGrams;
  final double totalMassGrams;
  final double totalMassKg;
  final double filamentLengthMeters;
  final double cost;
}

class FilamentCalculator {
  /// Formats a mass using the most readable unit: kg, g or mg.
  static String formatMass(double grams, {int decimals = 2}) {
    if (!grams.isFinite || grams < 0) {
      throw ArgumentError.value(grams, 'grams', 'must be finite and >= 0');
    }
    if (grams >= 1000) return '${(grams / 1000).toStringAsFixed(decimals)} kg';
    if (grams >= 1) return '${grams.toStringAsFixed(decimals)} g';
    return '${(grams * 1000).toStringAsFixed(decimals)} mg';
  }

  /// Converts extruded filament length to mass.
  /// Length is in mm, diameter in mm, density in g/cm³.
  static double massFromExtrusion({
    required double lengthMm,
    required double diameterMm,
    required double densityGPerCm3,
  }) {
    _requireFiniteNonNegative(lengthMm, 'lengthMm');
    _requireFinitePositive(diameterMm, 'diameterMm');
    _requireFinitePositive(densityGPerCm3, 'densityGPerCm3');

    final radius = diameterMm / 2;
    final crossSectionMm2 = math.pi * radius * radius;
    final volumeCm3 = crossSectionMm2 * lengthMm / 1000;
    return volumeCm3 * densityGPerCm3;
  }

  /// Estimates deposited material from an estimated solid-equivalent volume.
  /// This is not a slicer result; the caller supplies the effective volume.
  static FilamentEstimate estimate({
    required double effectiveVolumeCm3,
    required FilamentMaterial material,
    required double pricePerKg,
    required double purgePerColorChangeGrams,
    required int colorChanges,
    required double wastePercent,
    double filamentDiameterMm = 1.75,
  }) {
    _requireFiniteNonNegative(effectiveVolumeCm3, 'effectiveVolumeCm3');
    _requireFiniteNonNegative(pricePerKg, 'pricePerKg');
    _requireFiniteNonNegative(purgePerColorChangeGrams, 'purgePerColorChangeGrams');
    _requireFiniteNonNegative(wastePercent, 'wastePercent');
    _requireFinitePositive(filamentDiameterMm, 'filamentDiameterMm');
    if (colorChanges < 0) {
      throw ArgumentError.value(colorChanges, 'colorChanges', 'must be >= 0');
    }
    _requireFinitePositive(material.densityGPerCm3, 'densityGPerCm3');

    final modelMass = effectiveVolumeCm3 * material.densityGPerCm3;
    final purgeMass = colorChanges * purgePerColorChangeGrams;
    final totalMass = (modelMass + purgeMass) * (1 + wastePercent / 100);
    final kg = totalMass / 1000;
    final filamentVolumeMm3 = totalMass / material.densityGPerCm3 * 1000;
    final filamentAreaMm2 = math.pi * math.pow(filamentDiameterMm / 2, 2);
    final filamentLengthMeters = filamentVolumeMm3 / filamentAreaMm2 / 1000;
    return FilamentEstimate(
      modelMassGrams: modelMass,
      purgeMassGrams: purgeMass,
      totalMassGrams: totalMass,
      totalMassKg: kg,
      filamentLengthMeters: filamentLengthMeters,
      cost: kg * pricePerKg,
    );
  }

  static void _requireFiniteNonNegative(double value, String name) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError.value(value, name, 'must be finite and >= 0');
    }
  }

  static void _requireFinitePositive(double value, String name) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, name, 'must be finite and > 0');
    }
  }
}
