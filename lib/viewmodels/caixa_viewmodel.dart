import 'package:flutter/foundation.dart';

import '../data/caixa_repository.dart';
import '../models/movimento_caixa.dart';
import '../models/venda.dart';
import '../services/sessao.dart';
import '../utils/validators.dart';

/// Saldo do dia e saídas manuais de caixa (RF05).
class CaixaViewModel extends ChangeNotifier {
  final CaixaRepository repo;
  final Sessao sessao;
  final DateTime Function() agora;

  CaixaViewModel(this.repo, this.sessao, {DateTime Function()? agora})
      : agora = agora ?? DateTime.now;

  ResumoCaixa resumo = const ResumoCaixa(0, 0);
  List<MovimentoCaixa> movimentos = [];

  Future<void> carregar() async {
    resumo = await repo.resumoDoDia(agora());
    movimentos = await repo.movimentosDoDia(agora());
    notifyListeners();
  }

  /// Lança uma saída manual. Retorna mensagem de erro ou null em caso de sucesso.
  Future<String?> lancarSaida({
    required int? valor,
    required String descricao,
    required String formaPagamento,
  }) async {
    sessao.exigirAtiva();
    final eValor = Validadores.valorPositivo(valor, campo: 'O valor');
    if (eValor != null) return eValor;
    final eDesc = Validadores.texto(descricao,
        campo: 'a descrição', max: Validadores.maxDescricao);
    if (eDesc != null) return eDesc;
    if (!formasPagamento.contains(formaPagamento)) {
      return 'Escolha a forma de pagamento.';
    }
    try {
      await repo.lancarSaida(
        valor: valor!,
        descricao: descricao,
        formaPagamento: formaPagamento,
        agora: agora(),
      );
    } catch (_) {
      return 'Não foi possível salvar. Tente novamente.';
    }
    await carregar();
    return null;
  }
}
