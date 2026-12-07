import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../services/sessao.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../tema.dart';
import '../widgets.dart';

/// Usuários e acessos (só o administrador master): cria usuários com
/// perfil Vendedor (só vendas; o resto só visualiza) ou Personalizado.
class UsuariosPage extends StatelessWidget {
  const UsuariosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Column(children: [
      CabecalhoPagina('Usuários e acessos',
          subtitulo: 'Cadastre quem usa o sistema e o que cada um pode fazer',
          acoes: [
            FilledButton.icon(
              icon: const Icon(Icons.person_add),
              label: const Text('Novo usuário'),
              onPressed: () => _editar(context, null),
            ),
          ]),
      Expanded(
        child: Dados<List<Usuario>>(
          chave: loja.versao,
          carregar: loja.auth.listar,
          construir: (context, us) => Rolavel(children: [
            const _Legenda(),
            for (final u in us)
              Card(
                child: ListTile(
                  leading: Miniatura(u.foto, icone: Icons.person, redonda: true),
                  title: Text(u.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '@${u.login} · ${u.rotuloPerfil}${u.cargo == null ? '' : ' · ${u.cargo}'}\n'
                      '${u.ultimoAcesso == null ? 'Nunca entrou' : 'Último acesso: ${Fmt.dataHora(u.ultimoAcesso!)}'}'),
                  isThreeLine: true,
                  trailing: Selo(u.ativo ? 'Ativo' : 'Desativado', tipo: u.ativo ? 'ok' : 'perigo'),
                  onTap: () => _editar(context, u),
                ),
              ),
          ]),
        ),
      ),
    ]);
  }

  Future<void> _editar(BuildContext context, Usuario? u) =>
      abrirFormulario(context, titulo: u == null ? 'Novo usuário' : 'Acesso de ${u.nome}', corpo: (c) => _FormUsuario(usuario: u));
}

class _Legenda extends StatelessWidget {
  const _Legenda();
  @override
  Widget build(BuildContext context) => const Card(
        color: Cores.azulFundo,
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Administrador master: acesso total, inclusive usuários e configurações.\n'
            'Vendedor: faz vendas no Caixa; nos outros módulos só visualiza.\n'
            'Personalizado: você escolhe, módulo a módulo, entre sem acesso, só visualizar ou ver e editar.',
            style: TextStyle(fontSize: 13),
          ),
        ),
      );
}

class _FormUsuario extends StatefulWidget {
  final Usuario? usuario;
  const _FormUsuario({this.usuario});

  @override
  State<_FormUsuario> createState() => _FormUsuarioState();
}

class _FormUsuarioState extends State<_FormUsuario> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.usuario?.nome);
  late final _login = TextEditingController(text: widget.usuario?.login);
  late final _cargo = TextEditingController(text: widget.usuario?.cargo);
  final _senha = TextEditingController();
  late String _perfil = widget.usuario?.perfil ?? 'vendedor';
  late bool _ativo = widget.usuario?.ativo ?? true;
  late Map<String, int> _perm = Map.of(widget.usuario?.permissoes.isNotEmpty == true
      ? widget.usuario!.permissoes
      : Permissoes.vendedor());

  bool get _novo => widget.usuario == null;

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    final loja = context.read<Loja>();
    final ok = await executar(context, () async {
      if (_novo) {
        await loja.auth.criarUsuario(
          nome: _nome.text,
          login: _login.text,
          senha: _senha.text,
          perfil: _perfil,
          permissoes: _perfil == 'personalizado' ? _perm : null,
          cargo: _cargo.text.trim().isEmpty ? null : _cargo.text.trim(),
        );
        await loja.auth.registrar(loja.sessao.idUsuario, 'usuario', 'Criou o usuário ${_login.text.trim()}');
      } else {
        await loja.auth.atualizarDados(loja.sessao, widget.usuario!.id, nome: _nome.text, login: _login.text, cargo: _cargo.text);
        await loja.auth.atualizarAcesso(loja.sessao, widget.usuario!.id,
            perfil: _perfil, permissoes: _perm, ativo: _ativo);
        if (_senha.text.isNotEmpty) await loja.auth.redefinirSenha(loja.sessao, widget.usuario!.id, _senha.text);
      }
    }, sucesso: _novo ? 'Usuário criado.' : 'Acesso atualizado.');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextFormField(
          controller: _nome,
          decoration: const InputDecoration(labelText: 'Nome'),
          validator: (v) => Validadores.texto(v, campo: 'o nome'),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _login,
          decoration: const InputDecoration(labelText: 'Usuário (login)', helperText: 'De 3 a 40 letras/números, sem espaços'),
          validator: (v) {
            final s = (v ?? '').trim();
            if (s.length < 3 || s.length > 40) return 'De 3 a 40 caracteres';
            if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(s)) return 'Use letras, números, ponto, hífen ou _';
            return null;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(controller: _cargo, decoration: const InputDecoration(labelText: 'Cargo (opcional)')),
        const SizedBox(height: 12),
        TextFormField(
          controller: _senha,
          obscureText: true,
          decoration: InputDecoration(
              labelText: _novo ? 'Senha inicial' : 'Nova senha (deixe em branco para manter)',
              helperText: 'Mínimo de 6 caracteres. O usuário pode trocar em Meu cadastro.'),
          validator: (v) {
            if (!_novo && (v ?? '').isEmpty) return null;
            return (v ?? '').length < 6 ? 'Mínimo de 6 caracteres' : null;
          },
        ),
        const SizedBox(height: 16),
        const Text('Perfil', style: TextStyle(fontWeight: FontWeight.w800)),
        RadioGroup<String>(
          groupValue: _perfil,
          onChanged: (v) => setState(() => _perfil = v ?? _perfil),
          child: const Column(children: [
            RadioListTile(value: 'master', title: Text('Administrador master'), subtitle: Text('Acesso total')),
            RadioListTile(value: 'vendedor', title: Text('Vendedor'), subtitle: Text('Só vendas; o resto apenas visualiza')),
            RadioListTile(value: 'personalizado', title: Text('Personalizado'), subtitle: Text('Escolha por módulo')),
          ]),
        ),
        if (_perfil == 'personalizado') ...[
          const SizedBox(height: 8),
          for (final m in modulos.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(m.value)),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: semAcesso, label: Text('Não'), tooltip: 'Sem acesso'),
                    ButtonSegment(value: visualizar, label: Text('Ver'), tooltip: 'Só visualizar'),
                    ButtonSegment(value: editar, label: Text('Editar'), tooltip: 'Ver e editar'),
                  ],
                  selected: {_perm[m.key] ?? semAcesso},
                  onSelectionChanged: (s) => setState(() => _perm = {..._perm, m.key: s.first}),
                ),
              ]),
            ),
        ],
        if (!_novo) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            value: _ativo,
            title: const Text('Usuário ativo'),
            subtitle: const Text('Desativado não consegue entrar (o histórico é mantido)'),
            onChanged: (v) => setState(() => _ativo = v),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('Salvar')),
      ]),
    );
  }
}
