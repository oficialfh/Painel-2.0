import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/enums.dart';
import '../../models/modelos.dart';
import '../../services/loja.dart';
import '../../utils/formatters.dart';
import '../tema.dart';
import '../widgets.dart';

/// Cadastrar produtos: lista com filtros, cadastro completo com foto,
/// produtos incompletos (vindos da planilha) e reajuste de preços.
class ProdutosPage extends StatelessWidget {
  const ProdutosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = context.watch<Loja>().sessao.pode('produtos', editar);
    return Abas(
      cabecalho: CabecalhoPagina('Cadastrar produtos',
          subtitulo: 'Ração a granel (kg), fardo, pacote fechado e mercadorias diversas',
          acoes: [
            if (pode)
              FilledButton.icon(
                  icon: const Icon(Icons.add), label: const Text('Novo produto'), onPressed: () => abrirProduto(context, null)),
          ]),
      abas: [
        ('Produtos', Icons.sell_outlined, const ListaProdutos()),
        ('Incompletos', Icons.edit_note, const ListaProdutos(situacaoFixa: 'incompleto')),
        if (pode) ('Reajuste de preços', Icons.percent, const _Reajuste()),
      ],
    );
  }
}

Future<void> abrirProduto(BuildContext context, Produto? p) => abrirFormulario(context,
    titulo: p == null ? 'Novo produto' : 'Editar produto', corpo: (c) => FormProduto(produto: p));

class ListaProdutos extends StatefulWidget {
  final String? situacaoFixa;
  const ListaProdutos({super.key, this.situacaoFixa});

  @override
  State<ListaProdutos> createState() => _ListaProdutosState();
}

class _ListaProdutosState extends State<ListaProdutos> {
  String _texto = '';
  String? _categoria, _especie, _forma;
  String _situacao = 'todos';

  @override
  Widget build(BuildContext context) {
    final loja = context.watch<Loja>();
    final pode = loja.sessao.pode('produtos', editar);
    final sit = widget.situacaoFixa ?? _situacao;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Grade(larguraMinima: 190, espaco: 8, children: [
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar nome, marca ou código', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _texto = v),
          ),
          Escolha(rotulo: 'Categoria', valor: _categoria, opcoes: categorias, permitirVazio: true, textoVazio: 'Todas',
              aoMudar: (v) => setState(() => _categoria = v)),
          Escolha(rotulo: 'Espécie', valor: _especie, opcoes: especies, permitirVazio: true, textoVazio: 'Todas',
              aoMudar: (v) => setState(() => _especie = v)),
          Escolha(rotulo: 'Forma de venda', valor: _forma, opcoes: formasVenda, permitirVazio: true, textoVazio: 'Todas',
              aoMudar: (v) => setState(() => _forma = v)),
          if (widget.situacaoFixa == null)
            Escolha(
                rotulo: 'Situação',
                valor: _situacao,
                opcoes: const {
                  'todos': 'Todos',
                  'baixo': 'Estoque baixo',
                  'zerado': 'Zerados',
                  'vencendo': 'Perto da validade',
                  'incompleto': 'Cadastro incompleto',
                },
                aoMudar: (v) => setState(() => _situacao = v ?? 'todos')),
        ]),
      ),
      if (widget.situacaoFixa == 'incompleto')
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Produtos criados pela importação da planilha: informe custo, tipo (forma de venda), espécie e foto. '
            'Ao salvar, o produto sai desta lista.',
            style: TextStyle(color: Cores.textoSec, fontSize: 13),
          ),
        ),
      Expanded(
        child: Dados<List<Produto>>(
          chave: (loja.versao, _texto, _categoria, _especie, _forma, sit),
          carregar: () => loja.produtos.listar(texto: _texto, categoria: _categoria, especie: _especie, formaVenda: _forma, situacao: sit),
          construir: (context, lista) {
            if (lista.isEmpty) return const Vazio('Nenhum produto encontrado.', icone: Icons.sell_outlined);
            final hoje = loja.agora();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: lista.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                if (i == 0) return Text('${lista.length} produtos', style: const TextStyle(color: Cores.textoSec));
                final p = lista[i - 1];
                final dias = p.diasParaVencer(hoje);
                return Card(
                  child: ListTile(
                    leading: Miniatura(p.foto, tamanho: 52),
                    title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text([
                        rotulo(formasVenda, p.formaVenda),
                        rotulo(categorias, p.categoria),
                        if (p.especie != null) rotulo(especies, p.especie),
                        if (p.marca != null) p.marca!,
                      ].join(' · ')),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (p.cadastroIncompleto) const Selo('Incompleto', tipo: 'atencao'),
                        if (p.quantidade <= 0)
                          const Selo('Zerado', tipo: 'perigo')
                        else if (p.estoqueBaixo)
                          const Selo('Baixo', tipo: 'atencao'),
                        if (dias != null && dias <= 30) Selo(dias < 0 ? 'Vencido' : 'Vence em $dias d', tipo: dias <= 7 ? 'perigo' : 'atencao'),
                      ]),
                    ]),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('${Fmt.moeda(p.precoVenda)}${p.granel ? '/kg' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${Fmt.qtd(p.quantidade)} ${p.granel ? 'kg' : 'un'}', style: const TextStyle(fontSize: 12, color: Cores.textoSec)),
                    ]),
                    onTap: pode ? () => abrirProduto(context, p) : null,
                  ),
                );
              },
            );
          },
        ),
      ),
    ]);
  }
}

