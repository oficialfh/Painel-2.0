import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../services/loja.dart';
import '../services/sessao.dart';
import 'paginas/analise_page.dart';
import 'paginas/caixa_page.dart';
import 'paginas/clientes_page.dart';
import 'paginas/configuracoes_page.dart';
import 'paginas/contas_page.dart';
import 'paginas/dashboard_page.dart';
import 'paginas/estoque_page.dart';
import 'paginas/financeiro_page.dart';
import 'paginas/fornecedores_page.dart';
import 'paginas/meu_cadastro_page.dart';
import 'paginas/produtos_page.dart';
import 'paginas/usuarios_page.dart';
import 'tema.dart';
import 'widgets.dart';

class _Item {
  final String chave;
  final String titulo;
  final IconData icone;
  final Widget Function() pagina;
  final bool soMaster;
  const _Item(this.chave, this.titulo, this.icone, this.pagina, {this.soMaster = false});
}

final _modulos = <_Item>[
  _Item('dashboard', modulos['dashboard']!, Icons.space_dashboard_outlined, () => const DashboardPage()),
  _Item('caixa', modulos['caixa']!, Icons.point_of_sale, () => const CaixaPage()),
  _Item('financeiro', modulos['financeiro']!, Icons.account_balance_outlined, () => const FinanceiroPage()),
  _Item('estoque', modulos['estoque']!, Icons.inventory_outlined, () => const EstoquePage()),
  _Item('produtos', modulos['produtos']!, Icons.sell_outlined, () => const ProdutosPage()),
  _Item('clientes', modulos['clientes']!, Icons.people_alt_outlined, () => const ClientesPage()),
  _Item('fornecedores', modulos['fornecedores']!, Icons.local_shipping_outlined, () => const FornecedoresPage()),
  _Item('contas', modulos['contas']!, Icons.receipt_long_outlined, () => const ContasPage()),
  _Item('analise', modulos['analise']!, Icons.insights_outlined, () => const AnalisePage()),
];

final _extras = <_Item>[
  _Item('meu_cadastro', 'Meu cadastro', Icons.badge_outlined, () => const MeuCadastroPage()),
  _Item('usuarios', 'Usuários e acessos', Icons.admin_panel_settings_outlined, () => const UsuariosPage(), soMaster: true),
  _Item('config', 'Configurações', Icons.settings_outlined, () => const ConfiguracoesPage(), soMaster: true),
];

/// Estrutura principal: menu lateral fixo em telas largas (≥ 900 px) e
/// gaveta (menu ☰) no celular. Só aparecem os módulos liberados ao usuário.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String _atual = '';

  List<_Item> _visiveis(Sessao s) => [
        ..._modulos.where((m) => s.pode(m.chave)),
        ..._extras.where((m) => !m.soMaster || s.master),
      ];

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<Sessao>();
    final itens = _visiveis(sessao);
    final atual = itens.firstWhere((i) => i.chave == _atual, orElse: () {
      return itens.firstWhere((i) => i.chave == (sessao.pode('dashboard') ? 'dashboard' : 'caixa'), orElse: () => itens.first);
    });
    final largo = MediaQuery.sizeOf(context).width >= 900;
    final menu = _Menu(
      itens: itens,
      atual: atual.chave,
      aoEscolher: (k) {
        setState(() => _atual = k);
        if (!largo) Navigator.of(context).maybePop();
      },
    );
    final corpo = KeyedSubtree(key: ValueKey(atual.chave), child: atual.pagina());
    if (largo) {
      return Scaffold(
        body: Row(children: [
          SizedBox(width: 264, child: menu),
          const VerticalDivider(width: 1),
          Expanded(child: SafeArea(child: corpo)),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: Cores.degradeCabecalho)),
        title: Row(children: [
          Image.asset('assets/logo.png', height: 38, semanticLabel: 'Logo Aviário Bom Jesus'),
          const SizedBox(width: 8),
          Flexible(child: Text(atual.titulo, overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Miniatura(sessao.usuario?.foto, icone: Icons.person, tamanho: 34, redonda: true),
          ),
        ],
      ),
      drawer: Drawer(width: 290, child: menu),
      body: corpo,
    );
  }
}

class _Menu extends StatelessWidget {
  final List<_Item> itens;
  final String atual;
  final ValueChanged<String> aoEscolher;
  const _Menu({required this.itens, required this.atual, required this.aoEscolher});

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<Sessao>();
    final u = sessao.usuario;
    final modulosVis = itens.where((i) => modulos.containsKey(i.chave)).toList();
    final extras = itens.where((i) => !modulos.containsKey(i.chave)).toList();
    Widget item(_Item i) {
      final sel = i.chave == atual;
      final soVer = modulos.containsKey(i.chave) && !sessao.pode(i.chave, editar);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: ListTile(
          dense: true,
          selected: sel,
          selectedTileColor: Colors.white.withValues(alpha: .16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          leading: Icon(i.icone, color: Colors.white),
          title: Text(i.titulo,
              style: TextStyle(color: Colors.white, fontWeight: sel ? FontWeight.w800 : FontWeight.w500, fontSize: 14.5)),
          trailing: soVer ? const Tooltip(message: 'Só visualização', child: Icon(Icons.visibility, size: 16, color: Colors.white70)) : null,
          onTap: () => aoEscolher(i.chave),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(gradient: Cores.degradeCabecalho),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              // Símbolo integrado ao degradê do menu, sem moldura nem borda.
              Image.asset('assets/logo.png', width: 64, height: 64, fit: BoxFit.contain, semanticLabel: 'Logo Aviário Bom Jesus'),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Aviário Bom Jesus', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('Painel 2.0', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
          if (u != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                Miniatura(u.foto, icone: Icons.person, tamanho: 36, redonda: true),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u.nome, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                    Text(u.rotuloPerfil, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          const Divider(color: Colors.white24, height: 1),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
              for (final i in modulosVis) item(i),
              const Padding(padding: EdgeInsets.symmetric(vertical: 6, horizontal: 16), child: Divider(color: Colors.white24, height: 1)),
              for (final i in extras) item(i),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                child: ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  leading: const Icon(Icons.switch_account, color: Colors.white),
                  title: const Text('Trocar usuário', style: TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: const Text('Sai deste usuário e entra outro (o caixa aberto continua aberto)', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                  onTap: () async {
                    final loja = context.read<Loja>();
                    await loja.auth.registrar(sessao.idUsuario, 'logout', 'Trocou de usuário');
                    sessao.encerrar();
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                child: ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  leading: const Icon(Icons.logout, color: Colors.white),
                  title: const Text('Sair', style: TextStyle(color: Colors.white, fontSize: 14.5)),
                  onTap: () async {
                    final loja = context.read<Loja>();
                    await loja.auth.registrar(sessao.idUsuario, 'logout', 'Saiu do sistema');
                    sessao.encerrar();
                  },
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
