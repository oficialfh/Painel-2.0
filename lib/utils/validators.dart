/// Validações de entrada aplicadas nos ViewModels (camada de regras),
/// independentes da interface (RNF02 - OWASP A03).
class Validadores {
  Validadores._();

  static const int maxNome = 80;
  static const int maxDescricao = 120;

  /// Caracteres não permitidos: marcação (< > { }) e caracteres de controle.
  static final RegExp _proibidos = RegExp(r'[<>{}\u0000-\u001F\u007F]');

  /// Retorna mensagem de erro orientativa ou null quando válido.
  static String? texto(String? valor,
      {required String campo, int max = maxNome, bool obrigatorio = true}) {
    final v = (valor ?? '').trim();
    if (v.isEmpty) {
      return obrigatorio ? 'Informe $campo.' : null;
    }
    if (v.length > max) {
      return '$campo pode ter no máximo $max caracteres.';
    }
    if (_proibidos.hasMatch(v)) {
      return 'Use apenas letras, números e pontuação simples em $campo (sem < > { }).';
    }
    return null;
  }

  static String? valorPositivo(int? centavos, {required String campo}) {
    if (centavos == null) return 'Informe $campo.';
    if (centavos <= 0) return '$campo deve ser maior que zero.';
    return null;
  }

  static String? quantidade(int? q, {bool permiteZero = true}) {
    if (q == null) return 'Informe a quantidade.';
    if (q < 0 || (!permiteZero && q == 0)) {
      return permiteZero
          ? 'A quantidade não pode ser negativa.'
          : 'A quantidade deve ser maior que zero.';
    }
    return null;
  }

  static String? senhaNova(String senha, String confirmacao) {
    if (senha.length < 6) return 'A senha deve ter pelo menos 6 caracteres.';
    if (senha != confirmacao) return 'As senhas não conferem.';
    return null;
  }
}
