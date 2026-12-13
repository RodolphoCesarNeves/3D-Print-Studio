import 'dart:typed_data';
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
    final bytes = ZipEncoder().encode(archive);
    final mesh = ModelMeshImporter.parse('tetra.3mf', bytes);
    expect(mesh.widthMm, closeTo(1, 1e-9));
    expect(mesh.volumeCm3, closeTo(1 / 6000, 1e-9));
  });


  test('imports repeated 3MF build items as separate instances', () {
    const model = '''
<model unit="millimeter">
<resources><object id="7" type="model"><mesh><vertices>
<vertex x="0" y="0" z="0"/><vertex x="1" y="0" z="0"/>
<vertex x="0" y="1" z="0"/><vertex x="0" y="0" z="1"/>
</vertices><triangles>
<triangle v1="0" v2="2" v3="1"/><triangle v1="0" v2="1" v3="3"/>
<triangle v1="0" v2="3" v3="2"/><triangle v1="1" v2="2" v3="3"/>
</triangles></mesh></object></resources>
<build><item objectid="7"/><item objectid="7" transform="1 0 0 0 1 0 0 0 1 10 0 0"/></build>
</model>
''';
    final encoded = utf8.encode(model);
    final archive = Archive()
      ..addFile(ArchiveFile('3D/3dmodel.model', encoded.length, encoded));
    final meshes = ModelMeshImporter.parseAll('assembly.3mf', ZipEncoder().encode(archive));
    expect(meshes, hasLength(2));
    expect(meshes[0].triangleCount, 4);
    expect(meshes[1].widthMm, closeTo(1, 1e-9));
    expect(meshes[0].originXmm, closeTo(0, 1e-9));
    expect(meshes[1].originXmm, closeTo(10, 1e-9));
    expect(meshes[1].originYmm, closeTo(0, 1e-9));
  });

  test('applies 3MF build item scale transform to mesh dimensions', () {
    const model = '''
<model unit="millimeter">
<resources><object id="2" type="model"><mesh><vertices>
<vertex x="0" y="0" z="0"/><vertex x="1" y="0" z="0"/>
<vertex x="0" y="1" z="0"/><vertex x="0" y="0" z="1"/>
</vertices><triangles>
<triangle v1="0" v2="2" v3="1"/><triangle v1="0" v2="1" v3="3"/>
<triangle v1="0" v2="3" v3="2"/><triangle v1="1" v2="2" v3="3"/>
</triangles></mesh></object></resources>
<build><item objectid="2" transform="2 0 0 0 1 0 0 0 1 0 0 0"/></build>
</model>
''';
    final encoded = utf8.encode(model);
    final archive = Archive()
      ..addFile(ArchiveFile('3D/3dmodel.model', encoded.length, encoded));
    final meshes = ModelMeshImporter.parseAll('scaled.3mf', ZipEncoder().encode(archive));
    expect(meshes, hasLength(1));
    expect(meshes.single.widthMm, closeTo(2, 1e-9));
    expect(meshes.single.depthMm, closeTo(1, 1e-9));
  });

  test('imports binary STL with solid header and trailing metadata', () {
    final data = ByteData(84 + 4 * 50 + 8);
    for (var i = 0; i < 5; i++) { data.setUint8(i, 'solid'.codeUnitAt(i)); }
    data.setUint32(80, 4, Endian.little);
    const faces = <List<List<double>>>[
      [[0,0,0],[1,0,0],[0,1,0]],
      [[0,0,0],[0,1,0],[0,0,1]],
      [[0,0,0],[0,0,1],[1,0,0]],
      [[1,0,0],[0,0,1],[0,1,0]],
    ];
    var offset = 84;
    for (final face in faces) {
      for (var i = 0; i < 3; i++) {
        data.setFloat32(offset, 0, Endian.little);
        offset += 4;
      }
      for (final vertex in face) {
        for (final coordinate in vertex) {
          data.setFloat32(offset, coordinate, Endian.little);
          offset += 4;
        }
      }
      data.setUint16(offset, 0, Endian.little);
      offset += 2;
    }
    final mesh = ModelMeshImporter.parse('binary-tetra.stl', data.buffer.asUint8List());
    expect(mesh.triangleCount, 4);
    expect(mesh.widthMm, 1);
    expect(mesh.depthMm, 1);
    expect(mesh.heightMm, 1);
    expect(mesh.volumeCm3, closeTo(1 / 6000, 1e-9));
  });

  test('rejects unsupported or empty geometry', () {
    expect(() => ModelMeshImporter.parse('part.scad', [1, 2]), throwsFormatException);
    expect(() => ModelMeshImporter.parse('empty.obj', utf8.encode('# no faces')), throwsFormatException);
  });
}