class FormProduto extends StatefulWidget {
  final Produto? produto;
  const FormProduto({super.key, this.produto});

  @override
  State<FormProduto> createState() => _FormProdutoState();
}

class _FormProdutoState extends State<FormProduto> {
  final _form = GlobalKey<FormState>();
  late final p = widget.produto;
  late final _nome = TextEditingController(text: p?.nome);
  late final _marca = TextEditingController(text: p?.marca);
  late final _sub = TextEditingController(text: p?.subcategoria);
  late final _codigo = TextEditingController(text: p?.codigoBarras);
  late final _custo = TextEditingController(text: _m(p?.precoCusto));
  late final _venda = TextEditingController(text: _m(p?.precoVenda));
  late final _inicial = TextEditingController();
  late final _minimo = TextEditingController(text: p == null ? '' : Fmt.qtd(p!.estoqueMinimo));
  late final _maximo = TextEditingController(text: p?.estoqueMaximo == null ? '' : Fmt.qtd(p!.estoqueMaximo!));
  late final _local = TextEditingController(text: p?.localizacao);
  late String _categoria = p?.categoria ?? 'racao';
  late String? _especie = p?.especie;
  late String _forma = p?.formaVenda ?? 'und_pct';
  late DateTime? _validade = p?.dataValidade;
  late Uint8List? _foto = p?.foto;

  static String _m(int? c) => (c == null || c == 0) ? '' : (c / 100).toStringAsFixed(2).replaceAll('.', ',');
  String? _vazio(String s) => s.trim().isEmpty ? null : s.trim();

  int get _custoC => Fmt.centavosDeTexto(_custo.text) ?? 0;
  int get _vendaC => Fmt.centavosDeTexto(_venda.text) ?? 0;

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    final loja = context.read<Loja>();
    final novo = Produto(
      id: p?.id,
      nome: _nome.text.trim(),
      categoria: _categoria,
      subcategoria: _vazio(_sub.text),
      especie: _especie,
      marca: _vazio(_marca.text),
      formaVenda: _forma,
      codigoBarras: _vazio(_codigo.text),
      precoCusto: _custoC,
      precoVenda: _vendaC,
      quantidade: p?.quantidade ?? 0,
      estoqueMinimo: Fmt.numeroDeTexto(_minimo.text) ?? 0,
      estoqueMaximo: Fmt.numeroDeTexto(_maximo.text),
      localizacao: _vazio(_local.text),
      dataValidade: _validade,
      foto: _foto,
      cadastroIncompleto: false,
    );
    final ok = await executar(context, () async {
      if (p == null) {
        await loja.produtos.inserir(novo, estoqueInicial: Fmt.numeroDeTexto(_inicial.text) ?? 0);
      } else {
        await loja.produtos.atualizar(novo);
      }
    }, sucesso: 'Produto salvo.');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final margem = _vendaC - _custoC;
    final unidade = _forma == 'granel' ? 'kg' : _forma == 'fardo' ? 'fardos' : 'un';
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        EditorFoto(foto: _foto, icone: Icons.add_a_photo, aoMudar: (f) => setState(() => _foto = f)),
        const SizedBox(height: 14),
        TextFormField(
          controller: _nome,
          decoration: const InputDecoration(labelText: 'Nome do produto', helperText: 'Ex.: Ração Golden Adulto Carne'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Informe o nome' : null,
        ),
        const SizedBox(height: 12),
        Grade(larguraMinima: 220, espaco: 12, children: [
          TextFormField(controller: _marca, decoration: const InputDecoration(labelText: 'Marca (opcional)')),
          Escolha(rotulo: 'Forma de venda (tipo)', valor: _forma, opcoes: formasVenda, aoMudar: (v) => setState(() => _forma = v ?? _forma)),
          Escolha(rotulo: 'Categoria', valor: _categoria, opcoes: categorias, aoMudar: (v) => setState(() => _categoria = v ?? _categoria)),
          Escolha(
              rotulo: 'Espécie',
              valor: _especie,
              opcoes: especies,
              permitirVazio: true,
              textoVazio: 'Não se aplica',
              aoMudar: (v) => setState(() => _especie = v)),
          TextFormField(controller: _sub, decoration: const InputDecoration(labelText: 'Subcategoria (opcional)', helperText: 'Ex.: Bebidas, Filhote')),
          TextFormField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Código de barras (opcional)'),
            validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[0-9]{6,14}$').hasMatch(v!.trim()) ? null : 'Só números (8 a 14)',
          ),
        ]),
        const SizedBox(height: 16),
        const Text('Preços', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Grade(larguraMinima: 200, espaco: 12, children: [
          CampoMoeda(_custo, _forma == 'granel' ? 'Custo por kg' : 'Custo unitário', obrigatorio: false, aoMudar: (_) => setState(() {})),
          CampoMoeda(_venda, _forma == 'granel' ? 'Preço de venda por kg' : 'Preço de venda', aoMudar: (_) => setState(() {})),
        ]),
        if (_vendaC > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Margem: ${Fmt.moeda(margem)} (${Fmt.percentual(margem / _vendaC)})${_custoC == 0 ? ' — informe o custo para calcular o lucro' : ''}',
              style: TextStyle(color: margem < 0 ? Cores.perigo : Cores.verde, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 16),
        const Text('Estoque', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Grade(larguraMinima: 180, espaco: 12, children: [
          if (p == null) CampoNumero(_inicial, 'Estoque inicial', sufixo: unidade, obrigatorio: false),
          CampoNumero(_minimo, 'Estoque mínimo', sufixo: unidade, obrigatorio: false),
          CampoNumero(_maximo, 'Estoque máximo (opcional)', sufixo: unidade, obrigatorio: false),
          TextFormField(controller: _local, decoration: const InputDecoration(labelText: 'Localização (opcional)', helperText: 'Ex.: Prateleira 2')),
          CampoData(rotulo: 'Validade (opcional)', valor: _validade, aoMudar: (d) => setState(() => _validade = d)),
        ]),
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Em estoque: ${Fmt.qtd(p!.quantidade)} $unidade. Para mudar a quantidade use Estoque › Ajustes ou Fornecedores › Entrada.',
                style: const TextStyle(color: Cores.textoSec, fontSize: 13)),
          ),
        const SizedBox(height: 20),
        Row(children: [
          if (p != null)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Cores.perigo),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Desativar'),
              onPressed: () async {
                final loja = context.read<Loja>();
                if (!await confirmar(context, 'Desativar produto', 'O produto sai das listas e do caixa. O histórico de vendas é mantido.',
                    ok: 'Desativar', perigo: true)) {
                  return;
                }
                if (!context.mounted) return;
                final ok = await executar(context, () => loja.produtos.desativar(p!.id!), sucesso: 'Produto desativado.');
                if (ok && context.mounted) Navigator.pop(context);
              },
            ),
          const Spacer(),
          FilledButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('Salvar')),
        ]),
      ]),
    );
  }
}

