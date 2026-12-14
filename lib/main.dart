// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'filament_calculator.dart';
import 'filament_spool.dart';
import 'model_mesh_importer.dart';
import 'mesh_viewer.dart';
import 'print_project.dart';

void main() => runApp(const PrintStudioApp());

class PrintStudioApp extends StatelessWidget {
  const PrintStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF32C5F4);
    return MaterialApp(
      title: '3D Print Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
          surface: const Color(0xFF111A2A),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1220),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF172337),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFF29384D)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: seed, width: 1.5),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF141F31),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF26364C)),
          ),
        ),
      ),
      home: const StudioHomePage(),
    );
  }
}

class StudioHomePage extends StatefulWidget {
  const StudioHomePage({super.key});

  @override
  State<StudioHomePage> createState() => _StudioHomePageState();
}

class _StudioHomePageState extends State<StudioHomePage> {
  final project = PrintProject();
  final spoolInventory = SpoolInventory();
  final priceController = TextEditingController(text: '120');
  final purgeController = TextEditingController(text: '1.5');
  final wasteController = TextEditingController(text: '3');
  final formKey = GlobalKey<FormState>();
  FilamentMaterial material = FilamentMaterial.defaults[1];
  double infillPercent = 15;
  String? importedModelName;
  String? selectedObjectId;

  @override
  void dispose() {
    project.dispose();
    spoolInventory.dispose();
    priceController.dispose();
    purgeController.dispose();
    wasteController.dispose();
    super.dispose();
  }

  double _number(TextEditingController controller, double fallback) {
    final value = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    return value != null && value.isFinite ? value : fallback;
  }

  int get colorChanges => project.colorChangeCount;

  PrintObject? get selectedMeshObject {
    for (final object in project.objects) {
      if (object.id == selectedObjectId) return object;
    }
    return null;
  }

  FilamentEstimate get estimate {
    final volume = project.totalModelVolumeCm3;
    final price = _number(priceController, 0);
    // The Medbox empirical calibration is used only for its matching PETG,
    // one-color, 0.20 mm / 2-wall / 15% profile. It scales with measured mesh
    // volume rather than the model's bounding-box volume.
    if (material.name == 'PETG' && infillPercent == 15 && colorChanges == 0) {
      return FilamentCalculator.estimateFromMedboxCalibration(
        meshVolumeCm3: volume,
        material: material,
        pricePerKg: price,
      );
    }
    // Fallback remains explicitly approximate until a slicer engine is integrated.
    final effectiveVolume = volume * (0.12 + 0.88 * infillPercent / 100);
    return FilamentCalculator.estimate(
      effectiveVolumeCm3: effectiveVolume,
      material: material,
      pricePerKg: price,
      purgePerColorChangeGrams: _number(purgeController, 0),
      colorChanges: colorChanges < 0 ? 0 : colorChanges,
      wastePercent: _number(wasteController, 0),
    );
  }

