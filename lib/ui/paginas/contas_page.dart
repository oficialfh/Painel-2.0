import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../seletores.dart';
import '../tema.dart';
import '../widgets.dart';
import 'clientes_page.dart' show receberConta;

/// Contas a pagar e a receber: parcelas, recorrentes, baixa total/parcial
/// e calendário de vencimentos.
class ContasPage extends StatelessWidget {
  const ContasPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('contas', editar);
    return Abas(
      cabecalho: CabecalhoPagina('Contas a pagar e a receber', subtitulo: 'Prazos, parcelas e recebimentos', acoes: [
        if (pode)
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Nova conta'),
            onPressed: () => abrirFormulario(context, titulo: 'Nova conta', corpo: (_) => const _FormConta()),
          ),
      ]),
      abas: const [
        ('A receber', Icons.call_received, _Lista(tipo: 'receber')),
        ('A pagar', Icons.call_made, _Lista(tipo: 'pagar')),
        ('Calendário', Icons.calendar_month, _Calendario()),
      ],
    );
  }
}

class _Lista extends StatefulWidget {
  final String tipo;
  const _Lista({required this.tipo});
  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> {
  String _sit = 'abertas';
  String _t = '';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('contas', editar);
    final receber = widget.tipo == 'receber';
    return Dados<(List<Conta>, Map<String, int>)>(
      chave: (loja.versao, _sit, _t),
      carregar: () async => (await loja.contas.listar(tipo: widget.tipo, situacao: _sit, texto: _t), await loja.contas.resumo()),
      construir: (context, d) {
        final (l, r) = d;
        final hoje = loja.agora();
        final k = widget.tipo;
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          Grade(larguraMinima: 180, children: [
            Kpi(rotulo: receber ? 'Total a receber (em aberto)' : 'Total a pagar (em aberto)', valor: Fmt.moeda(r[k] ?? 0),
                icone: receber ? Icons.call_received : Icons.call_made, cor: Cores.laranjaForte),
            Kpi(rotulo: 'Vencido', valor: Fmt.moeda(r['${k}_vencido'] ?? 0), icone: Icons.warning_amber, cor: Cores.vermelhoForte),
            Kpi(rotulo: 'Vence hoje', valor: Fmt.moeda(r['${k}_hoje'] ?? 0), icone: Icons.today, cor: Cores.vermelhoForte),
            Kpi(rotulo: 'Vencem nos próximos 3 dias', valor: '${r['proximas3'] ?? 0} contas', icone: Icons.upcoming, cor: Cores.serie[5]),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 260,
              child: TextField(
                decoration: InputDecoration(labelText: receber ? 'Buscar descrição ou cliente' : 'Buscar descrição ou fornecedor', prefixIcon: const Icon(Icons.search)),
                onChanged: (v) => setState(() => _t = v),
              ),
            ),
            for (final (s, t, cor) in const [
              ('abertas', 'Em aberto', Cores.laranjaForte),
              ('hoje', 'Vencem hoje', Cores.vermelhoForte),
              ('vencidas', 'Vencidas', Cores.vermelhoForte),
              ('pagas', 'Pagas', Cores.verdeForte),
              ('todas', 'Todas', Cores.azulForte),
            ])
              FiltroColorido(texto: t, cor: cor, selecionado: _sit == s, aoTocar: () => setState(() => _sit = s)),
          ]),
          const SizedBox(height: 10),
          if (l.isEmpty) const Vazio('Nenhuma conta nesta situação.', icone: Icons.receipt_long_outlined),
          for (final c in l)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Selo.corDoTipo(Selo.tipoDaSituacao(c.situacao(hoje))), width: 1.6),
              ),
              child: ListTile(
                title: Text(c.descricao, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([
                  'Vence ${Fmt.data(c.vencimento)}',
                  if (c.parcela != null) 'parcela ${c.parcela}',
                  if (c.nomePessoa != null) c.nomePessoa!,
                  if (c.destino != null && destinosSaida.containsKey(c.destino)) rotulo(destinosSaida, c.destino),
                  if (c.valorPago > 0 && c.status == 'aberta') 'pago ${Fmt.moeda(c.valorPago)} de ${Fmt.moeda(c.valor)}',
                  if (c.recorrente) 'recorrente',
                ].join(' · ')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(Fmt.moeda(c.status == 'aberta' ? c.saldo : c.valor), style: const TextStyle(fontWeight: FontWeight.w800)),
                    Selo(c.situacao(hoje), tipo: Selo.tipoDaSituacao(c.situacao(hoje))),
                  ]),
                  if (pode && c.status == 'aberta')
                    PopupMenuButton<String>(
                      tooltip: 'Ações',
                      onSelected: (a) async {
                        if (a == 'baixar') await receberConta(context, c);
                        if (a == 'cancelar' && context.mounted) {
                          if (!await confirmar(context, 'Cancelar conta', 'A conta deixa de aparecer nos prazos.', ok: 'Cancelar conta', perigo: true)) return;
                          if (context.mounted) await executar(context, () => loja.contas.cancelar(c.id!), sucesso: 'Conta cancelada.');
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'baixar', child: Text(receber ? 'Registrar recebimento' : 'Registrar pagamento')),
                        const PopupMenuItem(value: 'cancelar', child: Text('Cancelar conta')),
                      ],
                    ),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _FormConta extends StatefulWidget {
  const _FormConta();
  @override
  State<_FormConta> createState() => _FormContaState();
}

class _FormContaState extends State<_FormConta> {
  final _form = GlobalKey<FormState>();
  String _tipo = 'pagar';
  final _desc = TextEditingController();
  final _valor = TextEditingController();
  DateTime? _venc;
  int _parcelas = 1;
  bool _mensal = true;
  int _intervalo = 30;
  bool _recorrente = false;
  int _meses = 12;
  String? _destino = 'desp_loja';
  String? _forma;
  Cliente? _cliente;
  int? _fornecedor;

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pagar = _tipo == 'pagar';
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'pagar', label: Text('A pagar'), icon: Icon(Icons.call_made)),
            ButtonSegment(value: 'receber', label: Text('A receber'), icon: Icon(Icons.call_received)),
          ],
          selected: {_tipo},
          onSelectionChanged: (s) => setState(() => _tipo = s.first),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _desc,
          maxLength: 120,
          decoration: InputDecoration(labelText: 'Descrição', helperText: pagar ? 'Ex.: aluguel, energia, boleto do fornecedor' : 'Ex.: fiado do Seu João'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Informe a descrição' : null,
        ),
        Grade(larguraMinima: 220, espaco: 12, children: [
          CampoMoeda(_valor, _recorrente ? 'Valor mensal' : 'Valor total'),
          CampoData(rotulo: _parcelas > 1 || _recorrente ? '1º vencimento' : 'Vencimento', valor: _venc, aoMudar: (d) => setState(() => _venc = d)),
          if (pagar)
            Escolha(rotulo: 'Destino', valor: _destino, opcoes: Map.fromEntries(destinosSaida.entries.where((e) => e.key != 'caixa_estoque')),
                aoMudar: (v) => setState(() => _destino = v)),
          Escolha(
              rotulo: 'Forma prevista (opcional)',
              valor: _forma,
              opcoes: pagar ? Map.fromEntries(formasPagamentoSaida.entries.where((e) => e.key != 'caixa_estoque')) : formasPagamentoVenda,
              permitirVazio: true,
              textoVazio: '—',
              aoMudar: (v) => setState(() => _forma = v)),
        ]),
        const SizedBox(height: 12),
        if (pagar && _destino == 'fornecedor')
          Dados<List<Fornecedor>>(
            chave: loja.versao,
            carregar: () => loja.fornecedores.listar(),
            construir: (context, l) => Escolha(
              rotulo: 'Fornecedor',
              valor: _fornecedor?.toString(),
              opcoes: {for (final f in l) '${f.id}': f.exibicao},
              permitirVazio: true,
              textoVazio: 'Não informado',
              aoMudar: (v) => setState(() => _fornecedor = v == null ? null : int.parse(v)),
            ),
          ),
        if (!pagar)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person),
            title: Text(_cliente?.nome ?? 'Cliente (opcional)'),
            trailing: TextButton(
              child: Text(_cliente == null ? 'Escolher' : 'Trocar'),
              onPressed: () async {
                final c = await escolherCliente(context);
                if (c != null) setState(() => _cliente = c);
              },
            ),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _recorrente,
          title: const Text('Conta recorrente (todo mês)'),
          subtitle: const Text('Ex.: aluguel, internet, contador'),
          onChanged: (v) => setState(() => _recorrente = v),
        ),
        if (_recorrente)
          Escolha(
              rotulo: 'Gerar para quantos meses',
              valor: '$_meses',
              opcoes: const {'3': '3 meses', '6': '6 meses', '12': '12 meses', '24': '24 meses'},
              aoMudar: (v) => setState(() => _meses = int.parse(v ?? '12')))
        else
          Grade(larguraMinima: 200, espaco: 12, children: [
            Escolha(
                rotulo: 'Parcelas',
                valor: '$_parcelas',
                opcoes: {for (var n = 1; n <= 24; n++) '$n': n == 1 ? 'Parcela única' : '${n}x'},
                aoMudar: (v) => setState(() => _parcelas = int.parse(v ?? '1'))),
            if (_parcelas > 1)
              Escolha(
                  rotulo: 'Intervalo',
                  valor: _mensal ? 'mensal' : '$_intervalo',
                  opcoes: const {'mensal': 'Mensal (mesmo dia)', '7': '7 dias', '14': '14 dias', '15': '15 dias', '28': '28 dias', '30': '30 dias'},
                  aoMudar: (v) => setState(() {
                        _mensal = v == 'mensal';
                        if (!_mensal) _intervalo = int.parse(v!);
                      })),
          ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Salvar conta'),
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            if (_venc == null) {
              mostrarMensagem(context, 'Informe o vencimento.', erro: true);
              return;
            }
            final ok = await executar(
              context,
              () => loja.contas.criar(
                tipo: _tipo,
                descricao: _desc.text,
                valor: Fmt.centavosDeTexto(_valor.text) ?? 0,
                vencimento: _venc!,
                parcelas: _recorrente ? 1 : _parcelas,
                mensal: _mensal,
                intervaloDias: _intervalo,
                idCliente: pagar ? null : _cliente?.id,
                idFornecedor: pagar && _destino == 'fornecedor' ? _fornecedor : null,
                destino: pagar ? _destino : null,
                formaPrevista: _forma,
                recorrente: _recorrente,
                mesesRecorrencia: _meses,
              ),
              sucesso: 'Conta cadastrada.',
            );
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

class _Calendario extends StatefulWidget {
  const _Calendario();
  @override
  State<_Calendario> createState() => _CalendarioState();
}

class _CalendarioState extends State<_Calendario> {
  late DateTime _mes;
  String? _diaSel;

  @override
  void initState() {
    super.initState();
    final h = context.read<Loja>().agora();
    _mes = DateTime(h.year, h.month);
  }

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final hojeIso = Fmt.iso(loja.agora());
    return Dados<(Map<String, Map<String, int>>, List<Conta>)>(
      chave: (loja.versao, _mes),
      carregar: () async {
        final p = Periodo.mes(_mes.year, _mes.month);
        final cal = await loja.contas.calendario(_mes.year, _mes.month);
        final contas = [
          ...await loja.contas.listar(tipo: 'receber', situacao: 'abertas', periodo: p),
          ...await loja.contas.listar(tipo: 'pagar', situacao: 'abertas', periodo: p),
        ];
        return (cal, contas);
      },
      construir: (context, d) {
        final (cal, contas) = d;
        final primeiro = DateTime(_mes.year, _mes.month);
        final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;
        final vazio = primeiro.weekday - 1; // segunda = 0
        final doDia = _diaSel == null ? <Conta>[] : contas.where((c) => Fmt.iso(c.vencimento) == _diaSel).toList();
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          Row(children: [
            IconButton.outlined(tooltip: 'Mês anterior', onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month - 1)), icon: const Icon(Icons.chevron_left)),
            Expanded(child: Text(Fmt.mesAno(_mes), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            IconButton.outlined(tooltip: 'Próximo mês', onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month + 1)), icon: const Icon(Icons.chevron_right)),
          ]),
          const SizedBox(height: 8),
          const Wrap(spacing: 14, children: [
            Text('● a receber', style: TextStyle(color: Cores.azul, fontWeight: FontWeight.w700)),
            Text('● a pagar', style: TextStyle(color: Cores.perigo, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(children: [
                Row(children: [
                  for (final d in Fmt.diasSemana)
                    Expanded(child: Text(d, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, color: Cores.textoSec))),
                ]),
                const SizedBox(height: 4),
                for (var semana = 0; semana * 7 < vazio + diasNoMes; semana++)
                  Row(children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: Builder(builder: (_) {
                          final dia = semana * 7 + col - vazio + 1;
                          if (dia < 1 || dia > diasNoMes) return const SizedBox(height: 64);
                          final iso = Fmt.iso(DateTime(_mes.year, _mes.month, dia));
                          final v = cal[iso];
                          final sel = iso == _diaSel;
                          return InkWell(
                            onTap: () => setState(() => _diaSel = sel ? null : iso),
                            child: Container(
                              height: 64,
                              margin: const EdgeInsets.all(2),
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: sel ? Cores.okFundo : (iso == hojeIso ? Cores.azulFundo : null),
                                border: Border.all(color: sel ? Cores.verde : Cores.borda),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('$dia', style: TextStyle(fontWeight: iso == hojeIso ? FontWeight.w900 : FontWeight.w600)),
                                if ((v?['receber'] ?? 0) > 0)
                                  FittedBox(child: Text(Fmt.moedaCurta(v!['receber']!), style: const TextStyle(color: Cores.azul, fontSize: 11, fontWeight: FontWeight.w700))),
                                if ((v?['pagar'] ?? 0) > 0)
                                  FittedBox(child: Text(Fmt.moedaCurta(v!['pagar']!), style: const TextStyle(color: Cores.perigo, fontSize: 11, fontWeight: FontWeight.w700))),
                              ]),
                            ),
                          );
                        }),
                      ),
                  ]),
              ]),
            ),
          ),
          if (_diaSel != null) ...[
            const SizedBox(height: 12),
            Text('Vencimentos em ${_diaSel!.substring(8, 10)}/${_diaSel!.substring(5, 7)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            if (doDia.isEmpty) const Vazio('Nada vence neste dia.'),
            for (final c in doDia)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(c.tipo == 'receber' ? Icons.call_received : Icons.call_made, color: c.tipo == 'receber' ? Cores.azul : Cores.perigo),
                title: Text(c.descricao),
                trailing: Text(Fmt.moeda(c.saldo), style: const TextStyle(fontWeight: FontWeight.w800)),
                onTap: loja.sessao.pode('contas', editar) ? () => receberConta(context, c) : null,
              ),
          ],
        ]);
      },
    );
  }
}
