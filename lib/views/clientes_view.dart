import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cliente.dart';
import '../models/venda.dart';
import '../utils/formatters.dart';
import '../viewmodels/cliente_viewmodel.dart';
import 'tema.dart';
import 'widgets.dart';

/// Lista de clientes com busca (pedido da rodada 1).
class ClientesView extends StatefulWidget {
  const ClientesView({super.key});

  @override
  State<ClientesView> createState() => _ClientesViewState();
}

class _ClientesViewState extends State<ClientesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<ClienteViewModel>().carregar());
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ClienteViewModel>();
    return Scaffold(
      appBar: Cabecalho(
        titulo: 'Clientes',
        subtitulo: '${vm.clientes.length} cadastrados',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Buscar por nome ou telefone',
              prefixIcon: Icon(Icons.search),
              counterText: '',
            ),
            onChanged: (t) => vm.carregar(filtro: t),
          ),
          const SizedBox(height: 10),
          if (vm.clientes.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nenhum cliente cadastrado. Toque em "Cadastrar cliente".',
                  style: TextStyle(color: Cores.textoSec)),
            ),
          for (final c in vm.clientes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Cores.borda),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                minVerticalPadding: 12,
                leading: CircleAvatar(
                  backgroundColor: Cores.okFundo,
                  child: Text(c.nome.characters.first.toUpperCase(),
                      style: const TextStyle(
                          color: Cores.verde, fontWeight: FontWeight.w800)),
                ),
                title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(c.telefone ?? 'Sem telefone'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ClienteDetalheView(cliente: c))),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: FilledButton.icon(
            key: const Key('botaoCadastrarCliente'),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const FormClienteView())),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Cadastrar cliente'),
          ),
        ),
      ),
    );
  }
}

/// Detalhe do cliente: resumo e histórico de compras.
class ClienteDetalheView extends StatelessWidget {
  final Cliente cliente;
  const ClienteDetalheView({super.key, required this.cliente});

  @override
  Widget build(BuildContext context) {
    final vm = context.read<ClienteViewModel>();
    return Scaffold(
      appBar: Cabecalho(
        titulo: cliente.nome,
        subtitulo: cliente.telefone ?? 'Cliente',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: FutureBuilder(
        future: Future.wait([vm.resumo(cliente.id!), vm.historico(cliente.id!)]),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final resumo = snap.data![0] as ResumoCliente;
          final vendas = snap.data![1] as List<Venda>;
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Row(children: [
                _Indicador(rotulo: 'Compras', valor: '${resumo.compras}'),
                const SizedBox(width: 8),
                _Indicador(rotulo: 'Total gasto', valor: Fmt.moeda(resumo.totalGasto)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _Indicador(rotulo: 'Ticket médio', valor: Fmt.moeda(resumo.ticketMedio)),
                const SizedBox(width: 8),
                _Indicador(
                    rotulo: 'Última compra',
                    valor: resumo.ultimaCompra == null
                        ? '—'
                        : Fmt.data(resumo.ultimaCompra!)),
              ]),
              if (cliente.observacao != null) ...[
                const SizedBox(height: 10),
                Text('Observação: ${cliente.observacao}',
                    style: const TextStyle(color: Cores.textoSec)),
              ],
              const SizedBox(height: 14),
              const Text('Histórico de compras',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (vendas.isEmpty)
                const Text('Nenhuma compra registrada para este cliente.',
                    style: TextStyle(color: Cores.textoSec)),
              for (final v in vendas)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Cores.borda),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    leading: Icon(
                        v.status == 'cancelada' ? Icons.block : Icons.receipt_long,
                        color: v.status == 'cancelada' ? Cores.perigo : Cores.verde),
                    title: Text('Venda #${v.id} · ${Fmt.moeda(v.valorTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${Fmt.dataHora(v.dataHora)} · ${nomesPagamento[v.formaPagamento]}'
                        '${v.status == 'cancelada' ? ' · Cancelada' : ''}'),
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => FormClienteView(cliente: cliente))),
            icon: const Icon(Icons.edit),
            label: const Text('Editar cliente'),
          ),
        ),
      ),
    );
  }
}

class _Indicador extends StatelessWidget {
  final String rotulo, valor;
  const _Indicador({required this.rotulo, required this.valor});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Cores.borda),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rotulo, style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
            const SizedBox(height: 2),
            Text(valor, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

/// Cadastro/edição de cliente.
class FormClienteView extends StatefulWidget {
  final Cliente? cliente;
  const FormClienteView({super.key, this.cliente});

  @override
  State<FormClienteView> createState() => _FormClienteViewState();
}

class _FormClienteViewState extends State<FormClienteView> {
  late final TextEditingController _nome =
      TextEditingController(text: widget.cliente?.nome ?? '');
  late final TextEditingController _tel =
      TextEditingController(text: widget.cliente?.telefone ?? '');
  late final TextEditingController _obs =
      TextEditingController(text: widget.cliente?.observacao ?? '');
  Map<String, String> _erros = {};

  @override
  void dispose() {
    _nome.dispose();
    _tel.dispose();
    _obs.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final vm = context.read<ClienteViewModel>();
    final nav = Navigator.of(context);
    final erros = await vm.salvar(
      id: widget.cliente?.id,
      nome: _nome.text,
      telefone: _tel.text,
      observacao: _obs.text,
      criadoEm: widget.cliente?.criadoEm,
    );
    if (!mounted) return;
    setState(() => _erros = erros);
    if (erros.isEmpty) {
      nav.pop();
      if (widget.cliente != null) nav.pop(); // volta para a lista após editar
    }
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.cliente != null;
    return Scaffold(
      appBar: Cabecalho(
        titulo: editando ? 'Editar cliente' : 'Novo cliente',
        acaoEsquerda: BotaoCabecalho(
          icone: Icons.chevron_left,
          rotulo: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('campoNomeCliente'),
            controller: _nome,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration:
                InputDecoration(labelText: 'Nome do cliente', errorText: _erros['nome']),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _tel,
            maxLength: 20,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Telefone (opcional)',
              helperText: 'Peça autorização do cliente antes de salvar o telefone.',
              errorText: _erros['telefone'],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _obs,
            maxLength: 120,
            decoration: InputDecoration(
              labelText: 'Observação (opcional)',
              hintText: 'Ex.: cria calopsitas, prefere ração X',
              errorText: _erros['observacao'],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('botaoSalvarCliente'),
            onPressed: _salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar'),
          ),
          if (editando) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final vm = context.read<ClienteViewModel>();
                final nav = Navigator.of(context);
                await vm.desativar(widget.cliente!.id!);
                nav.popUntil((r) => r.isFirst);
              },
              icon: const Icon(Icons.person_off_outlined),
              label: const Text('Desativar cliente'),
            ),
          ],
        ],
      ),
    );
  }
}
