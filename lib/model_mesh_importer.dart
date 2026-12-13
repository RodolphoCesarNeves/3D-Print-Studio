import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Geometry recovered from a triangle mesh. Volume is the signed-tetrahedron
/// mesh volume in cm³; it is meaningful for closed, consistently wound meshes.
class ImportedMesh {
  const ImportedMesh({
    required this.widthMm,
    required this.depthMm,
    required this.heightMm,
    required this.volumeCm3,
    required this.triangleCount,
    required this.isWatertightEstimate,
  });

  final double widthMm;
  final double depthMm;
  final double heightMm;
  final double volumeCm3;
  final int triangleCount;
  final bool isWatertightEstimate;
}

class ModelMeshImporter {
  static ImportedMesh parse(String fileName, List<int> bytes) {
    if (bytes.isEmpty) throw const FormatException('Arquivo vazio.');
    final extension = fileName.split('.').last.toLowerCase();
    switch (extension) {
      case 'stl':
        return _parseStl(bytes);
      case 'obj':
        return _parseObj(utf8.decode(bytes, allowMalformed: true));
      case '3mf':
        return _parse3mf(bytes);
      default:
        throw FormatException('Formato .$extension não suportado.');
    }
  }

  static ImportedMesh _parseStl(List<int> bytes) {
    final triangles = <List<_Point3>>[];
    if (bytes.length >= 84) {
      final data = ByteData.sublistView(Uint8List.fromList(bytes));
      final count = data.getUint32(80, Endian.little);
      if (count > 0 && 84 + count * 50 == bytes.length) {
        var offset = 84;
        for (var i = 0; i < count; i++) {
          offset += 12; // facet normal
          final points = <_Point3>[];
          for (var j = 0; j < 3; j++) {
            points.add(_Point3(
              data.getFloat32(offset, Endian.little),
              data.getFloat32(offset + 4, Endian.little),
              data.getFloat32(offset + 8, Endian.little),
            ));
            offset += 12;
          }
          offset += 2; // attribute byte count
          triangles.add(points);
        }
      }
    }
    if (triangles.isEmpty) {
      final text = utf8.decode(bytes, allowMalformed: true);
      final vertex = RegExp(r'vertex\\s+([-+0-9.eE]+)\\s+([-+0-9.eE]+)\\s+([-+0-9.eE]+)');
      final points = vertex.allMatches(text).map((m) => _Point3(
        double.parse(m.group(1)!), double.parse(m.group(2)!), double.parse(m.group(3)!),
      )).toList();
      if (points.length % 3 != 0) throw const FormatException('STL ASCII contém triângulos incompletos.');
      for (var i = 0; i < points.length; i += 3) {
        triangles.add(points.sublist(i, i + 3));
      }
    }
    return _fromTriangles(triangles);
  }

  static ImportedMesh _parseObj(String text) {
    final vertices = <_Point3>[];
    final triangles = <List<_Point3>>[];
    for (final line in const LineSplitter().convert(text)) {
      final parts = line.trim().split(RegExp(r'\\s+'));
      if (parts.isEmpty) continue;
      if (parts.first == 'v' && parts.length >= 4) {
        final values = parts.skip(1).take(3).map(double.tryParse).toList();
        if (values.every((v) => v != null && v.isFinite)) {
          vertices.add(_Point3(values[0]!, values[1]!, values[2]!));
        }
      } else if (parts.first == 'f' && parts.length >= 4) {
        final indices = <int>[];
        for (final token in parts.skip(1)) {
          final raw = int.tryParse(token.split('/').first);
          if (raw == null || raw == 0) throw const FormatException('Face OBJ com índice inválido.');
          final index = raw > 0 ? raw - 1 : vertices.length + raw;
          if (index < 0 || index >= vertices.length) throw const FormatException('Face OBJ referencia vértice inexistente.');
          indices.add(index);
        }
        for (var i = 1; i < indices.length - 1; i++) {
          triangles.add([vertices[indices[0]], vertices[indices[i]], vertices[indices[i + 1]]]);
        }
      }
    }
    if (triangles.isEmpty) throw const FormatException('OBJ sem faces trianguláveis.');
    return _fromTriangles(triangles);
  }

