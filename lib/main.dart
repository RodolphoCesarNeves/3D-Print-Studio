import 'package:flutter/material.dart';
import 'filament_calculator.dart';
import 'print_project.dart';

void main() => runApp(const PrintStudioApp());

class PrintStudioApp extends StatelessWidget {
  const PrintStudioApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '3D Print Studio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF29B6F6),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const StudioHomePage(),
      );
}

class StudioHomePage extends StatefulWidget {
  const StudioHomePage({super.key});

  @override
  State<StudioHomePage> createState() => _StudioHomePageState();
}

class _StudioHomePageState extends State<StudioHomePage> {
  final project = PrintProject();
  final priceController = TextEditingController(text: '120');
  final purgeController = TextEditingController(text: '1.5');
  final changesController = TextEditingController(text: '0');
  final wasteController = TextEditingController(text: '3');
  FilamentMaterial material = FilamentMaterial.defaults[0];
  double infillPercent = 20;

  @override
  void dispose() {
    project.dispose();
    priceController.dispose();
    purgeController.dispose();
    changesController.dispose();
    wasteController.dispose();
    super.dispose();
  }

  double _number(TextEditingController controller, double fallback) =>
      double.tryParse(controller.text.replaceAll(',', '.')) ?? fallback;

  FilamentEstimate get estimate {
    // Bounding-box volume is only a placeholder estimate. The real value
    // must come from mesh analysis and ultimately from slicer extrusion data.
    final volume = project.objects.fold<double>(
      0,
      (sum, object) => sum + object.boundingBoxVolumeCm3,
    );
    final effectiveVolume = volume * (0.12 + 0.88 * infillPercent / 100);
    return FilamentCalculator.estimate(
      effectiveVolumeCm3: effectiveVolume,
      material: material,
      pricePerKg: _number(priceController, 0),
      purgePerColorChangeGrams: _number(purgeController, 0),
      colorChanges: int.tryParse(changesController.text) ?? 0,
      wastePercent: _number(wasteController, 0),
    );
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final result = estimate;
    return Scaffold(
      appBar: AppBar(
        title: const Text('3D Print Studio'),
        actions: [
          IconButton(
            tooltip: 'Adicionar peça',
            onPressed: () {
              setState(project.addObject);
            },
            icon: const Icon(Icons.add_box_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle('MESA DE IMPRESSÃO'),
          Container(
            height: 190,
            decoration: BoxDecoration(
              color: const Color(0xFF17232E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white24),
            ),
            child: CustomPaint(
              painter: _BuildPlatePainter(),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.view_in_ar, size: 48, color: Colors.lightBlueAccent),
                    SizedBox(height: 8),
                    Text('Visualização 3D será integrada nesta área'),
                    Text('MVP: gerenciamento e estimativa de consumo',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle('MATERIAL E CUSTOS'),
          DropdownButtonFormField<FilamentMaterial>(
            value: material,
            decoration: const InputDecoration(labelText: 'Tipo de filamento'),
            items: FilamentMaterial.defaults
                .map((m) => DropdownMenuItem(
                      value: m,
                      child: Text('${m.name} • ${m.densityGPerCm3} g/cm³'),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => material = value);
            },
          ),
          const SizedBox(height: 8),
          _numberField(priceController, 'Preço por kg (R$)', _refresh),
          _numberField(wasteController, 'Perda adicional (%)', _refresh),
          Row(
            children: [
              Expanded(child: _numberField(purgeController, 'Purga por troca (g)', _refresh)),
              const SizedBox(width: 10),
              Expanded(child: _numberField(changesController, 'Trocas de cor', _refresh, integer: true)),
            ],
          ),
          const SizedBox(height: 12),
          Text('Preenchimento estimado: ${infillPercent.round()}%'),
          Slider(
            value: infillPercent,
            min: 0,
            max: 100,
            divisions: 20,
            label: '${infillPercent.round()}%',
            onChanged: (value) => setState(() => infillPercent = value),
          ),
          const SizedBox(height: 16),
          _sectionTitle('OBJETOS DO PROJETO'),
          ListenableBuilder(
            listenable: project,
            builder: (context, _) => Column(
              children: [
                for (final object in project.objects)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.view_in_ar),
                      title: Text(object.name),
                      subtitle: Text(
                        '${object.widthMm.toStringAsFixed(1)} × '
                        '${object.depthMm.toStringAsFixed(1)} × '
                        '${object.heightMm.toStringAsFixed(1)} mm',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'clone') project.duplicateObject(object);
                          if (value == 'delete') project.removeObject(object.id);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'clone', child: Text('Duplicar')),
                          PopupMenuItem(value: 'delete', child: Text('Excluir')),
                        ],
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: project.addObject,
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar peça de exemplo'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: const Color(0xFF18364A),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('ESTIMATIVA DO PROJETO'),
                  _metric('Material base', '${result.modelMassGrams.toStringAsFixed(2)} g'),
                  _metric('Purga', '${result.purgeMassGrams.toStringAsFixed(2)} g'),
                  _metric('Peso total', '${result.totalMassGrams.toStringAsFixed(2)} g'),
                  _metric('Peso total', '${result.totalMassKg.toStringAsFixed(4)} kg'),
                  const Divider(),
                  const Text('CUSTO ESTIMADO'),
                  Text(
                    'R$ ${result.cost.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Estimativa preliminar por volume de caixa. '
                    'Não substitui o resultado de um fatiador.',
                    style: TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
      );

  Widget _numberField(
    TextEditingController controller,
    String label,
    VoidCallback onChanged, {
    bool integer = false,
  }) =>
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => onChanged(),
      );

  Widget _metric(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(label), Text(value, style: const TextStyle(fontWeight: FontWeight.w600))],
        ),
      );
}

class _BuildPlatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width * .72,
      height: size.height * .62,
    );
    canvas.drawRect(rect, paint);
    for (var i = 1; i < 8; i++) {
      final x = rect.left + rect.width * i / 8;
      final y = rect.top + rect.height * i / 8;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), paint);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
