import 'dart:math' as math;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'model_mesh_importer.dart';

/// Lightweight interactive mesh preview. It projects the actual imported triangles.
class MeshViewer extends StatefulWidget {
  const MeshViewer({super.key, required this.triangles, required this.color});
  final List<MeshTriangle> triangles;
  final Color color;

  @override
  State<MeshViewer> createState() => _MeshViewerState();
}

class _MeshViewerState extends State<MeshViewer> {
  double _yaw = -0.65, _pitch = 0.55, _zoom = 1;

  void _reset() => setState(() { _yaw = -0.65; _pitch = 0.55; _zoom = 1; });

  @override
  Widget build(BuildContext context) => Container(
    height: 270,
    decoration: BoxDecoration(
      color: const Color(0xFF0D1727),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFF354965)),
    ),
    child: Stack(children: [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleUpdate: (details) => setState(() {
            _yaw += details.focalPointDelta.dx * 0.012;
            _pitch = (_pitch + details.focalPointDelta.dy * 0.012).clamp(-1.5, 1.5);
            _zoom = (_zoom * details.scale).clamp(0.25, 5.0);
          }),
          child: CustomPaint(
            painter: _MeshPainter(widget.triangles, widget.color, _yaw, _pitch, _zoom),
            child: const SizedBox.expand(),
          ),
        ),
      ),
      Positioned(left: 12, top: 10, child: Text(
        'VISUALIZAÇÃO 3D • arraste para girar • pinça para zoom',
        style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w600),
      )),
      Positioned(right: 8, bottom: 8, child: IconButton(
        tooltip: 'Restaurar visualização',
        onPressed: _reset,
        icon: const Icon(Icons.center_focus_strong_rounded, color: Colors.white70),
      )),
    ]),
  );
}

class _MeshPainter extends CustomPainter {
  _MeshPainter(this.triangles, this.color, this.yaw, this.pitch, this.zoom);
  final List<MeshTriangle> triangles;
  final Color color;
  final double yaw, pitch, zoom;

  @override
  void paint(Canvas canvas, Size size) {
    if (triangles.isEmpty) return;
    final raw = <List<double>>[];
    for (final t in triangles) {
      raw.addAll([
        [t.ax,t.ay,t.az], [t.bx,t.by,t.bz], [t.cx,t.cy,t.cz]
      ]);
    }
    final minV = List<double>.generate(3, (i) => raw.map((p) => p[i]).reduce(math.min));
    final maxV = List<double>.generate(3, (i) => raw.map((p) => p[i]).reduce(math.max));
    final center = List<double>.generate(3, (i) => (minV[i] + maxV[i]) / 2);
    final extent = List<double>.generate(3, (i) => maxV[i] - minV[i]).reduce(math.max);
    if (extent <= 0 || !extent.isFinite) return;
    List<double> project(double x, double y, double z) {
      x = (x-center[0]) / extent; y = (y-center[1]) / extent; z = (z-center[2]) / extent;
      final cy=math.cos(yaw), sy=math.sin(yaw), cp=math.cos(pitch), sp=math.sin(pitch);
      final rx=x*cy-z*sy, rz=x*sy+z*cy;
      final ry=y*cp-rz*sp, depth=y*sp+rz*cp;
      final scale=math.min(size.width, size.height)*0.72*zoom;
      return [size.width/2+rx*scale, size.height/2-ry*scale, depth];
    }
    final faces = <({List<Offset> points, double depth, double shade})>[];
    for (final t in triangles) {
      final a=project(t.ax,t.ay,t.az), b=project(t.bx,t.by,t.bz), c=project(t.cx,t.cy,t.cz);
      final ux=b[0]-a[0], uy=b[1]-a[1], vx=c[0]-a[0], vy=c[1]-a[1];
      final cross=ux*vy-uy*vx;
      if (cross.abs()<0.05) continue;
      final shade=(0.42+(cross.abs()/(cross.abs()+180))*0.58).clamp(0.42,1.0);
      faces.add((points:[Offset(a[0],a[1]),Offset(b[0],b[1]),Offset(c[0],c[1])],
        depth:(a[2]+b[2]+c[2])/3,shade:shade));
    }
    faces.sort((a,b)=>a.depth.compareTo(b.depth));
    for(final face in faces) {
      final path=Path()..addPolygon(face.points, true);
      final paint=Paint()..color=color.withValues(alpha: face.shade)..style=PaintingStyle.fill;
      canvas.drawPath(path,paint);
      canvas.drawPath(path,Paint()..color=Colors.white.withValues(alpha:0.13)..style=PaintingStyle.stroke..strokeWidth=0.45);
    }
  }

  @override
  bool shouldRepaint(covariant _MeshPainter old) =>
    old.triangles != triangles || old.color != color || old.yaw != yaw || old.pitch != pitch || old.zoom != zoom;
}