  String? _validateNumber(String? value, {bool whole = false}) {
    final parsed = whole
        ? int.tryParse((value ?? '').trim())
        : double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite) return 'Informe um número válido';
    if (parsed < 0) return 'O valor não pode ser negativo';
    return null;
  }

  void _refresh() => setState(() {});

  Future<void> _importModel() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['stl', 'obj', '3mf'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) {
      return;
    }
    final file = picked.files.single;
    if (file.bytes == null || file.bytes!.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível ler o arquivo selecionado.')),
        );
      }
      return;
    }
    try {
      final meshes = ModelMeshImporter.parseAll(file.name, file.bytes!);
      for (var index = 0; index < meshes.length; index++) {
        final mesh = meshes[index];
        final objectName = meshes.length == 1
            ? file.name
            : '${file.name} • peça ${index + 1}';
        project.addImportedObject(
          name: objectName,
          widthMm: mesh.widthMm,
          depthMm: mesh.depthMm,
          heightMm: mesh.heightMm,
          meshVolumeCm3: mesh.volumeCm3,
          meshTriangles: mesh.triangles,
          positionXmm: mesh.originXmm,
          positionYmm: mesh.originYmm,
          positionZmm: mesh.originZmm,
        );
      }
      final totalTriangles = meshes.fold<int>(0, (sum, mesh) => sum + mesh.triangleCount);
      final totalVolume = meshes.fold<double>(0, (sum, mesh) => sum + mesh.volumeCm3);
      if (mounted) {
        setState(() {
          importedModelName = file.name;
          selectedObjectId = project.objects.last.id;
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(
            '${meshes.length} peça(s) importada(s) • $totalTriangles triângulos • '
            '${totalVolume.toStringAsFixed(2)} cm³ estimados.',
          )),
        );
      }
    } on FormatException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Falha ao importar modelo: $error')));
    }
  }

  Future<void> _addSpool() async {
    final brand = TextEditingController(text: 'Genérico');
    var selectedSpoolColor = 'Preto';
    final initial = TextEditingController(text: '1000');
    final remaining = TextEditingController(text: '1000');
    final price = TextEditingController(text: '120');
    final key = GlobalKey<FormState>();
    var selectedMaterial = material.name;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cadastrar bobina'),
        content: Form(
          key: key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(controller: brand, decoration: const InputDecoration(labelText: 'Marca'), validator: _requiredText),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedMaterial,
                  decoration: const InputDecoration(labelText: 'Material'),
                  items: FilamentMaterial.defaults.map((item) => DropdownMenuItem(value: item.name, child: Text(item.name))).toList(),
                  onChanged: (value) { if (value != null) selectedMaterial = value; },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(initialValue: selectedSpoolColor, decoration: const InputDecoration(labelText: 'Cor'), items: _spoolColorNames.map((name) => DropdownMenuItem(value: name, child: Text(name))).toList(), onChanged: (value) { if (value != null) selectedSpoolColor = value; }),
                const SizedBox(height: 10),
                _spoolNumberField(initial, 'Peso inicial (g)', positive: true),
                const SizedBox(height: 10),
                _spoolNumberField(remaining, 'Peso restante (g)'),
                const SizedBox(height: 10),
                _spoolNumberField(price, 'Preço por kg (R\$)'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                final start = _parseNumber(initial.text);
                final left = _parseNumber(remaining.text);
                if (left > start) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('O peso restante não pode superar o peso inicial.')));
                  return;
                }
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Salvar bobina'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      spoolInventory.add(
        brand: brand.text,
        material: selectedMaterial,
        color: selectedSpoolColor,
        initialWeightGrams: _parseNumber(initial.text),
        remainingWeightGrams: _parseNumber(remaining.text),
        pricePerKg: _parseNumber(price.text),
      );
      setState(() {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    brand.dispose(); initial.dispose(); remaining.dispose(); price.dispose();
  }

  String? _requiredText(String? value) =>
      (value ?? '').trim().isEmpty ? 'Campo obrigatório' : null;

  double _parseNumber(String value) =>
      double.tryParse(value.trim().replaceAll(',', '.')) ?? 0;

  Widget _spoolNumberField(TextEditingController controller, String label, {bool positive = false}) =>
      TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final number = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
          if (number == null || !number.isFinite || (positive ? number <= 0 : number < 0)) {
            return positive ? 'Informe um valor maior que zero' : 'Informe um valor válido';
          }
          return null;
        },
      );

  Future<void> _consumeSpool(FilamentSpool spool) async {
    final amount = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Registrar consumo • ${spool.material}'),
        content: TextField(
          controller: amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Quantidade consumida (g)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final grams = _parseNumber(amount.text);
              if (!grams.isFinite || grams <= 0) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('Informe uma quantidade maior que zero.')));
                return;
              }
              if (grams > spool.remainingWeightGrams) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('Consumo maior que o estoque disponível.')));
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      spoolInventory.consume(spool.id, _parseNumber(amount.text));
      setState(() {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    amount.dispose();
  }

  Future<void> _replicateObject(PrintObject object) async {
    final quantity = TextEditingController(text: '3');
    final spacing = TextEditingController(text: '5');
    final key = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Criar réplicas • ${object.name}'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: quantity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantidade de cópias (1 a 100)'),
              validator: (value) {
                final parsed = int.tryParse((value ?? '').trim());
                return parsed == null || parsed < 1 || parsed > 100 ? 'Informe de 1 a 100 cópias' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: spacing,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Espaçamento entre peças (mm)'),
              validator: (value) {
                final parsed = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
                return parsed == null || !parsed.isFinite || parsed < 0 ? 'Informe um espaçamento válido' : null;
              },
            ),
            const SizedBox(height: 8),
            const Text('As cópias serão distribuídas em grade ao lado da peça original. A peça original será preservada.', style: TextStyle(color: Colors.white60, fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: const Text('Criar réplicas')),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final count = int.parse(quantity.text.trim());
      final gap = _parseNumber(spacing.text);
      final created = project.createReplicas(object.id, quantity: count, spacingMm: gap);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${created.length} réplica(s) criada(s) para ${object.name}.')));
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    quantity.dispose();
    spacing.dispose();
  }

  void _deleteSelectedObject() {
    final id = selectedObjectId;
    if (id == null) return;
    project.removeObject(id);
    setState(() => selectedObjectId = project.objects.isEmpty ? null : project.objects.first.id);
  }

  void _keepOnlySelectedObject() {
    final id = selectedObjectId;
    if (id == null) return;
    for (final object in project.objects.where((item) => item.id != id).toList()) {
      project.removeObject(object.id);
    }
    setState(() {});
  }

  void _arrangeBed() {
    final result = project.arrangeOnBed(PrinterProfile.ad5x, marginMm: 3, spacingMm: 3);
    if (!mounted) return;
    setState(() {});
    final message = result.success
        ? (result.placedCount == 0
            ? 'Adicione peças para organizar a mesa.'
            : '${result.placedCount} peça(s) organizadas na mesa da AD5X.')
        : 'Não foi possível acomodar todas as peças. Confira: ${result.unplacedNames.join(', ')}.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editObject(PrintObject object) async {
    final name = TextEditingController(text: object.name);
    final width = TextEditingController(text: object.widthMm.toStringAsFixed(1));
    final depth = TextEditingController(text: object.depthMm.toStringAsFixed(1));
    final height = TextEditingController(text: object.heightMm.toStringAsFixed(1));
    var selectedColor = object.color;
    var selectedRotation = object.rotationZDegrees;
    var keepProportions = true;
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Dimensões • ${object.name}'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 48,
                decoration: const InputDecoration(labelText: 'Nome da peça'),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Informe um nome para a peça'
                    : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: selectedColor,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cor do filamento'),
                items: const [
                  DropdownMenuItem(value: 0xFF4FC3F7, child: Text('Azul')),
                  DropdownMenuItem(value: 0xFFFF7043, child: Text('Laranja')),
                  DropdownMenuItem(value: 0xFF66BB6A, child: Text('Verde')),
                  DropdownMenuItem(value: 0xFFFFCA28, child: Text('Amarelo')),
                  DropdownMenuItem(value: 0xFFAB80F5, child: Text('Roxo')),
                  DropdownMenuItem(value: 0xFFECEFF1, child: Text('Branco')),
                  DropdownMenuItem(value: 0xFF263238, child: Text('Preto')),
                ],
                onChanged: (value) { if (value != null) selectedColor = value; },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: keepProportions,
                title: const Text('Manter proporção ao alterar largura'),
                onChanged: (value) { if (value != null) keepProportions = value; },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<double>(
                initialValue: selectedRotation,
                decoration: const InputDecoration(labelText: 'Orientação na mesa (Z)'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('0°')),
                  DropdownMenuItem(value: 90, child: Text('90°')),
                  DropdownMenuItem(value: 180, child: Text('180°')),
                  DropdownMenuItem(value: 270, child: Text('270°')),
                ],
                onChanged: (value) { if (value != null) selectedRotation = value; },
              ),
              const SizedBox(height: 10),
              _dimensionField(width, 'Largura X (mm)'),
              const SizedBox(height: 10),
              _dimensionField(depth, 'Profundidade Y (mm)'),
              const SizedBox(height: 10),
              _dimensionField(height, 'Altura Z (mm)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(dialogContext, true);
            },
            child: const Text('Salvar dimensões'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      project.renameObject(object.id, name.text);
      project.updateObjectColor(object.id, selectedColor);
      project.setObjectRotation(object.id, selectedRotation);
      final newWidth = double.parse(width.text.replaceAll(',', '.'));
      if (keepProportions) {
        project.scaleObjectUniformly(object.id, newWidth / object.widthMm);
      } else {
        project.updateDimensions(
          object.id,
          widthMm: newWidth,
          depthMm: double.parse(depth.text.replaceAll(',', '.')),
          heightMm: double.parse(height.text.replaceAll(',', '.')),
        );
      }
      setState(() {});
    }
    // Keep controllers alive until the dialog route finishes its exit animation.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    width.dispose();
    depth.dispose();
    height.dispose();
  }

  Widget _dimensionField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final number = double.tryParse((value ?? '').replaceAll(',', '.'));
          if (number == null || !number.isFinite || number <= 0) {
            return 'Informe um valor maior que zero';
          }
          return null;
        },
      );

  @override
  Widget build(BuildContext context) {
    final result = estimate;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Row(
          children: [
            _BrandMark(size: 36),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('3D PRINT STUDIO', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                  Text('WORKSPACE • FDM / FFF', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 8, color: Colors.white54, letterSpacing: 1.0)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Adicionar objeto',
            onPressed: _importModel,
            icon: const Icon(Icons.file_open_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _heroPanel(),
            if (importedModelName != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Modelo importado: $importedModelName', style: const TextStyle(color: Color(0xFF9FE4C2), fontSize: 12))),
            const SizedBox(height: 22),
            _sectionHeading('MATERIAL E CUSTOS', 'Defina o filamento e os parâmetros'),
            const SizedBox(height: 12),
            _materialCard(),
            const SizedBox(height: 22),
            _sectionHeading('ESTOQUE DE FILAMENTOS', '${spoolInventory.spools.length} bobina(s) cadastrada(s)'),
            const SizedBox(height: 12),
            _spoolInventoryCard(),
            const SizedBox(height: 22),
            _sectionHeading('IMPRESSORA', 'Verificação do volume útil da máquina'),
            const SizedBox(height: 12),
            _printerCompatibilityCard(),
            const SizedBox(height: 22),
            _sectionHeading('MESA DE IMPRESSÃO', '${project.objects.length} objeto(s) no projeto'),
            const SizedBox(height: 12),
            _objectsPanel(),
            const SizedBox(height: 22),
            _sectionHeading('RESUMO DO PROJETO', 'Estimativa atualizada automaticamente'),
            const SizedBox(height: 12),
            _estimatePanel(result),
            const SizedBox(height: 14),
            const Text(
              'Atenção: estimativa baseada no volume da malha e nos parâmetros informados. '
              'O consumo real varia com paredes, suportes, purga, perfil e fatiamento. Use o slicer para o valor final.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.5),
            ),
          ],
        ),
      ),

    );
  }

  Widget _heroPanel() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF123B58), Color(0xFF20264A), Color(0xFF172237)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFF35617D)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 340;
            final copy = const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SEU PRÓXIMO PROJETO', style: TextStyle(color: Color(0xFF8FE2FF), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
                SizedBox(height: 9),
                Text('Crie. Ajuste.\\nImprima.', style: TextStyle(fontSize: 26, height: 1.08, fontWeight: FontWeight.w800)),
                SizedBox(height: 9),
                Text('Organize peças e acompanhe custos em um só lugar.', style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
              ],
            );
            if (compact) return copy;
            return Row(
              children: [
                Expanded(child: copy),
                const SizedBox(width: 12),
                const _BrandMark(size: 76),
              ],
            );
          },
        ),
      );

  Widget _sectionHeading(String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        ],
      );

  Widget _materialCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<FilamentMaterial>(
                initialValue: material,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Material do filamento', prefixIcon: Icon(Icons.recycling_rounded)),
                items: FilamentMaterial.defaults.map((m) => DropdownMenuItem(
                  value: m,
                  child: Text('${m.name}  •  ${m.densityGPerCm3.toStringAsFixed(2)} g/cm³'),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => material = value);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _input(priceController, 'Preço por kg', 'R\$', Icons.payments_outlined)),
                  const SizedBox(width: 10),
                  Expanded(child: _input(wasteController, 'Perda extra', '%', Icons.trending_up_rounded)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _input(purgeController, 'Purga / troca', 'g', Icons.color_lens_outlined)),
                  const SizedBox(width: 10),
                  Expanded(child: _colorChangeSummary()),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(child: Text('Preenchimento estimado', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                  const SizedBox(width: 8),
                  Text('${infillPercent.round()}%', style: const TextStyle(color: Color(0xFF69D8FF), fontWeight: FontWeight.bold)),
                ],
              ),
              Slider(
                value: infillPercent,
                min: 0,
                max: 100,
                divisions: 20,
                label: '${infillPercent.round()}%',
                onChanged: (value) => setState(() => infillPercent = value),
              ),
            ],
          ),
        ),
      );

  Widget _colorChangeSummary() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        decoration: BoxDecoration(color: const Color(0xFF172337), borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF29384D))),
        child: Row(children: [
          const Icon(Icons.palette_outlined, size: 19, color: Color(0xFF79DFFF)),
          const SizedBox(width: 8),
          Expanded(child: Text('$colorChanges troca(s) automática(s)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _input(TextEditingController controller, String label, String suffix, IconData icon, {bool whole = false}) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: !whole),
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          prefixIcon: Icon(icon, size: 19),
        ),
        validator: (value) => _validateNumber(value, whole: whole),
        onChanged: (_) => _refresh(),
      );

  Widget _spoolInventoryCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined, color: Color(0xFF79DFFF)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(FilamentCalculator.formatMass(spoolInventory.totalRemainingGrams), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        const Text('FILAMENTO DISPONÍVEL', style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1)),
                      ],
                    ),
                  ),
                  Text('R\$ ${spoolInventory.totalRemainingValue.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF7BE2B2), fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 12),
              if (spoolInventory.spools.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('Nenhuma bobina cadastrada. Registre suas bobinas para acompanhar o estoque.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                ),
              for (final spool in spoolInventory.spools)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('${spool.brand} • ${spool.material} • ${spool.color}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                          PopupMenuButton<String>(
                            tooltip: 'Ações da bobina',
                            onSelected: (value) {
                              if (value == 'consume') _consumeSpool(spool);
                              if (value == 'delete') setState(() => spoolInventory.remove(spool.id));
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'consume', child: Text('Registrar consumo')),
                              PopupMenuItem(value: 'delete', child: Text('Excluir bobina')),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: LinearProgressIndicator(value: (spool.remainingPercent / 100).clamp(0.0, 1.0).toDouble(), minHeight: 7, borderRadius: BorderRadius.circular(8))),
                          const SizedBox(width: 10),
                          Text('${spool.remainingPercent.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 11, color: Colors.white70)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('${FilamentCalculator.formatMass(spool.remainingWeightGrams)} de ${FilamentCalculator.formatMass(spool.initialWeightGrams)} • R\$ ${spool.pricePerKg.toStringAsFixed(2)}/kg', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _addSpool,
                  icon: const Icon(Icons.add),
                  label: const Text('Cadastrar bobina'),
                ),
              ),
              const Text('O estoque é mantido nesta sessão; sincronização e persistência serão implementadas posteriormente.', style: TextStyle(color: Colors.white38, fontSize: 10, height: 1.4)),
            ],
          ),
        ),
      );

  Widget _printerCompatibilityCard() {
    final profile = PrinterProfile.ad5x;
    final outside = project.objectsOutsideBuildVolume(profile);
    final outsideBed = project.objectsOutsideBed(profile);
    final overlaps = project.overlappingObjects();
    final fitsAll = outside.isEmpty && outsideBed.isEmpty && overlaps.isEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.print_rounded, color: Color(0xFF79DFFF), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(profile.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${profile.widthMm.toInt()} × ${profile.depthMm.toInt()} × ${profile.heightMm.toInt()} mm', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                    ],
                  ),
                ),
                Icon(fitsAll ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: fitsAll ? const Color(0xFF7BE2B2) : const Color(0xFFFFB74D)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              fitsAll
                  ? (project.objects.isEmpty ? 'Adicione peças para verificar a compatibilidade.' : 'Todas as peças cabem no volume nominal da AD5X.')
                  : '${outside.length} peça(s) excedem uma ou mais dimensões; ${outsideBed.length} estão fora dos limites da mesa; ${overlaps.length} sobreposição(ões).',
              style: TextStyle(color: fitsAll ? Colors.white70 : const Color(0xFFFFC46B), fontSize: 12, fontWeight: FontWeight.w600),
            ),
            for (final object in outside)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '• ${object.name}: ${object.widthMm.toStringAsFixed(1)} × ${object.depthMm.toStringAsFixed(1)} × ${object.heightMm.toStringAsFixed(1)} mm',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'A verificação considera dimensões e posição retangular das peças. Brim, suportes e geometrias reais ainda dependem do fatiador.',
              style: TextStyle(color: Colors.white38, fontSize: 10, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bedPreview() => LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth;
          final scale = side / PrinterProfile.ad5x.widthMm;
          return AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF10182B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF354965)),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BedGridPainter(),
                    ),
                  ),
                  for (final object in project.objects)
                    Positioned(
                      left: object.positionXmm * scale,
                      top: object.positionYmm * scale,
                      width: (object.footprintWidthMm * scale).clamp(18.0, side),
                      height: (object.footprintDepthMm * scale).clamp(18.0, side),
                      child: GestureDetector(
                        onTap: () => setState(() => selectedObjectId = object.id),
                        onPanUpdate: (details) {
                          project.setObjectPosition(
                            object.id,
                            xMm: object.positionXmm + details.delta.dx / scale,
                            yMm: object.positionYmm + details.delta.dy / scale,
                          );
                          setState(() {});
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Color(object.color).withValues(alpha: 0.75),
                            border: Border.all(
                              color: object.id == selectedObjectId ? Colors.white : Color(object.color),
                              width: object.id == selectedObjectId ? 2 : 1,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(Icons.view_in_ar_rounded, size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    bottom: 6,
                    child: Text(
                      'MESA AD5X • 220 × 220 mm • arraste para posicionar',
                      style: TextStyle(color: Colors.white70, fontSize: 9),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  Widget _objectsPanel() => Card(
        child: ListenableBuilder(
          listenable: project,
          builder: (context, _) {
            if (project.objects.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                child: Column(
                  children: [
                    const Icon(Icons.view_in_ar_rounded, size: 42, color: Color(0xFF6C829E)),
                    const SizedBox(height: 10),
                    const Text('Sua mesa está vazia', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 5),
                    const Text('Importe um modelo STL, OBJ ou 3MF para começar.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _importModel,
                      icon: const Icon(Icons.file_open_rounded),
                      label: const Text('Importar modelo STL / OBJ'),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                if (selectedMeshObject != null && selectedMeshObject!.meshTriangles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                    child: MeshViewer(
                      triangles: selectedMeshObject!.meshTriangles,
                      color: Color(selectedMeshObject!.color),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: _bedPreview(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _arrangeBed,
                      icon: const Icon(Icons.auto_awesome_mosaic_rounded),
                      label: const Text('Organizar todas as peças na mesa'),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Distribui as peças sem sobreposição, com margem de 3 mm e espaçamento de 3 mm. Pode girar peças em 90°.', style: TextStyle(color: Colors.white54, fontSize: 10)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: selectedObjectId == null ? null : _deleteSelectedObject,
                        child: const Text('Excluir peça selecionada'),
                      ),
                      FilledButton.tonal(
                        onPressed: selectedObjectId == null ? null : _keepOnlySelectedObject,
                        child: const Text('Manter só a selecionada'),
                      ),
                      OutlinedButton(
                        onPressed: selectedObjectId == null ? null : () {
                          final object = project.objects.firstWhere((item) => item.id == selectedObjectId);
                          project.setObjectRotation(object.id, object.rotationZDegrees + 180);
                          setState(() {});
                        },
                        child: const Text('Inverter peça 180°'),
                      ),
                      OutlinedButton(
                        onPressed: () { project.rotateAllObjects(); setState(() {}); },
                        child: const Text('Inverter todas 180°'),
                      ),
                      OutlinedButton(
                        onPressed: () { project.restoreAllOrientations(); setState(() {}); },
                        child: const Text('Restaurar orientação'),
                      ),
                    ],
                  ),
                ),
                for (final object in project.objects)
                  ListTile(
                    selected: object.id == selectedObjectId,
                    selectedTileColor: const Color(0xFF243A58),
                    onTap: () => setState(() => selectedObjectId = object.id),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: Color(object.color).withValues(alpha: 0.22), borderRadius: BorderRadius.circular(13), border: Border.all(color: Color(object.color))),
                      child: Icon(Icons.view_in_ar_rounded, color: Color(object.color)),
                    ),
                    title: Text(object.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(
                      '${object.widthMm.toStringAsFixed(1)} × ${object.depthMm.toStringAsFixed(1)} × ${object.heightMm.toStringAsFixed(1)} mm  •  Mesa X ${object.positionXmm.toStringAsFixed(1)} / Y ${object.positionYmm.toStringAsFixed(1)} mm${object.rotationZDegrees % 180 == 0 ? '' : ' • Girada 90°'}  •  ${FilamentCalculator.formatMass(object.boundingBoxVolumeCm3 * (0.12 + 0.88 * infillPercent / 100) * material.densityGPerCm3, decimals: 1)}${PrinterProfile.ad5x.fits(object) ? '' : '  •  EXCEDE AD5X'}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Ações da peça',
                      onSelected: (value) {
                        if (value == 'edit') _editObject(object);
                        if (value == 'rotate') setState(() => project.rotateObject(object.id));
                        if (value == 'clone') setState(() => project.duplicateObject(object));
                        if (value == 'replicas') _replicateObject(object);
                        if (value == 'delete') {
                          setState(() {
                            project.removeObject(object.id);
                            if (selectedObjectId == object.id) {
                              selectedObjectId = project.objects.isEmpty ? null : project.objects.first.id;
                            }
                          });
                        }
                        if (value == 'up') {
                          setState(() => project.moveObject(object.id, offset: -1));
                        }
                        if (value == 'down') {
                          setState(() => project.moveObject(object.id, offset: 1));
                        }
                      },
                      itemBuilder: (_) {
                        final index = project.objects.indexWhere((item) => item.id == object.id);
                        return [
                          PopupMenuItem(value: 'up', enabled: index > 0, child: const Text('Mover para cima')),
                          PopupMenuItem(value: 'down', enabled: index >= 0 && index < project.objects.length - 1, child: const Text('Mover para baixo')),
                          const PopupMenuDivider(),
                          const PopupMenuItem(value: 'rotate', child: Text('Girar 90° na mesa')),
                          const PopupMenuItem(value: 'edit', child: Text('Editar dimensões')),
                          const PopupMenuItem(value: 'clone', child: Text('Duplicar 1 cópia')),
                          const PopupMenuItem(value: 'replicas', child: Text('Criar várias réplicas...')),
                          const PopupMenuItem(value: 'delete', child: Text('Excluir')),
                        ];
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      );

  Widget _estimatePanel(FilamentEstimate result) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _statTile('MATERIAL BASE', FilamentCalculator.formatMass(result.modelMassGrams), Icons.layers_outlined)),
                  const SizedBox(width: 10),
                  Expanded(child: _statTile('PURGA', FilamentCalculator.formatMass(result.purgeMassGrams), Icons.color_lens_outlined)),
                ],
              ),
              const SizedBox(height: 10),
              _statTile(
                'COMPRIMENTO ESTIMADO DE FILAMENTO (1,75 mm)',
                '${result.filamentLengthMeters.toStringAsFixed(2)} m',
                Icons.straighten_rounded,
              ),
              if (result.estimatedPrintHours > 0) ...[
                const SizedBox(height: 10),
                _statTile(
                  'TEMPO DE IMPRESSÃO ESTIMADO (CALIBRAÇÃO MEDBOX)',
                  _formatPrintDuration(result.estimatedPrintHours),
                  Icons.schedule_rounded,
                ),
              ],
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF102E40),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('PESO TOTAL ESTIMADO', style: TextStyle(color: Color(0xFF8FE2FF), fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 5),
                    Text(FilamentCalculator.formatMass(result.totalMassGrams), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                    Text('${result.totalMassGrams.toStringAsFixed(3)} g  •  ${result.totalMassKg.toStringAsFixed(5)} kg', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: Text('CUSTO APROXIMADO', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1, fontSize: 11))),
                  Text('R\$ ${result.cost.toStringAsFixed(2)}', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: Color(0xFF7BE2B2))),
                ],
              ),
            ],
          ),
        ),
      );

  String _formatPrintDuration(double hours) {
    final minutes = (hours * 60).round();
    final wholeHours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return wholeHours > 0 ? '${wholeHours}h ${remainingMinutes}min' : '${remainingMinutes}min';
  }

  Widget _statTile(String label, String value, IconData icon) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A293D), borderRadius: BorderRadius.circular(15)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: const Color(0xFF76DFFF), size: 19),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 0.8)),
            const SizedBox(height: 3),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
      );
}

