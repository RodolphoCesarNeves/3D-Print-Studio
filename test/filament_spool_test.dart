import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/filament_spool.dart';

void main() {
  late SpoolInventory inventory;

  setUp(() => inventory = SpoolInventory());
  tearDown(() => inventory.dispose());

  test('adds spools and calculates remaining stock and value', () {
    inventory.add(
      brand: 'Flashforge',
      material: 'PETG',
      color: 'Preto',
      initialWeightGrams: 1000,
      remainingWeightGrams: 750,
      pricePerKg: 120,
    );
    inventory.add(
      brand: 'Generic',
      material: 'PLA',
      color: 'Branco',
      initialWeightGrams: 1000,
      remainingWeightGrams: 500,
      pricePerKg: 80,
    );

    expect(inventory.spools, hasLength(2));
    expect(inventory.totalRemainingGrams, 1250);
    expect(inventory.totalRemainingValue, 130);
    expect(inventory.spools.first.remainingPercent, 75);
    expect(inventory.spools.first.id, isNot(inventory.spools.last.id));
  });

  test('consumes filament without allowing stock below zero', () {
    final spool = inventory.add(
      brand: 'Marca',
      material: 'PETG',
      color: 'Azul',
      initialWeightGrams: 1000,
      remainingWeightGrams: 200,
      pricePerKg: 100,
    );

    expect(inventory.consume(spool.id, 75), isTrue);
    expect(inventory.spools.single.remainingWeightGrams, 125);
    expect(inventory.consume(spool.id, 126), isFalse);
    expect(inventory.spools.single.remainingWeightGrams, 125);
  });

  test('removes an existing spool and ignores unknown identifiers', () {
    final spool = inventory.add(
      brand: 'Marca',
      material: 'PLA',
      color: 'Verde',
      initialWeightGrams: 1000,
      remainingWeightGrams: 1000,
      pricePerKg: 90,
    );

    expect(inventory.remove('missing'), isFalse);
    expect(inventory.remove(spool.id), isTrue);
    expect(inventory.spools, isEmpty);
  });

  test('rejects invalid spool weights, prices and labels', () {
    expect(
      () => inventory.add(
        brand: 'Marca', material: 'PLA', color: 'Preto',
        initialWeightGrams: 100, remainingWeightGrams: 101, pricePerKg: 90,
      ),
      throwsArgumentError,
    );
    expect(
      () => inventory.add(
        brand: ' ', material: 'PLA', color: 'Preto',
        initialWeightGrams: 100, remainingWeightGrams: 50, pricePerKg: 90,
      ),
      throwsArgumentError,
    );
    expect(
      () => inventory.add(
        brand: 'Marca', material: 'PLA', color: 'Preto',
        initialWeightGrams: double.infinity, remainingWeightGrams: 50, pricePerKg: 90,
      ),
      throwsArgumentError,
    );
    expect(
      () => inventory.consume('missing', 0),
      throwsArgumentError,
    );
  });

  test('exposes an immutable spool list', () {
    inventory.add(
      brand: 'Marca', material: 'ABS', color: 'Branco',
      initialWeightGrams: 500, remainingWeightGrams: 250, pricePerKg: 100,
    );
    expect(() => inventory.spools.clear(), throwsUnsupportedError);
  });
}
