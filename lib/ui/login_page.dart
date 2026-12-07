import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/loja.dart';
import '../utils/validators.dart';
import 'tema.dart';
import 'widgets.dart';

/// Tela de entrada. No primeiro uso cria o administrador master.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _login = TextEditingController();
  final _senha = TextEditingController();
  final _confirma = TextEditingController();
  bool? _primeiroUso;
  bool _ocupado = false;
  bool _ver = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    context.read<Loja>().auth.existeUsuario().then((v) {
      if (mounted) setState(() => _primeiroUso = !v);
    });
  }

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    final loja = context.read<Loja>();
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      if (_primeiroUso == true) {
        await loja.auth.criarUsuario(
            nome: _nome.text, login: _login.text, senha: _senha.text, perfil: 'master', cargo: 'Administrador');
      }
      final r = await loja.auth.entrar(_login.text, _senha.text, loja.sessao);
      setState(() {
        _erro = switch (r) {
          ResultadoLogin.sucesso => null,
          ResultadoLogin.senhaIncorreta => 'Usuário ou senha incorretos.',
          ResultadoLogin.bloqueado => 'Muitas tentativas. Aguarde 5 minutos e tente de novo.',
          ResultadoLogin.inativo => 'Usuário desativado. Fale com o administrador.',
          ResultadoLogin.semUsuarios => 'Nenhum usuário cadastrado.',
        };
      });
    } catch (e) {
      setState(() => _erro = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primeiro = _primeiroUso;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: Cores.degradeCabecalho),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: primeiro == null
                        ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
                        : Form(
                            key: _form,
                            child: AutofillGroup(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Center(
                                  child: Image.asset('assets/simbolo.png', height: 128, width: 128, semanticLabel: 'Símbolo Aviário Bom Jesus'),
                                ),
                                const SizedBox(height: 8),
                                const Text('Painel 2.0',
                                    textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                                Text(primeiro ? 'Primeiro acesso: crie o administrador master' : 'Entre com seu usuário e senha',
                                    textAlign: TextAlign.center, style: const TextStyle(color: Cores.textoSec)),
                                const SizedBox(height: 18),
                                if (primeiro) ...[
                                  TextFormField(
                                    controller: _nome,
                                    decoration: const InputDecoration(labelText: 'Seu nome', prefixIcon: Icon(Icons.person)),
                                    validator: (v) => Validadores.texto(v, campo: 'o nome'),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextFormField(
                                  controller: _login,
                                  autofillHints: const [AutofillHints.username],
                                  textInputAction: TextInputAction.next,
                                  decoration: InputDecoration(
                                      labelText: 'Usuário (login)',
                                      helperText: primeiro ? 'Ex.: admin — de 3 a 40 letras/números' : null,
                                      prefixIcon: const Icon(Icons.alternate_email)),
                                  validator: (v) {
                                    final s = (v ?? '').trim();
                                    if (s.length < 3 || s.length > 40) return 'O usuário deve ter de 3 a 40 caracteres';
                                    if (primeiro && !RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(s)) {
                                      return 'Use só letras, números, ponto, hífen ou _';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _senha,
                                  obscureText: !_ver,
                                  autofillHints: const [AutofillHints.password],
                                  onFieldSubmitted: (_) => primeiro ? null : _entrar(),
                                  decoration: InputDecoration(
                                    labelText: 'Senha',
                                    prefixIcon: const Icon(Icons.lock),
                                    suffixIcon: IconButton(
                                      tooltip: _ver ? 'Ocultar senha' : 'Mostrar senha',
                                      icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                                      onPressed: () => setState(() => _ver = !_ver),
                                    ),
                                  ),
                                  validator: (v) => primeiro
                                      ? ((v ?? '').length < 6 ? 'A senha deve ter pelo menos 6 caracteres.' : null)
                                      : ((v ?? '').isEmpty ? 'Digite a senha' : null),
                                ),
                                if (primeiro) ...[
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _confirma,
                                    obscureText: !_ver,
                                    decoration: const InputDecoration(labelText: 'Confirme a senha', prefixIcon: Icon(Icons.lock_outline)),
                                    validator: (v) => v != _senha.text ? 'As senhas não conferem' : null,
                                  ),
                                ],
                                if (_erro != null) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                        color: Cores.perigoFundo,
                                        border: Border.all(color: Cores.perigoBorda),
                                        borderRadius: BorderRadius.circular(10)),
                                    child: Text(_erro!, style: const TextStyle(color: Cores.perigoTexto, fontWeight: FontWeight.w600)),
                                  ),
                                ],
                                const SizedBox(height: 18),
                                FilledButton.icon(
                                  onPressed: _ocupado ? null : _entrar,
                                  icon: _ocupado
                                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                      : Icon(primeiro ? Icons.how_to_reg : Icons.login),
                                  label: Text(primeiro ? 'Criar administrador e entrar' : 'Entrar'),
                                ),
                                const SizedBox(height: 10),
                                const Text('Esqueceu a senha? Peça ao administrador master para redefinir.',
                                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Cores.textoSec)),
                              ]),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
