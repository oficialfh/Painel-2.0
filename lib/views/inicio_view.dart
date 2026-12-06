import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../utils/formatters.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/caixa_viewmodel.dart';
import '../viewmodels/estoque_viewmodel.dart';
import 'caixa_view.dart';
import 'clientes_view.dart';
import 'estoque_view.dart';
import 'nova_venda_view.dart';
import 'resultado_view.dart';
import 'tema.dart';
import 'widgets.dart';

/// Tela 1 — Início: saldo do dia, resumo de alertas e acesso à Nova venda.
class InicioView extends StatefulWidget {
  const InicioView({super.key});

  @override
  State<InicioView> createState() => _InicioViewState();
}

class _InicioViewState extends State<InicioView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recarregar());
  }

  Future<void> _recarregar() async {
    await context.read<CaixaViewModel>().carregar();
    if (!mounted) return;
    await context.read<EstoqueViewModel>().carregar();
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => tela));
    if (mounted) await _recarregar();
  }

  @override
  Widget build(BuildContext context) {
    final caixa = context.watch<CaixaViewModel>();
    final estoque = context.watch<EstoqueViewModel>();
    final hoje = DateTime.now();

    return Scaffold(
      appBar: Cabecalho(
        titulo: 'Aviário Bom Jesus',
        subtitulo: '${Fmt.data(hoje)} · Início',
        logoGrande: true,
        acaoDireita: BotaoCabecalho(
          icone: Icons.logout,
          rotulo: 'Sair',
          onPressed: () => context.read<AuthViewModel>().sair(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _recarregar,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            _CardSaldo(
              saldo: caixa.resumo.saldo,
              entradas: caixa.resumo.entradas,
              saidas: caixa.resumo.saidas,
            ),
            const SizedBox(height: 14),
            const Text('Atenção',
                style: TextStyle(color: Cores.textoSec, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            _CardAlerta(
              key: const Key('alertaEstoque'),
              icone: Icons.warning_amber_rounded,
              titulo: estoque.alertasEstoque.isEmpty
                  ? 'Nenhum produto com estoque baixo'
                  : '${estoque.alertasEstoque.length} produtos com estoque baixo',
              detalhe: estoque.alertasEstoque.take(3).map((p) => p.nome).join(', '),
              cor: Cores.alerta,
              fundo: Cores.alertaFundo,
              borda: Cores.alertaBorda,
              onTap: () => _abrir(const ResultadoView()),
            ),
            const SizedBox(height: 10),
            _CardAlerta(
              key: const Key('alertaValidade'),
              icone: Icons.alarm,
              titulo: estoque.alertasValidade.isEmpty
                  ? 'Nenhum produto vencendo em 30 dias'
                  : '${estoque.alertasValidade.length} produtos vencendo em até 30 dias',
              detalhe: estoque.alertasValidade.take(3).map((p) => p.nome).join(', '),
              cor: Cores.perigoTexto,
              fundo: Cores.perigoFundo,
              borda: Cores.perigoBorda,
              onTap: () => _abrir(const ResultadoView()),
            ),
            const SizedBox(height: 14),
            const Text('Menu',
                style: TextStyle(color: Cores.textoSec, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(children: [
              _BotaoMenu(
                  icone: Icons.inventory_2_outlined,
                  rotulo: 'Estoque',
                  onTap: () => _abrir(const EstoqueView())),
              const SizedBox(width: 10),
              _BotaoMenu(
                  icone: Icons.payments_outlined,
                  rotulo: 'Caixa',
                  onTap: () => _abrir(const CaixaView())),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _BotaoMenu(
                  icone: Icons.groups_outlined,
                  rotulo: 'Clientes',
                  onTap: () => _abrir(const ClientesView())),
              const SizedBox(width: 10),
              _BotaoMenu(
                  icone: Icons.bar_chart,
                  rotulo: 'Relatórios',
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Relatórios chegam na próxima versão.')))),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton.icon(
            key: const Key('botaoNovaVenda'),
            onPressed: () => _abrir(const NovaVendaView()),
            icon: const Icon(Icons.add, size: 26),
            label: const Text('Nova venda'),
          ),
        ),
      ),
    );
  }
}

class _CardSaldo extends StatelessWidget {
  final int saldo, entradas, saidas;
  const _CardSaldo({required this.saldo, required this.entradas, required this.saidas});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
          side: const BorderSide(color: Cores.borda),
          borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Saldo de hoje',
              style: TextStyle(color: Cores.textoSec, fontSize: 15)),
          Text(Fmt.moeda(saldo),
              key: const Key('saldoHoje'),
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Wrap(spacing: 16, children: [
            Text('▲ Entradas: ${Fmt.moeda(entradas)}',
                style: const TextStyle(color: Cores.verde, fontWeight: FontWeight.w600)),
            Text('▼ Saídas: ${Fmt.moeda(saidas)}',
                style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w600)),
          ]),
        ]),
      ),
    );
  }
}

class _CardAlerta extends StatelessWidget {
  final IconData icone;
  final String titulo, detalhe;
  final Color cor, fundo, borda;
  final VoidCallback onTap;

  const _CardAlerta({
    super.key,
    required this.icone,
    required this.titulo,
    required this.detalhe,
    required this.cor,
    required this.fundo,
    required this.borda,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$titulo. $detalhe. Ver lista',
      child: Material(
        color: fundo,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: borda, width: 2),
            borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Icon(icone, color: cor, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titulo,
                        style: TextStyle(
                            color: cor, fontSize: 16, fontWeight: FontWeight.w700)),
                    if (detalhe.isNotEmpty)
                      Text(detalhe, style: TextStyle(color: cor, fontSize: 13)),
                  ]),
                ),
                Text('Ver ›', style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BotaoMenu extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback onTap;
  const _BotaoMenu({required this.icone, required this.rotulo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: rotulo,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
              side: const BorderSide(color: Cores.borda, width: 2),
              borderRadius: BorderRadius.circular(14)),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 84,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icone, color: Cores.verde, size: 28),
                const SizedBox(height: 4),
                Text(rotulo,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
