import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:archive/archive.dart';

@immutable
class MeshTriangle {
  const MeshTriangle(this.ax, this.ay, this.az, this.bx, this.by, this.bz, this.cx, this.cy, this.cz);
  final double ax, ay, az, bx, by, bz, cx, cy, cz;
}

class ImportedMesh {
  const ImportedMesh({
    required this.widthMm,
    required this.depthMm,
    required this.heightMm,
    required this.volumeCm3,
    required this.triangleCount,
    required this.triangles,
    this.originXmm = 0,
    this.originYmm = 0,
    this.originZmm = 0,
  });
  final double widthMm;
  final double depthMm;
  final double heightMm;
  final double volumeCm3;
  final int triangleCount;
  final List<MeshTriangle> triangles;
  /// Original 3MF build-item origin in millimeters, before mesh normalization.
  final double originXmm;
  final double originYmm;
  final double originZmm;
}

class ModelMeshImporter {
  static ImportedMesh parse(String fileName, List<int> bytes) =>
      parseAll(fileName, bytes).first;

  /// Imports every printable build item. STL and OBJ contain a single scene;
  /// 3MF may contain several objects and repeated, transformed instances.
  static List<ImportedMesh> parseAll(String fileName, List<int> bytes) {
    if (bytes.isEmpty) throw const FormatException('Arquivo vazio.');
    switch (fileName.split('.').last.toLowerCase()) {
      case 'stl': return [_parseStl(bytes)];
      case 'obj': return [_parseObj(utf8.decode(bytes, allowMalformed: true))];
      case '3mf': return _parse3mfAll(bytes);
      default: throw FormatException('Formato não suportado: $fileName');
    }
  }