  static ImportedMesh _parse3mf(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final modelFile = archive.findFile('3D/3dmodel.model');
    if (modelFile == null) throw const FormatException('3MF inválido: 3D/3dmodel.model não encontrado.');
    final xml = utf8.decode(modelFile.content as List<int>, allowMalformed: true);
    final unitMatch = RegExp(r'<model\\b[^>]*\\bunit="([^"]+)"').firstMatch(xml);
    final unit = unitMatch?.group(1) ?? 'millimeter';
    final scale = switch (unit) {
      'micron' => 0.001,
      'millimeter' => 1.0,
      'centimeter' => 10.0,
      'inch' => 25.4,
      'foot' => 304.8,
      'meter' => 1000.0,
      _ => throw FormatException('Unidade 3MF não suportada: $unit'),
    };
    final meshMatch = RegExp(r'<mesh\\b[^>]*>([\\s\\S]*?)</mesh>').firstMatch(xml);
    if (meshMatch == null) throw const FormatException('3MF não contém uma malha triangular.');
    final mesh = meshMatch.group(1)!;
    final vertices = RegExp(r'<vertex\\b([^>]*)/?>').allMatches(mesh).map((m) {
      final attrs = m.group(1)!;
      double read(String key) {
        final match = RegExp('\\\\b$key="([-+0-9.eE]+)"').firstMatch(attrs);
        if (match == null) throw FormatException('Vértice 3MF sem coordenada $key.');
        return double.parse(match.group(1)!) * scale;
      }
      return _Point3(read('x'), read('y'), read('z'));
    }).toList();
    final triangles = <List<_Point3>>[];
    for (final match in RegExp(r'<triangle\\b([^>]*)/?>').allMatches(mesh)) {
      final attrs = match.group(1)!;
      int index(String key) {
        final value = RegExp('\\\\b$key="(\\\\d+)"').firstMatch(attrs)?.group(1);
        if (value == null) throw FormatException('Triângulo 3MF sem índice $key.');
        final result = int.parse(value);
        if (result < 0 || result >= vertices.length) throw const FormatException('Índice de triângulo 3MF fora da malha.');
        return result;
      }
      triangles.add([vertices[index('v1')], vertices[index('v2')], vertices[index('v3')]]);
    }
    if (triangles.isEmpty) throw const FormatException('3MF sem triângulos no primeiro objeto de malha.');
    return _fromTriangles(triangles);
  }

  static ImportedMesh _fromTriangles(List<List<_Point3>> triangles) {
    final points = triangles.expand((triangle) => triangle).toList();
    if (points.any((p) => !p.x.isFinite || !p.y.isFinite || !p.z.isFinite)) {
      throw const FormatException('A malha contém coordenadas inválidas.');
    }
    final minX = points.map((p) => p.x).reduce(math.min);
    final minY = points.map((p) => p.y).reduce(math.min);
    final minZ = points.map((p) => p.z).reduce(math.min);
    final maxX = points.map((p) => p.x).reduce(math.max);
    final maxY = points.map((p) => p.y).reduce(math.max);
    final maxZ = points.map((p) => p.z).reduce(math.max);
    var signedVolumeMm3 = 0.0;
    for (final t in triangles) {
      final a = t[0], b = t[1], c = t[2];
      signedVolumeMm3 += (
        a.x * (b.y * c.z - b.z * c.y) +
        a.y * (b.z * c.x - b.x * c.z) +
        a.z * (b.x * c.y - b.y * c.x)
      ) / 6;
    }
    final volume = signedVolumeMm3.abs() / 1000;
    final width = maxX - minX, depth = maxY - minY, height = maxZ - minZ;
    if ([width, depth, height].any((v) => !v.isFinite || v <= 0)) {
      throw const FormatException('A malha possui dimensões nulas ou inválidas.');
    }
    if (!volume.isFinite || volume <= 0) {
      throw const FormatException('Não foi possível calcular o volume fechado da malha. Verifique se ela é estanque e tem normais consistentes.');
    }
    return ImportedMesh(
      widthMm: width,
      depthMm: depth,
      heightMm: height,
      volumeCm3: volume,
      triangleCount: triangles.length,
      isWatertightEstimate: true,
    );
  }
}

class _Point3 {
  const _Point3(this.x, this.y, this.z);
  final double x, y, z;
}
