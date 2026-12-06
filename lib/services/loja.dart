import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../data/operacoes.dart';
import '../data/relatorios.dart';
import '../data/repositorios.dart';
import 'auth_service.dart';
import 'sessao.dart';

/// Ponto único de acesso às regras de negócio do Painel 2.0.
/// As telas chamam os repositórios daqui e chamam [avisarMudanca] após
/// gravar, para que painéis e listas se recalculem automaticamente.
class Loja extends ChangeNotifier {
  final Database db;
  final Sessao sessao;
  final DateTime Function() agora;

  late final AuthService auth;
  late final ConfigRepository config;
  late final ProdutoRepository produtos;
  late final ClienteRepository clientes;
  late final FornecedorRepository fornecedores;
  late final VendaService vendas;
  late final CaixaRepository caixa;
  late final ContaRepository contas;
  late final RelatorioRepository relatorios;

  int _versao = 0;
  int get versao => _versao;

  Loja(this.db, this.sessao, {ParametrosHash parametrosHash = const ParametrosHash(), DateTime Function()? agora})
      : agora = agora ?? DateTime.now {
    auth = AuthService(db, parametros: parametrosHash, agora: this.agora);
    config = ConfigRepository(db, sessao, this.agora);
    produtos = ProdutoRepository(db, sessao, this.agora);
    clientes = ClienteRepository(db, sessao, this.agora);
    fornecedores = FornecedorRepository(db, sessao, this.agora, produtos);
    vendas = VendaService(db, sessao, this.agora, produtos, config);
    caixa = CaixaRepository(db, sessao, this.agora, produtos, config);
    contas = ContaRepository(db, sessao, this.agora);
    relatorios = RelatorioRepository(db, this.agora);
  }

  /// Sinaliza que os dados mudaram (todas as telas abertas recarregam).
  void avisarMudanca() {
    _versao++;
    notifyListeners();
  }
}
