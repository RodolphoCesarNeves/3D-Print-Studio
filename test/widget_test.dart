// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/main.dart';

void main() {
  testWidgets('shows the studio identity, material form and empty project state', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());

    expect(find.text('3D PRINT STUDIO'), findsOneWidget);
    expect(find.text('MATERIAL E CUSTOS'), findsOneWidget);
    await tester.ensureVisible(find.text('Sua mesa está vazia'));
    await tester.pumpAndSettle();
    expect(find.text('Sua mesa está vazia'), findsOneWidget);
    expect(find.byIcon(Icons.view_in_ar_rounded), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('registers a filament spool and displays its remaining stock', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.ensureVisible(find.text('Cadastrar bobina'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cadastrar bobina'));
    await tester.pumpAndSettle();

    final dialogFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(dialogFields.at(0), 'Minha marca');
    await tester.enterText(dialogFields.at(1), 'Preto');
    await tester.enterText(dialogFields.at(2), '1000');
    await tester.enterText(dialogFields.at(3), '750');
    await tester.enterText(dialogFields.at(4), '120');
    await tester.tap(find.text('Salvar bobina'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Minha marca'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.textContaining('750.00 g'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adds a sample object from the empty state', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.ensureVisible(find.text('Adicionar primeira peça'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar primeira peça'));
    await tester.pumpAndSettle();

    expect(find.text('Peça 1'), findsOneWidget);
    expect(find.text('1 objeto(s) no projeto'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('renames a piece from its actions menu', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Ações da peça'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ações da peça'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar dimensões'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Suporte PETG');
    await tester.tap(find.text('Salvar dimensões'));
    await tester.pumpAndSettle();

    expect(find.text('Suporte PETG'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('warns when a piece exceeds the AD5X build volume', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();
    final actions = find.byTooltip('Ações da peça');
    await tester.ensureVisible(actions);
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar dimensões'));
    await tester.pumpAndSettle();

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)).at(1), '221');
    await tester.tap(find.text('Salvar dimensões'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.textContaining('EXCEDE AD5X'));
    expect(find.textContaining('excedem uma ou mais dimensões'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves a piece up from the actions menu', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();

    final actionButtons = find.byTooltip('Ações da peça');
    await tester.scrollUntilVisible(actionButtons.last, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(actionButtons.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mover para cima'));
    await tester.pumpAndSettle();

    final pieceTiles = tester.widgetList<ListTile>(find.byType(ListTile)).where(
      (tile) => tile.title is Text && ((tile.title as Text).data ?? '').startsWith('Peça '),
    ).toList();
    expect((pieceTiles.first.title as Text).data, 'Peça 2');
    expect((pieceTiles.last.title as Text).data, 'Peça 1');
    expect(tester.takeException(), isNull);
  });
  testWidgets('creates replicas from a selected piece action menu', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();

    final actions = find.byTooltip('Ações da peça').first;
    await tester.ensureVisible(actions);
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Criar várias réplicas...'));
    await tester.pumpAndSettle();

    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), '3');
    await tester.enterText(fields.at(1), '4');
    await tester.tap(find.text('Criar réplicas'));
    await tester.pumpAndSettle();

    expect(find.text('4 objeto(s) no projeto'), findsOneWidget);
    expect(find.text('Peça 1 (réplica 1)'), findsOneWidget);
    expect(find.text('Peça 1 (réplica 2)'), findsOneWidget);
    expect(find.text('Peça 1 (réplica 3)'), findsOneWidget);
    expect(find.textContaining('3 réplica(s) criada(s)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rotates a piece from its actions menu', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();
    final actions = find.byTooltip('Ações da peça').first;
    await tester.ensureVisible(actions);
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Girar 90° na mesa'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Girada 90°'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('organizes all pieces with the print bed action', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nova peça'));
    await tester.pumpAndSettle();

    final organizeButton = find.text('Organizar todas as peças na mesa');
    await tester.ensureVisible(organizeButton);
    await tester.pumpAndSettle();
    await tester.tap(organizeButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('2 peça(s) organizadas'), findsOneWidget);
    expect(find.textContaining('Mesa X 3.0 / Y 3.0 mm'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

}
