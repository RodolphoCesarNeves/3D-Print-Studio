import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/model_mesh_importer.dart';

void main() {
  test('calculates closed tetrahedron volume from ASCII STL', () {
    const stl = '''
solid tetra
facet normal 0 0 1
outer loop
vertex 0 0 0
vertex 1 0 0
vertex 0 1 0
endloop
endfacet
facet normal 0 0 1
outer loop
vertex 0 0 0
vertex 0 1 0
vertex 0 0 1
endloop
endfacet
facet normal 0 0 1
outer loop
vertex 0 0 0
vertex 0 0 1
vertex 1 0 0
endloop
endfacet
facet normal 0 0 1
outer loop
vertex 1 0 0
vertex 0 0 1
vertex 0 1 0
endloop
endfacet
endsolid tetra
''';
    final mesh = ModelMeshImporter.parse('tetra.stl', utf8.encode(stl));
    expect(mesh.widthMm, 1);
    expect(mesh.depthMm, 1);
    expect(mesh.heightMm, 1);
    expect(mesh.triangleCount, 4);
    expect(mesh.volumeCm3, closeTo(1 / 6000, 1e-9));
  });

  test('triangulates OBJ polygon faces and computes volume', () {
    const obj = '''
v 0 0 0
v 1 0 0
v 0 1 0
v 0 0 1
f 1 3 2
f 1 2 4
f 1 4 3
f 2 3 4
''';
    final mesh = ModelMeshImporter.parse('tetra.obj', utf8.encode(obj));
    expect(mesh.triangleCount, 4);
    expect(mesh.volumeCm3, closeTo(1 / 6000, 1e-9));
  });

  test('reads the first mesh and unit scale from a 3MF archive', () {
    const model = '''
<?xml version="1.0" encoding="UTF-8"?>
<model unit="centimeter">
<resources><object id="1" type="model"><mesh>
<vertices>
<vertex x="0" y="0" z="0"/><vertex x="0.1" y="0" z="0"/>
<vertex x="0" y="0.1" z="0"/><vertex x="0" y="0" z="0.1"/>
</vertices>
<triangles>
<triangle v1="0" v2="2" v3="1"/><triangle v1="0" v2="1" v3="3"/>
<triangle v1="0" v2="3" v3="2"/><triangle v1="1" v2="2" v3="3"/>
</triangles></mesh></object></resources></model>
''';
    final archive = Archive()
      ..addFile(ArchiveFile('3D/3dmodel.model', utf8.encode(model).length, utf8.encode(model)));
    final bytes = ZipEncoder().encode(archive)!;
    final mesh = ModelMeshImporter.parse('tetra.3mf', bytes);
    expect(mesh.widthMm, closeTo(1, 1e-9));
    expect(mesh.volumeCm3, closeTo(1 / 6000, 1e-9));
  });

  test('rejects unsupported or empty geometry', () {
    expect(() => ModelMeshImporter.parse('part.scad', [1, 2]), throwsFormatException);
    expect(() => ModelMeshImporter.parse('empty.obj', utf8.encode('# no faces')), throwsFormatException);
  });
}
