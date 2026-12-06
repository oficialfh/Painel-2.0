import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../viewmodels/auth_viewmodel.dart';
import 'tema.dart';
import 'widgets.dart';

/// Tela de senha. No primeiro uso, cria a senha; depois, pede para entrar.
class LoginView extends StatefulWidget {
  const LoginView({super.key});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _senha = TextEditingController();
  final _confirmacao = TextEditingController();

  @override
  void dispose() {
    _senha.dispose();
    _confirmacao.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    final criando = !vm.configurada;
    return Scaffold(
      appBar: const Cabecalho(
          titulo: 'Aviário Bom Jesus', subtitulo: 'Acesso protegido', logoGrande: true),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(criando ? 'Crie sua senha de acesso' : 'Digite sua senha',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            criando
                ? 'Mínimo de 6 caracteres. Ela protege as vendas e o caixa.'
                : 'Os dados só aparecem depois da senha.',
            style: const TextStyle(color: Cores.textoSec, fontSize: 15),
          ),
          const SizedBox(height: 20),
          TextField(
            key: const Key('campoSenha'),
            controller: _senha,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            maxLength: 64,
            decoration: const InputDecoration(labelText: 'Senha de acesso'),
          ),
          if (criando) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('campoConfirmacao'),
              controller: _confirmacao,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              maxLength: 64,
              decoration: const InputDecoration(labelText: 'Confirme a senha'),
            ),
          ],
          if (vm.erro != null) ...[
            const SizedBox(height: 8),
            MensagemErro(vm.erro!),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('botaoEntrar'),
            onPressed: vm.processando
                ? null
                : () async {
                    if (criando) {
                      await vm.criarSenha(_senha.text, _confirmacao.text);
                    } else {
                      await vm.entrar(_senha.text);
                    }
                    _senha.clear();
                    _confirmacao.clear();
                  },
            icon: const Icon(Icons.lock_open),
            label: Text(vm.processando
                ? 'Verificando...'
                : (criando ? 'Criar senha e entrar' : 'Entrar')),
          ),
        ],
      ),
    );
  }
}
