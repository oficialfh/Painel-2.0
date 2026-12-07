import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite/sqflite.dart';

import '../models/enums.dart';
import '../models/modelos.dart';
import 'sessao.dart';

/// Parâmetros do Argon2id (padrão: mínimo recomendado pela OWASP).
class ParametrosHash {
  final int memoriaKb;
  final int iteracoes;
  const ParametrosHash({this.memoriaKb = 19456, this.iteracoes = 2});
}

enum ResultadoLogin { sucesso, senhaIncorreta, bloqueado, inativo, semUsuarios }

class LoginDuplicadoException implements Exception {
  @override
  String toString() => 'Já existe um usuário com esse login.';
}

/// Autenticação multiusuário (RF01 / RNF01 do Painel 2.0).
/// Senhas nunca em texto limpo: apenas hash Argon2id + salt aleatório.
/// Após 5 erros, o usuário fica bloqueado por 5 minutos (gravado no banco).
class AuthService {
  static const int maxTentativas = 5;
  static const Duration tempoBloqueio = Duration(minutes: 5);

  final Database db;
  final ParametrosHash parametros;
  final DateTime Function() agora;
  final Random _rng;

  AuthService(this.db, {this.parametros = const ParametrosHash(), DateTime Function()? agora, Random? rng})
      : agora = agora ?? DateTime.now,
        _rng = rng ?? Random.secure();

  Future<bool> existeUsuario() async =>
      (await db.query('usuarios', columns: ['id_usuario'], limit: 1)).isNotEmpty;

