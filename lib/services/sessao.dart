import 'package:flutter/foundation.dart';

import '../models/enums.dart';
import '../models/modelos.dart';

class AcessoNegadoException implements Exception {
  final String mensagem;
  AcessoNegadoException([this.mensagem = 'Acesso negado. Entre com seu usuário e senha.']);
  @override
  String toString() => mensagem;
}

/// Permissões padrão de cada perfil.
class Permissoes {
  Permissoes._();

  static Map<String, int> master() => {for (final m in modulos.keys) m: editar};

  /// Vendedor: realiza vendas no Caixa; nos demais módulos só visualiza.
  static Map<String, int> vendedor() =>
      {for (final m in modulos.keys) m: m == 'caixa' ? editar : visualizar};

  static Map<String, int> doPerfil(String perfil, Map<String, int>? personalizadas) =>
      switch (perfil) {
        'master' => master(),
        'vendedor' => vendedor(),
        _ => {for (final m in modulos.keys) m: personalizadas?[m] ?? semAcesso},
      };
}

/// Sessão em memória do usuário logado. Toda operação de escrita consulta a
/// sessão (autorização por operação — OWASP A01).
class Sessao extends ChangeNotifier {
  static const Duration limiteSegundoPlano = Duration(minutes: 5);

  Usuario? _usuario;
  DateTime? _foiParaSegundoPlano;

  Usuario? get usuario => _usuario;
  bool get ativa => _usuario != null;
  bool get master => _usuario?.master ?? false;
  int? get idUsuario => _usuario?.id;

  void iniciar(Usuario u) {
    _usuario = u;
    _foiParaSegundoPlano = null;
    notifyListeners();
  }

  void atualizarUsuario(Usuario u) {
    if (_usuario?.id == u.id) {
      _usuario = u;
      notifyListeners();
    }
  }

  void encerrar() {
    _usuario = null;
    _foiParaSegundoPlano = null;
    notifyListeners();
  }

  int nivel(String modulo) {
    final u = _usuario;
    if (u == null) return semAcesso;
    return Permissoes.doPerfil(u.perfil, u.permissoes)[modulo] ?? semAcesso;
  }

  bool pode(String modulo, [int minimo = visualizar]) => nivel(modulo) >= minimo;

  void exigirAtiva() {
    if (!ativa) throw AcessoNegadoException();
  }

  /// Exige permissão de edição no módulo (ou ser master).
  void exigir(String modulo, [int minimo = editar]) {
    exigirAtiva();
    if (nivel(modulo) < minimo) {
      throw AcessoNegadoException(
          'Seu perfil não tem permissão para esta ação em ${modulos[modulo] ?? modulo}.');
    }
  }

  void exigirMaster() {
    exigirAtiva();
    if (!master) throw AcessoNegadoException('Apenas o administrador master pode fazer isso.');
  }

  void marcarSegundoPlano(DateTime agora) => _foiParaSegundoPlano = agora;

  void retomar(DateTime agora) {
    final saida = _foiParaSegundoPlano;
    _foiParaSegundoPlano = null;
    if (ativa && saida != null && agora.difference(saida) > limiteSegundoPlano) encerrar();
  }
}