const _spoolColorNames = <String>['Preto', 'Branco', 'Cinza', 'Vermelho', 'Laranja', 'Amarelo', 'Verde', 'Azul', 'Roxo', 'Rosa'];

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.27),
          gradient: const LinearGradient(
            colors: [Color(0xFF38D3F5), Color(0xFF4C7CF3)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: const [BoxShadow(color: Color(0x4438BDF8), blurRadius: 18, offset: Offset(0, 7))],
        ),
        child: Icon(Icons.view_in_ar_rounded, size: size * 0.57, color: const Color(0xFF071522)),
      );
}

class _BedGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0xFF263751);
    final minor = Paint()..color = const Color(0xFF354762)..strokeWidth = 0.45;
    final major = Paint()..color = const Color(0xFF526783)..strokeWidth = 0.9;
    canvas.drawRect(Offset.zero & size, fill);
    final step = size.width / 22;
    for (var i = 0; i <= 22; i++) {
      final p = i % 5 == 0 ? major : minor;
      final offset = i * step;
      canvas.drawLine(Offset(offset, 0), Offset(offset, size.height), p);
      canvas.drawLine(Offset(0, offset), Offset(size.width, offset), p);
    }
    final axis = Paint()..color = const Color(0xFF8FA8C5)..strokeWidth = 1.2;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), axis);
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), axis);
  }

  @override
  bool shouldRepaint(covariant _BedGridPainter oldDelegate) => false;
}

