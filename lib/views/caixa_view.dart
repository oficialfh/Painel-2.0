import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/caixa_viewmodel.dart';
import 'tema.dart';
import 'widgets.dart';

/// Caixa do dia: saldo, movimentos e lançamento de saídas (RF05).
class CaixaView extends StatefulWidget {
  const CaixaView({super.key});

  @override
  State<CaixaView> createState() => _CaixaViewState();
}

class _CaixaViewState extends State<CaixaView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<CaixaViewModel>().carregar());
  }

  Future<void> _novaSaida() async {
    final valor = TextEditingController();
    final desc = TextEditingController();
    String forma = 'dinheiro';
    String? erro;
    final vm = context.read<CaixaViewModel>();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Lançar saída',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(
                controller: valor,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor (R\$)')),
            const SizedBox(height: 10),
            TextField(
                controller: desc,
                maxLength: 120,
                decoration: const InputDecoration(
                    labelText: 'Descrição', hintText: 'Ex.: Compra fornecedor ração')),
            DropdownButtonFormField<String>(
              value: forma,
              decoration: const InputDecoration(labelText: 'Forma de pagamento'),
              items: [
                for (final f in formasPagamento)
                  DropdownMenuItem(value: f, child: Text(nomesPagamento[f]!)),
              ],
              onChanged: (v) => setModal(() => forma = v!),
            ),
            if (erro != null) ...[const SizedBox(height: 8), MensagemErro(erro!)],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                final nav = Navigator.of(c);
                final e = await vm.lancarSaida(
                  valor: Fmt.centavosDeTexto(valor.text),
                  descricao: desc.text,
                  formaPagamento: forma,
                );
                if (e == null) {
                  nav.pop();
                } else {
                  setModal(() => erro = e);
                }
              },
              child: const Text('Salvar saída'),
            ),
          ]),
        ),
      ),
    );
    valor.dispose();
    desc.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CaixaViewModel>();
    return Scaffold(
      appBar: Cabecalho(
        titulo: 'Caixa',
        subtitulo: 'Hoje · ${Fmt.data(DateTime.now())}',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Cores.borda),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Saldo de hoje', style: TextStyle(color: Cores.textoSec)),
              Text(Fmt.moeda(vm.resumo.saldo),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              Text(
                  '▲ Entradas: ${Fmt.moeda(vm.resumo.entradas)}   ▼ Saídas: ${Fmt.moeda(vm.resumo.saidas)}'),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('Movimentos do dia',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          if (vm.movimentos.isEmpty)
            const Text('Nenhum movimento hoje.', style: TextStyle(color: Cores.textoSec)),
          for (final m in vm.movimentos)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Cores.borda),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                leading: Icon(m.entrada ? Icons.arrow_upward : Icons.arrow_downward,
                    color: m.entrada ? Cores.verde : Cores.perigo),
                title: Text(m.descricao),
                subtitle: Text(
                    '${m.entrada ? 'Entrada' : 'Saída'} · ${nomesPagamento[m.formaPagamento]} · ${Fmt.dataHora(m.dataHora)}'),
                trailing: Text(
                  '${m.entrada ? '+' : '−'} ${Fmt.moeda(m.valor)}',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: m.entrada ? Cores.verde : Cores.perigo),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton.icon(
            onPressed: _novaSaida,
            icon: const Icon(Icons.remove_circle_outline),
            label: const Text('Lançar saída'),
          ),
        ),
      ),
    );
  }
}
