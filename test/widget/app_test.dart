import 'package:atv1/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../helpers.dart';

void main() {
  testWidgets('primeiro acesso cria o administrador e abre o painel com os 9 módulos', (tester) async {
    await initializeDateFormatting('pt_BR');
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = await tester.runAsync(abrirBancoTeste);
    await tester.pumpWidget(PainelApp(db: db!, parametrosHash: hashTeste, agora: () => DateTime(2026, 12, 6, 10)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();

    expect(find.textContaining('Primeiro acesso'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Seu nome'), 'Anderson');
    await tester.enterText(find.widgetWithText(TextFormField, 'Usuário (login)'), 'admin');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'senha123');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirme a senha'), 'senha123');
    await tester.tap(find.text('Criar administrador e entrar'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    for (final m in [
      'Dashboard', 'Caixa', 'Financeiro', 'Estoque', 'Cadastrar produtos', 'Clientes', 'Fornecedores',
      'Contas a pagar e a receber', 'Análise da loja', 'Usuários e acessos', 'Configurações', 'Meu cadastro',
    ]) {
      expect(find.text(m), findsWidgets, reason: m);
    }
    await tester.runAsync(db.close);
  });
}
