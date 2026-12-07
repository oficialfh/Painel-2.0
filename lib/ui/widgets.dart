import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/repositorios.dart';
import '../models/enums.dart';
import '../models/modelos.dart';
import '../services/auth_service.dart';
import '../services/loja.dart';
import '../services/sessao.dart';
import '../utils/formatters.dart';
import 'tema.dart';

// ------------------------------------------------------------------ mensagens
void mostrarMensagem(BuildContext context, String texto, {bool erro = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(
    content: Text(texto),
    backgroundColor: erro ? Cores.perigo : Cores.verdeEscuro,
    behavior: SnackBarBehavior.floating,
  ));
}

String mensagemDeErro(Object e) {
  if (e is RegraException) return e.mensagem;
  if (e is AcessoNegadoException) return e.mensagem;
  if (e is LoginDuplicadoException) return e.toString();
  if (e is ArgumentError) return '${e.message}';
  return 'Não foi possível concluir: $e';
}

/// Executa uma ação de gravação, mostra erro amigável e avisa as telas.
Future<bool> executar(BuildContext context, Future<void> Function() acao, {String? sucesso}) async {
  final loja = context.read<Loja>();
  try {
    await acao();
    loja.avisarMudanca();
    if (sucesso != null && context.mounted) mostrarMensagem(context, sucesso);
    return true;
  } catch (e) {
    if (context.mounted) mostrarMensagem(context, mensagemDeErro(e), erro: true);
    return false;
  }
}

Future<bool> confirmar(BuildContext context, String titulo, String texto, {String ok = 'Confirmar', bool perigo = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(
          style: perigo ? FilledButton.styleFrom(backgroundColor: Cores.perigo) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> pedirTexto(BuildContext context, String titulo, {String rotulo = 'Motivo', String inicial = ''}) async {
  final c = TextEditingController(text: inicial);
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(titulo),
      content: TextField(controller: c, autofocus: true, maxLength: 120, decoration: InputDecoration(labelText: rotulo)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
  return (r == null || r.isEmpty) ? null : r;
}

// ---------------------------------------------------------- carregamento
/// Carrega dados assíncronos e recarrega quando [chave] muda (inclua
/// `loja.versao` na chave para recalcular após qualquer gravação).
class Dados<T> extends StatefulWidget {
  final Object? chave;
  final Future<T> Function() carregar;
  final Widget Function(BuildContext context, T dados) construir;
  const Dados({super.key, required this.chave, required this.carregar, required this.construir});

  @override
  State<Dados<T>> createState() => _DadosState<T>();
}

class _DadosState<T> extends State<Dados<T>> {
  T? _dados;
  Object? _erro;
  bool _tem = false;
  int _geracao = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void didUpdateWidget(covariant Dados<T> old) {
    super.didUpdateWidget(old);
    if (old.chave != widget.chave) _carregar();
  }

  Future<void> _carregar() async {
    final g = ++_geracao;
    try {
      final d = await widget.carregar();
      if (!mounted || g != _geracao) return;
      setState(() {
        _dados = d;
        _erro = null;
        _tem = true;
      });
    } catch (e) {
      if (!mounted || g != _geracao) return;
      setState(() => _erro = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_erro != null && !_tem) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(mensagemDeErro(_erro!), style: const TextStyle(color: Cores.perigoTexto))));
    }
    if (!_tem) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    return widget.construir(context, _dados as T);
  }
}

// ------------------------------------------------------------- layout
/// Cabeçalho de página com título, subtítulo e ações.
class CabecalhoPagina extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final List<Widget> acoes;
  const CabecalhoPagina(this.titulo, {super.key, this.subtitulo, this.acoes = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            if (subtitulo != null)
              Text(subtitulo!, style: const TextStyle(color: Cores.textoSec)),
          ]),
          if (acoes.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: acoes),
        ],
      ),
    );
  }
}

/// Cartão de seção com título.
class Secao extends StatelessWidget {
  final String titulo;
  final Widget child;
  final Widget? acao;
  final String? ajuda;
  const Secao({super.key, required this.titulo, required this.child, this.acao, this.ajuda});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            if (acao != null) acao!,
          ]),
          if (ajuda != null) Text(ajuda!, style: const TextStyle(fontSize: 12.5, color: Cores.textoSec)),
          const SizedBox(height: 10),
          child,
        ]),
      ),
    );
  }
}