  /// Cria um usuário. O primeiro usuário do sistema é sempre master.
  Future<int> criarUsuario({
    required String nome,
    required String login,
    required String senha,
    String perfil = 'vendedor',
    Map<String, int>? permissoes,
    String? email,
    String? telefone,
    String? cargo,
  }) async {
    if (senha.length < 6) throw ArgumentError('A senha deve ter pelo menos 6 caracteres.');
    final primeiro = !await existeUsuario();
    final salt = List<int>.generate(16, (_) => _rng.nextInt(256));
    final hash = await _hash(senha, salt, parametros);
    try {
      return await db.insert('usuarios', {
        'nome': nome.trim(),
        'login': login.trim().toLowerCase(),
        'senha_hash': base64Encode(hash),
        'salt': base64Encode(salt),
        'memoria_kb': parametros.memoriaKb,
        'iteracoes': parametros.iteracoes,
        'perfil': primeiro ? 'master' : perfil,
        'permissoes': permissoes == null ? null : jsonEncode(permissoes),
        'email': email,
        'telefone': telefone,
        'cargo': cargo,
        'criado_em': agora().toIso8601String(),
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw LoginDuplicadoException();
      rethrow;
    }
  }

  Future<ResultadoLogin> entrar(String login, String senha, Sessao sessao) async {
    if (!await existeUsuario()) return ResultadoLogin.semUsuarios;
    final r = await db.query('usuarios',
        where: 'login = ? COLLATE NOCASE', whereArgs: [login.trim()], limit: 1);
    if (r.isEmpty) {
      // Mesmo custo de processamento para login inexistente (não revela quais logins existem).
      await _hash(senha, List<int>.filled(16, 0), parametros);
      return ResultadoLogin.senhaIncorreta;
    }
    final u = r.first;
    if (u['ativo'] != 1) return ResultadoLogin.inativo;
    final bloqueio = u['bloqueado_ate'] as String?;
    if (bloqueio != null && DateTime.parse(bloqueio).isAfter(agora())) {
      return ResultadoLogin.bloqueado;
    }
    final calculado = await _hash(
      senha,
      base64Decode(u['salt'] as String),
      ParametrosHash(memoriaKb: u['memoria_kb'] as int, iteracoes: u['iteracoes'] as int),
    );
    final id = u['id_usuario'] as int;
    if (_iguais(base64Decode(u['senha_hash'] as String), calculado)) {
      await db.update('usuarios',
          {'tentativas_falhas': 0, 'bloqueado_ate': null, 'ultimo_acesso': agora().toIso8601String()},
          where: 'id_usuario = ?', whereArgs: [id]);
      sessao.iniciar(_usuarioDe(u));
      await registrar(id, 'login', 'Entrou no sistema');
      return ResultadoLogin.sucesso;
    }
    final falhas = (u['tentativas_falhas'] as int) + 1;
    if (falhas >= maxTentativas) {
      await db.update('usuarios',
          {'tentativas_falhas': 0, 'bloqueado_ate': agora().add(tempoBloqueio).toIso8601String()},
          where: 'id_usuario = ?', whereArgs: [id]);
      return ResultadoLogin.bloqueado;
    }
    await db.update('usuarios', {'tentativas_falhas': falhas},
        where: 'id_usuario = ?', whereArgs: [id]);
    return ResultadoLogin.senhaIncorreta;
  }

  Future<List<Usuario>> listar() async =>
      (await db.query('usuarios', orderBy: 'ativo DESC, nome COLLATE NOCASE')).map(_usuarioDe).toList();

  Future<Usuario?> buscar(int id) async {
    final r = await db.query('usuarios', where: 'id_usuario = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : _usuarioDe(r.first);
  }

  /// Altera perfil/permissões/situação de outro usuário (só master).
  Future<void> atualizarAcesso(Sessao sessao, int id,
      {required String perfil, Map<String, int>? permissoes, required bool ativo}) async {
    sessao.exigirMaster();
    if (id == sessao.idUsuario && (perfil != 'master' || !ativo)) {
      throw ArgumentError('Você não pode remover o seu próprio acesso de administrador.');
    }
    await db.update(
        'usuarios',
        {
          'perfil': perfil,
          'permissoes': perfil == 'personalizado' ? jsonEncode(permissoes ?? {}) : null,
          'ativo': ativo ? 1 : 0,
        },
        where: 'id_usuario = ?',
        whereArgs: [id]);
    await registrar(sessao.idUsuario, 'usuario', 'Alterou acesso do usuário #$id');
  }

  /// O master corrige nome, login e cargo de qualquer usuário (mesmo perfil
  /// ou não), sem precisar apagar e criar de novo.
  Future<void> atualizarDados(Sessao sessao, int id, {required String nome, required String login, String? cargo}) async {
    sessao.exigirMaster();
    final n = nome.trim(), l = login.trim().toLowerCase();
    if (n.isEmpty || n.length > 80) throw ArgumentError('Informe o nome (até 80 caracteres).');
    if (l.length < 3 || l.length > 40 || !RegExp(r'^[a-z0-9._-]+$').hasMatch(l)) {
      throw ArgumentError('Login inválido: de 3 a 40 letras, números, ponto, hífen ou _.');
    }
    final outro = await db.query('usuarios',
        columns: ['id_usuario'], where: 'lower(login) = ? AND id_usuario <> ?', whereArgs: [l, id], limit: 1);
    if (outro.isNotEmpty) throw LoginDuplicadoException();
    await db.update('usuarios', {'nome': n, 'login': l, 'cargo': (cargo ?? '').trim().isEmpty ? null : cargo!.trim()},
        where: 'id_usuario = ?', whereArgs: [id]);
    if (id == sessao.idUsuario) {
      final u = await buscar(id);
      if (u != null) sessao.atualizarUsuario(u);
    }
    await registrar(sessao.idUsuario, 'usuario', 'Alterou os dados do usuário #$id');
  }

  Future<void> redefinirSenha(Sessao sessao, int id, String nova) async {
    sessao.exigirMaster();
    await _gravarSenha(id, nova);
    await registrar(sessao.idUsuario, 'usuario', 'Redefiniu a senha do usuário #$id');
  }

  /// Meu cadastro: dados pessoais e foto do próprio usuário.
  Future<Usuario> atualizarMeuCadastro(Sessao sessao,
      {required String nome, String? email, String? telefone, String? cargo, Uint8List? foto, bool removerFoto = false}) async {
    sessao.exigirAtiva();
    final id = sessao.idUsuario!;
    await db.update(
        'usuarios',
        {
          'nome': nome.trim(),
          'email': email,
          'telefone': telefone,
          'cargo': cargo,
          if (foto != null || removerFoto) 'foto': foto,
        },
        where: 'id_usuario = ?',
        whereArgs: [id]);
    final u = (await buscar(id))!;
    sessao.atualizarUsuario(u);
    return u;
  }

  /// Troca da própria senha: exige a senha atual.
  Future<bool> trocarMinhaSenha(Sessao sessao, String atual, String nova) async {
    sessao.exigirAtiva();
    final u = sessao.usuario!;
    final r = (await db.query('usuarios', where: 'id_usuario = ?', whereArgs: [u.id])).first;
    final calc = await _hash(atual, base64Decode(r['salt'] as String),
        ParametrosHash(memoriaKb: r['memoria_kb'] as int, iteracoes: r['iteracoes'] as int));
    if (!_iguais(base64Decode(r['senha_hash'] as String), calc)) return false;
    await _gravarSenha(u.id, nova);
    return true;
  }

  Future<void> _gravarSenha(int id, String nova) async {
    if (nova.length < 6) throw ArgumentError('A senha deve ter pelo menos 6 caracteres.');
    final salt = List<int>.generate(16, (_) => _rng.nextInt(256));
    final hash = await _hash(nova, salt, parametros);
    await db.update(
        'usuarios',
        {
          'senha_hash': base64Encode(hash),
          'salt': base64Encode(salt),
          'memoria_kb': parametros.memoriaKb,
          'iteracoes': parametros.iteracoes,
          'tentativas_falhas': 0,
          'bloqueado_ate': null,
        },
        where: 'id_usuario = ?',
        whereArgs: [id]);
  }

  Future<void> registrar(int? idUsuario, String acao, String detalhe) => db.insert('auditoria', {
        'id_usuario': idUsuario,
        'acao': acao,
        'detalhe': detalhe,
        'data_hora': agora().toIso8601String(),
      });

  static Usuario _usuarioDe(Map<String, Object?> u) {
    Map<String, int> perms = {};
    final p = u['permissoes'] as String?;
    if (p != null) {
      perms = (jsonDecode(p) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt()));
    }
    return Usuario(
      id: u['id_usuario'] as int,
      nome: u['nome'] as String,
      login: u['login'] as String,
      perfil: u['perfil'] as String,
      permissoes: perms,
      email: u['email'] as String?,
      telefone: u['telefone'] as String?,
      cargo: u['cargo'] as String?,
      foto: u['foto'] as Uint8List?,
      ativo: u['ativo'] == 1,
      ultimoAcesso: u['ultimo_acesso'] == null ? null : DateTime.parse(u['ultimo_acesso'] as String),
    );
  }

  static Future<List<int>> _hash(String senha, List<int> salt, ParametrosHash p) async {
    final algoritmo = Argon2id(parallelism: 1, memory: p.memoriaKb, iterations: p.iteracoes, hashLength: 32);
    final chave = await algoritmo.deriveKeyFromPassword(password: senha, nonce: salt);
    return chave.extractBytes();
  }

  static bool _iguais(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Rótulo amigável de um módulo (usado em telas de permissão).
  static String nomeModulo(String m) => modulos[m] ?? m;
}
