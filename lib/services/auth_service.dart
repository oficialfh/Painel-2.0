import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite/sqflite.dart';

/// Parâmetros do Argon2id. Padrão segue a recomendação mínima da OWASP
/// (19 MiB, 2 iterações, paralelismo 1). Os testes usam valores menores.
class ParametrosHash {
  final int memoriaKb;
  final int iteracoes;
  const ParametrosHash({this.memoriaKb = 19456, this.iteracoes = 2});
}

enum ResultadoLogin { sucesso, senhaIncorreta, bloqueado, semSenha }

class BloqueioInfo {
  final DateTime ate;
  BloqueioInfo(this.ate);
}

/// Autenticação local do proprietário (RF01 / RNF01).
/// - A senha NUNCA é armazenada em texto limpo, nem com MD5/SHA-1.
/// - É guardado apenas o hash Argon2id + salt aleatório de 16 bytes.
/// - Hash é função de mão única (não reversível), diferente de criptografia.
/// - Após 5 erros consecutivos, bloqueio de 5 minutos persistido no banco.
class AuthService {
  static const int maxTentativas = 5;
  static const Duration tempoBloqueio = Duration(minutes: 5);

  final Database db;
  final ParametrosHash parametros;
  final DateTime Function() agora;
  final Random _rng;

  AuthService(
    this.db, {
    this.parametros = const ParametrosHash(),
    DateTime Function()? agora,
    Random? rng,
  })  : agora = agora ?? DateTime.now,
        _rng = rng ?? Random.secure();

  Future<bool> senhaConfigurada() async {
    final r = await db.query('usuario', columns: ['id'], limit: 1);
    return r.isNotEmpty;
  }

  Future<void> definirSenha(String senha) async {
    if (senha.length < 6) {
      throw ArgumentError('A senha deve ter pelo menos 6 caracteres.');
    }
    final salt = List<int>.generate(16, (_) => _rng.nextInt(256));
    final hash = await _hash(senha, salt, parametros);
    await db.insert(
      'usuario',
      {
        'id': 1,
        'senha_hash': base64Encode(hash),
        'salt': base64Encode(salt),
        'memoria_kb': parametros.memoriaKb,
        'iteracoes': parametros.iteracoes,
        'tentativas_falhas': 0,
        'bloqueado_ate': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Retorna o momento até quando o acesso está bloqueado, ou null.
  Future<DateTime?> bloqueadoAte() async {
    final r = await db.query('usuario', limit: 1);
    if (r.isEmpty || r.first['bloqueado_ate'] == null) return null;
    final ate = DateTime.parse(r.first['bloqueado_ate'] as String);
    return ate.isAfter(agora()) ? ate : null;
  }

  Future<ResultadoLogin> entrar(String senha) async {
    final r = await db.query('usuario', limit: 1);
    if (r.isEmpty) return ResultadoLogin.semSenha;
    final u = r.first;

    if (await bloqueadoAte() != null) return ResultadoLogin.bloqueado;

    final salt = base64Decode(u['salt'] as String);
    final esperado = base64Decode(u['senha_hash'] as String);
    final calculado = await _hash(
      senha,
      salt,
      ParametrosHash(
        memoriaKb: u['memoria_kb'] as int,
        iteracoes: u['iteracoes'] as int,
      ),
    );

    if (_iguaisTempoConstante(esperado, calculado)) {
      await db.update('usuario', {'tentativas_falhas': 0, 'bloqueado_ate': null},
          where: 'id = 1');
      return ResultadoLogin.sucesso;
    }

    final falhas = (u['tentativas_falhas'] as int) + 1;
    if (falhas >= maxTentativas) {
      await db.update(
        'usuario',
        {
          'tentativas_falhas': 0,
          'bloqueado_ate': agora().add(tempoBloqueio).toIso8601String(),
        },
        where: 'id = 1',
      );
      return ResultadoLogin.bloqueado;
    }
    await db.update('usuario', {'tentativas_falhas': falhas}, where: 'id = 1');
    return ResultadoLogin.senhaIncorreta;
  }

  /// Troca de senha exige a senha atual.
  Future<bool> trocarSenha(String atual, String nova) async {
    if (await entrar(atual) != ResultadoLogin.sucesso) return false;
    await definirSenha(nova);
    return true;
  }

  static Future<List<int>> _hash(
      String senha, List<int> salt, ParametrosHash p) async {
    final algoritmo = Argon2id(
      parallelism: 1,
      memory: p.memoriaKb,
      iterations: p.iteracoes,
      hashLength: 32,
    );
    final chave = await algoritmo.deriveKeyFromPassword(
      password: senha,
      nonce: salt,
    );
    return chave.extractBytes();
  }

  static bool _iguaisTempoConstante(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