/// Grade responsiva: distribui os filhos em colunas conforme a largura.
class Grade extends StatelessWidget {
  final List<Widget> children;
  final double larguraMinima;
  final double espaco;
  const Grade({super.key, required this.children, this.larguraMinima = 180, this.espaco = 12});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final colunas = (c.maxWidth / larguraMinima).floor().clamp(1, 6);
      final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;
      return Wrap(
        spacing: espaco,
        runSpacing: espaco,
        children: [for (final w in children) SizedBox(width: largura, child: w)],
      );
    });
  }
}

/// Indicador (KPI) com variação em relação ao período anterior.
class Kpi extends StatelessWidget {
  final String rotulo;
  final String valor;
  final String? detalhe;
  final IconData icone;
  final Color cor;
  final double? variacao; // fração (0,12 = +12%)
  final bool variacaoBoaQuandoSobe;
  const Kpi({
    super.key,
    required this.rotulo,
    required this.valor,
    this.detalhe,
    required this.icone,
    this.cor = Cores.verde,
    this.variacao,
    this.variacaoBoaQuandoSobe = true,
  });

  @override
  Widget build(BuildContext context) {
    final v = variacao;
    final bom = v == null ? null : (v >= 0) == variacaoBoaQuandoSobe;
    return Semantics(
      label: '$rotulo: $valor${detalhe == null ? '' : '. $detalhe'}',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: cor.withValues(alpha: .1), borderRadius: BorderRadius.circular(9)),
                child: Icon(icone, color: cor, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(rotulo,
                      style: const TextStyle(fontSize: 13, color: Cores.textoSec, fontWeight: FontWeight.w600),
                      maxLines: 2)),
            ]),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            if (v != null)
              Text('${v >= 0 ? '▲' : '▼'} ${Fmt.percentual(v.abs())} vs. período anterior',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: bom! ? Cores.verde : Cores.perigo)),
            if (detalhe != null) Text(detalhe!, style: const TextStyle(fontSize: 12, color: Cores.textoSec)),
          ]),
        ),
      ),
    );
  }
}

double? variacao(num atual, num anterior) => anterior == 0 ? null : (atual - anterior) / anterior;

/// Selo de situação com cor forte e texto (nunca só cor — acessibilidade).
class Selo extends StatelessWidget {
  final String texto;
  final String tipo; // ok | atencao | perigo | info | neutro
  const Selo(this.texto, {super.key, this.tipo = 'neutro'});

  static String tipoDaSituacao(String s) => switch (s) {
        'Paga' || 'Finalizado' || 'Em dia' || 'OK' || 'Normal' => 'ok',
        'Vencida' || 'Vence hoje' || 'Em débito' || 'Zerado' || 'Vencido' || 'Vencendo' || 'Cancelada' => 'perigo',
        'Em aberto' || 'Aguardando pagamento' || 'Baixo' || 'Paga parcialmente' || 'Incompleto' => 'atencao',
        _ => 'info',
      };

  static Color corDoTipo(String tipo) => switch (tipo) {
        'ok' => Cores.verdeForte,
        'atencao' => Cores.laranjaForte,
        'perigo' => Cores.vermelhoForte,
        'info' => Cores.azulForte,
        _ => const Color(0xFF5B635D),
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: corDoTipo(tipo), borderRadius: BorderRadius.circular(20)),
      child: Text(texto, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
    );
  }
}

/// Indicador de estoque (cores do cliente): vencido/vencendo = vermelho
/// forte, baixo = laranja forte, normal = verde forte. Mostra os dois
/// quando o produto está baixo e perto da validade.
class SeloEstoque extends StatelessWidget {
  final Produto produto;
  final DateTime hoje;
  final int diasValidade;
  const SeloEstoque({super.key, required this.produto, required this.hoje, this.diasValidade = 30});

