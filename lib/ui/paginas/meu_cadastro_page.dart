import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/loja.dart';
import '../../utils/validators.dart';
import '../widgets.dart';

/// Meu cadastro: dados pessoais, foto (câmera ou galeria) e troca de senha.
class MeuCadastroPage extends StatefulWidget {
  const MeuCadastroPage({super.key});

  @override
  State<MeuCadastroPage> createState() => _MeuCadastroPageState();
}

class _MeuCadastroPageState extends State<MeuCadastroPage> {
  final _form = GlobalKey<FormState>();
  final _formSenha = GlobalKey<FormState>();
  late final Loja loja = context.read<Loja>();
  late final _nome = TextEditingController(text: loja.sessao.usuario?.nome);
  late final _email = TextEditingController(text: loja.sessao.usuario?.email);
  late final _tel = TextEditingController(text: loja.sessao.usuario?.telefone);
  late final _cargo = TextEditingController(text: loja.sessao.usuario?.cargo);
  late Uint8List? _foto = loja.sessao.usuario?.foto;
  bool _fotoMudou = false;
  final _atual = TextEditingController();
  final _nova = TextEditingController();
  final _confirma = TextEditingController();

  String? _vazio(String s) => s.trim().isEmpty ? null : s.trim();

  @override
  Widget build(BuildContext context) {
    final u = context.watch<Loja>().sessao.usuario;
    if (u == null) return const SizedBox.shrink();
    return Column(children: [
      CabecalhoPagina('Meu cadastro', subtitulo: '@${u.login} · ${u.rotuloPerfil}'),
      Expanded(
        child: Rolavel(children: [
          Secao(
            titulo: 'Dados pessoais',
            child: Form(
              key: _form,
              child: Column(children: [
                EditorFoto(
                  foto: _foto,
                  redonda: true,
                  icone: Icons.person,
                  aoMudar: (f) => setState(() {
                    _foto = f;
                    _fotoMudou = true;
                  }),
                ),
                const SizedBox(height: 14),
                TextFormField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome'), validator: (v) => Validadores.texto(v, campo: 'o nome')),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail (opcional)'),
                  validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v!.trim())
                      ? null
                      : 'E-mail inválido',
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _tel, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone (opcional)')),
                const SizedBox(height: 12),
                TextFormField(controller: _cargo, decoration: const InputDecoration(labelText: 'Cargo (opcional)')),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.save),
                    label: const Text('Salvar dados'),
                    onPressed: () async {
                      if (!_form.currentState!.validate()) return;
                      await executar(
                        context,
                        () => loja.auth.atualizarMeuCadastro(loja.sessao,
                            nome: _nome.text,
                            email: _vazio(_email.text),
                            telefone: _vazio(_tel.text),
                            cargo: _vazio(_cargo.text),
                            foto: _fotoMudou ? _foto : null,
                            removerFoto: _fotoMudou && _foto == null),
                        sucesso: 'Cadastro atualizado.',
                      );
                      _fotoMudou = false;
                    },
                  ),
                ),
              ]),
            ),
          ),
          Secao(
            titulo: 'Trocar minha senha',
            child: Form(
              key: _formSenha,
              child: Column(children: [
                TextFormField(
                    controller: _atual,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Senha atual'),
                    validator: (v) => (v ?? '').isEmpty ? 'Digite a senha atual' : null),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _nova,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Nova senha'),
                    validator: (v) => Validadores.senhaNova(v ?? '', _confirma.text)),
                const SizedBox(height: 12),
                TextFormField(controller: _confirma, obscureText: true, decoration: const InputDecoration(labelText: 'Confirme a nova senha')),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.lock_reset),
                    label: const Text('Trocar senha'),
                    onPressed: () async {
                      if (!_formSenha.currentState!.validate()) return;
                      final ok = await loja.auth.trocarMinhaSenha(loja.sessao, _atual.text, _nova.text);
                      if (!context.mounted) return;
                      if (ok) {
                        _atual.clear();
                        _nova.clear();
                        _confirma.clear();
                      }
                      mostrarMensagem(context, ok ? 'Senha alterada.' : 'A senha atual está incorreta.', erro: !ok);
                    },
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}
