import 'package:flutter/foundation.dart';

class AcessoNegadoException implements Exception {
  @override
  String toString() => 'Acesso negado. Entre com sua senha.';
}

/// Sessão em memória. Os ViewModels verificam a sessão antes de qualquer
/// operação de escrita (autorização por operação - OWASP A01).
class Sessao extends ChangeNotifier {
  static const Duration limiteSegundoPlano = Duration(minutes: 5);

  bool _ativa = false;
  DateTime? _foiParaSegundoPlano;

  bool get ativa => _ativa;

  void iniciar() {
    _ativa = true;
    _foiParaSegundoPlano = null;
    notifyListeners();
  }

  void encerrar() {
    _ativa = false;
    _foiParaSegundoPlano = null;
    notifyListeners();
  }

  void exigirAtiva() {
    if (!_ativa) throw AcessoNegadoException();
  }

  void marcarSegundoPlano(DateTime agora) => _foiParaSegundoPlano = agora;

  /// Ao voltar ao app: encerra a sessão se ficou mais de 5 min em segundo plano.
  void retomar(DateTime agora) {
    final saida = _foiParaSegundoPlano;
    _foiParaSegundoPlano = null;
    if (_ativa && saida != null && agora.difference(saida) > limiteSegundoPlano) {
      encerrar();
    }
  }
}
