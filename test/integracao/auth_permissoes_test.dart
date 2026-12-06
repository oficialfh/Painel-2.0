import 'package:atv1/models/enums.dart';
import 'package:atv1/models/modelos.dart';
import 'package:atv1/services/auth_service.dart';
import 'package:atv1/services/sessao.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  test('primeiro usuário é sempre master e entra com a senha', () async {
    final loja = await lojaTeste();
    expect(loja.sessao.ativa, isTrue);
    expect(loja.sessao.master, isTrue);
    expect(loja.sessao.pode('financeiro', editar), isTrue);
  });

  test('login errado 5 vezes bloqueia o usuário', () async {
    final loja = await lojaTeste();
    final s = Sessao();
    for (var i = 0; i < 4; i++) {
      expect(await loja.auth.entrar('admin', 'errada', s), ResultadoLogin.senhaIncorreta);
    }
    expect(await loja.auth.entrar('admin', 'errada', s), ResultadoLogin.bloqueado);
    expect(await loja.auth.entrar('admin', 'senha123', s), ResultadoLogin.bloqueado);
  });

  test('login duplicado é recusado', () async {
    final loja = await lojaTeste();
    expect(() => loja.auth.criarUsuario(nome: 'Outro', login: 'ADMIN', senha: '123456'),
        throwsA(isA<LoginDuplicadoException>()));
  });

  test('vendedor vende, mas só visualiza os outros módulos', () async {
    final loja = await lojaTeste();
    await loja.auth.criarUsuario(nome: 'Kleber', login: 'kleber', senha: '123456');
    final s = Sessao();
    expect(await loja.auth.entrar('kleber', '123456', s), ResultadoLogin.sucesso);
    expect(s.master, isFalse);
    expect(s.pode('caixa', editar), isTrue);
    expect(s.pode('estoque', visualizar), isTrue);
    expect(s.pode('estoque', editar), isFalse);
    expect(() => s.exigir('financeiro'), throwsA(isA<AcessoNegadoException>()));
    expect(() => s.exigirMaster(), throwsA(isA<AcessoNegadoException>()));
  });

  test('perfil personalizado respeita as permissões gravadas', () async {
    final loja = await lojaTeste();
    final id = await loja.auth.criarUsuario(
        nome: 'Estoquista', login: 'est', senha: '123456', perfil: 'personalizado',
        permissoes: {'estoque': editar, 'produtos': editar, 'caixa': semAcesso});
    final s = Sessao();
    await loja.auth.entrar('est', '123456', s);
    expect(s.pode('estoque', editar), isTrue);
    expect(s.pode('caixa'), isFalse);
    expect(s.pode('financeiro'), isFalse);
    // Master desativa o usuário.
    await loja.auth.atualizarAcesso(loja.sessao, id, perfil: 'personalizado', permissoes: {}, ativo: false);
    expect(await loja.auth.entrar('est', '123456', Sessao()), ResultadoLogin.inativo);
  });

  test('sessão expira após 5 minutos em segundo plano', () {
    final s = Sessao()..iniciar(const Usuario(id: 1, nome: 'A', login: 'a', perfil: 'master'));
    s.marcarSegundoPlano(DateTime(2026, 1, 1, 10));
    s.retomar(DateTime(2026, 1, 1, 10, 3));
    expect(s.ativa, isTrue);
    s.marcarSegundoPlano(DateTime(2026, 1, 1, 10));
    s.retomar(DateTime(2026, 1, 1, 10, 6));
    expect(s.ativa, isFalse);
  });

  test('troca da própria senha exige a senha atual', () async {
    final loja = await lojaTeste();
    expect(await loja.auth.trocarMinhaSenha(loja.sessao, 'errada', 'nova1234'), isFalse);
    expect(await loja.auth.trocarMinhaSenha(loja.sessao, 'senha123', 'nova1234'), isTrue);
    expect(await loja.auth.entrar('admin', 'nova1234', Sessao()), ResultadoLogin.sucesso);
  });
}
