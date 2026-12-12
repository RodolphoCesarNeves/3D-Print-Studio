import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/print_project.dart';

void main() {
  late PrintProject project;

  setUp(() => project = PrintProject());
  tearDown(() => project.dispose());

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

  test('rejects invalid dimensions', () {
    project.addObject();
    final id = project.objects.first.id;
    expect(
      () => project.updateDimensions(id, widthMm: 0, depthMm: 10, heightMm: 10),
      throwsArgumentError,
    );
  });
}
