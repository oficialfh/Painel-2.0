import 'package:atv1/models/produto.dart';
import 'package:atv1/models/venda.dart';
import 'package:atv1/services/sessao.dart';
import 'package:atv1/utils/formatters.dart';
import 'package:atv1/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  group('Validadores (RNF02 - entradas)', () {
    test('rejeita nome vazio', () {
      expect(Validadores.texto('  ', campo: 'o nome'), isNotNull);
    });

    test('rejeita conteúdo de script (XSS)', () {
      expect(Validadores.texto('<script>alert(1)</script>', campo: 'o nome'),
          contains('sem < > { }'));
    });

    test('rejeita texto acima do limite', () {
      expect(Validadores.texto('a' * 81, campo: 'o nome'), contains('80'));
    });

    test('aceita nome válido com acentos', () {
      expect(Validadores.texto('Ração para calopsita 1 kg', campo: 'o nome'), isNull);
    });

    test('valor deve ser maior que zero', () {
      expect(Validadores.valorPositivo(0, campo: 'O preço'), isNotNull);
      expect(Validadores.valorPositivo(-10, campo: 'O preço'), isNotNull);
      expect(Validadores.valorPositivo(2990, campo: 'O preço'), isNull);
    });

    test('senha nova: mínimo 6 caracteres e confirmação igual', () {
      expect(Validadores.senhaNova('123', '123'), isNotNull);
      expect(Validadores.senhaNova('123456', '654321'), isNotNull);
      expect(Validadores.senhaNova('123456', '123456'), isNull);
    });
  });

  group('Formatação', () {
    test('centavos -> reais', () {
      expect(Fmt.moeda(5980), 'R\$ 59,80');
    });

    test('texto digitado -> centavos', () {
      expect(Fmt.centavosDeTexto('29,90'), 2990);
      expect(Fmt.centavosDeTexto('29.90'), 2990);
      expect(Fmt.centavosDeTexto('1.234,56'), 123456);
      expect(Fmt.centavosDeTexto('abc'), isNull);
    });
  });

  group('Alertas do produto (RF06)', () {
    final hoje = DateTime(2026, 12, 5);

    test('estoque baixo quando quantidade <= mínimo', () {
      expect(racaoCalopsita(quantidade: 8, minimo: 8).estoqueBaixo, isTrue);
      expect(racaoCalopsita(quantidade: 9, minimo: 8).estoqueBaixo, isFalse);
    });

    test('vencendo quando validade em até 30 dias', () {
      expect(vermifugo(DateTime(2026, 12, 18)).vencendo(hoje), isTrue);
      expect(vermifugo(DateTime(2026, 12, 18)).diasParaVencer(hoje), 13);
      expect(vermifugo(DateTime(2027, 3, 1)).vencendo(hoje), isFalse);
    });

    test('produto sem validade nunca gera alerta de vencimento', () {
      expect(racaoCalopsita().vencendo(hoje), isFalse);
    });
  });

  group('Item de venda', () {
    test('subtotal e lucro usam os preços copiados', () {
      const item = ItemVenda(
          idProduto: 1,
          nomeProduto: 'Ração',
          quantidade: 2,
          precoUnitario: 2990,
          custoUnitario: 2000);
      expect(item.subtotal, 5980);
      expect(item.lucro, 1980);
    });
  });

  group('Sessão (RNF01)', () {
    test('operação sem sessão é negada', () {
      expect(() => Sessao().exigirAtiva(), throwsA(isA<AcessoNegadoException>()));
    });

    test('encerra após mais de 5 minutos em segundo plano', () {
      final s = Sessao()..iniciar();
      final t0 = DateTime(2026, 12, 5, 10);
      s.marcarSegundoPlano(t0);
      s.retomar(t0.add(const Duration(minutes: 6)));
      expect(s.ativa, isFalse);
    });

    test('mantém a sessão se voltar antes de 5 minutos', () {
      final s = Sessao()..iniciar();
      final t0 = DateTime(2026, 12, 5, 10);
      s.marcarSegundoPlano(t0);
      s.retomar(t0.add(const Duration(minutes: 2)));
      expect(s.ativa, isTrue);
    });
  });
}
