import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../tema.dart';
import '../widgets.dart';

/// Estoque: posição atual, movimentações, ajustes/perdas e inventário.
class EstoquePage extends StatelessWidget {
  const EstoquePage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = context.watch<Loja>().sessao.pode('estoque', editar);
    return Abas(
      cabecalho: const CabecalhoPagina('Estoque', subtitulo: 'Posição, movimentações, perdas e inventário'),
      abas: [
        ('Posição', Icons.inventory_outlined, const _Posicao()),
        ('Movimentações', Icons.swap_vert, const _Movimentacoes()),
        if (pode) ('Inventário', Icons.fact_check_outlined, const _Inventario()),
      ],
    );
  }
}

Future<void> abrirAjuste(BuildContext context, Produto p) => abrirFormulario(context,
    titulo: 'Ajustar estoque', corpo: (c) => _FormAjuste(produto: p));

class _Posicao extends StatefulWidget {
  const _Posicao();
  @override
  State<_Posicao> createState() => _PosicaoState();
}

class _PosicaoState extends State<_Posicao> {
  String _situacao = 'todos';
  String _texto = '';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('estoque', editar);
    return Dados<(Map<String, num>, List<Produto>)>(
      chave: (loja.versao, _situacao, _texto),
      carregar: () async =>
          (await loja.produtos.resumoEstoque(), await loja.produtos.listar(situacao: _situacao, texto: _texto)),
      construir: (context, d) {
        final (r, lista) = d;
        final hoje = loja.agora();
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          Grade(larguraMinima: 180, children: [
            Kpi(rotulo: 'Produtos ativos', valor: '${r['itens'] ?? 0}', icone: Icons.inventory_2_outlined),
            Kpi(rotulo: 'Valor em estoque (custo)', valor: Fmt.moeda(r['valor_custo'] ?? 0), icone: Icons.savings_outlined, cor: Cores.azul),
            Kpi(rotulo: 'Valor em estoque (venda)', valor: Fmt.moeda(r['valor_venda'] ?? 0), icone: Icons.sell_outlined, cor: Cores.serie[4]),
            Kpi(rotulo: 'Para repor', valor: '${r['baixos'] ?? 0}', icone: Icons.warning_amber, cor: Cores.alerta,
                detalhe: '${r['zerados'] ?? 0} zerados'),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 280,
              child: TextField(
                decoration: const InputDecoration(labelText: 'Buscar produto', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _texto = v),
              ),
            ),
            for (final (k, t) in const [
              ('todos', 'Todos'),
              ('baixo', 'Estoque baixo'),
              ('zerado', 'Zerados'),
              ('vencendo', 'Perto da validade'),
            ])
              ChoiceChip(label: Text(t), selected: _situacao == k, onSelected: (_) => setState(() => _situacao = k)),
          ]),
          const SizedBox(height: 12),
          if (lista.isEmpty) const Vazio('Nenhum produto nesta situação.'),
          for (final p in lista)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Miniatura(p.foto),
                title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([
                  rotulo(formasVenda, p.formaVenda),
                  'mín. ${Fmt.qtd(p.estoqueMinimo)}',
                  if (p.localizacao != null) p.localizacao!,
                  if (p.dataValidade != null) 'validade ${Fmt.data(p.dataValidade!)}',
                ].join(' · ')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${Fmt.qtd(p.quantidade)} ${p.granel ? 'kg' : 'un'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (p.quantidade <= 0)
                      const Selo('Zerado', tipo: 'perigo')
                    else if (p.estoqueBaixo)
                      const Selo('Baixo', tipo: 'atencao')
                    else if ((p.diasParaVencer(hoje) ?? 999) <= 30)
                      const Selo('Vencendo', tipo: 'atencao')
                    else
                      const Selo('OK', tipo: 'ok'),
                  ]),
                  if (pode)
                    IconButton(tooltip: 'Ajustar / registrar perda', icon: const Icon(Icons.tune), onPressed: () => abrirAjuste(context, p)),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _FormAjuste extends StatefulWidget {
  final Produto produto;
  const _FormAjuste({required this.produto});
  @override
  State<_FormAjuste> createState() => _FormAjusteState();
}

class _FormAjusteState extends State<_FormAjuste> {
  final _form = GlobalKey<FormState>();
  final _qtd = TextEditingController();
  final _motivo = TextEditingController();
  String _tipo = 'perda';

  @override
  Widget build(BuildContext context) {
    final p = widget.produto;
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Miniatura(p.foto),
          title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Em estoque: ${Fmt.qtd(p.quantidade)} ${p.granel ? 'kg' : 'un'}'),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'perda', label: Text('Perda / avaria'), icon: Icon(Icons.broken_image_outlined)),
            ButtonSegment(value: 'vencido', label: Text('Vencido'), icon: Icon(Icons.event_busy)),
            ButtonSegment(value: 'ajuste', label: Text('Ajuste (+/−)'), icon: Icon(Icons.exposure)),
          ],
          selected: {_tipo},
          onSelectionChanged: (s) => setState(() => _tipo = s.first),
        ),
        const SizedBox(height: 12),
        CampoNumero(_qtd, _tipo == 'ajuste' ? 'Quantidade (use − para diminuir)' : 'Quantidade perdida', sufixo: p.granel ? 'kg' : 'un'),
        const SizedBox(height: 12),
        TextFormField(
          controller: _motivo,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Motivo', helperText: 'Ex.: pacote rasgado, contagem, ração úmida'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o motivo' : null,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.check),
          label: const Text('Registrar'),
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final loja = context.read<Loja>();
            final ok = await executar(
                context, () => loja.produtos.ajustar(p.id!, _tipo, Fmt.numeroDeTexto(_qtd.text) ?? 0, _motivo.text),
                sucesso: 'Estoque atualizado.');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

class _Movimentacoes extends StatefulWidget {
  const _Movimentacoes();
  @override
  State<_Movimentacoes> createState() => _MovimentacoesState();
}

class _MovimentacoesState extends State<_Movimentacoes> {
  late Periodo _periodo = Periodo.ultimosDias(context.read<Loja>().agora(), 30);

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SeletorPeriodo(periodo: _periodo, hoje: loja.agora(), aoMudar: (p) => setState(() => _periodo = p)),
        ),
      ),
      Expanded(
        child: Dados<List<Map<String, Object?>>>(
          chave: (loja.versao, _periodo.inicio, _periodo.fim),
          carregar: () => loja.produtos.movimentacoes(periodo: _periodo, limite: 1000),
          construir: (context, movs) => movs.isEmpty
              ? const Vazio('Nenhuma movimentação no período.', icone: Icons.swap_vert)
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: movs.length,
                  itemBuilder: (context, i) {
                    final m = movs[i];
                    final q = (m['quantidade'] as num).toDouble();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        leading: Icon(q >= 0 ? Icons.arrow_downward : Icons.arrow_upward, color: q >= 0 ? Cores.verde : Cores.perigo),
                        title: Text('${m['produto']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([
                          rotulo(tiposMovimentoEstoque, m['tipo'] as String),
                          Fmt.dataHora(DateTime.parse(m['data_hora'] as String)),
                          if (m['motivo'] != null) '${m['motivo']}',
                          if (m['usuario'] != null) 'por ${m['usuario']}',
                        ].join(' · ')),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('${q >= 0 ? '+' : ''}${Fmt.qtd(q)}',
                              style: TextStyle(fontWeight: FontWeight.w800, color: q >= 0 ? Cores.verde : Cores.perigo)),
                          Text('saldo ${Fmt.qtd(m['saldo'] as num)}', style: const TextStyle(fontSize: 11.5, color: Cores.textoSec)),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

class _Inventario extends StatefulWidget {
  const _Inventario();
  @override
  State<_Inventario> createState() => _InventarioState();
}

class _InventarioState extends State<_Inventario> {
  final Map<int, TextEditingController> _contado = {};
  String _texto = '';

  @override
  void dispose() {
    for (final c in _contado.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    return Dados<List<Produto>>(
      chave: (loja.versao, _texto),
      carregar: () => loja.produtos.listar(texto: _texto, comFoto: false),
      construir: (context, lista) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        const Text('Conte o que existe na loja e digite a quantidade. Só os produtos preenchidos são ajustados; '
            'a diferença vira um ajuste de inventário no histórico.', style: TextStyle(color: Cores.textoSec)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              decoration: const InputDecoration(labelText: 'Buscar produto', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => _texto = v),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: const Icon(Icons.fact_check),
            label: const Text('Aplicar contagem'),
            onPressed: () async {
              final preenchidos = {
                for (final e in _contado.entries)
                  if (Fmt.numeroDeTexto(e.value.text) != null) e.key: Fmt.numeroDeTexto(e.value.text)!,
              };
              if (preenchidos.isEmpty) {
                mostrarMensagem(context, 'Digite a quantidade contada de pelo menos um produto.', erro: true);
                return;
              }
              final ok = await executar(context, () async {
                for (final e in preenchidos.entries) {
                  await loja.produtos.inventariar(e.key, e.value);
                }
              }, sucesso: 'Inventário aplicado em ${preenchidos.length} produtos.');
              if (ok) {
                for (final c in _contado.values) {
                  c.clear();
                }
              }
            },
          ),
        ]),
        const SizedBox(height: 10),
        for (final p in lista)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(
                child: Text('${p.nome} (${rotulo(formasVenda, p.formaVenda)})', maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              SizedBox(width: 90, child: Text('Sistema: ${Fmt.qtd(p.quantidade)}', style: const TextStyle(color: Cores.textoSec, fontSize: 12.5))),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _contado.putIfAbsent(p.id!, () => TextEditingController()),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Contado'),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