  @override
  Widget build(BuildContext context) {
    final p = produto;
    final dias = p.diasParaVencer(hoje);
    final selos = <Widget>[
      if (dias != null && dias < 0) const Selo('Vencido', tipo: 'perigo')
      else if (dias != null && dias <= diasValidade) Selo(dias == 0 ? 'Vence hoje' : 'Vence em $dias d', tipo: 'perigo'),
      if (p.quantidade <= 0) const Selo('Zerado', tipo: 'perigo')
      else if (p.estoqueBaixo) const Selo('Baixo', tipo: 'atencao'),
    ];
    if (selos.isEmpty) return const Selo('Normal', tipo: 'ok');
    return Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.end, children: selos);
  }
}

/// Faixa de departamentos (Ração cachorro, Ração de gato, Doces, Refri,
/// A granel, Brinde, Acessórios...) para segmentar listas e o caixa.
class FiltroDepartamentos extends StatelessWidget {
  final String? valor;
  final ValueChanged<String?> aoMudar;
  const FiltroDepartamentos({super.key, required this.valor, required this.aoMudar});

  static const icones = <String, IconData>{
    'racao_caes': Icons.pets,
    'racao_gatos': Icons.cruelty_free_outlined,
    'racao_passaros': Icons.flutter_dash,
    'a_granel': Icons.scale_outlined,
    'sementes': Icons.grass,
    'doces': Icons.cake_outlined,
    'refri': Icons.local_drink_outlined,
    'brinde': Icons.card_giftcard,
    'acessorios': Icons.toys_outlined,
    'higiene': Icons.soap_outlined,
    'farmacia': Icons.medication_outlined,
    'gaiolas': Icons.house_siding,
    'outros': Icons.category_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(label: const Text('Todos'), selected: valor == null, onSelected: (_) => aoMudar(null)),
        ),
        for (final d in departamentos.entries)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              avatar: Icon(icones[d.key], size: 18, color: valor == d.key ? Colors.white : Cores.verde),
              label: Text(d.value, style: TextStyle(color: valor == d.key ? Colors.white : null, fontWeight: FontWeight.w700)),
              showCheckmark: false,
              selectedColor: Cores.verde,
              selected: valor == d.key,
              onSelected: (_) => aoMudar(valor == d.key ? null : d.key),
            ),
          ),
      ]),
    );
  }
}

/// Botão de filtro colorido: contorno na cor quando livre, preenchido
/// (texto branco) quando selecionado.
class FiltroColorido extends StatelessWidget {
  final String texto;
  final bool selecionado;
  final Color cor;
  final VoidCallback aoTocar;
  final IconData? icone;
  const FiltroColorido({super.key, required this.texto, required this.selecionado, required this.cor, required this.aoTocar, this.icone});

  @override
  Widget build(BuildContext context) => FilterChip(
        avatar: icone == null ? null : Icon(icone, size: 18, color: selecionado ? Colors.white : cor),
        label: Text(texto, style: TextStyle(color: selecionado ? Colors.white : cor, fontWeight: FontWeight.w800)),
        selected: selecionado,
        showCheckmark: false,
        selectedColor: cor,
        backgroundColor: cor.withValues(alpha: .08),
        side: BorderSide(color: cor, width: 1.6),
        onSelected: (_) => aoTocar(),
      );
}

class Vazio extends StatelessWidget {
  final String texto;
  final IconData icone;
  const Vazio(this.texto, {super.key, this.icone = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 44, color: Cores.textoSec),
          const SizedBox(height: 8),
          Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Cores.textoSec)),
        ]),
      );
}

/// Barra de abas no topo de um módulo.
class Abas extends StatelessWidget {
  final List<(String, IconData, Widget)> abas;
  final Widget? cabecalho;
  const Abas({super.key, required this.abas, this.cabecalho});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: abas.length,
      child: Column(children: [
        if (cabecalho != null) cabecalho!,
        Material(
          color: Colors.white,
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: Cores.verde,
            unselectedLabelColor: Cores.textoSec,
            indicatorColor: Cores.verde,
            tabs: [for (final a in abas) Tab(icon: Icon(a.$2, size: 20), text: a.$1, height: 58)],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: TabBarView(children: [for (final a in abas) a.$3])),
      ]),
    );
  }
}

/// Área rolável padrão das páginas.
class Rolavel extends StatelessWidget {
  final List<Widget> children;
  final double espaco;
  const Rolavel({super.key, required this.children, this.espaco = 12});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: espaco),
            children[i],
          ]
        ],
      );
}

