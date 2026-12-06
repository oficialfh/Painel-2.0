import 'package:flutter/foundation.dart';

import '../data/cliente_repository.dart';
import '../models/cliente.dart';
import '../models/venda.dart';
import '../services/sessao.dart';
import '../utils/validators.dart';

/// Cadastro de clientes e histórico de compras (pedido da rodada 1).
class ClienteViewModel extends ChangeNotifier {
  final ClienteRepository repo;
  final Sessao sessao;
  final DateTime Function() agora;

  ClienteViewModel(this.repo, this.sessao, {DateTime Function()? agora})
      : agora = agora ?? DateTime.now;

  List<Cliente> clientes = [];

  static final RegExp _telefone = RegExp(r'^[0-9()\-+ ]{8,20}$');

  Future<void> carregar({String filtro = ''}) async {
    clientes = await repo.listarAtivos(filtro: filtro);
    notifyListeners();
  }

  /// Valida e salva. Retorna mapa campo -> erro (vazio = sucesso).
  Future<Map<String, String>> salvar({
    int? id,
    required String nome,
    String telefone = '',
    String observacao = '',
    DateTime? criadoEm,
  }) async {
    sessao.exigirAtiva();
    final erros = <String, String>{};
    final eNome = Validadores.texto(nome, campo: 'o nome do cliente');
    if (eNome != null) erros['nome'] = eNome;
    final tel = telefone.trim();
    if (tel.isNotEmpty && !_telefone.hasMatch(tel)) {
      erros['telefone'] = 'Telefone inválido. Use apenas números, ex.: (41) 99999-0000.';
    }
    final eObs = Validadores.texto(observacao,
        campo: 'a observação', max: Validadores.maxDescricao, obrigatorio: false);
    if (eObs != null) erros['observacao'] = eObs;
    if (erros.isNotEmpty) return erros;

    final c = Cliente(
      id: id,
      nome: nome.trim(),
      telefone: tel.isEmpty ? null : tel,
      observacao: observacao.trim().isEmpty ? null : observacao.trim(),
      criadoEm: criadoEm ?? agora(),
    );
    if (id == null) {
      await repo.inserir(c);
    } else {
      await repo.atualizar(c);
    }
    await carregar();
    return {};
  }

  Future<void> desativar(int id) async {
    sessao.exigirAtiva();
    await repo.desativar(id);
    await carregar();
  }

  Future<ResumoCliente> resumo(int id) => repo.resumo(id);
  Future<List<Venda>> historico(int id) => repo.historico(id);
}
