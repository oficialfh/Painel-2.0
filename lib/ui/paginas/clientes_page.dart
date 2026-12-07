import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../tema.dart';
import '../widgets.dart';

/// Clientes: cadastro com foto, fiado (contas a receber), histórico de
/// compras, aniversariantes, clientes sumidos e anonimização (LGPD).
class ClientesPage extends StatefulWidget {
  const ClientesPage({super.key});

  @override
  State<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends State<ClientesPage> {
  String _t = '';
  String _sit = 'todos';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('clientes', editar);
    return Column(children: [
      CabecalhoPagina('Clientes', subtitulo: 'Cadastro, fiado e histórico de compras', acoes: [
        if (pode)
          FilledButton.icon(icon: const Icon(Icons.person_add), label: const Text('Novo cliente'), onPressed: () => _form(context, null)),
      ]),
      Dados<int>(
        chave: loja.versao,
        carregar: () async => (await loja.config.carregar()).diasRecompra,
        construir: (context, dias) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 300,
              child: TextField(
                decoration: const InputDecoration(labelText: 'Buscar nome ou telefone', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _t = v),
              ),
            ),
            for (final (k, t) in [
              ('todos', 'Todos'),
              ('devedores', 'Com fiado em aberto'),
              ('aniversariantes', 'Aniversariantes do mês'),
              ('recompra', 'Aviso de recompra: sem comprar há $dias dias'),
            ])
              ChoiceChip(label: Text(t), selected: _sit == k, onSelected: (_) => setState(() => _sit = k)),
            if (loja.sessao.master)
              OutlinedButton.icon(
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text('Dias do aviso: $dias'),
                onPressed: () => _definirDias(context, dias),
              ),
          ]),
        ),
      ),
      Expanded(
        child: Dados<(List<Cliente>, Map<int, DateTime>)>(
          chave: (loja.versao, _t, _sit),
          carregar: () async {
            final dias = (await loja.config.carregar()).diasRecompra;
            return (await loja.clientes.listar(filtro: _t, situacao: _sit, diasRecompra: dias), await loja.clientes.ultimasCompras());
          },
          construir: (context, d) => d.$1.isEmpty
              ? const Vazio('Nenhum cliente encontrado.', icone: Icons.people_alt_outlined)
              : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                  Text('${d.$1.length} clientes', style: const TextStyle(color: Cores.textoSec)),
                  const SizedBox(height: 6),
                  for (final c in d.$1)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: Cores.okFundo, child: Icon(Icons.person, color: Cores.verde)),
                        title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          if (c.telefone != null) c.telefone!,
                          if (c.animais != null) c.animais!,
                          if (c.nascimento != null) 'aniversário ${Fmt.data(c.nascimento!).substring(0, 5)}',
                          if (d.$2[c.id] != null) 'última compra ${Fmt.data(d.$2[c.id]!)}',
                        ].join(' · ')),
                        trailing: d.$2[c.id] == null
                            ? const Icon(Icons.chevron_right)
                            : Builder(builder: (_) {
                                final dias = loja.agora().difference(d.$2[c.id]!).inDays;
                                return Selo('há $dias dias', tipo: _sit == 'recompra' ? 'atencao' : 'info');
                              }),
                        onTap: () async {
                          final completo = await loja.clientes.buscar(c.id!);
                          if (completo != null && context.mounted) {
                            await abrirFormulario(context, titulo: completo.nome, corpo: (_) => _Detalhe(id: completo.id!));
                          }
                        },
                      ),
                    ),
                ]),
        ),
      ),
    ]);
  }
}

Future<void> _definirDias(BuildContext context, int atual) async {
  final loja = context.read<Loja>();
  final ctrl = TextEditingController(text: '$atual');
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Aviso de recompra'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Avisar quando o cliente ficar sem comprar por quantos dias?'),
        const SizedBox(height: 12),
        TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dias', suffixText: 'dias')),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final d in [7, 15, 30, 45, 60, 90]) ActionChip(label: Text('$d'), onPressed: () => ctrl.text = '$d'),
        ]),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await executar(context, () => loja.config.salvarDiasRecompra(int.tryParse(ctrl.text.trim()) ?? 0), sucesso: 'Aviso de recompra atualizado.');
}

Future<void> _form(BuildContext context, Cliente? c) =>
    abrirFormulario(context, titulo: c == null ? 'Novo cliente' : 'Editar cliente', corpo: (_) => _Form(c: c));