// --------------------------------------------------------------- campos
class CampoMoeda extends StatelessWidget {
  final TextEditingController controller;
  final String rotulo;
  final bool obrigatorio;
  final ValueChanged<String>? aoMudar;
  const CampoMoeda(this.controller, this.rotulo, {super.key, this.obrigatorio = true, this.aoMudar});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(labelText: rotulo, prefixText: 'R\$ '),
        onChanged: aoMudar,
        validator: (v) {
          if (!obrigatorio && (v == null || v.trim().isEmpty)) return null;
          final c = Fmt.centavosDeTexto(v);
          if (c == null) return 'Valor inválido';
          if (c < 0) return 'Não pode ser negativo';
          return null;
        },
      );
}

class CampoNumero extends StatelessWidget {
  final TextEditingController controller;
  final String rotulo;
  final String? sufixo;
  final bool decimal;
  final bool obrigatorio;
  const CampoNumero(this.controller, this.rotulo, {super.key, this.sufixo, this.decimal = true, this.obrigatorio = true});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal, signed: false),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.,\-]' : r'[0-9\-]'))],
        decoration: InputDecoration(labelText: rotulo, suffixText: sufixo),
        validator: (v) {
          if (!obrigatorio && (v == null || v.trim().isEmpty)) return null;
          return Fmt.numeroDeTexto(v) == null ? 'Número inválido' : null;
        },
      );
}

/// Lista suspensa a partir de um mapa chave → rótulo.
class Escolha extends StatelessWidget {
  final String rotulo;
  final String? valor;
  final Map<String, String> opcoes;
  final ValueChanged<String?> aoMudar;
  final bool permitirVazio;
  final String textoVazio;
  const Escolha({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.opcoes,
    required this.aoMudar,
    this.permitirVazio = false,
    this.textoVazio = 'Todos',
  });

  @override
  Widget build(BuildContext context) {
    final v = (valor != null && opcoes.containsKey(valor)) ? valor : null;
    return DropdownButtonFormField<String?>(
      key: ValueKey('$rotulo-$v'),
      initialValue: v,
      isExpanded: true,
      decoration: InputDecoration(labelText: rotulo),
      items: [
        if (permitirVazio) DropdownMenuItem<String?>(value: null, child: Text(textoVazio)),
        for (final e in opcoes.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: aoMudar,
    );
  }
}

/// Seletor de data em um campo.
class CampoData extends StatelessWidget {
  final String rotulo;
  final DateTime? valor;
  final ValueChanged<DateTime?> aoMudar;
  final bool permitirLimpar;
  const CampoData({super.key, required this.rotulo, required this.valor, required this.aoMudar, this.permitirLimpar = true});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: valor ?? DateTime.now(),
          firstDate: DateTime(2015),
          lastDate: DateTime(2100),
        );
        if (d != null) aoMudar(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: rotulo,
          suffixIcon: (permitirLimpar && valor != null)
              ? IconButton(tooltip: 'Limpar data', icon: const Icon(Icons.close), onPressed: () => aoMudar(null))
              : const Icon(Icons.calendar_month),
        ),
        child: Text(valor == null ? '—' : Fmt.data(valor!)),
      ),
    );
  }
}

// --------------------------------------------------------------- fotos
/// Tira ou escolhe uma foto (câmera ou galeria), já reduzida para o banco.
Future<Uint8List?> escolherFoto(BuildContext context) async {
  final origem = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Tirar foto'),
            onTap: () => Navigator.pop(c, ImageSource.camera)),
        ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Escolher da galeria'),
            onTap: () => Navigator.pop(c, ImageSource.gallery)),
      ]),
    ),
  );
  if (origem == null) return null;
  try {
    final x = await ImagePicker().pickImage(source: origem, maxWidth: 800, maxHeight: 800, imageQuality: 72);
    if (x == null) return null;
    final b = await x.readAsBytes();
    if (b.length > 1500 * 1024) {
      if (context.mounted) mostrarMensagem(context, 'Foto muito grande. Escolha outra.', erro: true);
      return null;
    }
    return b;
  } catch (e) {
    if (context.mounted) mostrarMensagem(context, 'Não foi possível abrir a câmera/galeria: $e', erro: true);
    return null;
  }
}

