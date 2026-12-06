import 'package:atv1/views/tema.dart';
import 'package:atv1/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verificações do RNF04: alertas por texto (não só cor), áreas de toque
/// mínimas e contraste dos componentes.
void main() {
  Widget envolver(Widget w) => MaterialApp(
        theme: temaApp(),
        home: Scaffold(body: Center(child: w)),
      );

  testWidgets('selos de alerta exibem texto além da cor', (tester) async {
    await tester.pumpWidget(envolver(const Column(children: [
      SeloStatus(TipoAlerta.estoque),
      SeloStatus(TipoAlerta.validade),
      SeloStatus(TipoAlerta.vencido),
    ])));
    expect(find.text('Baixo'), findsOneWidget);
    expect(find.text('Vencendo'), findsOneWidget);
    expect(find.text('Vencido'), findsOneWidget);
    expect(find.byType(Icon), findsNWidgets(3));
  });

  testWidgets('mensagem de erro orienta a correção', (tester) async {
    await tester.pumpWidget(envolver(const MensagemErro(
        'Estoque insuficiente: restam 2 unidades. Diminua a quantidade.')));
    expect(find.textContaining('Diminua a quantidade'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('botões atendem área de toque e contraste mínimos', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(envolver(Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        color: Cores.verde,
        padding: const EdgeInsets.all(8),
        child: BotaoCabecalho(icone: Icons.logout, rotulo: 'Sair', onPressed: () {}),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: 300,
        child: FilledButton(onPressed: () {}, child: const Text('Nova venda')),
      ),
    ])));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
