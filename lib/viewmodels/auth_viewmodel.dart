import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import '../services/sessao.dart';
import '../utils/validators.dart';

/// Tela de senha: criação no primeiro uso e login (RF01 / RNF01).
class AuthViewModel extends ChangeNotifier {
  final AuthService auth;
  final Sessao sessao;

  AuthViewModel(this.auth, this.sessao);

  bool carregando = true;
  bool configurada = false;
  bool processando = false;
  String? erro;

  Future<void> iniciar() async {
    configurada = await auth.senhaConfigurada();
    carregando = false;
    notifyListeners();
  }

  Future<bool> criarSenha(String senha, String confirmacao) async {
    erro = Validadores.senhaNova(senha, confirmacao);
    if (erro != null) {
      notifyListeners();
      return false;
    }
    processando = true;
    notifyListeners();
    await auth.definirSenha(senha);
    configurada = true;
    processando = false;
    sessao.iniciar();
    notifyListeners();
    return true;
  }

  Future<bool> entrar(String senha) async {
    processando = true;
    erro = null;
    notifyListeners();
    final r = await auth.entrar(senha);
    processando = false;
    switch (r) {
      case ResultadoLogin.sucesso:
        sessao.iniciar();
        break;
      case ResultadoLogin.senhaIncorreta:
        erro = 'Senha incorreta. Tente novamente.';
        break;
      case ResultadoLogin.bloqueado:
        erro = 'Muitas tentativas. Acesso bloqueado por 5 minutos.';
        break;
      case ResultadoLogin.semSenha:
        configurada = false;
        break;
    }
    notifyListeners();
    return r == ResultadoLogin.sucesso;
  }

  void sair() => sessao.encerrar();
}