/// Miniatura de foto (ou ícone, quando não há foto).
class Miniatura extends StatelessWidget {
  final Uint8List? foto;
  final IconData icone;
  final double tamanho;
  final bool redonda;
  const Miniatura(this.foto, {super.key, this.icone = Icons.inventory_2_outlined, this.tamanho = 44, this.redonda = false});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(redonda ? tamanho : 10);
    return ClipRRect(
      borderRadius: r,
      child: Container(
        width: tamanho,
        height: tamanho,
        color: Cores.okFundo,
        child: foto == null
            ? Icon(icone, color: Cores.verde, size: tamanho * .55)
            : Image.memory(foto!, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

/// Editor de foto: miniatura + botões trocar/remover.
class EditorFoto extends StatelessWidget {
  final Uint8List? foto;
  final ValueChanged<Uint8List?> aoMudar;
  final IconData icone;
  final bool redonda;
  const EditorFoto({super.key, required this.foto, required this.aoMudar, this.icone = Icons.photo_camera, this.redonda = false});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Miniatura(foto, icone: icone, tamanho: 84, redonda: redonda),
      const SizedBox(width: 12),
      Expanded(
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.add_a_photo),
            label: Text(foto == null ? 'Adicionar foto' : 'Trocar foto'),
            onPressed: () async {
              final f = await escolherFoto(context);
              if (f != null) aoMudar(f);
            },
          ),
          if (foto != null)
            TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('Remover'), onPressed: () => aoMudar(null)),
        ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------- período
/// Seletor de período: dia, mês, ano, intervalo e atalhos.
class SeletorPeriodo extends StatelessWidget {
  final Periodo periodo;
  final ValueChanged<Periodo> aoMudar;
  final DateTime hoje;
  final Future<Periodo> Function()? historico;
  const SeletorPeriodo({super.key, required this.periodo, required this.aoMudar, required this.hoje, this.historico});

  @override
  Widget build(BuildContext context) {
    final ehMes = periodo.inicio.day == 1 && periodo.fim == DateTime(periodo.inicio.year, periodo.inicio.month + 1);
    Periodo deslocar(int n) {
      final d = DateTime(periodo.inicio.year, periodo.inicio.month + n);
      return Periodo.mes(d.year, d.month);
    }

    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (ehMes)
        IconButton.outlined(tooltip: 'Mês anterior', icon: const Icon(Icons.chevron_left), onPressed: () => aoMudar(deslocar(-1))),
      ActionChip(
        avatar: const Icon(Icons.date_range, size: 18),
        label: Text(periodo.rotulo, style: const TextStyle(fontWeight: FontWeight.w700)),
        onPressed: () => _abrir(context),
      ),
      if (ehMes)
        IconButton.outlined(tooltip: 'Próximo mês', icon: const Icon(Icons.chevron_right), onPressed: () => aoMudar(deslocar(1))),
    ]);
  }

  Future<void> _abrir(BuildContext context) async {
    final escolha = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, t, i) in [
              ('hoje', 'Hoje', Icons.today),
              ('dia', 'Escolher um dia', Icons.event),
              ('7', 'Últimos 7 dias', Icons.view_week),
              ('30', 'Últimos 30 dias', Icons.calendar_view_month),
              ('mes', 'Este mês', Icons.calendar_month),
              ('mesx', 'Escolher mês e ano', Icons.edit_calendar),
              ('ano', 'Este ano', Icons.calendar_today),
              ('anox', 'Escolher ano', Icons.event_note),
              ('intervalo', 'Intervalo de datas', Icons.date_range),
              if (historico != null) ('tudo', 'Todo o histórico', Icons.all_inclusive),
            ])
              ListTile(leading: Icon(i), title: Text(t), onTap: () => Navigator.pop(c, k)),
          ]),
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;
    switch (escolha) {
      case 'hoje':
        aoMudar(Periodo.dia(hoje));
      case 'dia':
        final d = await showDatePicker(context: context, initialDate: hoje, firstDate: DateTime(2015), lastDate: DateTime(2100));
        if (d != null) aoMudar(Periodo.dia(d));
      case '7':
        aoMudar(Periodo.ultimosDias(hoje, 7));
      case '30':
        aoMudar(Periodo.ultimosDias(hoje, 30));
      case 'mes':
        aoMudar(Periodo.mes(hoje.year, hoje.month));
      case 'mesx':
        final m = await _escolherMes(context, periodo.inicio);
        if (m != null) aoMudar(Periodo.mes(m.year, m.month));
      case 'ano':
        aoMudar(Periodo.ano(hoje.year));
      case 'anox':
        final a = await _escolherAno(context, periodo.inicio.year);
        if (a != null) aoMudar(Periodo.ano(a));
      case 'intervalo':
        final r = await showDateRangePicker(
            context: context,
            firstDate: DateTime(2015),
            lastDate: DateTime(2100),
            initialDateRange: DateTimeRange(start: periodo.inicio, end: periodo.fim.subtract(const Duration(days: 1))));
        if (r != null) aoMudar(Periodo.intervalo(r.start, r.end));
      case 'tudo':
        aoMudar(await historico!());
    }
  }

  Future<int?> _escolherAno(BuildContext context, int atual) => showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('Ano'), children: [
          for (var a = hoje.year + 1; a >= 2020; a--)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(c, a),
                child: Text('$a', style: TextStyle(fontWeight: a == atual ? FontWeight.w800 : FontWeight.normal))),
        ]),
      );

  Future<DateTime?> _escolherMes(BuildContext context, DateTime atual) async {
    var ano = atual.year;
    return showDialog<DateTime>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Row(children: [
            IconButton(tooltip: 'Ano anterior', onPressed: () => set(() => ano--), icon: const Icon(Icons.chevron_left)),
            Expanded(child: Text('$ano', textAlign: TextAlign.center)),
            IconButton(tooltip: 'Próximo ano', onPressed: () => set(() => ano++), icon: const Icon(Icons.chevron_right)),
          ]),
          content: SizedBox(
            width: 320,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (var m = 1; m <= 12; m++)
                SizedBox(
                  width: 92,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(c, DateTime(ano, m)),
                    child: Text(Fmt.mesesCurto[m - 1]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Linha "rótulo .... valor" usada em resumos.
class LinhaValor extends StatelessWidget {
  final String rotulo;
  final String valor;
  final bool destaque;
  final Color? cor;
  const LinhaValor(this.rotulo, this.valor, {super.key, this.destaque = false, this.cor});

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(fontWeight: destaque ? FontWeight.w800 : FontWeight.w500, fontSize: destaque ? 16 : 14, color: cor);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [Expanded(child: Text(rotulo, style: estilo)), Text(valor, style: estilo)]),
    );
  }
}

/// Tabela rolável horizontalmente.
class Tabela extends StatelessWidget {
  final List<String> colunas;
  final List<List<Widget>> linhas;
  final Set<int> numericas;
  final void Function(int)? aoTocar;
  const Tabela({super.key, required this.colunas, required this.linhas, this.numericas = const {}, this.aoTocar});

  @override
  Widget build(BuildContext context) {
    if (linhas.isEmpty) return const Vazio('Nada para mostrar no período.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        showCheckboxColumn: false,
        headingRowHeight: 40,
        dataRowMinHeight: 40,
        dataRowMaxHeight: 60,
        columnSpacing: 18,
        columns: [for (var i = 0; i < colunas.length; i++) DataColumn(label: Text(colunas[i]), numeric: numericas.contains(i))],
        rows: [
          for (var r = 0; r < linhas.length; r++)
            DataRow(
              onSelectChanged: aoTocar == null ? null : (_) => aoTocar!(r),
              cells: [for (final c in linhas[r]) DataCell(c)],
            ),
        ],
      ),
    );
  }
}

/// Diálogo de formulário genérico com rolagem (largura máx. 560).
Future<T?> abrirFormulario<T>(BuildContext context, {required String titulo, required Widget Function(BuildContext) corpo}) {
  final largo = MediaQuery.sizeOf(context).width >= 700;
  if (largo) {
    return showDialog<T>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(title: Text(titulo), automaticallyImplyLeading: false, actions: [
              IconButton(tooltip: 'Fechar', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c)),
            ]),
            body: corpo(c),
          ),
        ),
      ),
    );
  }
  return Navigator.of(context).push<T>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (c) => Scaffold(appBar: AppBar(title: Text(titulo)), body: corpo(c)),
  ));
}
