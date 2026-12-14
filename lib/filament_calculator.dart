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
    this.estimatedPrintHours = 0,
  });

  final double modelMassGrams;
  final double purgeMassGrams;
  final double totalMassGrams;
  final double totalMassKg;
  final double filamentLengthMeters;
  final double cost;
  /// Empirical duration estimate; zero when no calibration is available.
  final double estimatedPrintHours;
}

class FilamentCalculator {
  /// Empirical reference extracted from the user's completed Medbox project.
  /// The reference mesh volume is the sum of the 11 printable model components.
  /// Valid for PETG 1.27 g/cm³, 1.75 mm filament, 0.4 mm nozzle,
  /// 0.20 mm layers, 2 walls, 15% infill and a single material/color.
  static const double medboxReferenceMeshVolumeCm3 = 619.8476048637282;
  static const double medboxReferenceMassGrams = 420.0;
  static const double medboxReferencePrintHours = 10.0;
  static const double medboxReferenceDensityGPerCm3 = 1.27;

  /// Scales the measured Medbox result by imported mesh volume and material
  /// density. This is a profile-specific estimate, not a replacement for slicing.
  static FilamentEstimate estimateFromMedboxCalibration({
    required double meshVolumeCm3,
    required FilamentMaterial material,
    required double pricePerKg,
    double filamentDiameterMm = 1.75,
  }) {
    _requireFiniteNonNegative(meshVolumeCm3, 'meshVolumeCm3');
    if (material.name != 'PETG') {
      throw ArgumentError.value(material.name, 'material', 'Medbox calibration is specific to PETG');
    }
    final calibratedMass = meshVolumeCm3 * material.densityGPerCm3 *
        medboxReferenceMassGrams /
        (medboxReferenceMeshVolumeCm3 * medboxReferenceDensityGPerCm3);
    final base = estimate(
      effectiveVolumeCm3: calibratedMass / material.densityGPerCm3,
      material: material,
      pricePerKg: pricePerKg,
      purgePerColorChangeGrams: 0,
      colorChanges: 0,
      wastePercent: 0,
      filamentDiameterMm: filamentDiameterMm,
    );
    return FilamentEstimate(
      modelMassGrams: base.modelMassGrams,
      purgeMassGrams: 0,
      totalMassGrams: base.totalMassGrams,
      totalMassKg: base.totalMassKg,
      filamentLengthMeters: base.filamentLengthMeters,
      cost: base.cost,
      estimatedPrintHours: base.totalMassGrams /
          medboxReferenceMassGrams * medboxReferencePrintHours,
    );
  }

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