class _Detalhe extends StatelessWidget {
  final int id;
  const _Detalhe({required this.id});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('clientes', editar);
    return Dados<(Cliente?, Map<String, Object?>, List<Venda>, List<Map<String, Object?>>, List<Conta>)>(
      chave: loja.versao,
      carregar: () async => (
        await loja.clientes.buscar(id),
        await loja.clientes.resumo(id),
        await loja.clientes.historico(id),
        await loja.clientes.produtosMaisComprados(id),
        (await loja.contas.listar(tipo: 'receber')).where((c) => c.idCliente == id).toList(),
      ),
      construir: (context, d) {
        final (c, r, vendas, prods, fiado) = d;
        if (c == null) return const Vazio('Cliente não encontrado.');
        final hoje = loja.agora();
        return ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Miniatura(c.foto, icone: Icons.person, tamanho: 72, redonda: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                if (c.telefone != null) Text(c.telefone!),
                Text('Cliente desde ${Fmt.data(c.criadoEm)}${c.consenteContato ? ' · aceita contato' : ''}',
                    style: const TextStyle(color: Cores.textoSec, fontSize: 12.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Grade(larguraMinima: 150, children: [
            Kpi(rotulo: 'Compras', valor: '${r['compras'] ?? 0}', icone: Icons.shopping_bag_outlined),
            Kpi(rotulo: 'Total comprado', valor: Fmt.moeda(r['total'] as num? ?? 0), icone: Icons.payments_outlined, cor: Cores.azul),
            Kpi(rotulo: 'Fiado em aberto', valor: Fmt.moeda(r['devedor'] as num? ?? 0), icone: Icons.schedule,
                cor: (r['devedor'] as num? ?? 0) > 0 ? Cores.perigo : Cores.verde,
                detalhe: c.limiteCredito > 0 ? 'Limite ${Fmt.moeda(c.limiteCredito)}' : null),
          ]),
          if (c.animais != null) LinhaValor('Animais', c.animais!),
          if (c.endereco != null) LinhaValor('Endereço', c.endereco!),
          if (c.documento != null) LinhaValor('CPF', c.documento!),
          if (c.observacao != null) LinhaValor('Observação', c.observacao!),
          if (fiado.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Fiado / a receber', style: TextStyle(fontWeight: FontWeight.w800)),
            for (final f in fiado)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(f.descricao, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('Vence ${Fmt.data(f.vencimento)}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(Fmt.moeda(f.saldo), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Selo(f.situacao(hoje), tipo: Selo.tipoDaSituacao(f.situacao(hoje))),
                  ]),
                  if (loja.sessao.pode('contas', editar))
                    IconButton(tooltip: 'Receber', icon: const Icon(Icons.price_check, color: Cores.verde), onPressed: () => receberConta(context, f)),
                ]),
              ),
          ],
          if (prods.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('O que mais compra', style: TextStyle(fontWeight: FontWeight.w800)),
            for (final p in prods) LinhaValor('${p['nome']}', '${Fmt.qtd(p['qtd'] as num)} · ${Fmt.moeda(p['total'] as num)}'),
          ],
          const SizedBox(height: 12),
          const Text('Últimas compras', style: TextStyle(fontWeight: FontWeight.w800)),
          if (vendas.isEmpty) const Vazio('Nenhuma compra registrada.'),
          for (final v in vendas.take(30))
            LinhaValor(
                '${Fmt.data(v.dataHora)} · ${rotulo(formasPagamentoVenda, v.formaPagamento)}${v.status == 'cancelada' ? ' (cancelada)' : ''}',
                Fmt.moeda(v.valorTotal)),
          const SizedBox(height: 16),
          if (pode)
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Editar'),
                onPressed: () {
                  Navigator.pop(context);
                  _form(context, c);
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.archive_outlined),
                label: const Text('Desativar'),
                onPressed: () async {
                  if (!await confirmar(context, 'Desativar cliente', 'O cliente sai da lista. As vendas são mantidas.', ok: 'Desativar')) return;
                  if (!context.mounted) return;
                  final ok = await executar(context, () => loja.clientes.desativar(c.id!), sucesso: 'Cliente desativado.');
                  if (ok && context.mounted) Navigator.pop(context);
                },
              ),
              if (loja.sessao.master)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Cores.perigo),
                  icon: const Icon(Icons.privacy_tip_outlined),
                  label: const Text('Anonimizar (LGPD)'),
                  onPressed: () async {
                    if (!await confirmar(
                        context,
                        'Anonimizar cliente',
                        'Apaga nome, telefone, foto e demais dados pessoais. As vendas continuam no histórico sem identificar a pessoa. '
                            'Não é possível desfazer.',
                        ok: 'Anonimizar',
                        perigo: true)) {
                      return;
                    }
                    if (!context.mounted) return;
                    final ok = await executar(context, () => loja.clientes.anonimizar(c.id!), sucesso: 'Dados pessoais removidos.');
                    if (ok && context.mounted) Navigator.pop(context);
                  },
                ),
            ]),
        ]);
      },
    );
  }
}

