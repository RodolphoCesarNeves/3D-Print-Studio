import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/filament_calculator.dart';

void main() {
  group('FilamentCalculator.massFromExtrusion', () {
    test('calculates mass for 100 m of 1.75 mm PETG', () {
      final mass = FilamentCalculator.massFromExtrusion(
        lengthMm: 100000,
        diameterMm: 1.75,
        densityGPerCm3: 1.27,
      );
      expect(mass, closeTo(305.47, 0.02));
    });

    test('zero extrusion produces zero mass', () {
      expect(
        FilamentCalculator.massFromExtrusion(
          lengthMm: 0,
          diameterMm: 1.75,
          densityGPerCm3: 1.24,
        ),
        0,
      );
    });

    test('rejects negative length', () {
      expect(
        () => FilamentCalculator.massFromExtrusion(
          lengthMm: -1,
          diameterMm: 1.75,
          densityGPerCm3: 1.24,
        ),
        throwsArgumentError,
      );
    });
  });

  test('includes purge and percentage loss in total cost', () {
    final result = FilamentCalculator.estimate(
      effectiveVolumeCm3: 100 / 1.27,
      material: FilamentMaterial.defaults[1],
      pricePerKg: 120,
      purgePerColorChangeGrams: 1.5,
      colorChanges: 10,
      wastePercent: 3,
    );
    expect(result.totalMassGrams, closeTo(118.45, 0.001));
    expect(result.totalMassKg, closeTo(0.11845, 0.000001));
    expect(result.cost, closeTo(14.214, 0.001));
  });

  group('FilamentCalculator.formatMass', () {
    test('formats kilogram quantities', () {
      expect(FilamentCalculator.formatMass(1250), '1.25 kg');
    });

    test('formats gram quantities below one kilogram', () {
      expect(FilamentCalculator.formatMass(12.5), '12.50 g');
    });

    test('converts sub-gram quantities to milligrams', () {
      expect(FilamentCalculator.formatMass(0.42), '420.00 mg');
    });

    test('formats zero in milligrams', () {
      expect(FilamentCalculator.formatMass(0), '0.00 mg');
    });

    test('rejects invalid mass values', () {
      expect(() => FilamentCalculator.formatMass(-1), throwsArgumentError);
      expect(() => FilamentCalculator.formatMass(double.nan), throwsArgumentError);
    });
  });

  test('rejects negative color change count', () {
    expect(
      () => FilamentCalculator.estimate(
        effectiveVolumeCm3: 1,
        material: FilamentMaterial.defaults.first,
        pricePerKg: 100,
        purgePerColorChangeGrams: 1,
        colorChanges: -1,
        wastePercent: 0,
      ),
      throwsArgumentError,
    );
  });

  test('reports filament length from estimated mass and material density', () {
    final result = FilamentCalculator.estimate(
      effectiveVolumeCm3: 10,
      material: FilamentMaterial.defaults.first,
      pricePerKg: 100,
      purgePerColorChangeGrams: 0,
      colorChanges: 0,
      wastePercent: 0,
    );
    expect(result.filamentLengthMeters, greaterThan(0));
    expect(result.filamentLengthMeters, closeTo(10 * 1000 / (3.141592653589793 * 0.875 * 0.875) / 1000, 0.001));
  });
}

  group('Medbox PETG empirical calibration', () {
    test('reproduces the measured 420 g and 10 h reference', () {
      final result = FilamentCalculator.estimateFromMedboxCalibration(
        meshVolumeCm3: FilamentCalculator.medboxReferenceMeshVolumeCm3,
        material: FilamentMaterial.defaults[1],
        pricePerKg: 120,
      );
      expect(result.totalMassGrams, closeTo(420, 1e-9));
      expect(result.estimatedPrintHours, closeTo(10, 1e-9));
      expect(result.purgeMassGrams, 0);
    });

    test('scales estimated mass, filament length, cost and time with mesh volume', () {
      final result = FilamentCalculator.estimateFromMedboxCalibration(
        meshVolumeCm3: FilamentCalculator.medboxReferenceMeshVolumeCm3 * 0.5,
        material: FilamentMaterial.defaults[1],
        pricePerKg: 100,
      );
      expect(result.totalMassGrams, closeTo(210, 1e-9));
      expect(result.estimatedPrintHours, closeTo(5, 1e-9));
      expect(result.cost, closeTo(21, 1e-9));
      expect(result.filamentLengthMeters, closeTo(68.7, 0.1));
    });

    test('rejects non-PETG material for the PETG calibration', () {
      expect(
        () => FilamentCalculator.estimateFromMedboxCalibration(
          meshVolumeCm3: 10,
          material: FilamentMaterial.defaults.first,
          pricePerKg: 100,
        ),
        throwsArgumentError,
      );
    });
  });
