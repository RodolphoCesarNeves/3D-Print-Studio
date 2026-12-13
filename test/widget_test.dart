// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/main.dart';

void main() {
  testWidgets('shows the studio workspace and model import action', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());

    expect(find.text('3D PRINT STUDIO'), findsOneWidget);
    expect(find.text('MATERIAL E CUSTOS'), findsOneWidget);
    expect(find.text('MESA DE IMPRESSÃO'), findsOneWidget);
    expect(find.byTooltip('Adicionar objeto'), findsOneWidget);
    expect(find.text('Nova peça'), findsNothing);
    await tester.ensureVisible(find.text('Sua mesa está vazia'));
    await tester.pumpAndSettle();
    expect(find.text('Importar modelo STL / OBJ / 3MF'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registers a filament spool using a color dropdown', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PrintStudioApp());
    await tester.ensureVisible(find.text('Cadastrar bobina'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cadastrar bobina'));
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Minha marca');
    await tester.tap(find.text('Preto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Azul').last);
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '1000');
    await tester.enterText(fields.at(2), '750');
    await tester.enterText(fields.at(3), '120');
    await tester.tap(find.text('Salvar bobina'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Minha marca'), findsOneWidget);
    expect(find.textContaining('Azul'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