class _Reajuste extends StatefulWidget {
  const _Reajuste();
  @override
  State<_Reajuste> createState() => _ReajusteState();
}

class _ReajusteState extends State<_Reajuste> {
  final _pct = TextEditingController();
  String? _categoria, _especie;

  @override
  Widget build(BuildContext context) {
    return Rolavel(children: [
      Secao(
        titulo: 'Reajuste de preços em massa',
        ajuda: 'Aplica um percentual sobre o preço de venda. Use negativo para reduzir (ex.: -5).',
        child: Column(children: [
          Grade(larguraMinima: 200, espaco: 12, children: [
            TextField(
              controller: _pct,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Percentual', suffixText: '%'),
            ),
            Escolha(rotulo: 'Categoria', valor: _categoria, opcoes: categorias, permitirVazio: true, textoVazio: 'Todas',
                aoMudar: (v) => setState(() => _categoria = v)),
            Escolha(rotulo: 'Espécie', valor: _especie, opcoes: especies, permitirVazio: true, textoVazio: 'Todas',
                aoMudar: (v) => setState(() => _especie = v)),
          ]),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              icon: const Icon(Icons.price_change),
              label: const Text('Aplicar reajuste'),
              onPressed: () async {
                final loja = context.read<Loja>();
                final pct = Fmt.numeroDeTexto(_pct.text);
                if (pct == null || pct == 0) {
                  mostrarMensagem(context, 'Informe o percentual.', erro: true);
                  return;
                }
                if (!await confirmar(context, 'Aplicar reajuste',
                    'Reajustar em ${Fmt.qtd(pct)}% os preços de ${_categoria == null ? 'todas as categorias' : rotulo(categorias, _categoria)}'
                        '${_especie == null ? '' : ' (${rotulo(especies, _especie)})'}?')) {
                  return;
                }
                if (!context.mounted) return;
                var n = 0;
                await executar(context, () async {
                  n = await loja.produtos.reajustar(percentual: pct, categoria: _categoria, especie: _especie);
                });
                if (context.mounted) mostrarMensagem(context, '$n produtos reajustados.');
              },
            ),
          ),
        ]),
      ),
    ]);
  }
}
