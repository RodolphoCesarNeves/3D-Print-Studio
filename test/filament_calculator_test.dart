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
}
