import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/print_project.dart';
import 'package:print_studio/model_mesh_importer.dart';

void main() {
  late PrintProject project;

  setUp(() => project = PrintProject());
  tearDown(() => project.dispose());

  test('scales retained mesh triangles when dimensions change', () {
    project.addImportedObject(
      name: 'tetra.stl',
      widthMm: 10,
      depthMm: 10,
      heightMm: 10,
      meshVolumeCm3: 0.1,
      meshTriangles: const [
        MeshTriangle(1, 2, 3, 4, 5, 6, 7, 8, 9),
      ],
    );
    final id = project.objects.single.id;
    project.updateDimensions(id, widthMm: 20, depthMm: 5, heightMm: 30);
    final triangle = project.objects.single.meshTriangles.single;
    expect(triangle.ax, 2);
    expect(triangle.ay, 1);
    expect(triangle.az, 9);
    expect(project.objects.single.meshVolumeCm3, closeTo(0.3, 1e-9));
  });

  test('sets and normalizes bed orientation in quarter turns', () {
    project.addObject();
    final id = project.objects.single.id;
    expect(project.setObjectRotation(id, 270), isTrue);
    expect(project.objects.single.rotationZDegrees, 270);
    expect(project.setObjectRotation(id, 450), isTrue);
    expect(project.objects.single.rotationZDegrees, 90);
    expect(() => project.setObjectRotation(id, double.nan), throwsArgumentError);
  });

  test('preserves imported build-item placement on the print bed', () {
    project.addImportedObject(
      name: 'instance.3mf',
      widthMm: 10,
      depthMm: 20,
      heightMm: 30,
      positionXmm: 12.5,
      positionYmm: 7.25,
      positionZmm: 2,
    );
    final object = project.objects.single;
    expect(object.positionXmm, 12.5);
    expect(object.positionYmm, 7.25);
    expect(object.positionZmm, 2);
    expect(project.objectsOutsideBed(PrinterProfile.ad5x), isEmpty);
  });

  test('adds and removes an object', () {
    project.addObject();
    expect(project.objects, hasLength(1));
    final id = project.objects.first.id;
    project.removeObject(id);
    expect(project.objects, isEmpty);
  });

  test('duplicates object with independent identifier', () {
    project.addObject();
    final original = project.objects.first;
    project.duplicateObject(original);
    expect(project.objects, hasLength(2));
    expect(project.objects.last.id, isNot(original.id));
    expect(project.objects.last.widthMm, original.widthMm);
  });

  test('updates dimensions and computes bounding box volume', () {
    project.addObject();
    final id = project.objects.first.id;
    project.updateDimensions(id, widthMm: 100, depthMm: 50, heightMm: 20);
    expect(project.objects.first.boundingBoxVolumeCm3, 100);
  });

  test('aggregates volume across every piece in the project', () {
    project.addObject();
    project.addObject();
    project.updateDimensions(project.objects.first.id, widthMm: 100, depthMm: 50, heightMm: 20);
    project.updateDimensions(project.objects.last.id, widthMm: 20, depthMm: 20, heightMm: 20);
    expect(project.totalBoundingBoxVolumeCm3, 108);
  });

  test('renames an object and trims surrounding whitespace', () {
    project.addObject();
    final id = project.objects.first.id;
    project.renameObject(id, '  Suporte da mesa  ');
    expect(project.objects.first.name, 'Suporte da mesa');
  });

  test('rejects an empty object name', () {
    project.addObject();
    final id = project.objects.first.id;
    expect(() => project.renameObject(id, '   '), throwsArgumentError);
    expect(project.objects.first.name, 'Peça 1');
  });

  test('ignores removal and duplication of unknown objects', () {
    project.addObject();
    final original = project.objects.single;
    var notifications = 0;
    project.addListener(() => notifications++);

    project.removeObject('missing');
    project.duplicateObject(original.copyWith(id: 'missing'));

    expect(project.objects, hasLength(1));
    expect(notifications, 0);
  });

  test('reorders pieces and recalculates color transitions', () {
    project.addObject();
    project.addObject();
    final firstId = project.objects.first.id;
    final secondId = project.objects.last.id;
    project.updateObjectColor(secondId, 0xFFFF7043);
    expect(project.colorChangeCount, 1);

    expect(project.moveObject(secondId, offset: -1), isTrue);
    expect(project.objects.first.id, secondId);
    expect(project.colorChangeCount, 1);
    expect(project.moveObject(secondId, offset: 1), isTrue);
    expect(project.objects.first.id, firstId);
  });

  test('does not move unknown pieces or cross project boundaries', () {
    project.addObject();
    final onlyId = project.objects.single.id;
    var notifications = 0;
    project.addListener(() => notifications++);

    expect(project.moveObject(onlyId, offset: -1), isFalse);
    expect(project.moveObject('missing', offset: 1), isFalse);
    expect(notifications, 0);
    expect(() => project.moveObject(onlyId, offset: 2), throwsArgumentError);
  });

  test('counts automatic color transitions between project pieces', () {
    project.addObject();
    project.addObject();
    expect(project.colorChangeCount, 0);

    final secondId = project.objects.last.id;
    project.updateObjectColor(secondId, 0xFFFF7043);
    expect(project.colorChangeCount, 1);

    project.updateObjectColor(secondId, 0xFF66BB6A);
    expect(project.colorChangeCount, 1);

    project.updateObjectColor(secondId, 0xFF4FC3F7);
    expect(project.colorChangeCount, 0);
  });

  test('ignores color changes for unknown pieces', () {
    project.addObject();
    var notifications = 0;
    project.addListener(() => notifications++);
    project.updateObjectColor('missing', 0xFFFF7043);
    expect(project.colorChangeCount, 0);
    expect(notifications, 0);
  });

  test('AD5X accepts dimensions at the limit and rejects any exceeded axis', () {
    const profile = PrinterProfile.ad5x;
    const within = PrintObject(id: 'within', name: 'Dentro', widthMm: 220, depthMm: 220, heightMm: 220);
    const tooWide = PrintObject(id: 'wide', name: 'Largo', widthMm: 220.1, depthMm: 100, heightMm: 100);
    const tooDeep = PrintObject(id: 'deep', name: 'Profundo', widthMm: 100, depthMm: 220.1, heightMm: 100);
    const tooTall = PrintObject(id: 'tall', name: 'Alto', widthMm: 100, depthMm: 100, heightMm: 220.1);

    expect(profile.fits(within), isTrue);
    expect(profile.fits(tooWide), isFalse);
    expect(profile.fits(tooDeep), isFalse);
    expect(profile.fits(tooTall), isFalse);
  });

  test('lists only pieces outside selected printer build volume', () {
    project.addObject();
    project.addObject();
    final ids = project.objects.map((piece) => piece.id).toList();
    project.updateDimensions(ids[1], widthMm: 221, depthMm: 40, heightMm: 40);

    final outside = project.objectsOutsideBuildVolume(PrinterProfile.ad5x);
    expect(outside, hasLength(1));
    expect(outside.single.id, ids[1]);
  });


  test('rejects malformed geometry when checking printer compatibility', () {
    const profile = PrinterProfile.ad5x;
    const invalidObjects = [
      PrintObject(id: 'zero', name: 'Zero', widthMm: 0, depthMm: 10, heightMm: 10),
      PrintObject(id: 'negative', name: 'Negative', widthMm: -1, depthMm: 10, heightMm: 10),
      PrintObject(id: 'nan', name: 'NaN', widthMm: double.nan, depthMm: 10, heightMm: 10),
      PrintObject(id: 'infinite', name: 'Infinite', widthMm: 10, depthMm: double.infinity, heightMm: 10),
    ];

    for (final object in invalidObjects) {
      expect(profile.fits(object), isFalse, reason: object.id);
    }
  });

  test('rejects an invalid printer profile', () {
    const invalidProfile = PrinterProfile(
      name: 'Invalid',
      widthMm: double.nan,
      depthMm: 220,
      heightMm: 220,
    );
    const validObject = PrintObject(
      id: 'valid',
      name: 'Valid',
      widthMm: 10,
      depthMm: 10,
      heightMm: 10,
    );

    expect(invalidProfile.fits(validObject), isFalse);
  });

  test('rejects invalid dimensions', () {
    project.addObject();
    final id = project.objects.first.id;
    expect(
      () => project.updateDimensions(id, widthMm: 0, depthMm: 10, heightMm: 10),
      throwsArgumentError,
    );
  });
  test('creates multiple independent replicas in a spaced grid', () {
    project.addObject();
    final sourceId = project.objects.single.id;
    project.updateObjectColor(sourceId, 0xFFFF7043);
    project.updateDimensions(sourceId, widthMm: 20, depthMm: 30, heightMm: 10);
    final source = project.objects.single;
    final created = project.createReplicas(source.id, quantity: 5, spacingMm: 2.5);

    expect(created, hasLength(5));
    expect(project.objects, hasLength(6));
    expect(project.objects.first.id, source.id);
    expect(created.map((item) => item.id).toSet(), hasLength(5));
    expect(created.first.name, 'Peça 1 (réplica 1)');
    expect(created.first.positionXmm, 22.5);
    expect(created.first.positionYmm, 0);
    expect(created[1].positionXmm, 45);
    expect(created[1].positionYmm, 0);
    expect(created[3].positionXmm, 22.5);
    expect(created[3].positionYmm, 32.5);
    expect(created.every((item) => item.color == source.color), isTrue);
    expect(created.every((item) => item.widthMm == 20 && item.depthMm == 30 && item.heightMm == 10), isTrue);
  });

  test('rejects invalid replica counts and spacing without changing project', () {
    project.addObject();
    final id = project.objects.single.id;
    expect(() => project.createReplicas(id, quantity: 0), throwsArgumentError);
    expect(() => project.createReplicas(id, quantity: 101), throwsArgumentError);
    expect(() => project.createReplicas(id, quantity: 2, spacingMm: -1), throwsArgumentError);
    expect(() => project.createReplicas(id, quantity: 2, spacingMm: double.nan), throwsArgumentError);
    expect(project.objects, hasLength(1));
  });

  test('does not create replicas for a missing source object', () {
    project.addObject();
    var notifications = 0;
    project.addListener(() => notifications++);
    expect(project.createReplicas('missing', quantity: 3), isEmpty);
    expect(project.objects, hasLength(1));
    expect(notifications, 0);
  });

  test('rotates a piece manually in quarter turns and wraps at 360 degrees', () {
    project.addObject();
    final id = project.objects.single.id;
    project.updateDimensions(id, widthMm: 30, depthMm: 20, heightMm: 10);

    expect(project.rotateObject(id), isTrue);
    expect(project.objects.single.rotationZDegrees, 90);
    expect(project.objects.single.footprintWidthMm, 20);
    expect(project.objects.single.footprintDepthMm, 30);
    project.rotateObject(id);
    project.rotateObject(id);
    project.rotateObject(id);
    expect(project.objects.single.rotationZDegrees, 0);
    expect(project.rotateObject('missing'), isFalse);
    expect(() => project.rotateObject(id, degrees: 45), throwsArgumentError);
  });

  test('organizes all pieces inside bed with spacing and no overlap', () {
    for (var i = 0; i < 8; i++) {
      project.addObject();
    }
    final result = project.arrangeOnBed(PrinterProfile.ad5x, marginMm: 3, spacingMm: 3);

    expect(result.success, isTrue);
    expect(result.placedCount, 8);
    expect(result.unplacedNames, isEmpty);
    expect(project.objectsOutsideBed(PrinterProfile.ad5x), isEmpty);
    expect(project.overlappingObjects(), isEmpty);
    for (final object in project.objects) {
      expect(object.positionXmm, greaterThanOrEqualTo(3));
      expect(object.positionYmm, greaterThanOrEqualTo(3));
      expect(object.positionXmm + object.footprintWidthMm, lessThanOrEqualTo(217.000001));
      expect(object.positionYmm + object.footprintDepthMm, lessThanOrEqualTo(217.000001));
    }
  });

  test('rotates a piece by 90 degrees when it improves bed packing', () {
    project.addObject();
    final id = project.objects.single.id;
    project.updateDimensions(id, widthMm: 30, depthMm: 210, heightMm: 20);

    final result = project.arrangeOnBed(PrinterProfile.ad5x);

    expect(result.success, isTrue);
    expect(project.objects.single.rotationZDegrees, 90);
    expect(project.objects.single.footprintWidthMm, 210);
    expect(project.objects.single.footprintDepthMm, 30);
    expect(project.objectsOutsideBed(PrinterProfile.ad5x), isEmpty);
  });

  test('does not partially move pieces when all cannot fit', () {
    project.addObject();
    project.addObject();
    final ids = project.objects.map((o) => o.id).toList();
    project.updateDimensions(ids[0], widthMm: 221, depthMm: 40, heightMm: 40);
    final before = project.objects.map((o) => (o.positionXmm, o.positionYmm, o.rotationZDegrees)).toList();
    var notifications = 0;
    project.addListener(() => notifications++);

    final result = project.arrangeOnBed(PrinterProfile.ad5x);

    expect(result.success, isFalse);
    expect(result.unplacedNames, contains('Peça 1'));
    expect(project.objects.map((o) => (o.positionXmm, o.positionYmm, o.rotationZDegrees)).toList(), before);
    expect(notifications, 0);
  });

  test('rejects invalid arrangement margin and spacing', () {
    project.addObject();
    expect(() => project.arrangeOnBed(PrinterProfile.ad5x, marginMm: -1), throwsArgumentError);
    expect(() => project.arrangeOnBed(PrinterProfile.ad5x, spacingMm: double.nan), throwsArgumentError);
  });

  test('arranging an empty bed succeeds without notifications', () {
    var notifications = 0;
    project.addListener(() => notifications++);
    final result = project.arrangeOnBed(PrinterProfile.ad5x);
    expect(result.success, isTrue);
    expect(result.placedCount, 0);
    expect(notifications, 0);
  });


  test('uses imported mesh volume and rescales it when dimensions change', () {
    project.addImportedObject(
      name: 'solid.stl',
      widthMm: 10,
      depthMm: 10,
      heightMm: 10,
      meshVolumeCm3: 0.5,
    );
    expect(project.totalModelVolumeCm3, 0.5);
    project.updateDimensions(
      project.objects.single.id,
      widthMm: 20,
      depthMm: 10,
      heightMm: 10,
    );
    expect(project.totalModelVolumeCm3, 1.0);
  });

  test('moves an object on the AD5X bed and clamps it to the usable area', () {
    project.addObject();
    final id = project.objects.single.id;
    expect(project.setObjectPosition(id, xMm: 45, yMm: 60), isTrue);
    expect(project.objects.single.positionXmm, 45);
    expect(project.objects.single.positionYmm, 60);
    project.setObjectPosition(id, xMm: 999, yMm: -20);
    expect(project.objects.single.positionXmm, 180);
    expect(project.objects.single.positionYmm, 0);
    expect(project.setObjectPosition('missing', xMm: 0, yMm: 0), isFalse);
    expect(() => project.setObjectPosition(id, xMm: double.nan, yMm: 0), throwsArgumentError);
  });

  test('rotates all objects by 180 degrees and restores orientation', () {
    project.addObject();
    project.addObject();
    final first = project.objects.first;
    project.rotateAllObjects();
    expect(project.objects.every((object) => object.rotationZDegrees == 180), isTrue);
    project.setObjectRotation(first.id, 90);
    expect(project.objects.first.rotationZDegrees, 90);
    project.restoreAllOrientations();
    expect(project.objects.every((object) => object.rotationZDegrees == 0), isTrue);
  });

  test('sets one object orientation without changing the others', () {
    project.addObject();
    project.addObject();
    final firstId = project.objects.first.id;
    project.setObjectRotation(firstId, 270);
    expect(project.objects.first.rotationZDegrees, 270);
    expect(project.objects.last.rotationZDegrees, 0);
  });

  test('uniform scaling preserves proportions and scales mesh geometry and volume', () {
    project.addImportedObject(
      name: 'shape.stl',
      widthMm: 10,
      depthMm: 20,
      heightMm: 30,
      meshVolumeCm3: 2,
      meshTriangles: const [MeshTriangle(1, 2, 3, 4, 5, 6, 7, 8, 9)],
    );
    final id = project.objects.single.id;

    expect(project.scaleObjectUniformly(id, 1.5), isTrue);
    final scaled = project.objects.single;
    expect(scaled.widthMm, 15);
    expect(scaled.depthMm, 30);
    expect(scaled.heightMm, 45);
    expect(scaled.meshVolumeCm3, closeTo(6.75, 1e-9));
    expect(scaled.meshTriangles.single.ax, 1.5);
    expect(scaled.meshTriangles.single.ay, 3);
    expect(scaled.meshTriangles.single.az, 4.5);
  });

  test('uniform scaling rejects invalid factors and ignores missing IDs', () {
    project.addObject();
    final id = project.objects.single.id;
    final before = project.objects.single;
    for (final factor in [0.0, -1.0, double.nan, double.infinity]) {
      expect(() => project.scaleObjectUniformly(id, factor), throwsArgumentError);
    }
    expect(project.objects.single.widthMm, before.widthMm);
    expect(project.scaleObjectUniformly('missing', 2), isFalse);
  });
}
