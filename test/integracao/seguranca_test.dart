import 'package:atv1/data/caixa_repository.dart';
import 'package:atv1/data/produto_repository.dart';
import 'package:atv1/services/auth_service.dart';
import 'package:atv1/services/sessao.dart';
import 'package:atv1/viewmodels/caixa_viewmodel.dart';
import 'package:atv1/viewmodels/estoque_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers.dart';

/// Parâmetros reduzidos apenas para acelerar os testes.
const hashTeste = ParametrosHash(memoriaKb: 256, iteracoes: 1);

void main() {
  late Database db;

  setUp(() async => db = await abrirBancoTeste());
  tearDown(() => db.close());

  group('Autenticação (RF01 / RNF01 / OWASP A07)', () {
    test('senha não é armazenada em texto limpo', () async {
      final auth = AuthService(db, parametros: hashTeste);
      await auth.definirSenha('aviario123');
      final linha = (await db.query('usuario')).single;
      final tudo = linha.values.join('|');
      expect(tudo.contains('aviario123'), isFalse);
      expect((linha['senha_hash'] as String).length, greaterThan(20));
    });

    test('mesma senha gera hashes diferentes (salt aleatório)', () async {
      final a = AuthService(db, parametros: hashTeste);
      await a.definirSenha('aviario123');
      final h1 = (await db.query('usuario')).single['senha_hash'];
      await a.definirSenha('aviario123');
      final h2 = (await db.query('usuario')).single['senha_hash'];
      expect(h1, isNot(equals(h2)));
    });

    test('login válido e inválido', () async {
      final auth = AuthService(db, parametros: hashTeste);
      await auth.definirSenha('aviario123');
      expect(await auth.entrar('aviario123'), ResultadoLogin.sucesso);
      expect(await auth.entrar('errada'), ResultadoLogin.senhaIncorreta);
    });

    test('5 erros bloqueiam por 5 minutos, mesmo reiniciando o app', () async {
      var relogio = DateTime(2026, 12, 5, 10);
      AuthService novo() => AuthService(db, parametros: hashTeste, agora: () => relogio);

      await novo().definirSenha('aviario123');
      for (var i = 0; i < 4; i++) {
        expect(await novo().entrar('x'), ResultadoLogin.senhaIncorreta);
      }
      expect(await novo().entrar('x'), ResultadoLogin.bloqueado);
      // "Reinicia" o app: nova instância continua bloqueada, até com a senha certa.
      expect(await novo().entrar('aviario123'), ResultadoLogin.bloqueado);

      relogio = relogio.add(const Duration(minutes: 6));
      expect(await novo().entrar('aviario123'), ResultadoLogin.sucesso);
    });

    test('troca de senha exige a senha atual', () async {
      final auth = AuthService(db, parametros: hashTeste);
      await auth.definirSenha('aviario123');
      expect(await auth.trocarSenha('errada', 'novaSenha1'), isFalse);
      expect(await auth.trocarSenha('aviario123', 'novaSenha1'), isTrue);
      expect(await auth.entrar('novaSenha1'), ResultadoLogin.sucesso);
    });
  });

  group('Injeção e integridade (OWASP A03 / RNF02)', () {
    test('texto de SQL injection é tratado como literal', () async {
      final repo = ProdutoRepository(db);
      await repo.inserir(racaoCalopsita());
      await repo.inserir(alpiste().copyWith(nome: "Ração'; DROP TABLE produto;--"));

      final busca = await repo.listarAtivos(filtro: "' OR '1'='1");
      expect(busca, isEmpty);
      final todos = await repo.listarAtivos();
      expect(todos.length, 2); // tabela intacta
    });

    test('ViewModel rejeita nome com marcação (XSS) e não grava', () async {
      final vm = EstoqueViewModel(ProdutoRepository(db), Sessao()..iniciar());
      final erros =
          await vm.salvar(racaoCalopsita().copyWith(nome: '<script>alert(1)</script>'));
      expect(erros.containsKey('nome'), isTrue);
      expect(await db.query('produto'), isEmpty);
    });

    test('banco recusa preço negativo e estoque abaixo de zero (CHECK)', () async {
      await expectLater(
        db.insert('produto', racaoCalopsita().copyWith(precoVenda: -1).toMap()),
        throwsA(isA<DatabaseException>()),
      );
      final p = await ProdutoRepository(db).inserir(racaoCalopsita());
      await expectLater(
        db.update('produto', {'quantidade_estoque': -5},
            where: 'id_produto = ?', whereArgs: [p.id]),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('nome duplicado entre produtos ativos é recusado com mensagem clara', () async {
      final vm = EstoqueViewModel(ProdutoRepository(db), Sessao()..iniciar());
      expect(await vm.salvar(racaoCalopsita()), isEmpty);
      final erros = await vm.salvar(racaoCalopsita());
      expect(erros['nome'], contains('Já existe'));
    });

    test('cadastro sem sessão é negado (OWASP A01)', () async {
      final vm = EstoqueViewModel(ProdutoRepository(db), Sessao());
      await expectLater(vm.salvar(racaoCalopsita()), throwsA(isA<AcessoNegadoException>()));
    });
  });

  group('Caixa (RF05)', () {
    test('saída manual exige valor e descrição válidos e atualiza o saldo', () async {
      final agora = DateTime(2026, 12, 5, 10);
      final vm = CaixaViewModel(CaixaRepository(db), Sessao()..iniciar(),
          agora: () => agora);
      expect(await vm.lancarSaida(valor: 0, descricao: 'x', formaPagamento: 'dinheiro'),
          isNotNull);
      expect(await vm.lancarSaida(valor: 2000, descricao: '', formaPagamento: 'dinheiro'),
          isNotNull);
      expect(
          await vm.lancarSaida(
              valor: 2000, descricao: 'Compra fornecedor', formaPagamento: 'dinheiro'),
          isNull);
      expect(vm.resumo.saidas, 2000);
      expect(vm.resumo.saldo, -2000);
    });
  });
}