/// Recebe (baixa) uma conta a receber, total ou parcial.
Future<void> receberConta(BuildContext context, Conta c) async {
  final loja = context.read<Loja>();
  final valor = TextEditingController(text: (c.saldo / 100).toStringAsFixed(2).replaceAll('.', ','));
  final juros = TextEditingController();
  var forma = c.tipo == 'receber' ? 'dinheiro' : 'pix';
  final formas = c.tipo == 'receber'
      ? Map.fromEntries(formasPagamentoVenda.entries.where((e) => formasParteMisto.contains(e.key) || e.key == 'credito_parcelado'))
      : Map.fromEntries(formasPagamentoSaida.entries.where((e) => !['caixa_estoque', 'nao_informado'].contains(e.key)));
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text(c.tipo == 'receber' ? 'Registrar recebimento' : 'Registrar pagamento'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(c.descricao),
            const SizedBox(height: 4),
            Text('Saldo: ${Fmt.moeda(c.saldo)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            CampoMoeda(valor, 'Valor ${c.tipo == 'receber' ? 'recebido' : 'pago'} (pode ser parcial)'),
            const SizedBox(height: 12),
            CampoMoeda(juros, 'Juros / multa incluídos no valor (opcional)', obrigatorio: false),
            const SizedBox(height: 12),
            Escolha(rotulo: 'Forma', valor: forma, opcoes: formas, aoMudar: (v) => set(() => forma = v ?? forma)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Confirmar')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await executar(
    context,
    () => loja.contas.baixar(c.id!,
        valor: Fmt.centavosDeTexto(valor.text) ?? 0, formaPagamento: forma, juros: Fmt.centavosDeTexto(juros.text) ?? 0),
    sucesso: c.tipo == 'receber' ? 'Recebimento registrado.' : 'Pagamento registrado.',
  );
}

class _Form extends StatefulWidget {
  final Cliente? c;
  const _Form({this.c});
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final _form = GlobalKey<FormState>();
  late final c = widget.c;
  late final _nome = TextEditingController(text: c?.nome);
  late final _tel = TextEditingController(text: c?.telefone);
  late final _doc = TextEditingController(text: c?.documento);
  late final _end = TextEditingController(text: c?.endereco);
  late final _animais = TextEditingController(text: c?.animais);
  late final _obs = TextEditingController(text: c?.observacao);
  late final _limite = TextEditingController(text: (c?.limiteCredito ?? 0) == 0 ? '' : (c!.limiteCredito / 100).toStringAsFixed(2).replaceAll('.', ','));
  late DateTime? _nasc = c?.nascimento;
  late bool _consente = c?.consenteContato ?? false;
  late Uint8List? _foto = c?.foto;

  String? _v(TextEditingController t) => t.text.trim().isEmpty ? null : t.text.trim();

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        EditorFoto(foto: _foto, redonda: true, icone: Icons.person, aoMudar: (f) => setState(() => _foto = f)),
        const SizedBox(height: 14),
        TextFormField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome'), validator: (v) => Validadores.texto(v, campo: 'o nome')),
        const SizedBox(height: 12),
        Grade(larguraMinima: 220, espaco: 12, children: [
          TextFormField(
            controller: _tel,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Telefone / WhatsApp'),
            validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[0-9()\-+ ]{8,20}$').hasMatch(v!.trim()) ? null : 'Ex.: (41) 99999-0000',
          ),
          CampoData(rotulo: 'Data de nascimento', valor: _nasc, aoMudar: (d) => setState(() => _nasc = d)),
          TextFormField(controller: _doc, decoration: const InputDecoration(labelText: 'CPF (opcional)')),
          CampoMoeda(_limite, 'Limite de fiado (opcional)', obrigatorio: false),
        ]),
        const SizedBox(height: 12),
        TextFormField(controller: _end, maxLength: 120, decoration: const InputDecoration(labelText: 'Endereço (opcional)')),
        TextFormField(controller: _animais, maxLength: 120, decoration: const InputDecoration(labelText: 'Animais', helperText: 'Ex.: 2 calopsitas, 1 cão (Thor)')),
        TextFormField(controller: _obs, maxLength: 120, decoration: const InputDecoration(labelText: 'Observação')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _consente,
          title: const Text('Aceita receber contato (WhatsApp/promoções)'),
          subtitle: const Text('Consentimento exigido pela LGPD'),
          onChanged: (v) => setState(() => _consente = v),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Salvar'),
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final loja = context.read<Loja>();
            final ok = await executar(
              context,
              () => loja.clientes.salvar(Cliente(
                id: c?.id,
                nome: _nome.text.trim(),
                telefone: _v(_tel),
                documento: _v(_doc),
                endereco: _v(_end),
                animais: _v(_animais),
                observacao: _v(_obs),
                nascimento: _nasc,
                limiteCredito: Fmt.centavosDeTexto(_limite.text) ?? 0,
                consenteContato: _consente,
                foto: _foto,
                criadoEm: c?.criadoEm ?? loja.agora(),
              )),
              sucesso: 'Cliente salvo.',
            );
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}