  static ImportedMesh _parseStl(List<int> bytes) {
    final triangles = <List<_Point3>>[];
    if (bytes.length >= 84) {
      final data = ByteData.sublistView(Uint8List.fromList(bytes));
      final count = data.getUint32(80, Endian.little);
      if (count > 0 && 84 + count * 50 <= bytes.length) {
        var offset = 84;
        for (var i = 0; i < count; i++) {
          offset += 12;
          final triangle = <_Point3>[];
          for (var j = 0; j < 3; j++) {
            triangle.add(_Point3(
              data.getFloat32(offset, Endian.little),
              data.getFloat32(offset + 4, Endian.little),
              data.getFloat32(offset + 8, Endian.little),
            ));
            offset += 12;
          }
          offset += 2;
          triangles.add(triangle);
        }
      }
    }
    if (triangles.isEmpty) {
      final text = utf8.decode(bytes, allowMalformed: true);
      final vertex = RegExp(r'vertex\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)');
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
      final parts = line.trim().split(RegExp(r'\s+'));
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

  static List<ImportedMesh> _parse3mfAll(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final modelFile = archive.findFile('3D/3dmodel.model');
    if (modelFile == null) throw const FormatException('3MF inválido: modelo 3D não encontrado.');
    final xml = utf8.decode(modelFile.content as List<int>, allowMalformed: true);
    final unitMatch = RegExp(r'<model\b[^>]*\bunit="([^"]+)"').firstMatch(xml);
    final unit = unitMatch?.group(1) ?? 'millimeter';
    final unitScale = switch (unit) {
      'micron' => 0.001,
      'millimeter' => 1.0,
      'centimeter' => 10.0,
      'inch' => 25.4,
      'foot' => 304.8,
      'meter' => 1000.0,
      _ => throw FormatException('Unidade 3MF não suportada: $unit'),
    };

    final objects = <String, List<List<_Point3>>>{};
    final objectPattern = RegExp(r'<object\b([^>]*)>([\s\S]*?)</object>');
    for (final objectMatch in objectPattern.allMatches(xml)) {
      final id = RegExp(r'\bid="([^"]+)"').firstMatch(objectMatch.group(1)!)?.group(1);
      final meshMatch = RegExp(r'<mesh\b[^>]*>([\s\S]*?)</mesh>').firstMatch(objectMatch.group(2)!);
      if (id == null || meshMatch == null) continue;
      final mesh = meshMatch.group(1)!;
      final vertices = RegExp(r'<vertex\b([^>]*)/?>').allMatches(mesh).map((m) {
        final attrs = m.group(1)!;
        double read(String key) {
          final match = RegExp('\\b$key="([-+0-9.eE]+)"').firstMatch(attrs);
          if (match == null) throw FormatException('Vértice 3MF sem coordenada $key.');
          final value = double.parse(match.group(1)!);
          if (!value.isFinite) throw const FormatException('Coordenada 3MF inválida.');
          return value * unitScale;
        }
        return _Point3(read('x'), read('y'), read('z'));
      }).toList();
      final triangles = <List<_Point3>>[];
      for (final match in RegExp(r'<triangle\b([^>]*)/?>').allMatches(mesh)) {
        final attrs = match.group(1)!;
        int index(String key) {
          final value = RegExp('\\b$key="(\\d+)"').firstMatch(attrs)?.group(1);
          if (value == null) throw FormatException('Triângulo 3MF sem índice $key.');
          final result = int.parse(value);
          if (result >= vertices.length) throw const FormatException('Índice 3MF fora da malha.');
          return result;
        }
        triangles.add([vertices[index('v1')], vertices[index('v2')], vertices[index('v3')]]);
      }
      if (triangles.isNotEmpty) objects[id] = triangles;
    }
    if (objects.isEmpty) throw const FormatException('3MF não contém objetos com malhas triangulares.');

    final items = <({String objectId, List<double> transform})>[];
    for (final match in RegExp(r'<item\b([^>]*)/?>').allMatches(xml)) {
      final attrs = match.group(1)!;
      final id = RegExp(r'\bobjectid="([^"]+)"').firstMatch(attrs)?.group(1);
      if (id == null || !objects.containsKey(id)) continue;
      final raw = RegExp(r'\btransform="([^"]+)"').firstMatch(attrs)?.group(1);
      final values = raw == null
          ? <double>[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]
          : raw.trim().split(RegExp(r'\s+')).map(double.parse).toList();
      if (values.length != 12 || values.any((v) => !v.isFinite)) {
        throw const FormatException('Transformação 3MF inválida.');
      }
      items.add((objectId: id, transform: values));
    }
    if (items.isEmpty) {
      for (final id in objects.keys) {
        items.add((objectId: id, transform: [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]));
      }
    }

    final result = <ImportedMesh>[];
    for (final item in items) {
      final m = item.transform;
      final transformed = objects[item.objectId]!.map((triangle) => triangle.map((p) =>
        _Point3(
          (m[0] * p.x + m[1] * p.y + m[2] * p.z + m[9] * unitScale),
          (m[3] * p.x + m[4] * p.y + m[5] * p.z + m[10] * unitScale),
          (m[6] * p.x + m[7] * p.y + m[8] * p.z + m[11] * unitScale),
        ),
      ).toList()).toList();
      result.add(_fromTriangles(transformed, preserveOrigin: true));
    }
    return List.unmodifiable(result);
  }

  static ImportedMesh _fromTriangles(
    List<List<_Point3>> triangles, {bool preserveOrigin = false}) {
    if (triangles.isEmpty) throw const FormatException('A malha não contém triângulos.');
    final points = triangles.expand((triangle) => triangle).toList();
    if (points.any((p) => !p.x.isFinite || !p.y.isFinite || !p.z.isFinite)) {
      throw const FormatException('A malha contém coordenadas inválidas.');
    }
    final minX = points.map((p) => p.x).reduce((a, b) => a < b ? a : b);
    final minY = points.map((p) => p.y).reduce((a, b) => a < b ? a : b);
    final minZ = points.map((p) => p.z).reduce((a, b) => a < b ? a : b);
    final maxX = points.map((p) => p.x).reduce((a, b) => a > b ? a : b);
    final maxY = points.map((p) => p.y).reduce((a, b) => a > b ? a : b);
    final maxZ = points.map((p) => p.z).reduce((a, b) => a > b ? a : b);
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
    if ([width, depth, height].any((v) => !v.isFinite || v <= 0) ||
        !volume.isFinite || volume <= 0) {
      throw const FormatException('Volume inválido. Verifique se a malha é fechada e tem orientação consistente.');
    }
    return ImportedMesh(
      widthMm: width,
      depthMm: depth,
      heightMm: height,
      volumeCm3: volume,
      triangleCount: triangles.length,
      originXmm: preserveOrigin ? minX : 0,
      originYmm: preserveOrigin ? minY : 0,
      originZmm: preserveOrigin ? minZ : 0,
      triangles: List.unmodifiable(triangles.map((t) => MeshTriangle(
        t[0].x - minX, t[0].y - minY, t[0].z - minZ,
        t[1].x - minX, t[1].y - minY, t[1].z - minZ,
        t[2].x - minX, t[2].y - minY, t[2].z - minZ,
      ))),
    );
  }
}

class _Point3 {
  const _Point3(this.x, this.y, this.z);
  final double x, y, z;
}
